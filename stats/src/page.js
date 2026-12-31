const DAY = 86400000, $ = (id) => document.getElementById(id);
const dayOf = (time) => new Date(time).toISOString().slice(0, 10), timeOf = (date) => Date.parse(date);
/** The day on this device, as the app counts it. */
const today = () => { const now = new Date(); return Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()); };
const monday = (time) => time - ((new Date(time).getUTCDay() + 6) % 7) * DAY;
const short = (time) => new Date(time).toLocaleDateString('en', { day: 'numeric', month: 'short', timeZone: 'UTC' });
const whole = (n) => Math.round(n).toLocaleString('en'), part = (n) => (n > 0 && n < 0.01 ? '<1%' : Math.round(n * 100) + '%');
const many = (n, one, more = one + 's') => `${whole(n)} ${n === 1 ? one : more}`;

const FEATURES = { write: 'Writing by hand', ask: 'Asking the AI', circle: 'Circling something', talk: 'Round button (talk or type)', organize: 'Organize', type: 'Typing up a notebook', canvas: 'Canvas', board: 'Whiteboard', pdf: 'PDF or slides', photo: 'Photos', scan: 'Scanning', paste: 'Pasting', shape: 'Exact shapes', laser: 'Laser pointer', ruler: 'Ruler', highlight: 'Highlighter', search: 'Search', reading: 'Reading mode', tabs: 'Tabs', share: 'Sharing', export: 'Exporting everything', goodnotes: 'Moving from GoodNotes', look: 'Changing the look', arrange: 'Arranging the buttons', claude: 'Claude from outside (MCP)', 'key-claude': 'Own Claude key', 'key-gemini': 'Own Gemini key', 'key-other': 'Another AI’s key', local: 'AI on the device', icloud: 'Saving in iCloud', drive: 'Saving in Google Drive', cloud: 'Saving in our cloud' };
const LANGUAGES = { en: 'English', ru: 'Russian', he: 'Hebrew', ar: 'Arabic', de: 'German', fr: 'French', es: 'Spanish', it: 'Italian', other: 'Another' };
const lands = new Intl.DisplayNames('en', { type: 'region' });
const land = (code) => { try { return lands.of(code); } catch { return code; } };

let range = 30, who = 'app', example = false, got = null, asked = 0;

// MARK: Making things. Every text goes in as text.

function make(tag, about = {}, ...inside) {
  const svg = ['svg', 'g', 'path', 'rect', 'line', 'circle', 'text'].includes(tag);
  const one = svg ? document.createElementNS('http://www.w3.org/2000/svg', tag) : document.createElement(tag);
  for (const [name, value] of Object.entries(about)) if (value !== undefined) name === 'class' ? one.setAttribute('class', value) : name.startsWith('on') ? one.addEventListener(name.slice(2), value) : name === 'style' ? one.style.cssText = value : one.setAttribute(name, value);
  one.append(...inside.filter((it) => it !== null && it !== undefined));
  return one;
}
const card = (size, ...inside) => make('div', { class: 'card ' + size }, ...inside);

const tip = $('tip');
function point(x, y, value, ...lines) {
  tip.replaceChildren(make('b', {}, value), ...lines.map((line) => make('div', { class: 'soft' }, line)));
  tip.hidden = false;
  const box = tip.getBoundingClientRect();
  tip.style.left = Math.max(8, Math.min(innerWidth - box.width - 8, x - box.width / 2)) + 'px';
  tip.style.top = (y - box.height - 14 < 8 ? y + 18 : y - box.height - 14) + 'px';
}
const unpoint = () => { tip.hidden = true; };
addEventListener('scroll', unpoint, { passive: true });

/** A round number at or above the highest value, and the steps to it. */
function scale(high) {
  const top = Math.max(high, 4), rough = top / 4, ten = 10 ** Math.floor(Math.log10(rough));
  const step = Math.max(1, [1, 2, 2.5, 5, 10].map((one) => one * ten).find((one) => one >= rough && (one % 1 === 0)) ?? ten * 10);
  return { top: step * Math.ceil(top / step), step };
}

