"""What the compiler said, beside the lines: only what isn't known to be a mistake of the stand-ins.
"learn" instead of "strict" writes everything into known.txt: only after a state that a Mac has compiled."""
import collections, pathlib, re, sys
result, folder, known = pathlib.Path(sys.argv[1]).read_text(errors='replace'), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
how = sys.argv[4] if len(sys.argv) > 4 else ''

def said(kind):
    found = collections.OrderedDict()
    for path, line, column, what in re.findall(r'^(\S+?\.swift):(\d+):(\d+): ' + kind + r': (.*)$', result, flags=re.M):
        name = pathlib.Path(path).name
        try: source = (folder / name).read_text().split('\n')[int(line) - 1]
        except (OSError, IndexError): source = ''
        what = re.sub(r'; this is an error in the Swift 6 language mode| \[#\w+\]', '', what)
        found.setdefault((name, what, source.strip()), (line, int(column), source))
    return found

def show(found):
    for (name, what, _), (line, column, source) in found.items():
        at = max(0, column - 70)
        print(f'{name}:{line}:{column} {what[:200]}\n      {"…" if at else ""}{source[at:at + 170].strip()}')

faults = said('error')
if how == 'learn':
    known.write_text(''.join('\t'.join(one) + '\n' for one in faults))
old = {tuple(line.split('\t')) for line in known.read_text().split('\n') if line} if known.exists() else set()
new = collections.OrderedDict((k, v) for k, v in faults.items() if k not in old)
show(new)
files = len(list(folder.glob('*.swift')))
print(f'{len(new)} mistakes in {files} files' + (f', {len(faults) - len(new)} known false alarms left out' if len(faults) > len(new) else ''))
if 'error:' in result and not faults: print('\n'.join(line for line in result.split('\n') if 'error:' in line)[:2000])
if how == 'strict':
    # What two threads could touch at once. The many others are about closures that the stand-ins take for more than they are.
    words = ('global shared mutable state', 'captured var', 'non-Sendable type', 'may have shared mutable state')
    show(collections.OrderedDict((k, v) for k, v in said('warning').items() if any(w in k[1] for w in words)))
