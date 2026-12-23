// node shot.js scene o t out [extra query]
const { chromium } = require('playwright');
(async () => {
  const [scene, o, t, out, extra] = process.argv.slice(2);
  const W = o === 'port' ? 1080 : 1920, H = o === 'port' ? 1920 : 1080;
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: W, height: H } });
  p.on('console', m => console.log('console:', m.text())); p.on('pageerror', e => console.log('ERR', e.message));
  const bgf = process.env.BG ? process.env.BG + '_' + o + '.png' : (o === 'port' ? 'sheikh2.webp' : 'sheikh1.webp');
  await p.goto(`file://${__dirname}/stage.html?scene=${scene}&o=${o}&bg=${bgf}${extra || ''}`);
  await p.evaluate(() => window.ready);
  for (const tt of t.split(',')) { await p.evaluate(x => window.render(x), +tt); await p.screenshot({ path: out.replace('%', tt) }); }
  await b.close();
})();
