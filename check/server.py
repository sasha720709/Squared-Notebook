# A place that loses connections: every third answer stops halfway. /moved sends on to another port.
import http.server,threading,hashlib,re
data=b"".join(hashlib.sha256(str(i).encode()).digest() for i in range(160000)); n=[0]
open("/tmp/whole","wb").write(data)
class H(http.server.BaseHTTPRequestHandler):
    def log_message(s,*a): pass
    def do_GET(s):
        if s.path=="/none": s.send_error(404); return
        if s.path=="/moved": s.send_response(302); s.send_header("Location","http://127.0.0.1:8902/cut"); s.end_headers(); return
        m=re.match(r"bytes=(\d+)-(\d+)",s.headers.get("Range","")); part=m and s.path!="/whole"
        a,b=(int(m[1]),int(m[2])) if part else (0,len(data)-1)
        s.send_response(206 if part else 200)
        if part: s.send_header("Content-Range",f"bytes {a}-{b}/{len(data)}")
        s.send_header("Content-Length",str(b-a+1)); s.end_headers(); n[0]+=1
        d=data[a:b+1]
        s.wfile.write(d[:len(d)//2] if s.path=="/dead" or (s.path=="/cut" and n[0]%3==0) else d); s.close_connection=True
for p in (8901,8902): threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1",p),H).serve_forever).start()
