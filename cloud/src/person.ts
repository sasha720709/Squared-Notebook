import { DurableObject } from 'cloudflare:workers';
import type { Tool } from './tools';

/** What the app shows of a page. `sight` is its own note of which part the picture shows: it gets it back when Claude points at something. */
export type Shot = { name: string; picture: string; sight: unknown };
/** How the app was left: the open page, and the list of what is in the app. */
export type Page = { said: string; shot?: Shot; library?: string };
/** What comes back from the app. */
export type Answer = { id: string; said: string; shots?: Shot[] };
export type Outcome = { said: string; shots: Shot[]; failed?: boolean };

const minute = 60_000, day = 24 * 60 * minute, week = 7 * day;
/** Claude waits 240 seconds for a tool. */
const patience = 200_000;
/** One row holds at most 2 MB. */
const room = 1_900_000;

/**
 * Everything that is kept about one person: the page they had open last, for a day, and for a week the list of what
 * is in the app and what is to be done once the app is there again. The app is on the line as long as it is on the screen.
 */
export class Person extends DurableObject<Env> {
  private sql = this.ctx.storage.sql;
  /** Who waits for an answer of the app, and who for its word that the question came in. */
  private waiting = new Map<string, (answer: Answer) => void>();
  private heard = new Map<string, () => void>();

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
  }

  private get(key: string) {
    return this.sql.exec<{ value: string; at: number }>('SELECT value, at FROM kept WHERE key = ?', key).toArray()[0];
  }
  private set(key: string, value: string) {
    this.sql.exec('INSERT OR REPLACE INTO kept VALUES (?, ?, ?)', key, value, Date.now());
  }

  // Whether Claude is connected

  private get linked() { return this.get('linked') !== undefined; }
  isLinked() { return this.linked; }

  async link() {
    this.set('linked', '1');
    this.set('checked', '1');
    this.send({ linked: true });
    await this.tidyLater();
  }

  /** A code was asked for: Claude is about to be connected, and may be asked to check something right after that. */
  async invite() {
    this.set('invited', '1');
    await this.tidyLater();
  }

  /** Whether it is time to see if Claude still has a key: once a day, and not right after it was connected. */
  shallCheck() {
    if (!this.linked || (this.get('checked')?.at ?? 0) > Date.now() - day) return false;
    this.set('checked', '1');
    return true;
  }

  /** The connection was ended in Claude. The app doesn't send anything any more. */
  unlink() {
    this.sql.exec("DELETE FROM kept WHERE key IN ('linked', 'page', 'library')");
    this.sql.exec('DELETE FROM sights');
    this.sql.exec('DELETE FROM jobs');
    this.send({ linked: false });
  }

  /** The switch in the app is off: nothing is left. */
  async forget() {
    for (const socket of this.ctx.getWebSockets()) socket.close(1000, 'off');
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
    this.tables();
  }

  // The app

  /** Its line, open while it is on the screen. */
  override async fetch(): Promise<Response> {
    const { 0: theirs, 1: ours } = new WebSocketPair();
    // One device at a time: the one that was opened last.
    for (const old of this.ctx.getWebSockets()) old.close(4000, 'another');
    this.ctx.acceptWebSocket(ours);
    // The clock too: some devices are set wrong.
    ours.send(JSON.stringify({ linked: this.linked, now: Date.now() }));
    for (const job of this.jobs()) ours.send(job.message);
    return new Response(null, { status: 101, webSocket: theirs });
  }

  /** The app says that a job came in. From then on it is never sent again, or it might be done twice. */
  override webSocketMessage(_: WebSocket, message: string | ArrayBuffer) {
    if (typeof message !== 'string' || !message.startsWith('got:')) return;
    const id = message.slice(4);
    this.sql.exec("UPDATE jobs SET state = 'sent' WHERE id = ? AND state = 'waits'", id);
    this.heard.get(id)?.();
  }

  override webSocketClose(socket: WebSocket) { try { socket.close(); } catch { /* It is closed already. */ } }

  private send(message: unknown): boolean {
    const socket = this.ctx.getWebSockets().find((one) => one.readyState === WebSocket.OPEN);
    if (!socket) return false;
    try { socket.send(JSON.stringify(message)); } catch { return false; }
    return true;
  }

  /** What is still to be done, in the order it was asked for. */
  private jobs() {
    const all = this.sql.exec<{ id: string; message: string; title: string }>("SELECT id, message, title FROM jobs WHERE state = 'waits' ORDER BY at, rowid").toArray();
    // Nobody wants to be taken to another page hours later.
    const late = all.filter((job) => (JSON.parse(job.message).until ?? Infinity) < Date.now());
    for (const job of late) this.sql.exec('DELETE FROM jobs WHERE id = ?', job.id);
    return all.filter((job) => !late.includes(job));
  }

  /** The open page and the list, as they are when the app is left. */
  async keep({ library, ...page }: Page): Promise<number> {
    if (!this.linked && (this.get('invited')?.at ?? 0) < Date.now() - 10 * minute) return 409;
    const text = JSON.stringify(page);
    if (new TextEncoder().encode(text).length > room || (library ?? '').length > 100_000) return 413;
    // Older versions of the app send no list, and without a page there is only the list.
    if (library !== undefined) this.set('library', library);
    if (page.shot || library === undefined) this.set('page', text);
    if (page.shot) this.remember([page.shot]);
    await this.tidyLater();
    return 204;
  }

  private remember(shots: Shot[]) {
    for (const shot of shots) this.sql.exec('INSERT OR REPLACE INTO sights VALUES (?, ?, ?)', shot.name, JSON.stringify(shot.sight ?? null), Date.now());
    this.sql.exec('DELETE FROM sights WHERE name NOT IN (SELECT name FROM sights ORDER BY at DESC LIMIT 60)');
  }

  async answer(answer: Answer) {
    this.remember(answer.shots ?? []);
    await this.tidyLater();
    const waiting = this.waiting.get(answer.id);
    if (waiting) return waiting(answer);
    // Nobody waits any more: it is told with the next thing Claude does.
    this.sql.exec("UPDATE jobs SET state = 'done', said = ? WHERE id = ? AND state != 'done'", answer.said.slice(0, 4000), answer.id);
  }

  // Claude

  async act(tool: Pick<Tool, 'app' | 'waits' | 'title'>, input: Record<string, unknown>): Promise<Outcome> {
    // Claude's keys take up to a minute until they stop working everywhere. This is at once.
    if (!this.linked) return { said: 'Open Write isn’t connected any more: this was ended in the settings of the app. It can be connected again there.', shots: [], failed: true };
    await this.tidyLater();
    const news = this.news(), outcome = tool.app === 'cancel' ? this.cancel(input.numbers) : await this.carryOut(tool, input);
    return news ? { ...outcome, said: `${news}\n\n${outcome.said}` } : outcome;
  }

  /** What was done since Claude last asked. */
  private news() {
    const done = this.sql.exec<{ title: string; said: string }>("SELECT title, said FROM jobs WHERE state = 'done' ORDER BY at").toArray();
    this.sql.exec("DELETE FROM jobs WHERE state = 'done'");
    return done.length ? 'Asked for earlier and finished in the meantime:\n' + done.map((job) => `- ${job.title}: ${job.said}`).join('\n') : '';
  }

  private cancel(numbers: unknown): Outcome {
    const asked = Array.isArray(numbers) ? numbers.map(String) : [], gone = this.jobs().filter((job) => asked.includes(number(job.id)));
    for (const job of gone) this.sql.exec("DELETE FROM jobs WHERE id = ? AND state = 'waits'", job.id);
    const left = asked.filter((one) => !gone.some((job) => number(job.id) === one));
    return {
      said: [gone.length ? `Cancelled: ${gone.map((job) => number(job.id)).join(', ')}.` : '', left.length || !asked.length ? `Nothing is waiting with ${left.join(', ') || 'no number'}: it may be done already.` : '', this.queue()].filter(Boolean).join('\n'),
      shots: [], failed: !gone.length,
    };
  }

  /** What is waiting, for Claude. */
  private queue() {
    const all = this.jobs();
    return all.length ? 'Waiting until the app is opened, in this order:\n' + all.map((job) => `- ${number(job.id)} ${job.title}: ${JSON.stringify(JSON.parse(job.message).input).slice(0, 300)}`).join('\n') : '';
  }

  private async carryOut(tool: Pick<Tool, 'app' | 'waits' | 'title'>, input: Record<string, unknown>): Promise<Outcome> {
    let sight: unknown;
    if (tool.app === 'point') {
      const known = this.sql.exec<{ sight: string }>('SELECT sight FROM sights WHERE name = ?', String(input.picture ?? '')).toArray()[0];
      if (!known) return { said: 'There is no picture of this name any more. Look at the page again, and point in the new picture.', shots: [], failed: true };
      sight = JSON.parse(known.sight);
    }
    // What can't wait must not be done later either, when an iPad wakes up and finds it on the line.
    const id = crypto.randomUUID(), message = JSON.stringify({ id, tool: tool.app, input, sight, until: tool.app === 'open' ? Date.now() + 60 * minute : tool.waits ? undefined : Date.now() + 15_000 });
    const answered = new Promise<Answer>((done) => this.waiting.set(id, done)), came = new Promise<boolean>((done) => this.heard.set(id, () => done(true)));
    try {
      if (this.ctx.getWebSockets().length) {
        this.sql.exec("INSERT INTO jobs VALUES (?, ?, ?, 'waits', NULL, ?)", id, message, tool.title, Date.now());
        if (this.send(JSON.parse(message)) && await Promise.race([came, after(4000, false)])) {
          const answer = await Promise.race([answered, after(tool.app === 'see' ? 12_000 : patience, null)]);
          if (answer) {
            this.sql.exec('DELETE FROM jobs WHERE id = ?', id);
            return { said: answer.said, shots: answer.shots ?? [] };
          }
          if (tool.app !== 'see') return { said: 'It isn’t finished yet and goes on in the app. How it went is said with the next thing you do there. Don’t ask for it again.', shots: [] };
        }
        // An iPad that sleeps doesn't say goodbye.
        else for (const socket of this.ctx.getWebSockets()) socket.close(4001, 'silent');
        this.sql.exec('DELETE FROM jobs WHERE id = ?', id);
      }
      return this.without(tool, id, message);
    } finally {
      this.waiting.delete(id);
      this.heard.delete(id);
    }
  }

  /** The app isn't on the screen. */
  private async without(tool: Pick<Tool, 'app' | 'waits' | 'title'>, id: string, message: string): Promise<Outcome> {
    const kept = this.get('page');
    if (tool.app === 'see') {
      if (!kept) return { said: 'Open Write isn’t open on the iPad, and no page was sent in the last day. Ask the user to open the notebook there, and try again.', shots: [], failed: true };
      const page = JSON.parse(kept.value) as Page;
      return { said: `${page.said}\nThe app isn’t on the screen now. This is the page as it was left ${ago(kept.at)} ago.`, shots: page.shot ? [page.shot] : [] };
    }
    if (tool.app === 'library' || tool.app === 'find') {
      const list = this.get('library'), waits = this.queue();
      const said = list
        ? `The app isn’t on the screen now. This is the list as it was left ${ago(list.at)} ago.${tool.app === 'find' ? ' Look through it yourself: the pages can be searched only while the app is open.' : ''} Things in it can be renamed, moved and deleted now, and new ones made: that is done as soon as the app is opened.\n${list.value || 'There is nothing in the app yet.'}`
        : 'The app isn’t on the screen now, and the list of what is in it wasn’t sent. What doesn’t need the list can be asked for all the same, and is done as soon as the app is opened: create_notebook and save_document, with folders by their names, and new folders with organize_library. Only for renaming, moving or deleting what is there already, the user has to open the app for a moment.';
      return { said: [said, waits].filter(Boolean).join('\n\n'), shots: [] };
    }
    if (!tool.waits) return { said: 'Open Write isn’t on the screen of the iPad now, and this one thing works only while it is. The user can open it, next to Claude if they like. Making, renaming, moving, deleting and saving work all the same.', shots: [], failed: true };
    if (this.jobs().length >= 50) return { said: 'Too much is waiting already. The user has to open Open Write first.', shots: [], failed: true };
    this.sql.exec("INSERT INTO jobs VALUES (?, ?, ?, 'waits', NULL, ?)", id, message, tool.title, Date.now());
    await this.tidyLater();
    return {
      said: `Taken on, with the number ${number(id)}. Open Write isn’t on the screen now, so the app does it by itself ${tool.app === 'open' ? 'if it is opened within the next hour' : 'as soon as it is opened'}. Nothing else is needed for it. Go on with the rest of what the user asked for, and tell them at the end that it will be there when they open Open Write. Something new has no tag before that: give it its right name and folder now.`,
      shots: [],
    };
  }

  // Nothing stays longer than it has to

  private async tidyLater() {
    if (await this.ctx.storage.getAlarm() === null) await this.ctx.storage.setAlarm(Date.now() + 60 * minute);
  }

  override async alarm() {
    const now = Date.now();
    this.sql.exec("DELETE FROM kept WHERE key = 'page' AND at < ?", now - (this.linked ? day : 10 * minute));
    this.sql.exec("DELETE FROM kept WHERE key = 'invited' AND at < ?", now - 10 * minute);
    this.sql.exec("DELETE FROM kept WHERE key = 'library' AND at < ?", now - (this.linked ? week : 10 * minute));
    this.sql.exec('DELETE FROM sights WHERE at < ?', now - day);
    this.sql.exec('DELETE FROM jobs WHERE at < ?', now - week);
    const left = this.sql.exec<{ n: number }>("SELECT (SELECT count(*) FROM kept WHERE key IN ('page', 'library', 'invited')) + (SELECT count(*) FROM sights) + (SELECT count(*) FROM jobs) AS n").one().n;
    if (left) await this.ctx.storage.setAlarm(now + 60 * minute);
  }
}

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
      CREATE TABLE IF NOT EXISTS tries (who TEXT NOT NULL, at INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS taken (code TEXT NOT NULL, asked TEXT NOT NULL, person TEXT NOT NULL, until INTEGER NOT NULL);
    `);
  }

  private tidy() {
    this.sql.exec('DELETE FROM codes WHERE until < ?', Date.now());
    this.sql.exec('DELETE FROM taken WHERE until < ?', Date.now());
    this.sql.exec('DELETE FROM tries WHERE at < ?', Date.now() - 10 * minute);
  }

  /** A new one, for ten minutes. The one before no longer works. */
  make(person: string): string {
    this.tidy();
    this.sql.exec('DELETE FROM codes WHERE person = ?', person);
    // 248 is the largest multiple of 31 in a byte: no letter comes more often than another.
    let code = '';
    while (code.length < 8) for (const byte of crypto.getRandomValues(new Uint8Array(16))) if (byte < 248 && code.length < 8) code += Codes.letters[byte % 31];
    this.sql.exec('INSERT INTO codes VALUES (?, ?, ?)', code, person, Date.now() + 10 * minute);
    return code;
  }

  /**
   * Whose it is. It works once, and nobody can try many. The same page of the same sign-in may arrive twice, by a second tap or a
   * bad connection: then it gets the same answer again, for a minute.
   */
  take(typed: string, who: string, asked: string): { person?: string; tooMany?: boolean } {
    this.tidy();
    const code = typed.toUpperCase().replace(/[^A-Z0-9]/g, '');
    const again = this.sql.exec<{ person: string }>('SELECT person FROM taken WHERE code = ? AND asked = ?', code, asked).toArray()[0];
    if (again) return { person: again.person };
    if (this.sql.exec<{ n: number }>('SELECT count(*) AS n FROM tries WHERE who = ?', who).one().n >= 10) return { tooMany: true };
    const found = this.sql.exec<{ person: string }>('DELETE FROM codes WHERE code = ? RETURNING person', code).toArray()[0];
    if (found) this.sql.exec('INSERT INTO taken VALUES (?, ?, ?, ?)', code, asked, found.person, Date.now() + minute);
    else this.sql.exec('INSERT INTO tries VALUES (?, ?)', who, Date.now());
    return { person: found?.person };
  }
}

/** Short enough for Claude to say it again. */
const number = (id: string) => 'w' + id.slice(0, 6);

const ago = (at: number) => {
  const minutes = Math.round((Date.now() - at) / minute);
  return minutes < 1 ? 'a moment' : minutes < 90 ? `${minutes} minutes` : minutes < 2880 ? `${Math.round(minutes / 60)} hours` : `${Math.round(minutes / 1440)} days`;
};