/** Values over time, as columns or as a line. `points` are { time, n, name }. */
function chart(points, { line = false, unit, label }) {
  const holder = make('div'), high = 190, left = 34, bottom = 24;
  let at = -1;
  const draw = () => {
    const wide = holder.clientWidth || 600, { top, step } = scale(Math.max(0, ...points.map((one) => one.n)));
    const slot = (wide - left) / points.length, y = (n) => high - (n / top) * (high - 8), x = (index) => left + slot * (index + 0.5);
    const svg = make('svg', { viewBox: `0 0 ${wide} ${high + bottom}`, height: high + bottom, role: 'img', tabindex: 0, 'aria-label': `${label}. ${points.map((one) => `${one.name}: ${one.n}`).slice(-14).join(', ')}` });
    for (let n = 0; n <= top; n += step) svg.append(make('line', { x1: left, x2: wide, y1: y(n), y2: y(n), stroke: 'var(--line)' }), make('text', { x: left - 8, y: y(n) + 4, 'text-anchor': 'end' }, n >= 10000 ? n / 1000 + 'K' : whole(n)));
    const every = Math.ceil(points.length / Math.max(2, Math.floor((wide - left) / 76)));
    points.forEach((one, index) => { if ((points.length - 1 - index) % every === 0 && x(index) - left > 14) svg.append(make('text', { x: Math.min(x(index), wide - 18), y: high + 18, 'text-anchor': 'middle' }, short(one.time))); });
    const cross = make('line', { y1: 8, y2: high, stroke: 'var(--soft)', visibility: 'hidden' }), marks = [];
    if (line) {
      const way = points.map((one, index) => `${index ? 'L' : 'M'}${x(index)} ${y(one.n)}`).join('');
      if (points.length) svg.append(make('path', { d: `${way}L${x(points.length - 1)} ${high}L${x(0)} ${high}Z`, fill: 'var(--wash)' }), make('path', { d: way, fill: 'none', stroke: 'var(--blue)', 'stroke-width': 2, 'stroke-linejoin': 'round', 'stroke-linecap': 'round' }));
      svg.append(cross);
    } else {
      const thick = Math.max(1, Math.min(24, slot - 2));
      points.forEach((one, index) => {
        if (!one.n) return;
        const r = Math.min(4, thick / 2, high - y(one.n)), a = x(index) - thick / 2, b = a + thick, t = y(one.n);
        const mark = make('path', { d: `M${a} ${high}V${t + r}Q${a} ${t} ${a + r} ${t}H${b - r}Q${b} ${t} ${b} ${t + r}V${high}Z`, fill: 'var(--blue)' });
        marks[index] = mark;
        svg.append(mark);
      });
    }
    const dot = make('circle', { r: 5, fill: 'var(--blue)', stroke: 'var(--card)', 'stroke-width': 2, visibility: 'hidden' });
    svg.append(dot);
    const show = (index) => {
      marks[at]?.removeAttribute('opacity');
      at = Math.max(0, Math.min(points.length - 1, index));
      const one = points[at], box = svg.getBoundingClientRect(), big = box.width / wide;
      if (!one) return;
      marks[at]?.setAttribute('opacity', 0.75);
      if (line) for (const [what, about] of [[cross, { x1: x(at), x2: x(at), visibility: 'visible' }], [dot, { cx: x(at), cy: y(one.n), visibility: 'visible' }]]) for (const [name, value] of Object.entries(about)) what.setAttribute(name, value);
      point(box.left + x(at) * big, box.top + y(one.n) * big, unit(one.n), one.name);
    };
    const hide = () => { marks[at]?.removeAttribute('opacity'); at = -1; for (const one of [cross, dot]) one.setAttribute('visibility', 'hidden'); unpoint(); };
    svg.addEventListener('pointermove', (event) => { const box = svg.getBoundingClientRect(); show(Math.floor(((event.clientX - box.left) * (wide / box.width) - left) / slot)); });
    svg.addEventListener('pointerleave', hide);
    svg.addEventListener('blur', hide);
    svg.addEventListener('keydown', (event) => { const go = { ArrowLeft: -1, ArrowRight: 1 }[event.key]; if (go) { event.preventDefault(); show(at < 0 ? points.length - 1 : at + go); } });
    holder.replaceChildren(svg);
  };
  let last = 0;
  new ResizeObserver(() => { if (holder.clientWidth !== last) { last = holder.clientWidth; draw(); } }).observe(holder);
  return make('div', {}, holder, table(['Date', 'Number'], points.map((one) => [one.name, whole(one.n)]).reverse()));
}

const table = (names, rows) => make('details', {}, make('summary', {}, 'As a table'), make('div', { class: 'scroll' }, make('table', {}, make('tr', {}, ...names.map((one) => make('th', {}, one))), ...rows.map(([first, ...rest]) => make('tr', {}, make('th', {}, first), ...rest.map((one) => make('td', {}, one)))))));

