import { createHash } from 'node:crypto';

// The folders, notebooks and files, as the app last sent them, and what Claude has changed in them since. The app does the
// same with the same rules (Hands.swift, Organizer.swift) once it is opened.

export type Folder = { id: string; name: string; parent?: string | null; pinned?: boolean };
export type Book = { id: string; name: string; folder?: string | null; pages: number; kind?: 'whiteboard' | 'canvas'; pinned?: boolean; used?: number; about?: string; cover?: string; stamp: string };
export type File = { id: string; name: string; folder?: string | null; stamp: string };
export type Whole = { folders: Folder[]; books: Book[]; files: File[]; open?: { book: string; page: number } };

/** Made or changed by Claude, and not in the app yet. `text` is what a file will say. */
type Waiting = { waits?: boolean; text?: string };
export type Item = { kind: 'folder'; it: Folder & Waiting } | { kind: 'notebook'; it: Book & Waiting } | { kind: 'document'; it: File & Waiting };
/** The ids of folders that a change makes, so that the app gives them the same. */
type Made = { way: string[]; id: string };
export type Input = Record<string, any> & { id?: string; made?: Made[] };
export type Done = { said: string; nothing?: boolean };

export const words = (value: unknown) => typeof value === 'string' ? value.trim() : '';
const plain = (text: string) => text.split(/\s+/).filter(Boolean).join(' ');
const same = (one: string, other: string) => one.toLocaleLowerCase() === other.toLocaleLowerCase();
const clean = (way: unknown) => Array.isArray(way) ? way.map(words).filter(Boolean) : undefined;
const list = (value: unknown): Record<string, any>[] => Array.isArray(value) ? value.filter((one) => one && typeof one === 'object') : [];
const newId = () => crypto.randomUUID().toUpperCase();
/** What is asked for, as the app keeps it: “waves.navy”. What isn't said stays as it is now. Empty: none. */
const covered = (input: Record<string, any>, now = '') => {
  if (input.cover === 'none') return '';
  const [pattern, tone] = now.split('.');
  return input.cover || input.colour ? `${input.cover ?? (pattern || 'plain')}.${input.colour ?? tone ?? 'navy'}` : now;
};
const worn = (cover?: string) => cover ? `the cover ${cover.replace('.', ' ')}` : 'no cover';
const ending = (name: string) => name.match(/\.[^.\s]{1,8}$/)?.[0] ?? '';

/** It comes from the thing itself, as in the app (`Shelf.Tags.own`), so a tag from days ago still means the same thing. */
export const tag = (kind: Item['kind'], id: string) => (kind === 'folder' ? 'f' : kind === 'notebook' ? 'n' : 'd') + createHash('sha256').update(`${kind}:${id}`).digest('hex').slice(0, 8);

export class Library {
  readonly folders: (Folder & Waiting)[];
  readonly books: (Book & Waiting)[];
  readonly files: (File & Waiting)[];
  readonly open?: { book: string; page: number };
  private tags = new Map<string, Item>();

  constructor(whole: Whole) {
    this.folders = whole.folders.map((one) => ({ ...one }));
    this.books = whole.books.map((one) => ({ ...one }));
    this.files = whole.files.map((one) => ({ ...one }));
    this.open = whole.open;
    for (const it of this.folders) this.name({ kind: 'folder', it });
    for (const it of this.books) this.name({ kind: 'notebook', it });
    for (const it of this.files) this.name({ kind: 'document', it });
  }

  private name(item: Item) { this.tags.set(tag(item.kind, item.it.id), item); }

  item(asked: unknown): Item | undefined {
    const sign = words(asked).replace(/[[\] ]/g, '');
    return this.tags.get(sign === 'this' && this.open ? tag('notebook', this.open.book) : sign);
  }

  // Places

  private folder(id: string | null | undefined) { return id ? this.folders.find((one) => one.id === id) : undefined; }
  private parent(item: Item) { return this.folder(item.kind === 'folder' ? item.it.parent : item.it.folder)?.id ?? null; }

  /** From the top down to the folder itself. */
  private way(id: string | null | undefined) {
    const way: Folder[] = [];
    for (let next = this.folder(id); next && !way.includes(next); next = this.folder(next.parent)) way.unshift(next);
    return way;
  }
  path(id: string | null | undefined): string[] { return this.way(id).map((one) => one.name); }
  place(item: Item) { return this.path(this.parent(item)); }

  private inside(place: string | null) { return this.folders.filter((one) => (this.folder(one.parent)?.id ?? null) === place); }

