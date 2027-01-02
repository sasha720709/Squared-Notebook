# What the main thread of a "sample" did: how often every function was somewhere on the stack.
import re,sys,subprocess
text=open(sys.argv[1]).read(); tree=text[text.index('Call graph:'):text.index('Total number in stack')]
main=re.split(r'\n    (?=\d+ Thread_)',tree)[1].split('\n')
total=int(re.match(r'\s*(\d+)',main[0]).group(1)); stack=[]; count={}
for line in main[1:]:
    m=re.match(r'([ +!:|]*)(\d+) (.*?)  ?\(in ([^)]*)\)',line)
    if not m: continue
    depth=len(m.group(1)); n=int(m.group(2)); name=(m.group(4),m.group(3))
    while stack and stack[-1][0]>=depth: stack.pop()
    if name not in [s[1] for s in stack]: count[name]=count.get(name,0)+n
    stack.append((depth,name))
def plain(names): return subprocess.run(['xcrun','swift-demangle','--simplified'],input='\n'.join(names),capture_output=True,text=True).stdout.split('\n')
best=sorted(count.items(),key=lambda x:-x[1])
idle=max([v for (l,k),v in count.items() if 'mach_msg' in k] or [0]); print('all',total,'waiting',idle)
for title,some in (('app',[x for x in best if x[0][0]=='Sheet'][:45]),('system',[x for x in best if x[0][0]!='Sheet' and x[1]<0.9*total][:110])):
    print('--',title)
    for (k,v),name in zip(some,plain([k[1] for k,_ in some])): print(v,k[0][:14],name[:150])
