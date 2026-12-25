# Packs PNG frames into one file for the app: b'AEFS', fps, count, width, height (int32 BE), then
# for each frame int32 length + WebP bytes.
import sys, glob, io, struct
from PIL import Image
src, out, fps, q = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
opaque = len(sys.argv) > 5 and sys.argv[5] == 'opaque'
files = sorted(glob.glob(src + '/f*.png'))
frames = []
for f in files:
    im = Image.open(f).convert('RGBA')
    if opaque: im = im.convert('RGB')
    b = io.BytesIO(); im.save(b, 'WEBP', quality=q, method=4, alpha_quality=100); frames.append(b.getvalue())
w, h = Image.open(files[0]).size
with open(out, 'wb') as o:
    o.write(b'AEFS' + struct.pack('>iiii', fps, len(frames), w, h))
    for fb in frames: o.write(struct.pack('>i', len(fb)) + fb)
print(out, len(frames), sum(map(len, frames)) // 1024, 'KB')
