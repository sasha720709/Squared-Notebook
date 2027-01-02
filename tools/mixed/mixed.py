#!/usr/bin/env python3
"""Two versions of the app share one pretend iCloud. Each device is a program of its own that does line by line what it is told.
Started by mixed.sh: python3 mixed.py [seconds of storms] [first seed]"""
import json, os, random, subprocess, sys, time, threading, queue

BOX, PLACE = os.environ.get('BOX', 'mixed'), os.environ.get('W', '/tmp/mixed')
wrong = []


def sh(*words):
    return subprocess.run(['docker', *words], capture_output=True, text=True)


class Device:
    def __init__(self, name, kind):
        self.name, self.kind, self.story, self.run = name, kind, [], None
        sh('exec', BOX, 'mkdir', '-p', *(f'/tmp/homes/{name}/{one}' for one in ('documentsDirectory', 'applicationSupportDirectory', 'cachesDirectory', 'homeDirectory')))
        self.start()

    def start(self):
        home = f'/tmp/homes/{self.name}'
        self.run = subprocess.Popen(['docker', 'exec', '-i', '-e', f'H={home}', '-e', f'HOME={home}', '-e', f'LD_LIBRARY_PATH=/tmp/{self.kind}', BOX, f'/tmp/{self.kind}/sky', 'icloud', 'player', self.name],
                                    stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        self.lines = queue.Queue()
        def read(run, lines):
            for line in run.stdout:
                lines.put(line)
            lines.put(None)
        threading.Thread(target=read, args=(self.run, self.lines), daemon=True).start()
        self.hear()

    def hear(self, patience=40):
        while True:
            try:
                line = self.lines.get(timeout=patience)
            except queue.Empty:
                raise RuntimeError(f'{self.name} ({self.kind}) says nothing for {patience} s')
            if line is None:
                raise RuntimeError(f'{self.name} ({self.kind}) has closed: {self.story[-6:]}')
            if line.startswith('R '):
                return json.loads(line[2:])
            self.story.append(line.rstrip()[:300])
            if 'WRONG' in line or 'Fatal' in line:
                wrong.append(f'{self.name} ({self.kind}): {line.strip()[:300]}')

    def ask(self, do, **more):
        self.run.stdin.write(json.dumps({'do': do, **more}) + '\n')
        self.run.stdin.flush()
        said = self.hear()
        # An older version says nothing about typed notes.
        for book in said.get('books', []):
            if not book.get('typed', True): del book['typed']
        if 'error' in said:
            raise RuntimeError(f'{self.name}: {said}')
        return said

    def sync(self, online=True):
        return self.ask('sync', online=online)

    def quit(self):
        try:
            self.ask('quit')
        except RuntimeError as error:
            wrong.append(str(error))
        try:
            self.run.wait(timeout=5)
        except subprocess.TimeoutExpired:
            wrong.append(f'{self.name} doesn\'t end')
            self.run.kill()

    def again(self, kind=None):
        """The app is closed and opened again, or the newer version is installed over it."""
        self.quit()
        self.kind = kind or self.kind
        self.start()

    def books(self):
        return {one['id']: one for one in self.ask('tell')['books']}


def settle(devices, rounds=5):
    for _ in range(rounds):
        for one in devices:
            one.sync()


def check(right, what):
    if not right:
        wrong.append(what)
        print('  WRONG', what, flush=True)
    return right


def guide(book):
    """The small notebook that explains the app."""
    return not book['marks'] and book['pages'] > 1


# One after the other

def plain():
    print('-- what one version does, the other understands')
    for first, second in (('old', 'new'), ('new', 'old')):
        tag = f'{first} then {second}'
        a, b = Device(f'plain {first} a'.replace(' ', '-'), first), Device(f'plain {first} b'.replace(' ', '-'), second)
        a.ask('clear')
        book = a.ask('new', name='Physics')['id']
        a.ask('write', id=book, x=1.0)
        settle([a, b], 3)
        check(b.books().get(book, {}).get('marks') == [1], f'{tag}: the other one has {b.books().get(book)}')
        b.ask('write', id=book, x=2.0)
        b.ask('ask', id=book)
        settle([b, a], 3)
        check(a.books()[book]['marks'] == [1, 2], f'{tag}: written there, here {a.books()[book]["marks"]}')
        # Into a folder that the other one makes.
        folder = b.ask('folder', name='Uni')['id']
        b.ask('move', id=book, folder=folder)
        settle([b, a], 3)
        check(a.books()[book]['folder'] == folder and [one['name'] for one in a.ask('tell')['folders']] == ['Uni'], f'{tag}: moved into a folder there, here {a.books()[book]["folder"]}')
        a.ask('rename', id=book, name='Mechanics')
        settle([a, b], 3)
        check(b.books()[book]['name'] == 'Mechanics' and b.books()[book]['folder'] == folder, f'{tag}: renamed here, there {b.books()[book]}')
        # Into the bin, and out of it.
        a.ask('delete', id=book)
        settle([a, b], 3)
        check(book not in b.books(), f'{tag}: deleted here, still there')
        a.ask('back', id=book)
        settle([a, b], 3)
        check(b.books().get(book, {}).get('marks') == [1, 2], f'{tag}: out of the bin here, there {b.books().get(book)}')
        b.ask('delete', id=book)
        settle([b, a], 3)
        check(book not in a.books(), f'{tag}: deleted there, still here')
        check(len(a.books()) == len(b.books()), f'{tag}: {len(a.books())} and {len(b.books())} notebooks')
        print(f'   {tag}: {len(a.books())} notebooks left on both ({[one["name"] for one in a.books().values()]}), files there: {len(a.ask("files")["files"])}')
        for one in (a, b):
            one.quit()


def update():
    print('-- the newer version is installed over the older one')
    a = Device('update-a', 'old')
    a.ask('clear')
    folder = a.ask('folder', name='Uni')['id']
    books = [a.ask('new', name=f'Book {n}', folder=folder if n % 2 else None)['id'] for n in range(6)]
    for n, book in enumerate(books):
        for x in range(n + 1):
            a.ask('write', id=book, x=float(100 * n + x))
    a.ask('delete', id=books[5])
    a.sync()
    # Written after everything was there, and not there yet when the update comes.
    a.ask('write', id=books[0], x=50.0)
    before = a.ask('tell')
    a.again('new')
    after = a.ask('tell')
    for key in ('books', 'folders', 'bin'):
        one, two = (sorted(map(json.dumps, said[key])) for said in (before, after))
        check(one == two, f'after the update {key} are others: {set(one) ^ set(two)}')
    a.sync()
    again = a.ask('tell')
    check(sorted(map(json.dumps, again['books'])) == sorted(map(json.dumps, after['books'])), 'after the first round with iCloud there are other notebooks')
    # Another device that is new has everything.
    b = Device('update-b', 'new')
    settle([b, a], 3)
    there = {key: one['marks'] for key, one in b.books().items()}
    check(there == {key: one['marks'] for key, one in a.books().items()}, f'the other device has {there}')
    a.ask('back', id=books[5])
    settle([a, b], 3)
    check(b.books().get(books[5], {}).get('marks') == [500 + x for x in range(6)], 'what was in the bin before the update comes out of it')
    print(f'   {len(after["books"])} notebooks, {len(after["folders"])} folder, {len(after["bin"])} in the bin, before and after')
    for one in (a, b):
        one.quit()


def shapes():
    print('-- a table and a comment, which the older version doesn\'t know')
    a, b = Device('shapes-a', 'new'), Device('shapes-b', 'old')
    a.ask('clear')
    book = a.ask('new', name='Tables')['id']
    a.ask('write', id=book, x=1.0)
    table = {'id': '11111111-1111-1111-1111-111111111111', 'kind': 'box', 'box': [[10, 10], [300, 200]], 'color': '#000000', 'words': 'a | b\n1 | 2', 'letters': 24, 'from': [0, 0], 'to': [1, 1],
             'table': {'cells': [['a', 'b'], ['1', '2']], 'head': True, 'widths': [0.5, 0.5], 'heights': [0.5, 0.5]}}
    note = {'id': '22222222-2222-2222-2222-222222222222', 'kind': 'note', 'box': [[400, 10], [200, 200]], 'color': '#FFE08A', 'words': 'Check the sign', 'letters': 24, 'from': [0, 0], 'to': [1, 1]}
    a.ask('thing', id=book, json=json.dumps([table, note]))
    settle([a, b], 3)
    def has(device):
        things = json.loads(device.books()[book]['things'])
        things = next(iter(things.values()), []) if isinstance(things, dict) else things[1] if things else []
        return [(one['kind'], one['words'], 'table' in one) for one in things]
    print('   made there:', has(a), '\n   in the older one:', has(b))
    check([one[1] for one in has(b)] == ['a | b\n1 | 2', 'Check the sign'], f'the older version shows {has(b)}')
    check(has(a)[0][2], 'the table is gone although the older one changed nothing')
    b.ask('rename', id=book, name='Renamed')
    settle([b, a], 3)
    print('   after the older one has given the notebook another name:', has(a))
    for one in (a, b):
        one.quit()


def notes():
    print('-- typed notes beside a version that knows nothing of them')
    a = Device('notes-a', 'new')
    a.ask('clear')
    b, c = Device('notes-b', 'old'), Device('notes-c', 'new')
    words = 'Lab report\n\n○ three weights\n✓ graph\n' + ''.join(f'{n} a longer line of a long note, with שלום and some more words after it.\n' for n in range(120)) + 'the end'
    note = a.ask('new', name='Lab report')['id']
    a.ask('type', id=note, words=words)
    settle([a, b, c], 3)
    many = a.books()[note]['pages']
    check(a.books()[note]['typed'] == words and many > 1, f'typed here, and it is {many} pages with {len(a.books()[note]["typed"])} letters')
    check(c.books()[note]['typed'] == words, 'the other new one has other words')
    check('the end' in b.books()[note]['things'], 'the old one doesn\'t show the words')
    # The old one saves it, in every way it can.
    folder = b.ask('folder', name='Uni')['id']
    b.ask('move', id=note, folder=folder)
    b.ask('rename', id=note, name='Pendulum')
    b.ask('write', id=note, x=3.0)
    settle([b, a, c], 3)
    for one in (a, c):
        now = one.books()[note]
        check(now['typed'] == words and now['name'] == 'Pendulum' and now['folder'] == folder and now['marks'] == [3], f'{one.name}: after the old one saved it: {len(now["typed"])} letters, {now["name"]}, {now["marks"]}')
    # Shorter again: the pages behind go, and what was written by hand stays.
    c.ask('type', id=note, words='short')
    settle([c, a, b], 3)
    now = a.books()[note]
    check(now['typed'] == 'short' and now['marks'] == [3] and now['pages'] <= 2, f'made short: {now["typed"][:40]!r}, {now["marks"]}, {now["pages"]} pages')
    check(b.books()[note]['marks'] == [3], 'the old one has lost the ink')
    # Both at once, without a connection: nothing that was typed is gone.
    a.ask('type', id=note, words='from the one')
    c.ask('type', id=note, words='from the other')
    a.sync(False), c.sync(False)
    settle([a, c, b, a, c], 3)
    said = {one['typed'] for one in a.books().values()}
    check({'from the one', 'from the other'} <= said, f'both at once: {said}')
    print(f'   a note of {many} pages, {len(a.books())} notebooks at the end')
    for one in (a, b, c):
        one.quit()


def setups():
    print('-- how the app is set up, on two iPads')
    a, b = Device('setup-a', 'new'), Device('setup-b', 'old')
    a.ask('clear')
    settle([a, b], 2)
    a.ask('set', key='tabs', value=False)
    a.ask('set', key='timer.minutes', value=40)
    settle([a, b], 2)
    b.ask('set', key='wide', value=True)
    settle([b, a], 3)
    print('   tabs on the newer one:', a.ask('get', key='tabs')['value'], ' files:', a.ask('files')['files'])
    check(a.ask('get', key='tabs')['value'] in ('0', 'false'), f'tabs were switched off, and are {a.ask("get", key="tabs")["value"]} after the older one')
    for one in (a, b):
        one.quit()


# Storms

def storm(seed, kinds, updates, bins=False):
    """Devices that are often alone write, rename, move and are updated. With `bins` they also delete notebooks and take them out
    of the bin again; what one deletes while another writes in it must be somewhere in the end."""
    dice = random.Random(seed)
    devices = [Device(f'{seed}-{n}', kind) for n, kind in enumerate(kinds)]
    started = len(wrong)
    devices[0].ask('clear')
    first = devices[0].ask('new', name='Physics')['id']
    devices[0].ask('write', id=first, x=1.0)
    written, number, online, steps = {1}, 2, [True] * len(devices), []
    for one in devices:
        one.sync()
    for step in range(40):
        n = dice.randrange(len(devices))
        one = devices[n]
        if dice.random() < 0.25:
            online[n] = not online[n]
        if updates and one.kind == 'old' and dice.random() < 0.12:
            steps.append(f'{n} is updated')
            one.again('new')
        elif dice.random() < 0.1:
            steps.append(f'{n} opened again')
            one.again()
        if dice.random() < 0.5:
            one.sync(online[n])
        for _ in range(dice.randint(0, 2)):
            books = sorted(key for key, book in one.books().items() if not guide(book))
            if not books:
                break
            book, what = dice.choice(books), dice.randrange(8)
            if bins and dice.random() < 0.3:
                there = one.ask('tell')['bin']
                if there and dice.random() < 0.5:
                    book = dice.choice(there)
                    one.ask('back', id=book)
                    steps.append(f'{n} {one.kind}{"" if online[n] else " alone"}: out of the bin {book[:4]}')
                elif len(books) > 1:
                    one.ask('delete', id=book)
                    steps.append(f'{n} {one.kind}{"" if online[n] else " alone"}: delete {book[:4]}')
                continue
            if what == 0:
                one.ask('rename', id=book, name=f'Name {number}')
            elif what == 1:
                one.ask('ask', id=book)
            elif what == 2:
                folders = [folder['id'] for folder in one.ask('tell')['folders']]
                target = dice.choice(folders + [None]) if folders and dice.random() < 0.7 else one.ask('folder', name=f'Folder {number}')['id']
                one.ask('move', id=book, **({'folder': target} if target else {}))
            else:
                one.ask('write', id=book, x=float(number))
                written.add(number)
            steps.append(f'{n} {one.kind}{"" if online[n] else " alone"}: {["rename", "ask", "move"][what] if what < 3 else "write " + str(number)} {book[:4]}')
            number += 1
        one.sync(online[n])
    settle(devices, 5)
    if bins:
        # Everything out of all bins: then every stroke has to be there again.
        for one in devices:
            for book in one.ask('tell')['bin']:
                one.ask('back', id=book)
            settle(devices, 2)
        settle(devices, 3)
    shelves = []
    for n, one in enumerate(devices):
        books = one.books()
        shelves.append({key: (book['name'], book['folder'], tuple(book['marks'])) for key, book in books.items()})
        lost = written - {mark for book in books.values() for mark in book['marks']}
        check(not lost, f'storm {seed}: device {n} ({one.kind}) has lost {sorted(lost)} of {len(written)} strokes')
    same = all(one == shelves[0] for one in shelves)
    check(same, f'storm {seed}: the devices don\'t have the same: {shelves}'[:900])
    if len(wrong) > started:
        print('   ' + '\n   '.join(steps[-60:]))
    print(f'   storm {seed}: {"+".join(kinds)}{" updated on the way" if updates else ""}{" with bins" if bins else ""}, {len(written)} strokes, {len(shelves[0])} notebooks', flush=True)
    for one in devices:
        one.quit()


if __name__ == '__main__':
    seconds, seed = float(sys.argv[1]) if len(sys.argv) > 1 else 60, int(sys.argv[2]) if len(sys.argv) > 2 else 1
    sh('rm', '-f', BOX)
    print(sh('run', '-d', '--name', BOX, '--network', 'none', '-v', f'{PLACE}:/mnt:ro', 'swift:latest', 'sleep', '3000').stderr, end='')
    try:
        for kind in ('new', 'old'):
            print(sh('exec', BOX, 'sh', '-c', f'mkdir -p /tmp/{kind} && cp /mnt/{kind}/sky /mnt/{kind}/libApple.so /mnt/{kind}/Guide.json /tmp/{kind}/').stderr, end='')
        for one in () if os.environ.get('ONLY') else (plain, update, shapes, *([notes] if os.path.exists(PLACE + "/new/app/Note.swift") else []), setups):
            try:
                one()
            except (RuntimeError, KeyError) as error:
                check(False, f'{one.__name__} stopped: {error!r}')
        print('-- storms')
        start = time.time()
        ways = [(('new', 'old'), False), (('old', 'old'), True), (('new', 'old', 'old'), False), (('old', 'new', 'new'), True), (('old', 'old', 'old'), True)]
        while time.time() - start < seconds:
            kinds, updates = ways[seed % len(ways)]
            try:
                storm(seed, kinds, updates, bins=seed % 2 == 0)
            except (RuntimeError, KeyError) as error:
                check(False, f'storm {seed} stopped: {error!r}')
            seed += 1
        print(f'{len(wrong)} things wrong')
        for line in wrong[:40]:
            print('  ', line[:600])
    finally:
        sh('rm', '-f', BOX)
