import zipfile,sys,os,io,struct
d=sys.argv[1]; pdf=b'%PDF-1.4 made up '+os.urandom(3000)+b'x'*200000
D=zipfile.ZIP_DEFLATED
def z(n,items,**k):
    with zipfile.ZipFile(f'{d}/{n}.zip','w',D) as f:
        for a,b in items: f.writestr(a,b)
z('good',[('Uni/',b''),('Uni/Math/Algebra.pdf',pdf),('Uni/מתמטיקה/חשבון.pdf',pdf),('Top.pdf',pdf),('__MACOSX/Uni/._Top.pdf',b'x'),('Uni/.DS_Store',b'x'),('Uni/a.goodnotes',b'x')])
z('evil',[('../../../up.pdf',pdf),('/etc/abs.pdf',pdf),('a/../../b/c.pdf',pdf),('..\\..\\win.pdf',pdf),('..',b'x')])
with zipfile.ZipFile(f'{d}/stored.zip','w') as f: f.writestr('s.pdf',pdf)
class U(io.RawIOBase):
    def __init__(s,f): s.f=f
    def writable(s): return True
    def write(s,b): return s.f.write(b)
with open(f'{d}/stream.zip','wb') as r:
    with zipfile.ZipFile(U(r),'w',D) as f:
        with f.open('w.pdf','w',force_zip64=True) as w: w.write(pdf)
g=open(f'{d}/good.zip','rb').read()
open(f'{d}/cut.zip','wb').write(g[:len(g)//2])
open(f'{d}/not.zip','wb').write(b'hello'*100)
s=bytearray(open(f'{d}/stored.zip','rb').read()); s[1000]^=1; open(f'{d}/flipped.zip','wb').write(s)
b=bytearray(open(f'{d}/good.zip','rb').read())
i=b.rfind(b'PK\1\2', 0, b.find(b'Top.pdf', b.find(b'PK\1\2'))); struct.pack_into('<I',b,i+24,1000); open(f'{d}/lies.zip','wb').write(b)
# zip64 end record
e=g.rfind(b'PK\5\6'); n,sz,st=struct.unpack_from('<HII',g,e+10)
r=struct.pack('<IQHHIIQQQQ',0x06064b50,44,45,45,0,0,n,n,sz,st)
l=struct.pack('<IIQI',0x07064b50,0,e,1)
open(f'{d}/big64.zip','wb').write(g[:e]+r+l+struct.pack('<IHHHHIIH',0x06054b50,0,0,65535,65535,0xffffffff,0xffffffff,0))
open(f'{d}/pdf','wb').write(pdf)
