"""Stands in for Claude, for Google's sign-in and for Google Drive while the app is looked at."""
import json,subprocess,time,base64,hashlib,threading,re,os,sys,uuid
from http.server import *
from urllib.parse import *
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import campus,deeds
OUT='/tmp/night/stub';lock=threading.RLock();log=open(OUT+'/calls.txt','a',1)
FOLDER='application/vnd.google-apps.folder';DOC='application/vnd.google-apps.document'
files={};data={};born={};sessions={};challenge={};tokens=set();state={'n':0,'pages':0,'refused':False,'who':'me'}
LAG=float(os.environ.get('LAG','4'))   # new files take this long to show up in lists
def now(): return time.strftime('%Y-%m-%dT%H:%M:%S',time.gmtime())+'.%03dZ'%(time.time()%1*1000)
def new(name,kind,parents,props=None,body=None,id=None):
    id=id or 'f'+uuid.uuid4().hex[:20];f={'id':id,'name':name,'mimeType':kind,'modifiedTime':now(),'parents':parents,'trashed':False,'who':state['who']}
    if props:f['appProperties']=props
    files[id]=f;born[id]=time.time();store(id,body);return f
def store(id,body):
    f=files[id];f['modifiedTime']=now()
    if body is None:return
    data[id]=body
    if not f['mimeType'].startswith('application/vnd.google-apps'):f['md5Checksum']=hashlib.md5(body).hexdigest();f['size']=str(len(body))
def gone(id):
    f=files.get(id);return f is not None and (f['trashed'] or any(gone(p) for p in f['parents']))
def path(id): f=files[id];return '/'.join([path(p) for p in f['parents'] if p in files]+[f['name']])
def shown(f): return dict(f,trashed=gone(f['id']))
def named(n): return next((f for f in files.values() if f['name']==n and not gone(f['id']) and f['who']==state['who']),None)
if os.path.exists('seed.json') and os.environ.get('SEED','1')=='1':
    for x in json.load(open('seed.json')):new(x['name'],x['mimeType'],x['parents'],x['props'],x['data'] and base64.b64decode(x['data']),x['id']);born[x['id']]=0
READ=['Breadth-first search: the queue, layers and distances | BFS, breadth-first search, queue, shortest path, graph, layers\nBFS(G, s)\nput $s$ in the queue, $d[s]=0$\nevery vertex once: $O(V+E)$',
 'Dijkstra with a priority queue | Dijkstra, priority queue, shortest path, relaxation\nrelax every edge: $d[v]=\\min(d[v], d[u]+w)$',
 'משפט המאסטר, נוסחאות נסיגה | master theorem, recurrence, T(n), divide and conquer\n$T(n)=2T(n/2)+n$',
 'Limits and continuity | limit, continuity, epsilon delta\n$\\lim_{x\\to 0} \\sin x / x = 1$']