/** Lines of bars: [name, value, text at the end, more about it]. */
function bars(rows) {
  const top = Math.max(...rows.map((one) => one[1]), 0) || 1, holder = make('div', { class: 'bars' });
  for (const [name, n, text, about] of rows) {
    const track = make('div', { class: 'track' }, make('div', { class: 'bar', style: `width:calc((100% - 4.5rem) * ${n / top})` }), make('span', { class: 'small' }, text));
    if (about) { track.addEventListener('pointermove', (event) => point(event.clientX, event.clientY, text, about)); track.addEventListener('pointerleave', unpoint); }
    holder.append(make('span', { class: 'small' }, name), track);
  }
  return holder;
}

// MARK: Counting

function look(rows) {
  const sums = new Map();
  for (const [source, kind, day, name, n] of rows) {
    if (source !== who && source !== 'apple') continue;
    if (!sums.has(kind)) sums.set(kind, []);
    sums.get(kind).push([timeOf(day), name, n]);
  }
  return {
    all: (kind) => sums.get(kind) ?? [],
    /** Everything of a kind from one day to another, both included. */
    sum: (kind, from, to, name) => (sums.get(kind) ?? []).reduce((all, [time, its, n]) => (time >= from && time <= to && (name === undefined || its === name) ? all + n : all), 0),
    by: (kind, from, to) => {
      const all = {};
      for (const [time, name, n] of sums.get(kind) ?? []) if (time >= from && time <= to) all[name] = (all[name] ?? 0) + n;
      return Object.entries(all).sort((a, b) => b[1] - a[1]);
    },
    days: (kind, from, to) => {
      const all = {};
      for (const [time, , n] of sums.get(kind) ?? []) all[time] = (all[time] ?? 0) + n;
      return Array.from({ length: Math.round((to - from) / DAY) + 1 }, (_, index) => from + index * DAY).map((time) => ({ time, n: all[time] ?? 0, name: short(time) }));
    },
  };
}

/** How it went compared with as many days before. Few numbers say nothing, so then there is no percentage. */
function change(now, before) {
  if (now + before < 10) return null;
  if (!before) return { up: true, text: 'none before' };
  const more = now / before - 1;
  return { up: more > 0.02 ? true : more < -0.02 ? false : null, text: Math.abs(more) <= 0.02 ? 'as before' : `${more > 0 ? '▲' : '▼'} ${part(Math.abs(more))} ${more > 0 ? 'more' : 'fewer'}`, more };
}
const changed = (it, than) => (it ? make('p', { class: 'small ' + (it.up === true ? 'up' : it.up === false ? 'down' : 'soft') }, `${it.text} than ${than}`.replace('as before than', 'about the same as')) : make('p', { class: 'small soft' }, 'too few to compare'));
const tile = (size, label, value, ...below) => card(size, make('p', { class: 'soft small' }, label), make('p', { class: 'number' }, value), ...below);
const none = (text) => make('p', { class: 'soft', style: 'margin-top:12px' }, text);

/** Of the people who began in these days, how many opened it again `weeks` later (or the next day). */
function returned(see, when) {
  const wait = when === 0 ? 2 : when * 7 + 7, last = today() - wait * DAY, first = last - (Math.max(range, 28) - 1) * DAY;
  const all = see.sum('back', first, last, '0');
  return { all, back: when === 0 ? see.sum('back', first, last, '1') : see.sum('stay', first, last, String(when)), first, last };
}

