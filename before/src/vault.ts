import { deflateRawSync, inflateRawSync } from 'node:zlib';
import type { Key } from './lock';
import { seal, unseal } from './lock';
import { Library, tag, words, type Book, type File, type Folder, type Item, type Whole } from './library';

// Whole notebooks. The app locks everything before it leaves the device: here are only ids, sizes and times in the clear.
//
// A thing (a notebook, a folder, another file, how the app is set up) is one row with a short `head` for lists and a `value` that says
// everything about it. What is large lies in R2 as pieces that never change: `value` says which piece holds what.

export const kinds = ['notebook', 'folder', 'file', 'setup'] as const;
export type Kind = typeof kinds[number];
/** A page as it is read out: what it says. */
export type Leaf = { id: string; about?: string; text?: string; found?: string };
/** Where something lies: the piece, the first byte and how many. What is very large lies in several. */
type Piece = [blob: string, from: number, length: number];
type Value = { files?: Record<string, Piece[]>; sights?: Record<string, unknown> };

export type Sent = { base: number; head: Uint8Array; value: Uint8Array; blobs: string[]; pages?: Uint8Array };
export type Thing = { kind: Kind; id: string; rev: number; at: number; gone: boolean; value: ArrayBuffer | null };
export type Put = { rev: number } | { now: number } | { missing: string[] };

const minute = 60_000, day = 24 * 60 * minute;
/** So long an older version stays, and something that was deleted. */
export const month = 30 * day;
/** One row holds at most 2 MB. */
const room = 1_800_000;
/** Between two pages, where they are searched. */
const gap = '\u0001';

/** Without capitals and accents. */
const fold = (text: string) => text.normalize('NFKD').replace(/\p{M}+/gu, '').toLowerCase();

/** Texts lie there packed. */
export const open = <T>(key: Key, sealed: ArrayBuffer): T => JSON.parse(inflateRawSync(unseal(key, sealed)).toString('utf8'));
const shut = (key: Key, text: string | Uint8Array) => seal(key, deflateRawSync(text));

export class Vault {
  constructor(private storage: DurableObjectStorage) { this.tables(); }
  private get sql() { return this.storage.sql; }