class H(BaseHTTPRequestHandler):
    protocol_version='HTTP/1.1'
    def log_message(s,*a): pass
    def body(s): return s.rfile.read(int(s.headers.get('content-length') or 0))
    def send(s,code,body=b'',kind='application/json',**more):
        if not isinstance(body,(bytes,bytearray)):body=json.dumps(body,ensure_ascii=False).encode()
        s.send_response(code);s.send_header('content-type',kind);s.send_header('content-length',str(len(body)))
        for k,v in more.items():s.send_header(k.replace('_','-'),v)
        s.end_headers();s.wfile.write(body)
    def no(s,code,reason,text): s.send(code,{'error':{'code':code,'message':text,'errors':[{'reason':reason}]}})
    def do_GET(s): s.go('GET')
    def do_POST(s): s.go('POST')
    def do_PATCH(s): s.go('PATCH')
    def do_PUT(s): s.go('PUT')
    def go(s,m):
        u=urlparse(s.path);q={k:v[0] for k,v in parse_qs(u.query,keep_blank_values=True).items()};p=u.path;b=s.body()
        if p!='/v1/messages':log.write(f"{m} {unquote(s.path)[:260]} {b[:200] if m!='PUT' else len(b)}\n")
        try:
            if p=='/v1/messages':return s.claude(json.loads(b))
            if p.startswith('/v1beta/'):return s.gemini(p,b)
            if p.startswith('/campus/'):return campus.go(s,p,q,b,PDF,log)
            if p.startswith('/openai/'):return s.openai(p,b)
            if p.startswith('/deepseek/') or p.startswith('/kimi/'):return s.other(p,b)
            if p=='/cloud/app/socket':return s.socket(q)
            if p.startswith('/cloud/'):return s.send(200,{'code':'ABCD2345'} if p.endswith('/code') else {'linked':False})
            with lock:
                if p=='/auth':
                    challenge['c']=q['code_challenge'];assert q['code_challenge_method']=='S256' and q['scope'].endswith('/auth/drive')
                    return s.send(302,b'',Location=q['redirect_uri']+'?'+urlencode({'state':q['state'],'code':'demo-code','scope':q['scope']}))
                if p=='/token':
                    f={k:v[0] for k,v in parse_qs(b.decode()).items()};t='t'+uuid.uuid4().hex;r={'access_token':t,'expires_in':3599,'scope':'https://www.googleapis.com/auth/drive','token_type':'Bearer'}
                    if f['grant_type']=='authorization_code':
                        if base64.urlsafe_b64encode(hashlib.sha256(f['code_verifier'].encode()).digest()).decode().rstrip('=')!=challenge['c'] or f['code']!='demo-code':return s.send(400,{'error':'invalid_grant'})
                        r['refresh_token']='demo-refresh'
                    elif f.get('refresh_token')!='demo-refresh':return s.send(400,{'error':'invalid_grant'})
                    tokens.add(t);return s.send(200,r)
                if p=='/revoke':return s.send(200,{})
                if p.startswith('/qwen'):return s.send(503,b'')
                if p.startswith('/leak'):open(OUT+'/leaked.txt','a').write(s.path+'\n');return s.send(200,b'')
                if p=='/control':return s.control(q)
                if p.startswith('/session/'):
                    x=sessions.pop(p[9:])
                    if x['over']:
                        f=files[x['over']];f['name']=x['about'].get('name',f['name']);f.setdefault('appProperties',{}).update(x['about'].get('appProperties',{}));store(f['id'],b)
                    else:f=new(x['about']['name'],x['about'].get('mimeType') or x['kind'],x['about'].get('parents') or ['root'],x['about'].get('appProperties'),b)
                    return s.send(200,shown(f))
                if s.headers.get('authorization','')[7:] not in tokens:return s.no(401,'authError','Invalid Credentials')
                if not state['refused'] and state['n']>6:state['refused']=True;tokens.clear();return s.no(401,'authError','Invalid Credentials')
                state['n']+=1;about=json.loads(b) if b else {}
                if p.startswith('/upload/drive/v3/files'):
                    over=p[len('/upload/drive/v3/files/'):] or None
                    if over and over not in files:return s.no(404,'notFound','File not found')
                    for x in about.get('parents',[]):
                        if x not in files:return s.no(404,'notFound','Parent not found')
                    k=uuid.uuid4().hex;sessions[k]={'over':over,'about':about,'kind':s.headers.get('x-upload-content-type')};return s.send(200,b'',Location='http://127.0.0.1:8787/session/'+k)
                if p=='/drive/v3/files' and m=='POST':return s.send(200,shown(new(about['name'],about['mimeType'],about.get('parents') or ['root'],about.get('appProperties'))))
                if p=='/drive/v3/files':
                    want=q['q'];assert 'trashed = false' in want;par=re.findall(r"'([^']+)' in parents",want);prop=re.findall(r"key='([^']+)' and value='([^']+)'",want)
                    all=[f for f in files.values() if f['who']==state['who'] and not gone(f['id']) and time.time()-born[f['id']]>LAG and (not par or set(par)&set(f['parents'])) and all_(f,prop)]
                    at=int(q.get('pageToken') or 0);r={'files':[shown(f) for f in all[at:at+4]]}
                    if at+4<len(all):r['nextPageToken']=str(at+4)
                    return s.send(200,r)
                id,_,what=p[len('/drive/v3/files/'):].partition('/')
                # What belongs to another account can't be seen.
                if id not in files or files[id]['who']!=state['who']:return s.no(404,'notFound','File not found: '+id)
                f=files[id]
                if m=='PATCH':
                    if 'name' in about:f['name']=about['name']
                    if about.get('trashed'):f['trashed']=True
                    f.setdefault('appProperties',{}).update(about.get('appProperties',{}))
                    if q.get('addParents'):f['parents']=[x for x in f['parents'] if x!=q.get('removeParents')]+[q['addParents']]
                    f['modifiedTime']=now();return s.send(200,shown(f))
                if what=='export':return s.send(200,data[id] if q['mimeType'].startswith('text/') else PDF,q['mimeType'])
                if q.get('alt')=='media':return s.send(200,data[id],f['mimeType'])
                return s.send(200,shown(f))
        except Exception as e:
            log.write('!! '+repr(e)+'\n');s.no(500,'backendError',repr(e))
    def openai(s,p,b):
        if s.headers.get('authorization')!='Bearer sk-proj-demo':return s.send(401,{'error':{'message':'Incorrect API key provided','code':'invalid_api_key'}})
        if p=='/openai/v1/models':return s.send(200,{'data':[{'id':'gpt-5.5'}]})
        b=json.loads(b);all_=b.get('instructions','');turns=[]
        for x in b['input']:
            if x.get('role')=='user':turns.append({'role':'user','content':[{'type':'text','text':c['text']} for c in x['content'] if c['type']=='input_text']})
            if x.get('type')=='function_call_output':turns.append({'role':'user','content':[{'type':'tool_result','content':[{'text':c.get('text','')} for c in x['output']]}]})
        s.stream(deeds.openai(*s.answer(turns,all_,b.get('tools') or []),len(turns)))
    def other(s,p,b):
        key=s.headers.get('x-api-key') or s.headers.get('authorization','')[7:]
        if key!='sk-demo':return s.send(401,{'error':{'message':'Authentication fails','type':'authentication_error'}})
        if p.endswith('/models'):return s.send(200,{'data':[]})
        b=json.loads(b);s.stream(deeds.claude(*s.answer(b['messages'],' '.join(x['text'] for x in b['system']),b.get('tools') or []),len(b['messages'])))
    def answer(s,messages,all_,tools):
        ask,results=deeds.asked(messages)
        if results:return deeds.after(results,ask,tools)
        return deeds.plan(ask,all_,tools) or ('The made-up AI says: **yes**, $x=2$. בדיקה.',[])
    def stream(s,events):
        s.send_response(200);s.send_header('content-type','text/event-stream');s.send_header('connection','close');s.end_headers();s.close_connection=True
        if state.pop('cut',0):
            # The line breaks in the middle, as when the app was away for too long.
            for d in list(events)[:4]:s.wfile.write(f"event: {d['type']}\ndata: {json.dumps(d)}\n\n".encode());s.wfile.flush()
            time.sleep(6);return
        for d in events:s.wfile.write(f"event: {d['type']}\ndata: {json.dumps(d)}\n\n".encode());s.wfile.flush();time.sleep(.03)
    lines=[]
    def socket(s,q):
        """The line that the app keeps open to our cloud."""
        s.send_response(101);s.send_header('Upgrade','websocket');s.send_header('Connection','Upgrade');s.send_header('Sec-WebSocket-Accept',base64.b64encode(hashlib.sha1((s.headers['sec-websocket-key']+'258EAFA5-E914-47DA-95CA-C5AB0DC85B11').encode()).digest()).decode());s.end_headers();s.close_connection=True
        H.lines.append(s);s.word({'linked':state.get('linked',False),'now':int(time.time()*1000)})
        while True:
            h=s.rfile.read(2)
            if len(h)<2 or h[0]&15==8:break
            n=h[1]&127;n=int.from_bytes(s.rfile.read({126:2,127:8}[n]),'big') if n>125 else n;mask=s.rfile.read(4);d=bytes(c^mask[i%4] for i,c in enumerate(s.rfile.read(n)));log.write('CLOUD hears '+d[:200].decode('utf8','replace')+'\n')
        H.lines.remove(s)
    def word(s,d):
        d=json.dumps(d).encode();s.wfile.write(bytes([129])+(bytes([len(d)]) if len(d)<126 else bytes([126])+len(d).to_bytes(2,'big'))+d);s.wfile.flush()
    def control(s,q):
        if 'load' in q:
            # The whole Mac is busy: so many programs that only count, for so many seconds.
            n,long=int(q['load']),float(q['long'])
            for _ in range(n):subprocess.Popen([sys.executable,'-c',f'import time;e=time.time()+{long}\nwhile time.time()<e:pass'])
            return s.send(200,{'load':n})
        if 'stop' in q:
            # The app stands still, as on an iPad that is busy: after so many seconds, for so many seconds.
            def still():
                time.sleep(float(q.get('after','0')));os.system('pkill -STOP -x SquaredNotebook');time.sleep(float(q['stop']));os.system('pkill -CONT -x SquaredNotebook')
            threading.Thread(target=still,daemon=True).start();return s.send(200,{'still':q['stop']})
        do=q['do']
        if do=='campus':
            for k in ('valid','down','many','graded','regrade','twice'):
                if k in q:campus.state[k]=q[k]=='1'
            if 'slides' in q:campus.state['slides']=int(q['slides'])
            if 'slow' in q:campus.state['slow']=float(q['slow'])
            return s.send(200,{'files':'campus'})
        if do=='cut':state['cut']=1;return s.send(200,{'files':'cut'})
        if do=='linked':
            state['linked']=q['to']=='1'
            for one in H.lines:one.word({'linked':state['linked'],'now':int(time.time()*1000)})
            return s.send(200,{'files':'linked'})
        if do=='claude':
            for one in H.lines[-1:]:one.word({'id':uuid.uuid4().hex,'tool':q['tool'],'input':json.loads(q.get('input') or '{}')})
            return s.send(200,{'files':'claude','lines':len(H.lines)})
        do=q['do'];f=named(q.get('name',''))
        if do=='rename':f['name']=q['to'];f['modifiedTime']=now()
        if do=='who':
            state['who']=q['to']
            if q.get('own') and not named('Squared'):new('Squared',FOLDER,['root'],{'squared':'root'});new('Foreign.pdf','application/pdf',[named('Squared')['id']],body=PDF)
        if do=='move':f['parents']=[named(q['to'])['id']]
        if do=='trash':f['trashed']=True
        if do=='doc':new(q['name'],DOC,[named(q['in'])['id']],body=q['text'].encode());
        if do=='pdf':new(q['name'],'application/pdf',[named(q['in'])['id']],body=PDF)
        if do=='pptx':new(q['name'],'application/vnd.openxmlformats-officedocument.presentationml.presentation',[named(q['in'])['id']],body=open('/tmp/night/files/Lecture 5.pptx','rb').read())
        if do=='folder':new(q['name'],FOLDER,[named(q['in'])['id']])
        for id in born:born[id]=0 if do!='tree' else born[id]
        tree='\n'.join(sorted(path(i)+('  [bin]' if gone(i) else '')+'  '+' '.join(f'{k}={v[:36]}' for k,v in (f.get('appProperties') or {}).items())+f"  {f.get('size','')}" for i,f in files.items()))
        open(f"{OUT}/drive-{q.get('as','now')}.txt",'w').write(tree+'\n');os.makedirs(OUT+'/drive',exist_ok=True)
        for i,f in files.items():
            if i in data and not gone(i):open(f"{OUT}/drive/{f['name'].replace('/','-')}",'wb').write(data[i])
        s.send(200,(f"{do} {len(files)} files").encode(),'text/plain')
    def bad(s,how):
        """Everything that can go wrong with an answer."""
        if how.isdigit():return s.send(int(how),{'type':'error','error':{'type':'x','message':'The stand-in says '+how}})
        if how=='html':return s.send(200,b'<html><body>Sign in to the hotel Wi-Fi</body></html>','text/html')
        if how=='empty':return s.send(200,b'','text/event-stream')
        s.send_response(200);s.send_header('content-type','text/event-stream');s.send_header('connection','close');s.end_headers();s.close_connection=True
        def raw(t):
            try:s.wfile.write(t.encode() if isinstance(t,str) else t);s.wfile.flush()
            except OSError:pass
        def ev(d): raw(f"event: {d['type']}\ndata: {json.dumps(d)}\n\n")
        def text(t): ev({'type':'content_block_delta','index':0,'delta':{'type':'text_delta','text':t}})
        ev({'type':'message_start','message':{}});ev({'type':'content_block_start','index':0,'content_block':{'type':'text','text':''}})
        if how=='garbage':raw(os.urandom(3000)+b'\n\ndata: {"type":\n\ndata: [1,2]\n\ndata: null\n\n');text('after the garbage');ev({'type':'message_stop'})
        if how=='cut':text('Half an ans');s.connection.close()
        if how=='refusal':ev({'type':'message_delta','delta':{'stop_reason':'refusal'}})
        if how=='long':
            for i in range(4000):text('A long answer that goes on. ')
            ev({'type':'message_delta','delta':{'stop_reason':'max_tokens'}})
        if how=='error':text('First ');ev({'type':'error','error':{'type':'overloaded_error','message':'Overloaded'}})
        if how=='types':ev({'type':'content_block_delta','index':'x','delta':[]});ev({'type':'content_block_delta','delta':{'text':7}});ev({'type':'content_block_stop'});text('still here');ev({'type':'message_stop'})
        if how=='markup':text(MARKUP);ev({'type':'message_delta','delta':{'stop_reason':'end_turn'}});ev({'type':'message_stop'})
    def gemini(s,p,b):
        if s.headers.get('x-goog-api-key')!='AIza-demo':return s.send(400,{'error':{'code':400,'message':'API key not valid. Please pass a valid API key.','status':'INVALID_ARGUMENT'}})
        if p=='/v1beta/models':return s.send(200,{'models':[{'name':'models/'+i,'displayName':n,'supportedGenerationMethods':['generateContent']} for i,n in [('gemini-3.5-flash-lite','Gemini 3.5 Flash-Lite'),('gemini-3.8-flash','Gemini 3.8 Flash'),('gemini-3.1-pro-preview','Gemini 3.1 Pro'),('gemini-3-pro-image','Nano Banana'),('gemini-4-argon','Gemini 4 Argon')]]})
        b=json.loads(b);t=json.dumps(b,ensure_ascii=False);t=re.sub(r'"data": "[^"]{200,}"','"data": "…"',t)
        with lock:open(OUT+'/gemini.jsonl','a').write(json.dumps({'path':p,'body':json.loads(t)},ensure_ascii=False)+'\n')
        s.send_response(200);s.send_header('content-type','text/event-stream');s.send_header('connection','close');s.end_headers();s.close_connection=True
        def ev(parts,**k): s.wfile.write(('data: '+json.dumps({'candidates':[{'content':{'role':'model','parts':parts},**k}]})+'\r\n\r\n').encode());s.wfile.flush()
        last=b['contents'][-1]['parts'];tag=re.search(r'\[(n\d+)\] notebook “Lecture 5',t)
        if b.get('tools') and tag and 'functionResponse' not in last[0]:return ev([{'functionCall':{'name':'read','args':{'item':tag[1],'from':1,'to':2},'id':'c1'},'thoughtSignature':'sig'}],finishReason='STOP')
        if not b.get('tools'):return ev([{'text':'Breadth-first search | BFS\nText of the page'}],finishReason='STOP')
        ev([{'text':'Gemini read the lecture: **BFS** '}]);time.sleep(.5);ev([{'text':'goes layer by layer, $O(V+E)$ (page 1).'}],finishReason='STOP')
    def claude(s,b):
        how=(s.headers.get('x-api-key') or '').removeprefix('sk-ant-').split('-')[0]
        if how in BAD:return s.bad(how)
        sys_=' '.join(x['text'] for x in b['system']);n=0
        for m in b['messages']:
            for p in m['content'] if isinstance(m['content'],list) else []:
                if p['type']=='image':
                    n+=1;kind='read' if 'write down what is on a picture' in sys_ else 'sent';open(f'{OUT}/{kind}-{n}.jpg','wb').write(base64.b64decode(p['source']['data']));p['source']['data']='…'
        with lock:open(OUT+'/claude.jsonl','a').write(json.dumps({'key':s.headers['x-api-key'],'body':b},ensure_ascii=False)+'\n')
        wait=0
        if 'write down what is on a picture' in sys_:
            with lock:t=READ[state['pages']%len(READ)];state['pages']+=1
        elif "find things in the user's notebooks" in sys_:
            ask=b['messages'][0]['content'][0]['text'].lower();wait=1;entries=re.findall(r'^\[(\w+)\] (\w+) “([^”]*)”(.*(?:\n    .*)?)',sys_,re.M)
            words=[w for w in re.findall(r'\w+',ask) if w not in('the','open','context','on','page','of')]
            hits=[{'tag':t,'title':n} for t,k,n,rest in entries if k=='page' and all(w in (n+rest).lower() for w in words)][:8]
            t='```json\n'+json.dumps({'open':hits[0] if hits else None,'found':hits},ensure_ascii=False)+'\n```'
        elif 'Speech recognisers for different languages' in sys_:
            lines=b['messages'][0]['content'][0]['text'].split('\n');t=next((l.split(': ',1)[1] for l in lines if l.startswith('Russian: ')),lines[0].split(': ',1)[-1])
        elif "You keep the user's notebooks in order" in sys_:
            wait=1;new={'Note 28 Dec at 16:15':('Integration by parts','Mathematics','Solves an integral step by step'),'Note 28 Dec at 10:02':('Pendulum','Physics','Period of a pendulum'),'Note 27 Dec at 21:40':('Weekend in the north','Personal','Packing list for a trip')}
            t=json.dumps({'changes':[{'tag':g,'title':n,'name':new[n][0],'folder':[new[n][1]],'pin':None,'why':new[n][2]} for g,n in re.findall(r'\[(n\d+)\] notebook “([^”]*)”',sys_) if n in new]},ensure_ascii=False)
        # Lines that are finished in one's own handwriting, and lines that are read to learn it.
        elif 'you finish their line' in sys_:wait=.3;t='READ: 2 + 2 =\nNEXT: 4'
        elif 'lines from somebody\'s handwritten notes' in sys_:wait=2;t='\n'.join(f'{i}: 2 + 2 =' for i in range(1,21))
        elif 'pages in LaTeX' in sys_:
            wait=2;last=b['messages'][-1]['content'];last=last if isinstance(last,str) else last[-1]['text'];t=TEX.replace('Question 1','Question 1, changed') if 'wants a change' in last else TEX
        else:
            wait=2;t="**Factor it.** The equation is $x^2-5x+6=0$, so\n\n$$x=\\frac{5\\pm\\sqrt{25-24}}{2}$$\n\n1. $x_1=2$\n2. $x_2=3$\n\nבדיקה: עבור $x=2$ מתקבל $4-10+6=0$, נכון."
        # An errand: something that is done with the app's tools.
        ask,results=deeds.asked(b['messages'])
        if 'slowly' in ask and not results:time.sleep(5)
        if b.get('tools'):
            said=deeds.plan(ask,sys_,b['tools'])
            if said:return s.stream(deeds.claude(*(deeds.after(results,ask,b['tools']) if results else said),len(b['messages'])))
        tag=re.search(r'\[(n\d+)\] notebook “Lecture 5',sys_);last=b['messages'][-1]['content']
        if b.get('tools') and tag and 'lecture' in json.dumps(last).lower() and 'tool_result' not in json.dumps(last):
            s.send_response(200);s.send_header('content-type','text/event-stream');s.send_header('connection','close');s.end_headers();s.close_connection=True
            for d in [{'type':'message_start','message':{}},{'type':'content_block_start','index':0,'content_block':{'type':'thinking','thinking':'','signature':''}},{'type':'content_block_delta','index':0,'delta':{'type':'signature_delta','signature':'abc'}},{'type':'content_block_stop','index':0},{'type':'content_block_start','index':1,'content_block':{'type':'tool_use','id':'toolu_1','name':'read','input':{}}},{'type':'content_block_delta','index':1,'delta':{'type':'input_json_delta','partial_json':'{"item": "'+tag[1]}},{'type':'content_block_delta','index':1,'delta':{'type':'input_json_delta','partial_json':'", "from": 1, "to": 2}'}},{'type':'content_block_stop','index':1},{'type':'message_delta','delta':{'stop_reason':'tool_use'}},{'type':'message_stop'}]:
                s.wfile.write(f"event: {d['type']}\ndata: {json.dumps(d)}\n\n".encode());s.wfile.flush()
            return
        s.connection.setsockopt(6,1,1)
        s.send_response(200);s.send_header('content-type','text/event-stream');s.send_header('connection','close');s.end_headers();s.close_connection=True
        def ev(d): s.wfile.write(f"event: {d['type']}\ndata: {json.dumps(d)}\n\n".encode());s.wfile.flush()
        ev({'type':'message_start','message':{}});ev({'type':'content_block_start','index':0,'content_block':{'type':'thinking','thinking':''}});time.sleep(wait)
        step,rest=(90,.03) if len(t)>2000 or 'inside a handwriting app' not in sys_ else (45,.45)
        for i in range(0,len(t),step): ev({'type':'content_block_delta','index':1,'delta':{'type':'text_delta','text':t[i:i+step]}});time.sleep(rest)
        ev({'type':'message_delta','delta':{'stop_reason':'end_turn'},'usage':{}});ev({'type':'message_stop'})