function show() {
  const { rows, apple } = example ? pretend() : got, see = look(rows), now = today();
  const end = now - DAY, start = end - (range - 1) * DAY, before = start - range * DAY;
  // Apple is a day or two behind.
  const appleEnd = apple.until ? Math.min(end, timeOf(apple.until)) : end, appleStart = appleEnd - (range - 1) * DAY;
  const than = range === 7 ? 'the week before' : `the ${range} days before`, page = $('numbers');
  const downloads = see.sum('got', appleStart, appleEnd), past = see.sum('got', appleStart - range * DAY, appleStart - DAY), way = change(downloads, past);
  const people = see.sum('open', start, end) / range, peoplePast = see.sum('open', before, start - DAY) / range;
  const week = monday(now), lastWeek = see.sum('week', week - 7 * DAY, week - DAY), month = Date.parse(dayOf(now).slice(0, 8) + '01'), earlier = new Date(month); earlier.setUTCMonth(earlier.getUTCMonth() - 1);
  const later = [0, 1, 4].map((when) => returned(see, when));

  const noApple = !apple.on && !example;
  const verdict = noApple ? 'Not connected to Apple yet' : way?.more === undefined ? `${many(downloads, 'download')} in ${range} days` : way.up === null ? 'Downloads are steady' : `Downloads are ${way.up ? 'growing' : 'falling'}`;
  const top = make('div', { class: 'grid' },
    card('', make('p', { class: 'soft small' }, 'Downloads a day, first-time only, from Apple'), make('p', { class: 'verdict' }, verdict),
      noApple ? make('div', {}, none('Apple counts the downloads. Connect it once in Settings, and they come in every day.'), make('div', { class: 'row' }, make('button', { class: 'main', onclick: () => settings() }, 'Connect Apple')))
        : make('div', {}, way ? changed(way, `${than} (${whole(downloads)} after ${whole(past)})`) : null, chart(see.days('got', appleStart, appleEnd), { unit: (n) => many(n, 'download'), label: 'Downloads a day' }))),
    tile('c3', 'People a day, on average', people < 10 && people > 0 ? people.toFixed(1) : whole(people), changed(change(people * range, peoplePast * range), than)),
    tile('c3', 'People this week so far', whole(see.sum('week', week, now)), make('p', { class: 'small soft' }, `${whole(lastWeek)} in all of last week`)),
    tile('c3', 'People this month so far', whole(see.sum('month', month, now)), make('p', { class: 'small soft' }, `${whole(see.sum('month', +earlier, month - DAY))} in all of last month`)),
    tile('c3', 'People today so far', whole(see.sum('open', now, now)), make('p', { class: 'small soft' }, `${whole(see.sum('open', end, end))} yesterday`)),
    card('', make('h3', {}, 'People who opened the app, each day'), chart(see.days('open', start, end), { line: true, unit: (n) => many(n, 'person', 'people'), label: 'People a day' })),
  );

  // Who stays.
  const names = ['The next day', 'A week later', 'A month later'], hints = ['opened it again the day after they began', 'opened it between day 7 and 13', 'opened it between day 28 and 34'];
  const stay = make('div', { class: 'grid' }, ...later.map((one, index) => tile('c4', names[index], one.all ? part(one.back / one.all) : '–', make('p', { class: 'small soft' }, one.all ? `${whole(one.back)} of ${whole(one.all)} ${hints[index]}. They began ${short(one.first)} to ${short(one.last)}.` : `Nobody has had the app for long enough yet.`))));
  const weeks = [];
  for (let begin = monday(now - DAY) - 7 * DAY; begin >= now - (2 * range + 45) * DAY && weeks.length < 12; begin -= 7 * DAY) {
    const all = see.sum('back', begin, begin + 6 * DAY, '0');
    if (all) weeks.push([begin, all]);
  }
  const most = Math.min(8, Math.max(0, ...weeks.map(([begin]) => Math.floor((now - begin - 13 * DAY) / (7 * DAY)))));
  const heat = make('table', {}, make('tr', {}, ...['Began in the week of', 'People', ...Array.from({ length: most }, (_, index) => `Week ${index + 1}`)].map((one) => make('th', { style: 'text-align:' + (one.startsWith('Began') ? 'left' : 'center') }, one))));
  for (const [begin, all] of weeks) {
    const line = make('tr', {}, make('th', {}, short(begin)), make('td', {}, whole(all)));
    for (let turn = 1; turn <= most; turn++) {
      // Only once everybody of that week has had the whole time.
      if (begin + (6 + turn * 7 + 7) * DAY > now) { line.append(make('td')); continue; }
      const back = see.sum('stay', begin, begin + 6 * DAY, String(turn)), share = Math.min(1, back / all), text = `${whole(back)} of ${whole(all)} people`;
      line.append(make('td', { style: `background:rgba(var(--heat),${(0.06 + share * 0.5).toFixed(2)})`, onpointermove: (event) => point(event.clientX, event.clientY, part(share), text, `opened it again in week ${turn}`), onpointerleave: unpoint }, part(share)));
    }
    heat.append(line);
  }
  stay.append(card('', make('h3', {}, 'Week by week'), make('p', { class: 'soft small' }, 'Each line is the people who began in one week, and how many of them used the app in the weeks after.'), most ? make('div', { class: 'scroll heat' }, heat) : none('This fills once the first people have had the app for two weeks.')));

  // How far people get.
  const began = see.sum('back', start, end, '0'), step = (name) => see.sum('step', start, end, name);
  const steps = [['Downloaded', noApple ? 0 : see.sum('got', start, end)], ['Opened it', began], ['Wrote, added or asked something', step('made')], ['Used it on a second day', step('two')], ['Used it on five days', step('five')]].filter((one, index) => index || one[1]);
  const base = began || 1;
  const funnel = card('c6', make('h3', {}, 'From download to regular user'), make('p', { class: 'soft small' }, `People who began in these ${range} days. The newest still have time to get further.`),
    began ? bars(steps.map(([name, n]) => [name, n, whole(n), name === 'Downloaded' ? 'Apple counts them. Some never open the app, or switched counting off.' : part(n / base) + ' of those who opened it'])) : none('Nobody new yet.'));
  const seen = see.sum('seen', appleStart, appleEnd), gone = see.sum('gone', appleStart, appleEnd);
  const store = card('c6', make('h3', {}, 'In the App Store'), noApple ? none('Comes with Apple’s numbers.') : apple.reports !== 'on' && !example ? none('Page visits and deletions come once Apple’s daily reports are switched on.')
    : bars([['Saw the page', seen, whole(seen)], ['Downloaded', downloads, whole(downloads), seen ? part(downloads / seen) + ' of those who saw the page' : undefined], ['Downloaded again', see.sum('again', appleStart, appleEnd), whole(see.sum('again', appleStart, appleEnd))], ['Deleted', gone, whole(gone), 'Only from people who share data with app makers, and from five people a day on.']]));

  // What they use.
  const opens = see.sum('open', start, end), used = see.by('use', start, end), tried = Object.fromEntries(see.by('try', start, end));
  const features = card('', make('h3', {}, 'What people use'), make('p', { class: 'soft small' }, 'On how many of the days on which somebody opened the app they also used this.'),
    used.length && opens ? make('div', {}, bars(used.map(([name, n]) => [FEATURES[name] ?? name, n / opens, part(n / opens), `${many(tried[name] ?? 0, 'person', 'people')} tried it for the first time`])), table(['Feature', 'Share of days', 'Times (once a person a day)', 'First time ever'], used.map(([name, n]) => [FEATURES[name] ?? name, part(n / opens), whole(n), whole(tried[name] ?? 0)]))) : none('Nothing yet.'));
  const never = Object.keys(FEATURES).filter((name) => !used.some((one) => one[0] === name));
  if (!example && used.length && never.length) features.append(make('p', { class: 'soft small', style: 'margin-top:12px' }, 'Nobody used: ' + never.map((name) => FEATURES[name]).join(', ') + '.'));

  // Who they are.
  const split = (title, kind, name, from = start, to = end) => {
    const list = see.by(kind, from, to), all = list.reduce((sum, one) => sum + one[1], 0), first = list.slice(0, 7), rest = list.slice(7).reduce((sum, one) => sum + one[1], 0);
    return card('c6', make('h3', {}, title), all ? bars([...first.map(([its, n]) => [name(its), n, part(n / all), kind === 'land' ? many(n, 'download') : undefined]), ...(rest ? [['Others', rest, part(rest / all)]] : [])]) : none(kind === 'land' && noApple ? 'Comes with Apple’s numbers.' : 'Nothing yet.'));
  };
  page.replaceChildren(top,
    make('h2', {}, 'Who comes back'), make('p', { class: 'soft' }, 'Of the people who opened the app for the first time.'), stay,
    make('h2', {}, 'How far they get'), make('div', { class: 'grid' }, funnel, store),
    make('h2', {}, 'Features'), make('div', { class: 'grid' }, features),
    make('h2', {}, 'Who they are'), make('div', { class: 'grid' }, split('Countries, by downloads', 'land', land, appleStart, appleEnd), split('Language of the app', 'language', (one) => LANGUAGES[one] ?? one), split('Device', 'device', (one) => (one === 'iphone' ? 'iPhone' : 'iPad')), split('Version of the app', 'version', (one) => one), split('iPadOS and iOS', 'system', (one) => one)),
  );

  // What to know first.
  const note = $('note'), text = $('noteText'), button = $('noteButton'), empty = !got.rows.length;
  note.hidden = false;
  if (example) { text.textContent = 'These are made-up numbers, to show how the page will look.'; button.textContent = 'Show the real ones'; button.onclick = () => { example = false; show(); }; }
  else if (apple.trouble) { text.textContent = 'Apple: ' + apple.trouble; button.textContent = 'Settings'; button.onclick = () => settings(); }
  else if (empty) { text.textContent = 'There are no numbers yet. They begin with the first version of the app that counts, and with Apple’s once it is connected.'; button.textContent = 'Show an example'; button.onclick = () => { example = true; show(); }; }
  else note.hidden = true;
}

