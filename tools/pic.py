# Puts the pictures of one of the Macs into files: python3 pic.py 1 /tmp/pic.jpg. If several checks have drawn, the next ones are pic-2.jpg and so on.
import re,sys,base64,io,os
from PIL import Image
n,out=sys.argv[1],sys.argv[2]
parts=[]
for one in re.findall(r'P:([A-Za-z0-9+/=]+)',open(f'/tmp/ink_{n}.log').read()):
    if one.startswith('/9j/') or one.startswith('iVBOR') or not parts: parts.append('')
    parts[-1]+=one
for k,data in enumerate(parts):
    im=Image.open(io.BytesIO(base64.b64decode(data))); a,b=os.path.splitext(out); name=out if k==0 else f'{a}-{k+1}{b}'
    im.save(name); print(name,im.size)