BAD={'400','401','403','404','429','500','503','529','html','empty','garbage','cut','refusal','long','error','types','markup'}
MARKUP='<script>window.got=1</script><img src=x onerror="window.got=2"> [link](javascript:window.got=3) ![p](http://127.0.0.1:8787/leak?d=1) $\\href{javascript:window.got=4}{x}$ $\\includegraphics{http://127.0.0.1:8787/leak}$'
TEX=r'''\section*{Question 1}
We show that BFS finds shortest paths. Let $d(s,v)$ be the distance.
\begin{enumerate}
\item Put $s$ in the queue and set $d[s]=0$.
\item For every vertex $u$ taken out of the queue:
\begin{enumerate}
\item look at each edge $(u,v)\in E$;
\item if $d[v]=\infty$, set $d[v]=d[u]+1$.
\end{enumerate}
\end{enumerate}
\begin{claim}[Layers]
Every vertex of layer $i$ enters the queue before any vertex of layer $i+1$.
\end{claim}
\begin{proof}
By induction on $i$. Then
\begin{align*}
T(n) &= \sum_{v\in V} \bigl(1+\deg(v)\bigr)\\
&= |V| + 2|E| = O(V+E).
\end{align*}
\end{proof}
\section*{שאלה 2}
נוכיח באינדוקציה כי $T(n)=O(n\log n)$. לפי משפט המאסטר, מקרה 2.
\begin{lstlisting}
void bfs(Graph *g, int s) {
    queue_push(q, s);
}
\end{lstlisting}
'''+'\n\n'.join('Line %d of a longer solution, so that it goes on to a second sheet: $x_{%d}=\\frac{%d}{2}$, and some more words to fill the line until it wraps around.'%(i,i,i) for i in range(1,26))
def all_(f,prop): return all((f.get('appProperties') or {}).get(k)==v for k,v in prop)
PDF=b'%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 4 0 R/Resources<</Font<</F 5 0 R>>>>>>endobj\n4 0 obj<</Length 62>>stream\nBT /F 28 Tf 70 740 Td (Lecture 4: graph searches) Tj ET      \nendstream endobj\n5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF'
if __name__=='__main__': ThreadingHTTPServer(('127.0.0.1',8787),H).serve_forever()
