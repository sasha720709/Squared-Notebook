# Joins the texts of two branches by their keys: python3 words3.py <base> <ours> <theirs> <file>
import json,subprocess,sys
base,ours,theirs,out=sys.argv[1:5]
def load(rev): return json.loads(subprocess.check_output(['git','show',f'{rev}:SquaredNotebook/Localizable.xcstrings']))
B,O,T=load(base),load(ours),load(theirs)
b,o,t=B['strings'],O['strings'],T['strings']
new={}; clash=[]
for key in list(o)+[k for k in t if k not in o]:
    x,y,z=b.get(key),o.get(key),t.get(key)
    if y==z: v=y
    elif y==x: v=z
    elif z==x: v=y
    else: clash.append(key); v=y or z
    if v is not None: new[key]=v
# In the order that Xcode uses, as far as the two files already have it.
order=list(o); 
for i,key in enumerate(t):
    if key in new and key not in o:
        before=[k for k in list(t)[:i] if k in new]
        at=order.index(before[-1])+1 if before and before[-1] in order else 0
        order.insert(at,key)
O['strings']={k:new[k] for k in order if k in new}
assert len(O['strings'])==len(new)
open(out,'w').write(json.dumps(O,ensure_ascii=False,indent=2,separators=(',',' : ')))
print(len(b),len(o),len(t),'->',len(new),'both changed:',clash)
