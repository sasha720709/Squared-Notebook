// node latex.js <out folder>: the LaTeX file of every sample and of every small piece.
const { chromium } = require('playwright'), fs = require('fs');
const page = process.env.PAGE || require('path').resolve(__dirname, '../../answers.html');
const swift = fs.readFileSync(__dirname + '/../../try/papers.swift', 'utf8'), out = process.argv[2];
const docs = [...swift.matchAll(/static let (\w+) = #"""\n([\s\S]*?)\n"""#/g)].map((m) => ['doc_' + m[1], m[2], 'A title & more', 'Somebody\n\n2027']);
docs.push(['doc_all', fs.readFileSync(__dirname + '/all.tex', 'utf8'), '', '']);
docs.push(['doc_mark', fs.readFileSync(__dirname + '/mark.tex', 'utf8'), '', '']);
const src = fs.readFileSync(__dirname + '/pieces.js', 'utf8'), a = src.indexOf('const all = ['), b = src.indexOf('\n];\n', a);
const all = eval(src.slice(a + 'const all = '.length, b + 2));
all.forEach(([name, tex], i) => docs.push([`p${String(i).padStart(2, '0')}_${name.replace(/[^a-z]+/gi, '_')}`, tex, '', '']));
(async () => {
  const br = await chromium.launch(), p = await br.newPage({ viewport: { width: 467, height: 788 } });
  await p.goto('file://' + page);
  for (const [name, tex, title, lines] of docs) fs.writeFileSync(`${out}/${name}.tex`, await p.evaluate(async ([a, b, c]) => { await paper('', '', c, 788); return texFile(a, b, c); }, [title, lines, tex]));
  console.log(docs.length, 'files');
  await br.close();
})();
