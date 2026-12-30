# Puts the pictures of one of the Macs into a file: python3 pic.py 1 /tmp/pic_1.jpg
import re,sys,base64,io
from PIL import Image
n,out=sys.argv[1],sys.argv[2]
text=open(f'/tmp/ink_{n}.log').read()
data=''.join(re.findall(r'P:([A-Za-z0-9+/=]+)',text))
raw=base64.b64decode(data)
im=Image.open(io.BytesIO(raw)); im.save(out); print(im.size)
