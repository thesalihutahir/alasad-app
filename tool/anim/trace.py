import numpy as np, json
from PIL import Image
from skimage import measure
out={}
for o in ['land','port']:
    im=np.asarray(Image.open('/home/user/alasad-app/assets/images/live_imprint_%s.png'%o).convert('RGBA')).astype(float)
    H,W=im.shape[:2]; a=im[...,3]/255; R,G,B=[im[...,i]*a for i in range(3)]
    # Solve premultiplied colour = fo*orange + fb*brown (shadow is black).
    M=np.array([[208,67],[117,46],[0,22]],float); Mi=np.linalg.pinv(M)
    f=np.einsum('ij,jhw->ihw',Mi,np.stack([R,G,B])); err=np.linalg.norm(np.einsum('ij,jhw->ihw',M,f)-np.stack([R,G,B]),axis=0)
    ok=(err<30)&(R>=G)
    fo=np.clip(f[0],0,1)*ok; fb=np.clip(f[1],0,1)*ok
    res={}
    for corner,(y0,y1) in {'top':(0,80),'bottom':(H-130,H)}.items():
        O=np.zeros_like(fo); Bm=np.zeros_like(fb); O[y0:y1]=fo[y0:y1]; Bm[y0:y1]=fb[y0:y1]
        # brown's left edge where its left neighbour is background -> line x = a*y + b
        pts=[]
        for y in range(y0,y1):
            xs=np.where(Bm[y]>0.5)[0]
            if len(xs)==0: continue
            x=xs[0]
            if x>3 and O[y,x-3]<0.1 and Bm[y,x-3]<0.1: pts.append((y,x))
        pts=np.array(pts); A=np.polyfit(pts[:,0],pts[:,1],1)
        yy,xx=np.mgrid[0:H,0:W]
        hidden=(xx>A[0]*yy+A[1]-1)&(O>0.5)
        Bfull=np.maximum(Bm,hidden.astype(float))
        for name,F in [('orange',O),('brown',Bfull)]:
            P=np.pad(F,40,mode='edge')
            cs=measure.find_contours(P,0.5)
            c=max(cs,key=len)
            c=measure.approximate_polygon(c,0.35)
            res[f'{corner}_{name}']=[[round(x-40,1),round(y-40,1)] for y,x in c]
            print(o,corner,name,len(c))
    out[o]=res
json.dump(out,open('corners.json','w'))
open('corners.js','w').write('const CORNERS = '+json.dumps(out)+';\n')
