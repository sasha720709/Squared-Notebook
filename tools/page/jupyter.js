// What the web side puts into Jupyter files (its own tags, tables, pictures, colours), each with what has to come out. `node jupyter.js`
const {chromium}=require('playwright');
const page = process.env.PAGE || require('path').resolve(__dirname, '../../answers.html');
const P='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
const att={'image (1).png':{'image/png':P},'a b.png':{'image/png':P},'image.png':{'image/png':P}};
const T='```';
const cases=[
 ['wrapped','one line\nand the next','p:one line and the next'],
 ['hard break','one line  \nand the next','p:one line|p:and the next'],
 ['list wrapped','- a\n  b\n- c','ul:a b/c'],
 ['plus list','+ a\n+ b','ul:a/b'],
 ['setext','Title\n=====\ntext\n\nSub\n---\nmore','h3:Title|p:text|h3:Sub|p:more'],
 ['rule','text\n\n---\n\nmore','p:text|p:more'],
 ['rule stars','text\n\n* * *\n\nmore','p:text|p:more'],
 ['list then rule','- item\n---\nmore','ul:item|p:more'],
 ['table','| a | b |\n|---|---|\n| `x|y` | 1 \\| 2 |\nafter','table:a,b/x|y,1 | 2|p:after'],
 ['table without edges','a | b\n--- | ---\n1 | 2','table:a,b/1,2'],
 ['dollars','costs 5\\$ and 7\\$ here','p:costs 5$ and 7$ here'],
 ['math','so \\\\(x^2\\\\) is','p:so x2 is'],
 ['placeholder','write <your_name> here','p:write <your_name> here'],
 ['picture names','![i](attachment:image%20%281%29.png)\n![i](attachment:image%20(1).png)\n![i](attachment:a%20b.png)\n\ntext ![i](attachment:image.png) more','img|img|img|p:text|img|p:more'],
 ['picture tag','<p align="center"><img src="attachment:image.png" width="300" alt="x"/></p>\n<img width=50% src=\'attachment:image.png\'>','img|img'],
 ['picture data','![x](data:image/png;base64,'+P+')','img'],
 ['missing picture','![tree](images/tree.png) and ![](pics/leaf.png) and ![z](attachment:gone.png)','p:tree and leaf.png and z'],
 ['badge','[![Open In Colab](https://colab.research.google.com/assets/colab-badge.svg)](https://colab.research.google.com/x)','p:Open In Colab (https://colab.research.google.com/x)'],
 ['badge tag','<a href="https://colab.research.google.com/x" target="_parent"><img src="https://colab.research.google.com/assets/colab-badge.svg" alt="Open In Colab"/></a>','p:Open In Colab (https://colab.research.google.com/x)'],
 ['fence','before\n'+T+'html\n<div class="a">*x* $y$ &lt;</div>\n'+T+'\nafter','p:before|pre:<div class="a">*x* $y$ &lt;</div>|p:after'],
 ['fence in a list','1. first\n   '+T+'python\n   x = 1\n     y = 2\n   '+T+'\n2. second','ol:first|pre:x = 1\n  y = 2|ol:second'],
 ['tilde','~~~\na\n~~~\nb','pre:a|p:b'],
 ['three on a line',T+'x = 1'+T+' is code\nand this not','p:x = 1 is code and this not'],
 ['open fence',T+'\nnever closed','pre:never closed'],
 ['inline code','call `<b>f</b>` and ``a`b`` and `x_1*y_2*z`','p:call <b>f</b> and a\u2032b and x_1*y_2*z'],
 ['marks','***both*** and __bold__ and *it* and _it_ and snake_case_name and 2 * 3 * 4 and **a *b* c**','p:both and bold and it and it and snake_case_name and 2 * 3 * 4 and a b c'],
 ['html list','<ol start="3"><li>c</li><li>d</li></ol><ul>\n<li>x</li>\n<li>y</li></ul>','ol:c/d|ul:x/y'],
 ['nested html list','<ul><li>a<ul><li>b</li></ul></li><li>c</li></ul>','ul:a/b/c'],
 ['html heading','<h3 align="center">Title<br>two</h3>text','h4:Title two|p:text'],
 ['entities','&lt;tag&gt; &amp; &rarr; &#8804; x','p:<tag> & \u2192 \u2264 x'],
 ['paragraphs','<p>one</p><p>two<br/>three</p>','p:one|p:two|p:three'],
 ['style','<style>\n.x{color:red}\n</style>\n<script>let a=1</script>text<!-- no\nno -->','p:text'],
 ['quote','> **Note:** read\n> this first\n\nthen','p:Note: read this first|p:then'],
 ['raised','n\u226410<sup>6</sup> and x<sub>1</sub>, 1<sup>st</sup>','p:n\u2264106 and x1, 1st'],
 ['raised math','2<sup>$n$</sup>','p:2n'],
 ['letters','a. first\nb. second\n(3) third','p:a. first|p:b. second|p:(3) third'],
 ['letters he','\u05e1\u05e2\u05d9\u05e4\u05d9\u05dd:\n\u05d0. \u05db\u05ea\u05d1\u05d5\n\u05d1. \u05d4\u05d5\u05db\u05d9\u05d7\u05d5','p:\u05e1\u05e2\u05d9\u05e4\u05d9\u05dd:|p:\u05d0. \u05db\u05ea\u05d1\u05d5|p:\u05d1. \u05d4\u05d5\u05db\u05d9\u05d7\u05d5'],
 ['blank between','1. a\n\n2. b\n\n   more','ol:a/b|p:more'],
 ['equation','\\begin{equation}\nx=1\n\\end{equation}\ntext','p:x=1 text'],
 ['align in dollars','$$\n\\begin{aligned}\na&=b\\\\\nc&=d\n\\end{aligned}\n$$','p:'],
 ['pre','<pre>\nfor i in x:\n    print(i &lt; 3)\n</pre>','pre:for i in x:\n    print(i < 3)'],
 ['code tag','<code>a_b_c</code> and <code>x&lt;y</code>','p:a_b_c and x<y'],
 ['link','[the docs](https://x.org/a_b_c "title") and [next](#next) and [file](data.csv) and a[0](1)','p:the docs (https://x.org/a_b_c) and next and file and a[0](1)'],
 ['bold with a break','<b>one<br>two</b>','p:one|p:two'],
 ['email','<https://x.org> and <a@b.c>','p:https://x.org and <a@b.c>'],
 ['pipe in text','a || b is or\nnext','p:a || b is or next'],
 ['comment','a <!-- b --> c','p:a  c'],
 ['struck','a ~~b~~ c by \\@me \\\\ and 1\\. x, \\alpha','p:a b c by @me \\ and 1. x, \\alpha'],
 ['task','- [ ] do\n- [x] done','ul:[ ] do/[x] done'],
];
(async()=>{
  const b=await chromium.launch(),p=await b.newPage({viewport:{width:467,height:788}});
  p.on('pageerror',e=>console.log('ERR',e.message));
  await p.goto('file://' + page);
  let bad=0;
  for(const [name,t,want] of cases){
    const got=await p.evaluate(async([t,att])=>{
      try{await book(JSON.stringify({cells:[{cell_type:'markdown',source:t,attachments:att}]}),788)}catch(e){return 'THROWS '+e.message}
      const o=document.querySelector('.paper'),words=e=>{const c=e.cloneNode(true);c.querySelectorAll('.katex-mathml,annotation').forEach(x=>x.remove());return c.textContent.replace(/[\u200b\u2066\u2069]/g,'')};
      return [...o.children].map(e=>{const k=e.tagName.toLowerCase();if(k==='img')return 'img';if(k==='ul'||k==='ol')return k+':'+[...e.children].map(words).join('/');if(k==='table')return 'table:'+[...e.rows].map(r=>[...r.cells].map(words).join(',')).join('/');return k+':'+words(e)}).join('|');
    },[t,att]);
    const ok=want.endsWith(':')?got.startsWith(want)&&!got.includes('ParseError'):got===want;
    if(!ok){bad++;console.log(`WRONG ${name}\n   got  ${JSON.stringify(got)}\n   want ${JSON.stringify(want)}`)}
  }
  console.log(bad,'of',cases.length,'wrong');
  await b.close();
})();
