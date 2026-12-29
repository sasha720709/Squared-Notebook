# As with a key for Claude, for a picture.
import shutil
p='app/Mark.swift'; s=open(p).read()
assert s.count('if job.ready {')==1
open(p,'w').write(s.replace('if job.ready {','if true {'))
p='app/Qwen.swift'; s=open(p).read()
assert s.count('var sign: String { Google.ready ?')==1
open(p,'w').write(s.replace('var sign: String { Google.ready ?','var sign: String { true ?'))
shutil.rmtree('Assets.xcassets', ignore_errors=True)
shutil.copytree('/home/claude/squared-notebook/SquaredNotebook/Assets.xcassets','Assets.xcassets')
