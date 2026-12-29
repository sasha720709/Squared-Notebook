"""Looks through the app's own text for what should not be there: python3 static.py <app>"""
import pathlib, plistlib, re, subprocess, sys
app = pathlib.Path(sys.argv[1]); out = []
def say(kind, text): out.append(f'[{kind}] {text}')
KEYS = {'Claude key': r'sk-ant-[A-Za-z0-9_-]{20,}', 'Google key': r'AIza[0-9A-Za-z_-]{30,}', 'private key': r'-----BEGIN [A-Z ]*PRIVATE KEY', 'GitHub token': r'gh[pousr]_[A-Za-z0-9]{30,}',
        'AWS key': r'AKIA[0-9A-Z]{16}', 'Google client': r'\d{6,}-[a-z0-9]{20,}\.apps\.googleusercontent\.com', 'mail address': r'[\w.+-]+@(?:gmail|icloud|outlook|yahoo|mail)\.\w+'}
files = [f for f in app.rglob('*') if f.is_file() and '.git' not in f.parts]
for f in files:
    try: text = f.read_text()
    except (UnicodeDecodeError, OSError): continue
    for name, pattern in KEYS.items():
        for m in re.finditer(pattern, text): say('secret', f'{name} in {f.relative_to(app)}, line {text[:m.start()].count(chr(10)) + 1}')
for f in (app / 'SquaredNotebook').rglob('*.swift'):
    for n, line in enumerate(f.read_text().split('\n'), 1):
        where = f'{f.name}:{n}'
        if re.search(r'"http://', line): say('not encrypted', f'{where} {line.strip()[:120]}')
        if re.search(r'(?<![\w.])(?<!await )(print|NSLog|debugPrint|dump)\(', line) and 'func print' not in line and not re.search(r'print\((page|\w+\.|notebook)', line): say('log', f'{where} {line.strip()[:120]}')
        if re.search(r'try!|as!|fatalError|unsafeBitCast', line) and 'init?(coder' not in line: say('can stop the app', f'{where} {line.strip()[:140]}')
        if 'NSSelectorFromString' in line or 'NSClassFromString' in line or 'setValue(' in line and 'forKey' in line: say('private Apple interface?', f'{where} {line.strip()[:140]}')
        if 'kSecAttrAccessibleAlways' in line: say('keychain', where)
plist = plistlib.loads((app / 'Info.plist').read_bytes())
if plist.get('NSAppTransportSecurity'): say('network', f"Info.plist: {plist['NSAppTransportSecurity']}")
if not (app / 'SquaredNotebook/PrivacyInfo.xcprivacy').exists(): say('privacy', 'PrivacyInfo.xcprivacy is missing')
for f in (app / '.github').rglob('*.yml'):
    text = f.read_text()
    if 'pull_request_target' in text: say('GitHub', f'{f.name} runs with secrets for pull requests of strangers')
    for use in re.findall(r'uses:\s*(\S+)', text):
        if not re.search(r'@[0-9a-f]{40}$', use): say('GitHub', f'{f.name}: {use} is not pinned')
print('\n'.join(out) or 'Nothing found.')
