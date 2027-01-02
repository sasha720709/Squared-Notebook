// node fuzz.js <how many> [seed] [jupyter]: the pieces of pieces.js, broken in every way that an AI or a cut connection
// might break them. Nothing may stop the page, take long, or lose all of the text.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { broken, start } = require('./broken.js');
const page = process.env.PAGE || path.resolve(__dirname, '../../answers.html');
const many = +process.argv[2] || 300, note = process.argv[4] === 'jupyter';
start(+process.argv[3] || 1, note); fs.mkdirSync('/tmp/fz', { recursive: true });
const plain = (t) => t.replace(/\\[a-zA-Z]+/g, ' ').replace(/[^\p{L}]/gu, '').length;
(async () => {
  let b = await chromium.launch(), p, wrong = 0, slow = [];
  const open = async () => { p = await b.newPage({ viewport: { width: 467, height: 788 } }); p.on('pageerror', (e) => { wrong++; console.log('ERROR', e.message); }); await p.goto('file://' + page); };
  await open();
  for (let k = 0; k < many; k++) {
    const text = broken();
    const work = p.evaluate(async ([text, note]) => {
      const start = performance.now();
      if (note) { await book(JSON.stringify({ cells: [{ cell_type: 'markdown', source: text }, { cell_type: 'code', source: text, outputs: [{ output_type: 'display_data', data: { 'text/html': text } }, { output_type: 'stream', text }] }] }), 788); } else { await paper('', '', text, 788); }
      const shown = document.querySelector('.paper')?.innerText ?? '', middle = performance.now();
      const file = note ? '' : await texFile('', '', text);
      return { shown, file: (file ?? '').length, first: middle - start, second: performance.now() - middle, out: outcome() };
    }, [text, note]).catch((e) => ({ failed: e.message.slice(0, 400) }));
    const done = await Promise.race([work, new Promise((r) => setTimeout(() => r({ hangs: true }), 15000))]);
    const why = done.hangs ? 'HANGS' : done.failed ? 'FAILED ' + done.failed : done.first + done.second > 1500 ? `SLOW ${Math.round(done.first)} + ${Math.round(done.second)} ms` : !note && plain(text) > 60 && !done.shown.trim() ? 'EMPTY' : !note && !done.file ? 'NO FILE' : '';
    if (!done.hangs && !done.failed) slow.push(done.first + done.second);
    if (why) { wrong++; fs.writeFileSync(`/tmp/fz/${note ? 'n' : 'p'}${process.argv[3] || 1}_${k}.txt`, text); console.log(k, why, JSON.stringify(text.slice(0, 160))); }
    if (done.hangs) { await b.close().catch(() => {}); b = await chromium.launch(); await open(); }
  }
  slow.sort((a, z) => a - z);
  console.log(`${many} tried, ${wrong} wrong, half of them within ${Math.round(slow[slow.length >> 1])} ms, the slowest ${Math.round(slow[slow.length - 1])} ms`);
  await b.close().catch(() => {});
})();
