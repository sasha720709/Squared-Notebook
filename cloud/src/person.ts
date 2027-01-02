import { DurableObject } from 'cloudflare:workers';
import type { Tool } from './tools';
import { Library, words, type Input } from './library';
import { newKey, read, seal, unseal, type Device, type Key } from './lock';
import type { Deal } from './paid';
import { gather, Vault, type Kind, type Put, type Sent } from './vault';

/** What the app shows of a page. `sight` is its own note of which part the picture shows: it gets it back when Claude points at something. */
export type Shot = { name: string; picture: string; sight: unknown };
/** How the app was left: the open page, and the list of what is in the app. */
export type Page = { said: string; shot?: Shot; library?: string; setup?: string };
/** What comes back from the app. */
export type Answer = { id: string; said: string; shots?: Shot[] };
export type Outcome = { said: string; shots: Shot[]; failed?: boolean };

const minute = 60_000, day = 24 * 60 * minute, week = 7 * day;
/** Claude waits 240 seconds for a tool. */
const patience = 200_000;
/** One row holds at most 2 MB. */
const room = 1_900_000;

type Asked = Pick<Tool, 'app' | 'waits' | 'title'>;
type Job = { id: string; message: string; title: string };
/** Which device has a line, whether it is an iPhone, and when it was used last. */
type Line = { name: string; phone: boolean; at: number };
/** The toolbar and the pens are only on an iPad. */
const everywhere = ['theme', 'light_or_dark', 'app_language'];
const forPad = (tool: string, { settings, ...more }: Input) => tool === 'setup' || tool === 'customize' && (Object.keys(more).some((one) => one !== 'for') || Object.keys(settings ?? {}).some((one) => !everywhere.includes(one)));
/** `back`: payments that were given back, and when Apple said so. */
type Paid = { id: string; until: number; play?: true; back: Record<string, number> };

/**
 * Everything that is kept about one person: the page they had open last, for a day, and for a week the list of what
 * is in the app and what is to be done once the app is there again. Who has an account keeps whole notebooks here too. The
 * app is on the line as long as it is on the screen. With an account there may be several devices: Claude asks the one
 * that was used last.
 *
 * Whatever says something about the notes is locked. The key isn't here: it comes from the app, from Claude's connection or
 * from the account with every request. The key of a device or an account only opens `lock`, where the key for everything lies.
 */
