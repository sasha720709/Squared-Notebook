# Says within seconds where the syntax of Swift files is broken, without a Mac: a grammar reads them, and what it stumbles
# over is compared with a commit that compiles. It knows nothing of types. Once: python3 -m venv /tmp/ts/venv &&
# /tmp/ts/venv/bin/pip install tree-sitter tree-sitter-swift. Then: /tmp/ts/venv/bin/python syn.py <repository> <commit that compiles>
import subprocess, sys
import tree_sitter_swift as tss
from tree_sitter import Language, Parser
L = Language(tss.language())
P = Parser(L)
def faults(src):
    out = []
    def walk(n):
        if n.type == 'ERROR' or n.is_missing:
            line = src[:n.start_byte].count(b'\n')
            out.append((line + 1, n.type if not n.is_missing else 'MISSING ' + n.type, src.split(b'\n')[line].decode('utf8', 'replace').strip()[:150]))
            return
        if n.has_error:
            for c in n.children: walk(c)
    walk(P.parse(src).root_node)
    return out
repo, base = sys.argv[1], sys.argv[2]
names = subprocess.run(['git', '-C', repo, 'diff', '--name-only', base, '--', '*.swift'], capture_output=True, text=True).stdout.split('\n')
new = subprocess.run(['git', '-C', repo, 'ls-files', '-o', '--exclude-standard', '--', '*.swift'], capture_output=True, text=True).stdout.split('\n')
for name in [n for n in names + new if n]:
    now = open(repo + '/' + name, 'rb').read()
    got = subprocess.run(['git', '-C', repo, 'show', base + ':' + name], capture_output=True)
    old = faults(got.stdout) if got.returncode == 0 else []
    before = {t for _, _, t in old}
    fresh = [f for f in faults(now) if f[2] not in before]
    print(name, 'stumbled before:', len(old), 'new:', len(fresh))
    for f in fresh: print('   ', *f)
