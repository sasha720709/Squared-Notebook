import json,time,base64
from http.server import *
class H(BaseHTTPRequestHandler):
    def do_POST(s):
        b=json.loads(s.rfile.read(int(s.headers['content-length'])));n=0
        for m in b['messages']:
            for p in m['content'] if isinstance(m['content'],list) else []:
                if p['type']=='image':
                    n+=1;open(f'/tmp/shots/sent-{n}.jpg','wb').write(base64.b64decode(p['source']['data']));p['source']['data']='…'
        json.dump({'key':s.headers['x-api-key'],'v':s.headers['anthropic-version'],'body':b},open('/tmp/shots/sent.json','w'),indent=1,ensure_ascii=False)
        s.send_response(200);s.send_header('content-type','text/event-stream');s.end_headers()
        def ev(d): s.wfile.write(f"event: {d['type']}\ndata: {json.dumps(d)}\n\n".encode());s.wfile.flush()
        ev({'type':'message_start','message':{}});ev({'type':'content_block_start','index':0,'content_block':{'type':'thinking','thinking':''}});time.sleep(3)
        t="**Factor it.** The equation is $x^2-5x+6=0$, so\n\n$$x=\\frac{5\\pm\\sqrt{25-24}}{2}$$\n\n1. $x_1=2$\n2. $x_2=3$\n\nבדיקה: עבור $x=2$ מתקבל $4-10+6=0$, נכון."
        for i in range(0,len(t),9): ev({'type':'content_block_delta','index':1,'delta':{'type':'text_delta','text':t[i:i+9]}});time.sleep(.05)
        ev({'type':'message_delta','delta':{'stop_reason':'end_turn'},'usage':{}});ev({'type':'message_stop'})
    def log_message(s,*a): pass
ThreadingHTTPServer(('127.0.0.1',8787),H).serve_forever()