export class Person extends DurableObject<Env> {
  private sql = this.ctx.storage.sql;
  private vault = new Vault(this.ctx.storage);
  /** Who waits for an answer of the app, and who for its word that the question came in. */
  private waiting = new Map<string, (answer: Answer) => void>();
  private heard = new Map<string, () => void>();
  /** What Claude asks at this moment, and to which line something that waited was given. Nothing goes to two devices. */
  private asked = new Set<string>();
  private given = new Map<string, WebSocket>();

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.tables();
    // The app asks whether the line still stands. That is answered without waking anybody.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'));
  }

  private tables() {
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS kept (key TEXT PRIMARY KEY, value TEXT NOT NULL, at INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS sights (name TEXT PRIMARY KEY, sight TEXT NOT NULL, at INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS jobs (id TEXT PRIMARY KEY, message TEXT NOT NULL, title TEXT NOT NULL, state TEXT NOT NULL, said TEXT, at INTEGER NOT NULL);
    `);
    // When it went to the app. The first ones were made without that.
    if (!this.sql.exec<{ name: string }>('PRAGMA table_info(jobs)').toArray().some((one) => one.name === 'sent')) this.sql.exec('ALTER TABLE jobs ADD COLUMN sent INTEGER');
  }

  private get(key: string) {
    return this.sql.exec<{ value: string | ArrayBuffer; at: number }>('SELECT value, at FROM kept WHERE key = ?', key).toArray()[0];
  }
  private set(key: string, value: string | ArrayBuffer) {
    this.sql.exec('INSERT OR REPLACE INTO kept VALUES (?, ?, ?)', key, value, Date.now());
  }
  private drop(...keys: string[]) { for (const key of keys) this.sql.exec('DELETE FROM kept WHERE key = ?', key); }

  // Keys

  /** The key for everything here, for the app that has the key to it. */
  private key(device: Device): Key {
    // Since there is an account, a device's own secret opens nothing any more. And an account that was deleted is gone.
    if (device.account !== (this.get('account') !== undefined)) throw new Error(stranger);
    const lock = this.get('lock');
    if (lock) return read(device.key, lock.value);
    const key = newKey();
    this.set('lock', seal(device.key, key));
    return key;
  }

  /** From now on this belongs to an account. What was here before stays, and Claude stays connected. */
  async enroll(account: Key, before?: Device): Promise<Key> {
    const lock = this.get('lock');
    if (this.get('account')) return read(account, lock!.value);
    const key = lock && before ? read(before.key, lock.value) : newKey();
    this.set('lock', seal(account, key));
    this.set('account', '1');
    await this.tidyLater();
    return key;
  }

  /** The key for an account, if it is still there. */
  opens(device: Device): Key | undefined { return this.get('account') ? this.key(device) : undefined; }

  /** Whoever was connected before there were keys gets one when Claude renews its connection. It lies here for that, for a day at most. */
  handOver(): Key | undefined {
    const key = this.get('handover')?.value as string | undefined;
    if (key) { this.drop('handover'); this.set('keyed', '1'); }
    return key;
  }

  // Whether Claude is connected

  private get linked() { return this.get('linked') !== undefined; }
  isLinked() { return this.linked; }

  /** `keyed`: Claude has got the key along with it. */
  async link(keyed = true) {
    // A second Claude account changes nothing for the first.
    if (!this.linked && keyed) this.set('keyed', '1');
    this.set('linked', '1');
    this.set('checked', '1');
    this.send({ linked: true });
    await this.tidyLater();
  }

  /** A code was asked for: Claude is about to be connected, and may be asked to check something right after that. */
  async invite(device: Device): Promise<Key> {
    this.set('invited', '1');
    await this.tidyLater();
    return this.key(device);
  }

  /** Whether it is time to see if Claude still has a key: once a day, and not right after it was connected. */
  shallCheck() {
    if (!this.linked || (this.get('checked')?.at ?? 0) > Date.now() - day) return false;
    this.set('checked', '1');
    return true;
  }

  /** The connection was ended in Claude. The app doesn't send anything for it any more. */
  unlink() {
    this.drop('linked', 'keyed', 'handover', 'page', 'library', 'setup');
    // A code that was just made has the key already.
    if (!this.get('invited') && !this.get('account')) this.drop('lock');
    this.sql.exec('DELETE FROM sights');
    this.sql.exec('DELETE FROM jobs');
    this.send({ linked: false });
  }

  /** The switch in the app is off: nothing is left of what was there for Claude. Notebooks in an account aren't touched. */
  async forget() {
    for (const socket of this.ctx.getWebSockets()) socket.close(1000, 'off');
    if (this.get('account')) { this.drop('invited'); return this.unlink(); }
    await this.empty();
  }

  private async empty() {
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
    this.tables();
    this.vault.tables();
  }

  /** The account is deleted, with everything in it. What lies in R2 takes a moment longer, if it is a lot. */
  async leave(device: Device) {
    this.key(device);
    for (const socket of this.ctx.getWebSockets()) socket.close(1000, 'off');
    for (const table of ['kept', 'sights', 'jobs', 'items', 'older', 'texts']) this.sql.exec(`DELETE FROM ${table}`);
    this.set('leaving', '1');
    await this.clear();
  }

  private async clear() {
    for (let n = 0; n < 20; n++) {
      const some = this.vault.all(1000);
      if (!some.length) { await this.grown(0); return this.empty(); }
      await this.env.FILES.delete(some.map((id) => this.place(id)));
      this.vault.removed(some);
    }
    await this.ctx.storage.setAlarm(Date.now() + 1000);
  }

  // The app

  /** Its line, open while it is on the screen. */
  override async fetch(request: Request): Promise<Response> {
    const device = JSON.parse(request.headers.get('X-Device')!) as Device, key = this.key(device), name = device.name ?? '', phone = new URL(request.url).searchParams.has('phone');
    if (this.linked && !this.get('keyed') && !this.get('handover')) { this.set('handover', key); await this.tidyLater(); }
    const { 0: theirs, 1: ours } = new WebSocketPair();
    // Each device has one.
    for (const { socket } of this.lines().filter((one) => one.name === name)) socket.close(4000, 'another');
    this.ctx.acceptWebSocket(ours);
    ours.serializeAttachment({ name, phone, at: Date.now() } satisfies Line);
    if (!phone) this.set('pad', '1');
    // The clock too: some devices are set wrong.
    ours.send(JSON.stringify({ linked: this.linked, now: Date.now() }));
    for (const job of this.jobs(key)) {
      if (this.asked.has(job.id) || phone && this.pad(job.message) || this.given.get(job.id)?.readyState === WebSocket.OPEN) continue;
      this.given.set(job.id, ours);
      ours.send(job.message);
    }
    return new Response(null, { status: 101, webSocket: theirs });
  }

  /** The app says that a job came in. From then on it is never sent again, or it might be done twice. */
  override webSocketMessage(socket: WebSocket, message: string | ArrayBuffer) {
    // Something is being written or read on it.
    if (message === 'here') return socket.serializeAttachment({ ...about(socket), at: Date.now() });
    if (typeof message !== 'string' || !message.startsWith('got:')) return;
    const id = message.slice(4);
    this.given.delete(id);
    this.sql.exec("UPDATE jobs SET state = 'sent', sent = ? WHERE id = ? AND state = 'waits'", Date.now(), id);
    this.heard.get(id)?.();
  }

  override webSocketClose(socket: WebSocket) { try { socket.close(); } catch { /* It is closed already. */ } }

  /** The devices with the app on the screen, the one that was used last first. */
  private lines() {
    return this.ctx.getWebSockets().filter((one) => one.readyState === WebSocket.OPEN).map((socket) => ({ ...about(socket), socket })).sort((one, other) => other.at - one.at);
  }
  /** To all of them. */
  private send(message: unknown) { for (const { socket } of this.lines()) post(socket, JSON.stringify(message)); }

  /** Only for the iPad, if there is one. */
  private pad(message: string) { const { tool, input } = JSON.parse(message); return this.get('pad') !== undefined && forPad(tool, input); }

  /** What is still to be done, in the order it was asked for. */
  private jobs(key: Key): Job[] {
    const all = this.sql.exec<{ id: string; message: string | ArrayBuffer; title: string }>("SELECT id, message, title FROM jobs WHERE state = 'waits' ORDER BY at, rowid").toArray().map((job) => ({ ...job, message: read(key, job.message) }));
    // Nobody wants to be taken to another page hours later.
    const late = all.filter((job) => (JSON.parse(job.message).until ?? Infinity) < Date.now());
    for (const job of late) this.sql.exec('DELETE FROM jobs WHERE id = ?', job.id);
    return all.filter((job) => !late.includes(job));
  }

  private wait(key: Key, id: string, message: string, title: string) {
    this.sql.exec("INSERT INTO jobs (id, message, title, state, at) VALUES (?, ?, ?, 'waits', ?)", id, seal(key, message), title, Date.now());
  }

  /** The open page and the list, as they are when the app is left. */
  async keep(device: Device, { library, setup, ...page }: Page): Promise<number> {
    if (!this.linked && (this.get('invited')?.at ?? 0) < Date.now() - 10 * minute) return 409;
    const text = JSON.stringify(page);
    if (new TextEncoder().encode(text).length > room || (library ?? '').length > 100_000 || (setup ?? '').length > 20_000) return 413;
    // Older versions of the app send no list, and without a page there is only the list.
    const key = this.key(device);
    if (library !== undefined) this.set('library', seal(key, library));
    if (setup !== undefined) this.set('setup', seal(key, setup));
    if (page.shot || library === undefined) this.set('page', seal(key, text));
    if (page.shot) this.remember([page.shot]);
    await this.tidyLater();
    return 204;
  }

  private remember(shots: Shot[]) {
    for (const shot of shots) this.sql.exec('INSERT OR REPLACE INTO sights VALUES (?, ?, ?)', shot.name, JSON.stringify(shot.sight ?? null), Date.now());
    this.sql.exec('DELETE FROM sights WHERE name NOT IN (SELECT name FROM sights ORDER BY at DESC LIMIT 60)');
  }

  async answer(device: Device, answer: Answer) {
    this.remember(answer.shots ?? []);
    await this.tidyLater();
    const waiting = this.waiting.get(answer.id);
    if (waiting) return waiting(answer);
    // Nobody waits any more: it is told with the next thing Claude does.
    this.sql.exec("UPDATE jobs SET state = 'done', said = ? WHERE id = ? AND state NOT IN ('done', 'told')", seal(this.key(device), answer.said.slice(0, 4000)), answer.id);
  }

  // Who pays. While nothing is sold (SOLD is empty), everybody with an account has everything. With “app” only those are asked who
  // have an app in which one can subscribe: whoever tries out an older one goes on as before. With “yes” everybody is.

  /** Apple's word about the subscription of this account. */
  pays(deal: Deal) {
    const known = this.get('paid'), last = known ? JSON.parse(known.value as string) as Paid : { id: deal.id, until: 0, back: {} }, back = last.back[deal.payment];
    // What was given back stays so, whoever brings an older paper. Now and then Apple takes that back later.
    if (back && !deal.ended && deal.at <= back) return;
    if (deal.ended) last.back = Object.fromEntries([...Object.entries(last.back), [deal.payment, deal.at] as const].slice(-20)); else delete last.back[deal.payment];
    // Papers from before what is known already come late, or from another device. Only for the last payment it counts that it was given back.
    if (deal.ended ? deal.id === last.id && deal.until >= last.until : deal.until > last.until) [last.id, last.until, last.play] = [deal.id, deal.ended ?? deal.until, deal.play];
    this.set('paid', JSON.stringify(last));
  }
  /**
   * Whether new things are kept here, and Claude may come in. What is here already can always be read and taken along.
   * `sells`: what the app says that asks. For Claude, and for an app that doesn't say, it stays as it was.
   */
  paid(sells?: boolean): boolean {
    const was = this.get('sells') !== undefined;
    if (sells && !was) this.set('sells', '1'); else if (sells === false && was) this.drop('sells');
    const sold: string = this.env.SOLD;
    if (!sold || sold === 'app' && !this.get('sells')) return true;
    const kept = this.get('paid');
    if (!kept) return false;
    const { until, play } = JSON.parse(kept.value as string) as Paid;
    // A few days more: the app may be without a connection, or the news from Apple late. In TestFlight Apple ends every
    // subscription after a week, and nobody who tries the app out should have to buy it again each time.
    return until + (play ? 60 : 3) * day > Date.now();
  }

  /** What Apple gave us for this person, only to give it back when the account is deleted. */
  permitted(device: Device, permit: string) { this.set('permit', seal(this.key(device), permit)); }
  permit(device: Device): string | undefined { const key = this.key(device), permit = this.get('permit'); return permit && read(key, permit.value); }

  // Whole notebooks, for who has an account. The app does the comparing: here only the last version of each thing counts.

  private place(blob: string) { return `${this.ctx.id.name}/${blob}`; }

  things(device: Device, since: number) { this.key(device); return this.vault.changes(since); }
  lacks(device: Device, blobs: string[]) { this.key(device); return this.vault.missing(blobs); }
  holds(device: Device, blob: string) { this.key(device); return this.vault.has(blob); }
  older(device: Device, kind: Kind, id?: string) { this.key(device); return this.vault.older(kind, id); }

  /** Whether there is room for so much more, for this person and for everybody together. */
  async fits(device: Device, size: number): Promise<boolean> {
    this.key(device);
    const all = this.vault.size + size;
    return all <= Number(this.env.EACH) && (all <= Number(this.get('granted')?.value ?? 0) || this.grown(all));
  }
  /** Taken in steps, so that not every page has to ask. */
  private async grown(size: number): Promise<boolean> {
    const step = 50_000_000, most = Math.ceil(size / step) * step;
    if (!await codes(this.env).grow(this.ctx.id.name!, most)) return false;
    this.set('granted', String(most));
    return true;
  }
  arrived(device: Device, blob: string, size: number) { this.key(device); this.vault.stored(blob, size); }

  async put(device: Device, kind: Kind, id: string, sent: Sent): Promise<Put> {
    const done = this.vault.put(this.key(device), kind, id, sent);
    await this.tidyLater();
    return done;
  }
  async remove(device: Device, kind: Kind, id: string, base: number): Promise<Put> {
    this.key(device);
    await this.tidyLater();
    return this.vault.drop(kind, id, base);
  }

  /** Everything that the app has is here now, also what it did for Claude before `since`. */
  even(device: Device, since: number) {
    this.key(device);
    this.set('even', String(Math.min(since, Date.now())));
    this.sql.exec("DELETE FROM jobs WHERE state = 'told' AND sent <= ?", since);
  }

  /** The library as it is with everything that Claude has asked for since. */
  private library(key: Key): { library: Library; at: number } | undefined {
    if (!this.vault.used) return undefined;
    const library = new Library(this.vault.library(key)), even = Number(this.get('even')?.value ?? 0);
    // What the app has already done is in what it sends after that.
    const jobs = this.sql.exec<{ message: string | ArrayBuffer }>("SELECT message FROM jobs WHERE state = 'waits' OR sent > ? ORDER BY at, rowid", even).toArray();
    for (const job of jobs) { const { tool, input } = JSON.parse(read(key, job.message)); library.apply(tool, input); }
    return { library, at: this.get('even')?.at ?? Date.now() };
  }

  // Claude

  async act(tool: Asked, input: Record<string, unknown>, theirs?: Key): Promise<Outcome> {
    // Claude's keys take up to a minute until they stop working everywhere. This is at once.
    if (!this.linked) return { said: 'Open Write isn’t connected any more: this was ended in the app. It can be connected again there, under “Connect to Claude”.', shots: [], failed: true };
    // Who connected Claude before there were subscriptions, and has no account, keeps it.
    if (this.get('account') && !this.paid()) return { said: 'The subscription to Open Write has ended, so Claude can’t see or change anything there now. Nothing is lost: all notebooks are on the user’s devices, and what was in the Open Write cloud is still there. It can be renewed in the app, in Settings under “Your notebooks”. Tell the user that, and don’t try again before.', shots: [], failed: true };
    await this.tidyLater();
    const key = theirs ?? this.get('handover')?.value as string | undefined;
    if (!key) {
      // It gets one as soon as the app is opened.
      this.drop('keyed');
      return { said: 'Open Write has to be opened once, for a moment, so that Claude gets the key to what is kept there. Ask the user to do that, and try again.', shots: [], failed: true };
    }
    const news = this.news(key), outcome = tool.app === 'cancel' ? this.cancel(key, input.numbers) : await this.carryOut(key, tool, input);
    return news ? { ...outcome, said: `${news}\n\n${outcome.said}` } : outcome;
  }

  /** What was done since Claude last asked. */
  private news(key: Key) {
    const done = this.sql.exec<{ title: string; said: string | ArrayBuffer }>("SELECT title, said FROM jobs WHERE state = 'done' ORDER BY at").toArray();
    this.sql.exec("UPDATE jobs SET state = 'told', said = NULL WHERE state = 'done'");
    return done.length ? 'Asked for earlier and finished in the meantime:\n' + done.map((job) => `- ${job.title}: ${read(key, job.said)}`).join('\n') : '';
  }

  private cancel(key: Key, numbers: unknown): Outcome {
    const asked = Array.isArray(numbers) ? numbers.map(String) : [], gone = this.jobs(key).filter((job) => asked.includes(number(job.id)));
    for (const job of gone) this.sql.exec("DELETE FROM jobs WHERE id = ? AND state = 'waits'", job.id);
    const left = asked.filter((one) => !gone.some((job) => number(job.id) === one));
    return {
      said: [gone.length ? `Cancelled: ${gone.map((job) => number(job.id)).join(', ')}.` : '', left.length || !asked.length ? `Nothing is waiting with ${left.join(', ') || 'no number'}: it may be done already.` : '', this.queue(key)].filter(Boolean).join('\n'),
      shots: [], failed: !gone.length,
    };
  }

  /** What is waiting, for Claude. */
  private queue(key: Key) {
    const all = this.jobs(key);
    return all.length ? 'Waiting until the app is opened, in this order:\n' + all.map((job) => `- ${number(job.id)} ${job.title}: ${told(JSON.parse(job.message).input)}`).join('\n') : '';
  }

  private async carryOut(key: Key, tool: Asked, input: Record<string, unknown>): Promise<Outcome> {
    let sight: unknown;
    if (tool.app === 'point') {
      const known = this.sql.exec<{ sight: string }>('SELECT sight FROM sights WHERE name = ?', String(input.picture ?? '')).toArray()[0];
      if (!known) return { said: 'There is no picture of this name any more. Look at the page again, and point in the new picture.', shots: [], failed: true };
      sight = JSON.parse(known.sight);
    }
    // What can't wait must not be done later either, when an iPad wakes up and finds it on the line. What can wait is done when it is
    // given out anew, on whichever device that is.
    const id = crypto.randomUUID(), pack = (soon?: number) => JSON.stringify({ id, tool: tool.app, input, sight, until: soon ? Date.now() + soon : tool.app === 'open' ? Date.now() + 60 * minute : tool.waits ? undefined : Date.now() + 15_000 });
    const answered = new Promise<Answer>((done) => this.waiting.set(id, done)), came = new Promise<boolean>((done) => this.heard.set(id, () => done(true))), pad = this.pad(pack());
    try {
      this.asked.add(id);
      for (let line; (line = this.lines().find((one) => !pad || !one.phone)); ) {
        this.wait(key, id, pack(), tool.title);
        // It counts for a little less than is waited for its word, so that a slow one never does it after the next.
        if (post(line.socket, pack(3000)) && await Promise.race([came, after(4000, false)])) {
          const answer = await Promise.race([answered, after(tool.app === 'see' ? 12_000 : patience, null)]);
          if (answer) {
            this.sql.exec('DELETE FROM jobs WHERE id = ?', id);
            return { said: answer.said, shots: answer.shots ?? [] };
          }
          if (tool.app !== 'see') return { said: 'It isn’t finished yet and goes on in the app. How it went is said with the next thing you do there. Don’t ask for it again.', shots: [] };
          this.sql.exec('DELETE FROM jobs WHERE id = ?', id);
          break;
        }
        // An iPad that sleeps doesn't say goodbye. Then it is the turn of the next one.
        line.socket.close(4001, 'silent');
        this.sql.exec('DELETE FROM jobs WHERE id = ?', id);
      }
      this.asked.delete(id);
      return await this.without(key, tool, input, id, pack, pad && this.lines().length > 0);
    } finally {
      this.asked.delete(id);
      this.waiting.delete(id);
      this.heard.delete(id);
    }
  }

  /** The app isn't on the screen. `phone`: only on the iPhone, and this is for the iPad. */
  private async without(key: Key, tool: Asked, input: Input, id: string, pack: () => string, phone: boolean): Promise<Outcome> {
    const fail = (said: string): Outcome => ({ said, shots: [], failed: true }), kept = this.get('page'), whole = this.library(key);
    if (tool.app === 'see' && kept) {
      const page = JSON.parse(read(key, kept.value)) as Page;
      return { said: `${page.said}\nThe app isn’t on the screen now. This is the page as it was left ${ago(kept.at)} ago.`, shots: page.shot ? [page.shot] : [] };
    }
    if (tool.app === 'see' && !whole?.library.open) return fail('Open Write isn’t on the screen, and no page was sent in the last day. Ask the user to open the notebook, and try again.');
    if (whole && ['see', 'library', 'find', 'read', 'look'].includes(tool.app)) return this.fromCloud(key, whole.library, whole.at, tool.app, input);
    if (tool.app === 'library' || tool.app === 'find') {
      const list = this.get('library'), waits = this.queue(key);
      const said = list
        ? `The app isn’t on the screen now. This is the list as it was left ${ago(list.at)} ago.${tool.app === 'find' ? ' Look through it yourself: the pages can be searched only while the app is open.' : ''} Things in it can be renamed, moved and deleted now, and new ones made: that is done as soon as the app is opened.\n${read(key, list.value) || 'There is nothing in the app yet.'}`
        : 'The app isn’t on the screen now, and the list of what is in it wasn’t sent. What doesn’t need the list can be asked for all the same, and is done as soon as the app is opened: create_notebook and save_document, with folders by their names, and new folders with organize_library. Only for renaming, moving or deleting what is there already, the user has to open the app for a moment.';
      return { said: [said, waits].filter(Boolean).join('\n\n'), shots: [] };
    }
    if (tool.app === 'setup') {
      const setup = this.get('setup'), waits = this.queue(key);
      return { said: [setup
        ? `The app isn’t on the screen ${phone ? 'of the iPad ' : ''}now. This is how it was set up when it was left ${ago(setup.at)} ago. It can be changed all the same with change_settings: that is done as soon as the app is opened.\n${read(key, setup.value)}`
        : 'The app isn’t on the screen now, and how it is set up isn’t known here. It can be changed all the same with change_settings: that is done as soon as the app is opened. A button that is there already is only moved, and one that isn’t there is added.', waits].filter(Boolean).join('\n\n'), shots: [] };
    }
    if (tool.app === 'read' || tool.app === 'look') return fail('Open Write isn’t on the screen now, and the notebooks aren’t kept in the Open Write cloud, where they could be read all the same. The user can open the app, or keep the notebooks in the Open Write cloud, which is switched on in Settings.');
    if (!tool.waits) return fail('Open Write isn’t on the screen now, and this one thing works only while it is. The user can open it, on an iPad next to Claude if they like. Making, renaming, moving, deleting and saving work all the same.');
    if (this.jobs(key).length >= 200) return fail('Too much is waiting already. The user has to open Open Write first.');
    let said = '';
    if (whole && ['new', 'write', 'arrange', 'trash'].includes(tool.app)) {
      // It is so from now on for Claude, and the app does the same when it is opened.
      const done = whole.library.apply(tool.app, input);
      if (done.nothing) return fail(done.said);
      said = `${done.said}\nThis counts from now on: you can go on working with it, with these tags and names. `;
    }
    this.wait(key, id, pack(), tool.title);
    await this.tidyLater();
    return {
      said: `${said}Taken on, with the number ${number(id)}. Open Write isn’t on the screen ${phone ? 'of the iPad ' : ''}now, so the app does it by itself ${tool.app === 'open' ? 'if it is opened within the next hour' : 'as soon as it is opened'}. Nothing else is needed for it. Go on with the rest of what the user asked for, and tell them at the end that it will be there when they open Open Write.${said ? '' : ' Something new has no tag before that: give it its right name and folder now.'}`,
      shots: [],
    };
  }

  /** What only looks, answered with what is kept here. */
  private async fromCloud(key: Key, library: Library, at: number, tool: string, input: Input): Promise<Outcome> {
    const fail = (said: string): Outcome => ({ said, shots: [], failed: true }), copied = `The app isn’t on the screen now. This is from the Open Write cloud, where everything was saved ${ago(at)} ago.`;
    if (tool === 'library') return { said: `${copied} It can be changed all the same.\n${library.list()}`, shots: [] };
    if (tool === 'find') {
      const asked = words(input.words), hits = asked ? this.vault.find(key, library, asked) : [];
      return { said: !asked ? 'Say what to look for.' : `${copied}\n${hits.join('\n') || 'Nothing was found. Try fewer or other words, also in another language of the notes.'}`, shots: [] };
    }
    const see = tool === 'see', item = library.item(see ? 'this' : input.item);
    if (!item || item.kind === 'folder') return fail('There is no notebook or document with this tag. Take one from list_library or find_in_notebooks.');
    if (item.kind === 'document' && item.it.text !== undefined) return { said: `You saved this text while the app was closed. The app makes the file of it when it is opened.\n\n${item.it.text.slice(0, 60_000)}`, shots: [] };
    if (item.it.waits && item.it.stamp === '') return fail(`“${item.it.name}” was just made and is still empty.`);
    const pages = this.vault.pages(key, item);
    if (!pages?.length) return fail(`What “${item.it.name}” says wasn’t sent yet, or it can’t be read. The rest is sent while Open Write is open.`);
    if (tool === 'read') return { said: `${copied}\n${gather(pages, input.from, input.to)}`, shots: [] };
    const page = see ? library.open!.page : Number(input.page), leaf = pages[page - 1];
    if (!leaf) return fail(`It has pages 1 to ${pages.length}.`);
    const found = this.vault.picture(key, item, leaf.id), text = words(leaf.text);
    const sealed = found && await (await this.env.FILES.get(this.place(found.piece[0]), { range: { offset: found.piece[1], length: found.piece[2] } }))?.arrayBuffer();
    const said = [`Page ${page} of ${pages.length} of “${item.it.name}”.${see ? ' It is the page that was open last.' : ''} ${copied}`, text && `This was read from the page automatically. Where it and the picture disagree, trust the picture:\n${text.slice(0, 12_000)}`];
    if (!found || !sealed) return text ? { said: [...said, 'There is no picture of this page here yet. The rest is sent while Open Write is open and on Wi-Fi.'].join('\n'), shots: [] } : fail(`There is no picture of page ${page} here yet. The rest is sent while Open Write is open and on Wi-Fi.`);
    const shot: Shot = { name: 'p' + crypto.randomUUID().slice(0, 6), picture: unseal(key, sealed).toString('base64'), sight: found.sight }, size = (found.sight as { size?: number[] } | null)?.size;
    this.remember([shot]);
    if (size) said.push(`The picture is ${size[0]} × ${size[1]} pixels large.`);
    return { said: said.filter(Boolean).join('\n'), shots: [shot] };
  }

  // Nothing stays longer than it has to

  private async tidyLater() {
    if (await this.ctx.storage.getAlarm() === null) await this.ctx.storage.setAlarm(Date.now() + 60 * minute);
  }

  override async alarm() {
    if (this.get('leaving')) return this.clear();
    const now = Date.now();
    this.sql.exec("DELETE FROM kept WHERE key = 'page' AND at < ?", now - (this.linked ? day : 10 * minute));
    this.sql.exec("DELETE FROM kept WHERE key = 'invited' AND at < ?", now - 10 * minute);
    this.sql.exec("DELETE FROM kept WHERE key = 'handover' AND at < ?", now - day);
    this.sql.exec("DELETE FROM kept WHERE key IN ('library', 'setup') AND at < ?", now - (this.linked ? week : 10 * minute));
    this.sql.exec('DELETE FROM sights WHERE at < ?', now - day);
    this.sql.exec('DELETE FROM jobs WHERE at < ?', now - week);
    if (!this.linked && !this.get('invited') && !this.get('account')) this.drop('lock');
    if (this.vault.used && (this.get('swept')?.at ?? 0) < now - day) {
      this.vault.tidy();
      const some = this.vault.unused().slice(0, 1000);
      if (some.length) { await this.env.FILES.delete(some.map((id) => this.place(id))); this.vault.removed(some); }
      // With a full thousand there may be more.
      if (some.length < 1000) this.set('swept', '1');
    }
    const left = this.sql.exec<{ n: number }>("SELECT (SELECT count(*) FROM kept WHERE key IN ('page', 'library', 'setup', 'invited', 'handover')) + (SELECT count(*) FROM sights) + (SELECT count(*) FROM jobs) AS n").one().n;
    if (left) await this.ctx.storage.setAlarm(now + 60 * minute);
    else if (this.vault.used) await this.ctx.storage.setAlarm(now + day);
  }
}

/** What is told to somebody who has no key to this. */
export const stranger = 'no key';

/** Everything lies in the European Union. The local stand-in of the cloud knows no such places. */
export const inside = <T extends DurableObject<any>>(space: DurableObjectNamespace<T>, place: string) => place ? space.jurisdiction(place as DurableObjectJurisdiction) : space;
export const codes = (env: Env) => { const space = inside(env.CODES, env.PLACE); return space.get(space.idFromName('all')); };

const after = <T>(time: number, value: T) => new Promise<T>((done) => setTimeout(() => done(value), time));

/** The short codes that the app shows and that are typed in when Claude is connected. There is one of these for all. */
export class Codes extends DurableObject<Env> {
  private sql = this.ctx.storage.sql;
  /** Without letters and digits that look alike. */
  private static letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS codes (code TEXT PRIMARY KEY, person TEXT NOT NULL, until INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS keys (person TEXT PRIMARY KEY, key TEXT NOT NULL, until INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS tries (who TEXT NOT NULL, at INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS taken (code TEXT NOT NULL, asked TEXT NOT NULL, person TEXT NOT NULL, until INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS doors (who TEXT PRIMARY KEY, account TEXT NOT NULL, at INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS sizes (account TEXT PRIMARY KEY, size INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS deals (deal TEXT PRIMARY KEY, account TEXT NOT NULL);
    `);
  }

  private tidy() {
    this.sql.exec('DELETE FROM codes WHERE until < ?', Date.now());
    this.sql.exec('DELETE FROM taken WHERE until < ?', Date.now());
    this.sql.exec('DELETE FROM keys WHERE until < ?', Date.now());
    this.sql.exec('DELETE FROM tries WHERE at < ?', Date.now() - 10 * minute);
  }

  /** A new one, for ten minutes. The one before no longer works. The key goes on to Claude with it. */
  make(person: string, key: Key): string {
    this.tidy();
    this.sql.exec('DELETE FROM codes WHERE person = ?', person);
    // 248 is the largest multiple of 31 in a byte: no letter comes more often than another.
    let code = '';
    while (code.length < 8) for (const byte of crypto.getRandomValues(new Uint8Array(16))) if (byte < 248 && code.length < 8) code += Codes.letters[byte % 31];
    this.sql.exec('INSERT INTO codes VALUES (?, ?, ?)', code, person, Date.now() + 10 * minute);
    this.sql.exec('INSERT OR REPLACE INTO keys VALUES (?, ?, ?)', person, key, Date.now() + 11 * minute);
    return code;
  }

  /**
   * Whose it is. It works once, and nobody can try many. The same page of the same sign-in may arrive twice, by a second tap or a
   * bad connection: then it gets the same answer again, for a minute.
   */
  take(typed: string, who: string, asked: string): { person?: string; key?: Key; tooMany?: boolean } {
    const keyFor = (person: string) => this.sql.exec<{ key: string }>('SELECT key FROM keys WHERE person = ?', person).toArray()[0]?.key;
    this.tidy();
    const code = typed.toUpperCase().replace(/[^A-Z0-9]/g, '');
    const again = this.sql.exec<{ person: string }>('SELECT person FROM taken WHERE code = ? AND asked = ?', code, asked).toArray()[0];
    if (again) return { person: again.person, key: keyFor(again.person) };
    if (this.sql.exec<{ n: number }>('SELECT count(*) AS n FROM tries WHERE who = ?', who).one().n >= 10) return { tooMany: true };
    const found = this.sql.exec<{ person: string }>('DELETE FROM codes WHERE code = ? RETURNING person', code).toArray()[0];
    if (found) this.sql.exec('INSERT INTO taken VALUES (?, ?, ?, ?)', code, asked, found.person, Date.now() + minute);
    else this.sql.exec('INSERT INTO tries VALUES (?, ?)', who, Date.now());
    return found ? { person: found.person, key: keyFor(found.person) } : {};
  }

  // Accounts. There can be several ways to sign in to one of them: `who` is a hash of what Apple or Google says about somebody.

  /** The account behind this door, or `fresh` as a new one. */
  door(who: string, fresh: string): string {
    this.sql.exec('INSERT OR IGNORE INTO doors VALUES (?, ?, ?)', who, fresh, Date.now());
    return this.sql.exec<{ account: string }>('SELECT account FROM doors WHERE who = ?', who).one().account;
  }
  /** Who can open it: apple, google. */
  ways(account: string): string[] { return this.sql.exec<{ who: string }>('SELECT who FROM doors WHERE account = ? ORDER BY at', account).toArray().map((one) => one.who.split(':')[0]); }
  close(account: string) { for (const table of ['doors', 'deals']) this.sql.exec(`DELETE FROM ${table} WHERE account = ?`, account); }

  /** One subscription is for one account: the first that brings it. Another one gets it only when that is deleted. */
  owner(deal: string, account: string): string {
    this.sql.exec('INSERT OR IGNORE INTO deals VALUES (?, ?)', deal, account);
    return this.whose(deal)!;
  }
  whose(deal: string): string | undefined { return this.sql.exec<{ account: string }>('SELECT account FROM deals WHERE deal = ?', deal).toArray()[0]?.account; }

  /** Whether somebody may take so much. All together never take more than was decided, so that no bill comes as a surprise. */
  grow(account: string, size: number): boolean {
    const others = this.sql.exec<{ n: number | null }>('SELECT sum(size) AS n FROM sizes WHERE account != ?', account).one().n ?? 0;
    if (size > 0 && others + size > Number(this.env.ROOM)) return false;
    if (size > 0) this.sql.exec('INSERT OR REPLACE INTO sizes VALUES (?, ?)', account, size);
    else this.sql.exec('DELETE FROM sizes WHERE account = ?', account);
    return true;
  }
}

const about = (socket: WebSocket): Line => socket.deserializeAttachment() ?? { name: '', phone: false, at: 0 };
const post = (socket: WebSocket, message: string) => { try { socket.send(message); return true; } catch { return false; } };

/** What was asked for, without what only the app needs. */
const told = ({ id, made, ...input }: Input) => JSON.stringify(input).slice(0, 300);

/** Short enough for Claude to say it again. */
const number = (id: string) => 'w' + id.slice(0, 6);

const ago = (at: number) => {
  const minutes = Math.round((Date.now() - at) / minute);
  return minutes < 1 ? 'a moment' : minutes < 90 ? `${minutes} minutes` : minutes < 2880 ? `${Math.round(minutes / 60)} hours` : `${Math.round(minutes / 1440)} days`;
};