/** Made-up numbers with the shape of real ones. The same ones every time. */
function pretend() {
  let seed = 7;
  const chance = () => ((seed = (seed * 16807) % 2147483647) / 2147483647), rows = [], sums = {}, end = today(), long = 2 * range + 45;
  const add = (source, kind, time, name, n) => { if (n && time <= end) { const id = [source, kind, dayOf(time), name].join('|'); sums[id] = (sums[id] ?? 0) + n; } };
  const some = (n, share) => { let all = 0; for (let index = 0; index < n; index++) if (chance() < share) all++; return all; };
  const use = { write: 0.71, ask: 0.46, pdf: 0.31, highlight: 0.27, circle: 0.19, organize: 0.14, search: 0.13, tabs: 0.12, photo: 0.1, reading: 0.09, type: 0.08, shape: 0.07, share: 0.06, scan: 0.05, canvas: 0.05, board: 0.04, claude: 0.04, laser: 0.02, ruler: 0.02 };
  for (let ago = long; ago >= 0; ago--) {
    const time = end - ago * DAY, fresh = Math.round((5 + (long - ago) * (26 / long)) * (0.7 + chance() * 0.6) * ([5, 6].includes(new Date(time).getUTCDay()) ? 0.7 : 1));
    if (ago > 1) {
      add('apple', 'got', time, '', fresh); add('apple', 'seen', time, '', Math.round(fresh * (3.4 + chance()))); add('apple', 'gone', time, '', some(fresh, 0.17)); add('apple', 'again', time, '', some(fresh, 0.12));
      let left = fresh; for (const [code, share] of [['IL', 0.5], ['US', 0.4], ['RU', 0.4], ['CA', 0.4], ['AU', 0.4], ['IN', 1]]) { const n = some(left, share); add('apple', 'land', time, code, n); left -= n; }
    }
    for (const it of ['app', 'test']) {
      const began = it === 'app' ? some(fresh, 0.88) : some(1, 0.12);
      add(it, 'back', time, '0', began); add(it, 'step', time, 'made', some(began, 0.74)); add(it, 'step', time, 'two', some(began, 0.47)); add(it, 'step', time, 'five', ago > 6 ? some(began, 0.24) : 0);
      for (let index = 0; index < began; index++) {
        const loyal = chance(), pad = chance() < 0.8 ? 'ipad' : 'iphone', tongue = ['he', 'he', 'he', 'en', 'en', 'ru', 'ru', 'ar', 'es', 'de'][Math.floor(chance() * 10)];
        let week = -1, month = '', its = -1;
        for (let age = 0; age <= ago; age++) {
          const there = age === 0 || chance() < (loyal > 0.72 ? 0.55 : loyal > 0.5 ? 0.16 : 0.24 * 0.6 ** age);
          if (!there) continue;
          const at = time + age * DAY;
          add(it, 'open', at, '', 1); if (age) add(it, 'back', time, String(age), 1);
          if (monday(at) !== week) { week = monday(at); add(it, 'week', at, '', 1); }
          if (dayOf(at).slice(0, 7) !== month) { month = dayOf(at).slice(0, 7); add(it, 'month', at, '', 1); }
          if (Math.floor(age / 7) !== its) { its = Math.floor(age / 7); add(it, 'stay', time, String(its), 1); }
          add(it, 'device', at, pad, 1); add(it, 'language', at, tongue, 1); add(it, 'version', at, end - at < 12 * DAY ? '1.2' : '1.1', 1); add(it, 'system', at, chance() < 0.7 ? '27' : '26', 1);
          for (const [name, share] of Object.entries(use)) if (chance() < share) { add(it, 'use', at, name, 1); if (chance() < 0.15) add(it, 'try', at, name, 1); }
        }
      }
    }
  }
  for (const [id, n] of Object.entries(sums)) { const [source, kind, day, name] = id.split('|'); rows.push([source, kind, day, name, n]); }
  return { rows, apple: { on: true, reports: 'on', until: dayOf(end - 2 * DAY) } };
}

