// node doc.js <text> <out folder>: the pages of one typed document.
const { chromium } = require('playwright'), fs = require('fs');
const page = process.env.PAGE || require('path').resolve(__dirname, '../../answers.html');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 467, height: 788 }, deviceScaleFactor: 1.6 });
  p.on('pageerror', (e) => console.log('ERROR', e.message));
  await p.goto('file://' + page);
  const cuts = await p.evaluate(async (t) => paper('', '', t, 788), fs.readFileSync(process.argv[2], 'utf8'));
  console.log(cuts.length, 'pages', JSON.stringify(await p.evaluate(() => outcome())));
  for (let i = 0; i < cuts.length; i++) {
    await p.evaluate(([a, z, n, all]) => part(a, z, n, all), [cuts[i][0], cuts[i][1], i + 1, cuts.length]);
    await p.screenshot({ path: `${process.argv[3]}/d_${i + 1}.png` });
  }
  await b.close();
})();
