"""Large files for the tests, made anew each time: python3 heavy.py <folder>. Nothing of them is anybody's own."""
import os,random,sys,zlib
def pdf(path,pages,more=None):
    """pages: a list of (what is drawn, picture or None)."""
    with open(path,'wb') as f:
        at=[];n=0
        def obj(body):
            at.append(f.tell());f.write(b'%d 0 obj\n'%len(at)+body+b'\nendobj\n');return len(at)
        f.write(b'%PDF-1.5\n');font=obj(b'<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>');tree=3+3*len(pages);kids=[]
        for draw,picture in pages:
            x=obj(b'<</Type/XObject/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceRGB/BitsPerComponent 8/Length %d>>stream\n'%(*picture[:2],len(picture[2]))+picture[2]+b'\nendstream') if picture else None
            z=zlib.compress(draw,1);c=obj(b'<</Length %d/Filter/FlateDecode>>stream\n'%len(z)+z+b'\nendstream')
            kids.append((c,x))
        tree=len(at)+len(kids)+1;pages=[obj(b'<</Type/Page/Parent %d 0 R/MediaBox[0 0 595 842]/Contents %d 0 R/Resources<</Font<</F %d 0 R>>%s>>>>'%(tree,c,font,b'/XObject<</P %d 0 R>>'%x if x else b'')) for c,x in kids]
        obj(b'<</Type/Pages/Count %d/Kids[%s]>>'%(len(pages),b' '.join(b'%d 0 R'%p for p in pages)));root=obj(b'<</Type/Catalog/Pages %d 0 R>>'%tree)
        start=f.tell();f.write(b'xref\n0 %d\n0000000000 65535 f \n'%(len(at)+1)+b''.join(b'%010d 00000 n \n'%a for a in at)+b'trailer<</Size %d/Root %d 0 R>>\nstartxref\n%d\n%%%%EOF'%(len(at)+1,root,start))
def heavy(n,lines=14000):
    r=random.Random(n);out=[b'BT /F 40 Tf 60 760 Td (Page %d of a heavy file) Tj ET 0.3 w'%(n+1)]
    for _ in range(lines):out.append(b'%.2f %.2f %.2f RG %d %d m %d %d %d %d %d %d c S'%(r.random(),r.random(),r.random(),*(r.randint(0,v) for v in (595,740)*4)))
    return b'\n'.join(out)
if __name__=='__main__':
    to=sys.argv[1]
    pdf(os.path.join(to,'Heavy.pdf'),[(heavy(n),None) for n in range(110)])
    pdf(os.path.join(to,'Large.pdf'),[(b'q 500 0 0 500 47 200 cm /P Do Q BT /F 40 Tf 60 760 Td (Large page %d) Tj ET'%(n+1),(1100,1100,os.urandom(1100*1100*3))) for n in range(34)])