// MARK: Coming in, and what can be pressed

const send = (path, what, method = 'POST') => fetch(path, { method, headers: what ? { 'Content-Type': 'application/json' } : {}, body: what && JSON.stringify(what) });

function door(text, link) {
  $('inside').hidden = true; $('door').hidden = false; $('doorText').textContent = text; $('enter').hidden = !link;
  $('enter').onclick = async () => {
    $('enter').disabled = true;
    const answer = await send('/enter', { link }).catch(() => null);
    $('enter').disabled = false;
    if (answer?.ok) { history.replaceState(null, '', '/'); load(); }
    else if (answer?.status === 403) door('This link was used already or is too old. Make a new one in Settings on a device that is signed in, or ask Claude for one.');
    else $('doorText').textContent = 'That didn’t work. Please try again in a minute.';
  };
}

async function load() {
  const turn = ++asked;
  $('numbers').classList.add('busy');
  const answer = await fetch('/data?from=' + dayOf(today() - (2 * range + 45) * DAY)).catch(() => null);
  if (turn !== asked) return;
  $('numbers').classList.remove('busy');
  if (answer?.status === 401) return door('This page is private. To open it here, make a link in Settings on a device that is signed in.');
  if (!answer?.ok) { if (got) return; return door('The numbers can’t be loaded right now. Please try again later.'); }
  got = await answer.json();
  $('door').hidden = true; $('inside').hidden = false;
  show();
}