  /** The folder at the end of this way. What isn't there yet is made. */
  private go(way: string[], input: Input, was = new Map<string, string>()): string | null {
    let place: string | null = null;
    way.forEach((name, at) => {
      const here = this.inside(place), there = here.find((one) => same(one.name, name)) ?? here.find((one) => same(was.get(one.id) ?? '', name));
      if (there) { place = there.id; return; }
      const path = way.slice(0, at + 1), known = (input.made ??= []).find((one) => one.way.length === path.length && one.way.every((part, i) => same(part, path[i])));
      const it: Folder & Waiting = { id: known?.id ?? newId(), name, parent: place, waits: true };
      if (!known) input.made.push({ way: path, id: it.id });
      this.folders.push(it);
      this.name({ kind: 'folder', it });
      place = it.id;
    });
    return place;
  }

  // Changes. What they need to be done in the same way in the app is written into `input`.

  apply(tool: string, input: Input): Done {
    switch (tool) {
      case 'new': return this.make(input);
      case 'write': return this.write(input);
      case 'arrange': return this.arrange(input);
      case 'trash': return this.trash(input);
      default: return { said: '' };
    }
  }

  private make(input: Input): Done {
    // The app has made it already, and Claude wasn't told yet.
    if (input.id && this.books.some((one) => one.id === input.id)) return { said: '' };
    input.id ??= newId();
    input.folder = clean(input.folder) ?? [];
    const kind = ['whiteboard', 'canvas'].includes(input.kind) ? input.kind : undefined;
    const it: Book & Waiting = { id: input.id, name: words(input.name).slice(0, 80) || 'Notebook', folder: this.go(input.folder, input), pages: 1, kind, used: Date.now(), stamp: '', waits: true };
    // Without a word about it, it gets the one the user has most. The app takes the same, and knows it even if the list doesn't say it.
    const own = input.cover || input.colour, cover = kind ? '' : covered(input, this.usual);
    if (cover) [it.cover, input.cover, input.colour] = [cover, ...cover.split('.')];
    this.books.unshift(it);
    this.name({ kind: 'notebook', it });
    return { said: `“${it.name}” is made, in ${this.where(it.folder)}. Its tag is ${tag('notebook', it.id)}.${it.cover ? ` It has ${worn(it.cover)}${own ? '' : ', the one the user has most'}.` : ''}` };
  }

  private write(input: Input): Done {
    const text = words(input.text);
    if (!text) return { said: 'The text is missing.', nothing: true };
    if (input.id && this.files.some((one) => one.id === 'new-' + input.id)) return { said: '' };
    input.id ??= newId();
    input.folder = clean(input.folder) ?? [];
    const folder = this.go(input.folder, input), end = input.format === 'tex' ? '.tex' : '.pdf', base = words(input.name).replace(/\.(pdf|tex)$/i, '') || 'Document';
    const taken = this.files.filter((one) => (this.folder(one.folder)?.id ?? null) === folder).map((one) => one.name.toLowerCase());
    let name = base + end;
    for (let number = 2; taken.includes(name.toLowerCase()); number++) name = `${base} ${number}${end}`;
    const it: File & Waiting = { id: 'new-' + input.id, name, folder, stamp: '', text, waits: true };
    this.files.push(it);
    this.name({ kind: 'document', it });
    return { said: `“${name}” is saved, in ${this.where(folder)}. Its tag is ${tag('document', it.id)}.${end === '.pdf' ? ' The PDF itself is made by the app.' : ''}` };
  }

  private arrange(input: Input): Done {
    const said: string[] = [], changes: { item: Item; old: string; name?: string; way?: string[]; pin?: boolean; cover?: string }[] = [], before = this.folders.length;
    for (const one of list(input.changes)) {
      const title = words(one.title), item = this.item(one.item);
      // Tag and name have to belong together, or something else would be moved.
      if (!item || plain(item.it.name) !== plain(title)) { said.push(`“${title}”: not done, there is nothing with this tag and this name.`); continue; }
      if (changes.some((other) => other.item === item)) continue;
      const now = this.place(item), name = words(one.name).slice(0, 80), way = clean(one.folder);
      // The user has moved it in the meantime: theirs counts.
      if (Array.isArray(one.from) && way && one.from.join('/') !== now.join('/')) { said.push(`“${title}”: not moved, the user has moved it in the meantime.`); continue; }
      if (way) one.from = now;
      const change = {
        item, old: item.it.name, name: name && name !== item.it.name ? name : undefined,
        way: way && way.join('\n') !== now.join('\n') && !this.within(item, way) ? way : undefined,
        pin: item.kind !== 'document' && typeof one.pin === 'boolean' && one.pin !== (item.it.pinned ?? false) ? one.pin : undefined,
        cover: item.kind === 'notebook' && !item.it.kind && covered(one, item.it.cover) !== (item.it.cover ?? '') ? covered(one, item.it.cover) : undefined,
      };
      if (change.name === undefined && change.way === undefined && change.pin === undefined && change.cover === undefined) said.push(`“${title}”: it is so already, or can't be done with this.`);
      else changes.push(change);
    }
    // New names of folders come first. The way to a folder may be told with its old name or its new one.
    const was = new Map<string, string>();
    for (const { item, old, name } of changes) if (item.kind === 'folder' && name) { was.set(item.it.id, old); item.it.name = name; }
    for (const { item, name, way, pin, cover } of changes) {
      if (way) { const to = this.go(way, input, was); if (item.kind === 'folder') item.it.parent = to; else item.it.folder = to; }
      if (name && item.kind !== 'folder') item.it.name = item.kind === 'document' && !name.toLowerCase().endsWith(ending(item.it.name).toLowerCase()) ? name + ending(item.it.name) : name;
      if (pin !== undefined && item.kind !== 'document') item.it.pinned = pin;
      if (cover !== undefined && item.kind === 'notebook') item.it.cover = cover || undefined;
      item.it.waits = true;
    }
    for (const way of Array.isArray(input.folders) ? input.folders : []) this.go(clean(way) ?? [], input);
    for (const { item, old, cover } of changes) said.push(`“${old}”: now “${item.it.name}” in ${this.where(this.parent(item))}${item.kind !== 'document' && item.it.pinned ? ', pinned' : ''}${cover === undefined ? '' : `, with ${worn(cover)}`}`);
    const made = this.folders.slice(before);
    for (const folder of made) said.push(`New folder: ${this.where(folder.id)}, with the tag ${tag('folder', folder.id)}`);
    return { said: said.join('\n') || 'Nothing was asked for.', nothing: !changes.length && !made.length };
  }

