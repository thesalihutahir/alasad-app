// node vid.js scene o seconds out.mp4 [extra]  -> 30 fps, 1280 wide (720 for portrait), no sound
const { chromium } = require('playwright'); const { spawn } = require('child_process');
(async () => {
  const [scene, o, secs, out, extra] = process.argv.slice(2);
  const W = o === 'port' ? 1080 : 1920, H = o === 'port' ? 1920 : 1080;
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: W, height: H } });
  p.on('pageerror', e => console.log('ERR', e.message));
  const bgf = o === 'port' ? 'sheikh2.webp' : 'sheikh1.webp';
  await p.goto(`file://${__dirname}/stage.html?scene=${scene}&o=${o}&bg=${bgf}${extra || ''}`);
  await p.evaluate(() => window.ready);
  const scale = o === 'port' ? '720:1280' : '1280:720';
  const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-framerate', '30', '-i', '-', '-vf', `scale=${scale}:flags=lanczos,format=yuv420p`, '-c:v', 'libx264', '-preset', 'medium', '-crf', '20', '-movflags', '+faststart', out], { stdio: ['pipe', 'inherit', 'inherit'] });
  const n = Math.round(+secs * 30);
  for (let i = 0; i < n; i++) {
    const t = i / 30;
    await p.evaluate(([x, s]) => { window.render(x); window.setBg(s); }, [t, 1 + 0.06 * t / +secs]);
    const buf = await p.screenshot({ type: 'jpeg', quality: 92 });
    if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r));
  }
  ff.stdin.end(); await new Promise(r => ff.on('close', r)); await b.close();
})();
