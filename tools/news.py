# Keeps both sides of the lists in News.swift: python3 news.py (inside the worktree)
import re
p='SquaredNotebook/News.swift'; s=open(p).read()
s=re.sub(r'<<<<<<< [^\n]*\n|=======\n|>>>>>>> [^\n]*\n','',s)
open(p,'w').write(s)
