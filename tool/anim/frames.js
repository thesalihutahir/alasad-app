// node frames.js what o secs fps scale outdir [clip]  -> PNG frames with a transparent background
const { chromium } = require('playwright'); const fs = require('fs');
(async () => {
  const [what, o, secs, fps, scale, outdir, clipArg] = process.argv.slice(2);
  const W = o === 'port' ? 1080 : 1920, H = o === 'port' ? 1920 : 1080;
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: +scale });
  p.on('pageerror', e => console.log('ERR', e.message));
  await p.goto(`file://${__dirname}/stage.html?scene=asset&what=${what}&o=${o}`);
  await p.evaluate(() => window.ready);
  fs.mkdirSync(outdir, { recursive: true });
  let clip;
  if (what === 'medal') {
    const m = await p.evaluate(() => window.medal);
    const half = m.md * 0.62 + 30;
    clip = { x: m.cx - half, y: m.cy - half, width: 2 * half, height: 2 * half };
    fs.writeFileSync(outdir + '/medal.json', JSON.stringify({ ...m, half }));
  }
  const n = Math.round(+secs * +fps) + 1;
  for (let i = 0; i < n; i++) {
    await p.evaluate(x => window.render(x), i / +fps);
    await p.screenshot({ path: `${outdir}/f${String(i).padStart(4, '0')}.png`, omitBackground: true, clip });
  }
  await b.close();
})();