  /** Nothing can go into itself. */
  private within(item: Item, way: string[]) {
    if (item.kind !== 'folder') return false;
    const own = this.path(item.it.id);
    return way.length >= own.length && own.every((part, at) => same(part, way[at]));
  }

  private trash(input: Input): Done {
    let gone = 0;
    const said = list(input.items).map((one) => {
      const title = words(one.title), item = this.item(one.item);
      if (!item || plain(item.it.name) !== plain(title)) return `“${title}”: not done, there is nothing with this tag and this name.`;
      if (item.kind === 'folder') {
        const all = this.folders.filter((one) => this.way(one.id).some((above) => above.id === item.it.id)).map((one) => one.id), inside = (one: Book | File) => all.includes(one.folder ?? '');
        for (const it of this.books.filter(inside)) this.drop({ kind: 'notebook', it });
        for (const it of this.files.filter(inside)) this.drop({ kind: 'document', it });
        for (const it of this.folders.filter((one) => all.includes(one.id))) this.drop({ kind: 'folder', it });
      } else this.drop(item);
      gone++;
      return `“${title}”: goes to the trash${item.kind === 'folder' ? ', with everything in it' : ''}. ${item.kind === 'folder' ? 'Its notebooks and documents' : 'It'} can be put back for 30 days, in Settings under Trash.`;
    });
    return { said: said.join('\n') || 'Say what to delete.', nothing: !gone };
  }

  private drop(item: Item) {
    const all: { id: string }[] = item.kind === 'folder' ? this.folders : item.kind === 'notebook' ? this.books : this.files;
    all.splice(all.indexOf(item.it), 1);
    this.tags.delete(tag(item.kind, item.it.id));
  }

  // For Claude

  private where(folder: string | null | undefined) { const way = this.path(folder); return way.length ? `“${way.join(' / ')}”` : 'the main page'; }

  /** What there is, the last used first. */
  list(): string {
    const lines: string[] = [];
    const say = (item: Item, what: string, more = '') => {
      const way = this.place(item).join(' › ');
      lines.push(`[${tag(item.kind, item.it.id)}] ${what} “${item.it.name}”` + (item.kind === 'notebook' ? `, ${item.it.pages} pages` : '') + (way ? ` in “${way}”` : '') + (item.kind !== 'document' && item.it.pinned ? ', pinned' : '') + (item.it.waits ? ', not in the app yet' : '') + more);
    };
    for (const it of [...this.folders].sort((a, b) => this.path(a.id).length - this.path(b.id).length)) say({ kind: 'folder', it }, 'folder');
    for (const it of this.recent) say({ kind: 'notebook', it }, it.kind ?? 'notebook', (it.cover ? `, ${worn(it.cover).slice(4)}` : '') + (it.about ? ': ' + it.about : ''));
    for (const it of this.files) say({ kind: 'document', it }, 'document');
    let room = 24_000;
    const shown = lines.filter((line) => (room -= line.length + 1) > 0);
    if (shown.length < lines.length) shown.push(`And ${lines.length - shown.length} more, which find_in_notebooks looks through too.`);
    return shown.join('\n') || 'There is nothing in the app yet.';
  }

  private get usual() {
    const count = new Map<string, number>();
    for (const { cover } of this.recent) if (cover) count.set(cover, (count.get(cover) ?? 0) + 1);
    return [...count].reduce((most, one) => one[1] > most[1] ? one : most, ['', 0])[0];
  }
  get recent() { return [...this.books].sort((a, b) => (b.used ?? 0) - (a.used ?? 0)); }
}
