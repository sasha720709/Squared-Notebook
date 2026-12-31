import type { Key } from './lock';
import { seal, unseal } from './lock';
import { Library, tag, words, type Item } from './library';

/** A page as the app sends it: what it says, and a mark that changes with how it looks. Without one there is no picture of it. */
export type Leaf = { id: string; stamp?: string; about?: string; text?: string; found?: string };

/** One row holds at most 2 MB. */
const room = 1_800_000;
/** More than anybody has. The free plan holds 5 GB for all together. */
const most = 600_000_000;
/** Between two pages, where they are searched. */
const gap = '\u0001';

/** Without capitals and accents. */
const fold = (text: string) => text.normalize('NFKD').replace(/\p{M}+/gu, '').toLowerCase();

/**
 * The readable copy of one person's notebooks: the text of every page, and a picture of it. The ink isn't here, it stays on the
 * device and in iCloud. Everything but the ids lies here locked.
 */
export class Copy {
  constructor(private storage: DurableObjectStorage) { this.tables(); }
  private get sql() { return this.storage.sql; }

  tables() {
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS books (id TEXT PRIMARY KEY, stamp TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS texts (book TEXT NOT NULL, kind TEXT NOT NULL, part INTEGER NOT NULL, value BLOB NOT NULL, PRIMARY KEY (book, kind, part));
      CREATE TABLE IF NOT EXISTS leaves (book TEXT NOT NULL, page TEXT NOT NULL, want TEXT NOT NULL, have TEXT, sight TEXT, picture BLOB, PRIMARY KEY (book, page));
    `);
  }

  clear() { for (const table of ['books', 'texts', 'leaves']) this.sql.exec(`DELETE FROM ${table}`); }

  /** Only these are still there. Returns those that have changed, or whose pictures aren't all here yet. */
  compare(things: { id: string; stamp: string }[]): string[] {
    const known = new Map(this.sql.exec<{ id: string; stamp: string }>('SELECT id, stamp FROM books').toArray().map((one) => [one.id, one.stamp])), here = new Set(things.map((one) => one.id));
    for (const id of known.keys()) if (!here.has(id)) this.drop(id);
    const open = new Set(this.sql.exec<{ book: string }>('SELECT DISTINCT book FROM leaves WHERE have IS NOT want').toArray().map((one) => one.book));
    return things.filter((one) => known.get(one.id) !== one.stamp || open.has(one.id)).map((one) => one.id);
  }

  private drop(id: string) {
    this.sql.exec('DELETE FROM books WHERE id = ?', id);
    this.sql.exec('DELETE FROM texts WHERE book = ?', id);
    this.sql.exec('DELETE FROM leaves WHERE book = ?', id);
  }

  get full() { return this.sql.databaseSize > most; }

  /** What a notebook or a file says. Returns the pages whose pictures are needed. */
  take(key: Key, id: string, stamp: string, pages: Leaf[]): string[] {
    this.storage.transactionSync(() => {
      this.write(key, id, 'pages', JSON.stringify(pages.map(({ id, about, text }) => ({ id, about, text }))));
      this.write(key, id, 'words', pages.map((page) => fold([page.about, page.text, page.found].filter(Boolean).join('\n')).replaceAll(gap, ' ')).join(gap));
      const had = new Map(this.sql.exec<{ page: string; want: string }>('SELECT page, want FROM leaves WHERE book = ?', id).toArray().map((one) => [one.page, one.want]));
      for (const page of pages) {
        if (page.stamp && had.get(page.id) !== page.stamp) this.sql.exec('INSERT INTO leaves (book, page, want) VALUES (?, ?, ?) ON CONFLICT (book, page) DO UPDATE SET want = excluded.want', id, page.id, page.stamp);
        if (page.stamp) had.delete(page.id);
      }
      for (const page of had.keys()) this.sql.exec('DELETE FROM leaves WHERE book = ? AND page = ?', id, page);
      this.sql.exec('INSERT OR REPLACE INTO books VALUES (?, ?)', id, stamp);
    });
    const needed = new Set(this.sql.exec<{ page: string }>('SELECT page FROM leaves WHERE book = ? AND have IS NOT want', id).toArray().map((one) => one.page));
    return pages.filter((page) => needed.has(page.id)).map((page) => page.id);
  }

  /** The picture of a page. False if the page looks different by now, or is gone. */
  show(key: Key, book: string, page: string, stamp: string, sight: string, picture: Uint8Array): boolean {
    return this.sql.exec('UPDATE leaves SET have = want, sight = ?, picture = ? WHERE book = ? AND page = ? AND want = ?', sight, seal(key, picture), book, page, stamp).rowsWritten > 0;
  }

  private write(key: Key, book: string, kind: string, text: string) {
    this.sql.exec('DELETE FROM texts WHERE book = ? AND kind = ?', book, kind);
    const bytes = Buffer.from(text, 'utf8');
    for (let at = 0, part = 0; at < bytes.length || part === 0; at += room, part++) this.sql.exec('INSERT INTO texts VALUES (?, ?, ?, ?)', book, kind, part, seal(key, bytes.subarray(at, at + room)));
  }

  private read(key: Key, book: string, kind: string): string | undefined {
    const parts = this.sql.exec<{ value: ArrayBuffer }>('SELECT value FROM texts WHERE book = ? AND kind = ? ORDER BY part', book, kind).toArray();
    return parts.length ? Buffer.concat(parts.map((part) => unseal(key, part.value))).toString('utf8') : undefined;
  }

  pages(key: Key, book: string): Leaf[] | undefined {
    const text = this.read(key, book, 'pages');
    return text === undefined ? undefined : JSON.parse(text);
  }

  /** One page as it looks, if it was sent already. `old` if it has changed since. */
  picture(key: Key, book: string, page: string): { picture: string; sight: unknown; old: boolean } | undefined {
    const row = this.sql.exec<{ want: string; have: string | null; sight: string; picture: ArrayBuffer | null }>('SELECT want, have, sight, picture FROM leaves WHERE book = ? AND page = ?', book, page).toArray()[0];
    return row?.picture ? { picture: unseal(key, row.picture).toString('base64'), sight: JSON.parse(row.sight), old: row.have !== row.want } : undefined;
  }

  // Searching

  /** What has the words in its name, and then the pages that say them, the best first. */
  find(key: Key, library: Library, request: string): string[] {
    const asked = [...new Set(fold(request).split(/[^\p{L}\p{N}]+/u).filter((word) => word.length > 1 || /\p{N}/u.test(word)))];
    if (!asked.length) return [];
    type Hit = { item: Item; page?: number; points: number };
    const things: Item[] = [...library.recent.map((it) => ({ kind: 'notebook' as const, it })), ...library.files.map((it) => ({ kind: 'document' as const, it })), ...library.folders.map((it) => ({ kind: 'folder' as const, it }))];
    const named = things.filter((item) => { const name = fold([item.it.name, ...library.place(item)].join(' ')); return asked.every((word) => name.includes(word)); });
    // How often each word is on each page.
    const leaves: { item: Item; page: number; counts: number[] }[] = [];
    for (const item of things) {
      if (item.kind === 'folder') continue;
      const all = item.kind === 'document' && item.it.text !== undefined ? fold(item.it.text) : this.read(key, item.it.id, 'words');
      all?.split(gap).forEach((text, page) => leaves.push({ item, page, counts: asked.map((word) => count(text, word)) }));
    }
    const rare = asked.map((_, at) => { const having = leaves.filter((leaf) => leaf.counts[at] > 0).length; return Math.log(1 + (leaves.length - having + 0.5) / (having + 0.5)); });
    const said: Hit[] = leaves.map(({ item, page, counts }) => ({ item, page, points: counts.reduce((sum, n, at) => sum + rare[at] * n * 2.2 / (n + 1.2), 0) })).filter((hit) => hit.points > 0).sort((a, b) => b.points - a.points);
    const texts = new Map<string, Leaf[]>();
    const about = (item: Item, page: number) => {
      if (item.kind === 'document' && item.it.text !== undefined) return item.it.text;
      if (!texts.has(item.it.id)) texts.set(item.it.id, this.pages(key, item.it.id) ?? []);
      const leaf = texts.get(item.it.id)![page];
      return leaf?.about || leaf?.text || '';
    };
    return [...named.map((item) => ({ item, page: undefined })), ...said].slice(0, 20).map(({ item, page }) => {
      const what = page === undefined || item.kind === 'folder' ? item.kind : `page ${page + 1} of`, more = page === undefined ? library.place(item).join(' › ') : about(item, page).replace(/\s+/g, ' ');
      return `[${tag(item.kind, item.it.id)}] ${what} “${item.it.name}”` + (more ? `: ${more.slice(0, 220)}` : '');
    });
  }
}

/** How often a word is there. Another form of it, such as a plural, counts less. A Hebrew word may have letters in front, such as “and” or “the”. */
function count(text: string, word: string): number {
  const start = word.length > 4 ? word.slice(0, Math.max(4, word.length - 2)) : word;
  let n = 0;
  for (let at = text.indexOf(start); at >= 0; at = text.indexOf(start, at + start.length)) {
    let from = at;
    while (from > 0 && at - from < 2 && 'והבלמשכ'.includes(text[from - 1])) from--;
    if (from > 0 && letter.test(text[from - 1]) && letter.test(text[at - 1])) continue;
    let end = at + start.length;
    while (end < text.length && end - at < word.length + 4 && letter.test(text[end])) end++;
    if (end - at >= word.length + 4) continue;
    if (text.startsWith(word, at) && end === at + word.length) n += 1;
    else if (word.length > 4) n += 0.6;
  }
  return n;
}
const letter = /[\p{L}\p{N}]/u;

/** The pages asked for, as far as there is room. */
export function gather(pages: Leaf[], from: unknown, to: unknown): string {
  const number = (value: unknown, usual: number) => Number.isInteger(value) ? value as number : usual, count = pages.length;
  const first = Math.min(Math.max(number(from, 1), 1), count), last = Math.min(Math.max(number(to, count), first), count), parts: string[] = [];
  let left = 60_000;
  for (let page = first; page <= last; page++) {
    const text = words(pages[page - 1].text);
    if (text.length >= left) { parts.push(`There was no room for pages ${page} to ${last}. Read them separately if you need them.`); break; }
    left -= text.length;
    parts.push(`## Page ${page} of ${count}\n${text || '(No text. Look at the picture if it may matter.)'}`);
  }
  return parts.join('\n\n');
}