  tables() {
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS items (kind TEXT NOT NULL, id TEXT NOT NULL, rev INTEGER NOT NULL, at INTEGER NOT NULL, gone INTEGER NOT NULL DEFAULT 0, head BLOB, value BLOB, blobs TEXT NOT NULL DEFAULT '', PRIMARY KEY (kind, id));
      CREATE INDEX IF NOT EXISTS revs ON items (rev);
      CREATE TABLE IF NOT EXISTS older (kind TEXT NOT NULL, id TEXT NOT NULL, rev INTEGER NOT NULL, written INTEGER NOT NULL, at INTEGER NOT NULL, value BLOB NOT NULL, blobs TEXT NOT NULL, PRIMARY KEY (kind, id, rev));
      CREATE TABLE IF NOT EXISTS blobs (id TEXT PRIMARY KEY, size INTEGER NOT NULL, at INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS texts (item TEXT NOT NULL, kind TEXT NOT NULL, part INTEGER NOT NULL, value BLOB NOT NULL, PRIMARY KEY (item, kind, part));
      CREATE TABLE IF NOT EXISTS counts (name TEXT PRIMARY KEY, n INTEGER NOT NULL);
    `);
  }

  private count(name: string) { return this.sql.exec<{ n: number }>('SELECT n FROM counts WHERE name = ?', name).toArray()[0]?.n ?? 0; }
  private setCount(name: string, n: number) { this.sql.exec('INSERT OR REPLACE INTO counts VALUES (?, ?)', name, n); }

  /** Whether anything was ever kept here. */
  get used() { return this.count('rev') > 0; }
  /** How much lies in R2. */
  get size() { return this.count('size'); }

  // Pieces

  has(id: string) { return this.sql.exec('SELECT 1 FROM blobs WHERE id = ?', id).toArray().length > 0; }

  /** Those of them that aren't here yet. The others stay at least another day, even if nothing needs them now. */
  missing(ids: string[]): string[] {
    return this.storage.transactionSync(() => ids.filter((id) => this.sql.exec('UPDATE blobs SET at = ? WHERE id = ?', Date.now(), id).rowsWritten === 0));
  }

  stored(id: string, size: number) {
    if (this.has(id)) return;
    this.sql.exec('INSERT INTO blobs VALUES (?, ?, ?)', id, size, Date.now());
    this.setCount('size', this.size + size);
  }

  /** What nothing needs any more. The rows go once R2 has deleted them. */
  unused(): string[] {
    const needed = new Set<string>();
    for (const table of ['items', 'older']) for (const { blobs } of this.sql.exec<{ blobs: string }>(`SELECT blobs FROM ${table} WHERE blobs != ''`)) for (const id of blobs.split(' ')) needed.add(id);
    return this.sql.exec<{ id: string }>('SELECT id FROM blobs WHERE at < ?', Date.now() - day).toArray().map((one) => one.id).filter((id) => !needed.has(id));
  }
  all(most: number) { return this.sql.exec<{ id: string }>('SELECT id FROM blobs LIMIT ?', most).toArray().map((one) => one.id); }
  removed(ids: string[]) {
    this.storage.transactionSync(() => {
      let size = this.size;
      for (const id of ids) size -= this.sql.exec<{ size: number }>('DELETE FROM blobs WHERE id = ? RETURNING size', id).toArray()[0]?.size ?? 0;
      this.setCount('size', size);
    });
  }

  // Things

  /** What has changed since then, the oldest change first. */
  changes(since: number): { rev: number; more: boolean; things: Thing[] } {
    const things: Thing[] = [];
    let left = 6_000_000, more = false;
    for (const row of this.sql.exec<{ kind: Kind; id: string; rev: number; at: number; gone: number; value: ArrayBuffer | null }>('SELECT kind, id, rev, at, gone, value FROM items WHERE rev > ? ORDER BY rev', since)) {
      left -= 200 + (row.value?.byteLength ?? 0);
      if (things.length && (left < 0 || things.length >= 500)) { more = true; break; }
      things.push({ ...row, gone: row.gone === 1 });
    }
    return { rev: more ? things.at(-1)!.rev : this.count('rev'), more, things };
  }

  private row(kind: Kind, id: string) { return this.sql.exec<{ rev: number; at: number; gone: number; value: ArrayBuffer | null; blobs: string }>('SELECT rev, at, gone, value, blobs FROM items WHERE kind = ? AND id = ?', kind, id).toArray()[0]; }
  private next() { const rev = this.count('rev') + 1; this.setCount('rev', rev); return rev; }

  /** Keeps it, if nobody else has changed it since the version that this one was made from. */
  put(key: Key, kind: Kind, id: string, { base, head, value, blobs, pages }: Sent): Put {
    const row = this.row(kind, id);
    if (row && row.rev !== base) return { now: row.rev };
    const missing = blobs.filter((blob) => !this.has(blob));
    if (missing.length) return { missing };
    // Whatever can't be opened here couldn't be opened on another device either.
    open(key, bytes(head)); open(key, bytes(value));
    const leaves = pages && open<Leaf[]>(key, bytes(pages));
    return this.storage.transactionSync(() => {
      if (row) this.keepOld(kind, id, row, false);
      const rev = this.next();
      this.sql.exec('INSERT OR REPLACE INTO items VALUES (?, ?, ?, ?, 0, ?, ?, ?)', kind, id, rev, Date.now(), head, value, blobs.join(' '));
      if (leaves) this.say(key, `${kind}:${id}`, leaves);
      return { rev };
    });
  }

  drop(kind: Kind, id: string, base: number): Put {
    const row = this.row(kind, id);
    if (!row) return { rev: 0 };
    if (row.rev !== base) return { now: row.rev };
    if (row.gone) return { rev: row.rev };
    return this.storage.transactionSync(() => {
      this.keepOld(kind, id, row, true);
      const rev = this.next();
      this.sql.exec("UPDATE items SET rev = ?, at = ?, gone = 1, head = NULL, value = NULL, blobs = '' WHERE kind = ? AND id = ?", rev, Date.now(), kind, id);
      this.sql.exec('DELETE FROM texts WHERE item = ?', `${kind}:${id}`);
      return { rev };
    });
  }

  /** A notebook is saved every few minutes while it is written in: one version of each hour is enough. */
  private keepOld(kind: Kind, id: string, row: { rev: number; at: number; value: ArrayBuffer | null; blobs: string }, always: boolean) {
    if (!row.value || kind === 'setup') return;
    const last = this.sql.exec<{ at: number | null }>('SELECT max(at) AS at FROM older WHERE kind = ? AND id = ?', kind, id).one().at ?? 0;
    if (always || last < Date.now() - 60 * minute) this.sql.exec('INSERT OR REPLACE INTO older VALUES (?, ?, ?, ?, ?, ?, ?)', kind, id, row.rev, row.at, Date.now(), row.value, row.blobs);
  }

  /** Older versions of one thing, or the last one of everything that was deleted. `written` is when it was saved. */
  older(kind: Kind, id?: string): { id: string; rev: number; written: number; at: number; value: ArrayBuffer }[] {
    const all = id === undefined
      ? this.sql.exec<{ id: string; rev: number; written: number; at: number; value: ArrayBuffer }>('SELECT older.id, max(older.rev) AS rev, written, older.at, older.value FROM older JOIN items ON items.kind = older.kind AND items.id = older.id AND items.gone = 1 WHERE older.kind = ? GROUP BY older.id ORDER BY older.at DESC LIMIT 100', kind)
      : this.sql.exec<{ id: string; rev: number; written: number; at: number; value: ArrayBuffer }>('SELECT id, rev, written, at, value FROM older WHERE kind = ? AND id = ? ORDER BY rev DESC LIMIT 100', kind, id);
    let left = 8_000_000;
    return all.toArray().filter((one) => (left -= one.value.byteLength) > 0);
  }

  /** What is too old. That something was deleted stays known, or a device that was away for long would bring it back. */
  tidy() { this.sql.exec('DELETE FROM older WHERE at < ?', Date.now() - month); }

  // For Claude

  library(key: Key): Whole {
    const heads = (kind: Kind) => this.sql.exec<{ head: ArrayBuffer }>('SELECT head FROM items WHERE kind = ? AND gone = 0', kind).toArray().map((one) => open<any>(key, one.head));
    const books = heads('notebook') as (Book & { open?: number })[], last = books.filter((one) => one.open).sort((a, b) => (b.used ?? 0) - (a.used ?? 0))[0];
    return { folders: heads('folder') as Folder[], books, files: heads('file') as File[], open: last && { book: last.id, page: last.open! } };
  }

  /** What it says, page by page. */
  private say(key: Key, item: string, pages: Leaf[]) {
    this.write(key, item, 'pages', JSON.stringify(pages.map(({ id, about, text }) => ({ id, about, text }))));
    this.write(key, item, 'words', pages.map((page) => fold([page.about, page.text, page.found].filter(Boolean).join('\n')).replaceAll(gap, ' ')).join(gap));
  }

  private write(key: Key, item: string, kind: string, text: string) {
    this.sql.exec('DELETE FROM texts WHERE item = ? AND kind = ?', item, kind);
    const all = Buffer.from(shut(key, text));
    for (let at = 0, part = 0; at < all.length; at += room, part++) this.sql.exec('INSERT INTO texts VALUES (?, ?, ?, ?)', item, kind, part, all.subarray(at, at + room));
  }

  private read(key: Key, item: Item, kind: string): string | undefined {
    const parts = this.sql.exec<{ value: ArrayBuffer }>('SELECT value FROM texts WHERE item = ? AND kind = ? ORDER BY part', name(item), kind).toArray();
    return parts.length ? inflateRawSync(unseal(key, parts.length === 1 ? parts[0].value : bytes(Buffer.concat(parts.map((part) => Buffer.from(part.value)))))).toString('utf8') : undefined;
  }

  pages(key: Key, item: Item): Leaf[] | undefined {
    const text = this.read(key, item, 'pages');
    return text === undefined ? undefined : JSON.parse(text);
  }

  /** Where the picture of a page lies, and which part of the page it shows. */
  picture(key: Key, item: Item, page: string): { piece: Piece; sight: unknown } | undefined {
    const row = this.row(item.kind === 'document' ? 'file' : item.kind, item.it.id), value = row?.value && open<Value>(key, row.value), piece = value && value.files?.[page + '.jpg']?.[0];
    return piece ? { piece, sight: value.sights?.[page] ?? null } : undefined;
  }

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
      const all = item.kind === 'document' && item.it.text !== undefined ? fold(item.it.text) : this.read(key, item, 'words');
      all?.split(gap).forEach((text, page) => leaves.push({ item, page, counts: asked.map((word) => count(text, word)) }));
    }
    const rare = asked.map((_, at) => { const having = leaves.filter((leaf) => leaf.counts[at] > 0).length; return Math.log(1 + (leaves.length - having + 0.5) / (having + 0.5)); });
    const said: Hit[] = leaves.map(({ item, page, counts }) => ({ item, page, points: counts.reduce((sum, n, at) => sum + rare[at] * n * 2.2 / (n + 1.2), 0) })).filter((hit) => hit.points > 0).sort((a, b) => b.points - a.points);
    const texts = new Map<string, Leaf[]>();
    const about = (item: Item, page: number) => {
      if (item.kind === 'document' && item.it.text !== undefined) return item.it.text;
      if (!texts.has(item.it.id)) texts.set(item.it.id, this.pages(key, item) ?? []);
      const leaf = texts.get(item.it.id)![page];
      return leaf?.about || leaf?.text || '';
    };
    return [...named.map((item) => ({ item, page: undefined })), ...said].slice(0, 20).map(({ item, page }) => {
      const what = page === undefined || item.kind === 'folder' ? item.kind : `page ${page + 1} of`, more = page === undefined ? library.place(item).join(' › ') : about(item, page).replace(/\s+/g, ' ');
      return `[${tag(item.kind, item.it.id)}] ${what} “${item.it.name}”` + (more ? `: ${more.slice(0, 220)}` : '');
    });
  }
}

const name = (item: Item) => `${item.kind === 'document' ? 'file' : item.kind}:${item.it.id}`;
/** Exactly these, and not all that lies in the same memory. */
const bytes = (part: Uint8Array) => part.buffer.slice(part.byteOffset, part.byteOffset + part.byteLength) as ArrayBuffer;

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