function pick(holder, choices, chosen, act) {
  const draw = () => holder.replaceChildren(...choices.map(([value, name]) => make('button', { 'aria-pressed': value === chosen, onclick: () => { chosen = value; draw(); act(value); } }, name)));
  draw();
}
pick($('range'), [[7, '7 days'], [30, '30 days'], [90, '90 days'], [365, 'Year']], range, (value) => { range = value; if (example) show(); load(); });
pick($('who'), [['app', 'App Store'], ['test', 'Testers']], who, (value) => { who = value; show(); });

function settings() {
  const { on, trouble, last, reports } = got.apple;
  $('appleState').textContent = !on ? 'Downloads, countries and visits of the store page come from Apple. For that, this page needs a key that can only read them.'
    : trouble ? trouble : (last ? `Connected. Last fetched ${new Date(last).toLocaleString('en')}.` : 'Connected.') + (reports === 'off' ? ' Page visits and deletions are not switched on at Apple yet.' : '');
  $('appleForm').hidden = on; $('connect').hidden = on; $('again').hidden = !on; $('disconnect').hidden = !on; $('keyTrouble').textContent = '';
  if (!$('settings').open) $('settings').showModal();
}
/** Not twice, and it shows that something is going on. */
const press = (id, act) => $(id).addEventListener('click', async () => { $(id).disabled = true; try { await act(); } finally { $(id).disabled = false; } });
$('more').onclick = () => settings();
$('close').onclick = () => $('settings').close();
press('connect', async () => {
  const file = $('keyFile').files[0];
  if (!file) { $('keyTrouble').textContent = 'Choose the key file first.'; return; }
  $('keyTrouble').textContent = 'Trying it with Apple…';
  const answer = await send('/apple', { key: await file.text(), id: $('keyId').value, issuer: $('issuer').value, vendor: $('vendor').value }).catch(() => null);
  if (!answer?.ok) { $('keyTrouble').textContent = (await answer?.json().catch(() => null))?.trouble ?? 'That didn’t work. Please try again.'; return; }
  $('keyFile').value = '';
  await load(); settings();
});
press('again', async () => { await send('/fetch').catch(() => null); await load(); settings(); });
press('disconnect', async () => { await send('/apple', undefined, 'DELETE').catch(() => null); await load(); settings(); });
press('makeLink', async () => {
  const answer = await send('/link').catch(() => null);
  if (!answer?.ok) return;
  $('linkBox').hidden = false; $('link').value = (await answer.json()).link; $('link').select();
  await navigator.clipboard?.writeText($('link').value).catch(() => null);
});
press('leave', async () => { await send('/leave').catch(() => null); location.reload(); });

const link = /^#([0-9a-f]{64})$/.exec(location.hash)?.[1];
if (link) door('Only you can see these numbers. This link works once.', link); else load();
