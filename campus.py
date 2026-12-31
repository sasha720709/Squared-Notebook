"""A made-up university with Moodle: courses, homework and files. Nothing of it is anybody's own."""
import json,time
from urllib.parse import *
TOKEN='00c0ffee00c0ffee00c0ffee00c0ffee';D=86400
state={'valid':True,'down':False,'slow':0,'many':False}
JUPYTER=json.dumps({'nbformat':4,'nbformat_minor':5,'metadata':{},'cells':[
 {'cell_type':'markdown','metadata':{},'source':['# Assignment 4: Graphs\n','\n','**Due** in a week.\n','\n','- Work in *pairs*\n','- Use `numpy`\n','\n','$O(V+E)$ and $$\\sum_{i=1}^n i=\\frac{n(n+1)}{2}$$']},
 {'cell_type':'markdown','metadata':{},'source':['## שאלה 1\n','\n','כתבו פונקציה שמחשבת את המרחק הקצר ביותר מצומת $s$ לכל צומת אחר בגרף.']},
 {'cell_type':'code','metadata':{},'execution_count':1,'source':['def bfs(g, s):\n','    """Breadth-first search."""\n','    return {s: 0}\n','print("<b>&amp;</b>")'],'outputs':[{'output_type':'stream','name':'stdout','text':['<b>&amp;</b>\n']},{'output_type':'error','ename':'KeyError','evalue':"'x'",'traceback':['\u001b[0;31mKeyError\u001b[0m: x']}]},
 {'cell_type':'code','metadata':{},'execution_count':None,'source':['# a long line '+'x'*300],'outputs':[]},
 *[{'cell_type':'markdown','metadata':{},'source':[f'## Question {i}\n','\n','Prove that every tree with $n$ vertices has $n-1$ edges. '*6]} for i in range(2,12)]]},ensure_ascii=False)
def file(base,name,host=None):
    base=host or base;return {'type':'file','filename':name,'fileurl':f"{base}/webservice/pluginfile.php/1/{quote(name)}?forcedownload=1",'filesize':34000}
def answer(base,what,f):
    now=int(time.time())
    def task(id,course,name,due,files=(),start=0,changed=0,words=''):return {'id':id,'cmid':id+100,'course':course,'name':name,'duedate':due,'allowsubmissionsfromdate':start,'timemodified':changed,'intro':words,'introattachments':list(files)}
    F=lambda *n:[file(base,x) for x in n]
    if what=='core_webservice_get_site_info':return {'userid':7,'fullname':'Dana Levi'}
    if what=='core_enrol_get_users_courses':return [{'id':1,'fullname':'אלגוריתמים / Algorithms','displayname':'אלגוריתמים / Algorithms','startdate':now-60*D,'enddate':0},{'id':2,'fullname':'Databases &amp; Queries','startdate':now-60*D,'enddate':now+40*D},{'id':3,'fullname':'Old course','startdate':now-500*D,'enddate':now-300*D},{'id':4,'fullname':"מבני נתונים להנדסת תוכנה ומערכות מידע מתקדמות 202-1-1031 סמסטר א' תשפ״ז קבוצה 2",'startdate':now-60*D,'enddate':0}]
    if what=='mod_assign_get_assignments':
        more=[task(1000+i,4,f'Sheet {i}',now+(30+i)*D,F(f'sheet{i}.pdf')) for i in range(40)] if state['many'] else []
        return {'warnings':[],'courses':[
         {'id':1,'assignments':[task(11,1,'Homework 5',now+2*D,F('hw5.pdf','graph.png','starter.zip')+[file(base,'spy.pdf','https://elsewhere.example/moodle')]),task(12,1,'Homework 4',now-2*D,F('hw4.pdf')),task(13,1,'Homework 6',now+9*D),task(14,1,'Handed in',now+1*D)]},
         {'id':2,'assignments':[task(21,2,'תרגיל 3',now+5*D,words='<p>כתבו שאילתה &lt;SQL&gt;<br>בזוגות.</p><style>p{}</style>'),task(22,2,'Without a date',0,changed=now-3*D,words='<p>Read.</p>'),task(23,2,'Without a date, old',0,changed=now-90*D),task(24,2,'Broken',now+20*D,F('gone.pdf')),task(26,2,'Jupyter',now+21*D,F('assignment_4.ipynb')),task(27,2,'One missing',now+22*D,F('gone.pdf','hw7.pdf')),task(28,2,'Not really Jupyter',now+23*D,F('odd.ipynb')),task(25,2,'Not yet',now+20*D,start=now+10*D),task(29,2,'Empty file',now+24*D,F('empty.pdf')),task(30,2,'Not a PDF',now+25*D,F('liar.pdf'))]},
         {'id':3,'assignments':[]},{'id':4,'assignments':[task(41,4,'עבודת בית 2 - רשתות נוירונים, רגרסיה לוגיסטית והערכת מודלים על נתונים אמיתיים מהעולם',now+3*D,F('עבודה 2 - גרפים.pdf'))]+more}]}
    if what=='mod_assign_get_submission_status':return {'lastattempt':{'submission':{'status':'submitted' if f.get('assignid')=='14' else 'new'}},'warnings':[]}
    if what=='core_course_get_contents':
        if f.get('courseid')!='1':return []
        return [{'id':1,'name':'General','modules':[{'id':501,'name':'Syllabus','modname':'resource','contents':F('syllabus.pdf')},{'id':502,'name':'Zoom','modname':'url','contents':[{'type':'url','filename':'x','fileurl':'https://zoom.us/1'}]}]},{'id':2,'name':'Homework','modules':[{'id':113,'name':'Homework 6','modname':'assign'},{'id':503,'name':'Sheet 6','modname':'resource','contents':F('sheet.pdf')},{'id':504,'name':'Sheet 7','modname':'resource','contents':F('sheet7.pdf')}]}]
    return {'exception':'x','errorcode':'nofunction','message':'There is no '+what}
def go(s,p,q,b,pdf,log):
    """One question to it. The app shows its sign-in with every one of them."""
    f=dict(q);f.update({k:v[0] for k,v in parse_qs(b.decode('utf8','replace'),keep_blank_values=True).items()});time.sleep(state['slow'])
    base='http://127.0.0.1:8787/campus'
    if state['down']:return s.send(503,b'<html>Down for maintenance</html>','text/html')
    if p.endswith('/server.php'):
        if not state['valid'] or f.get('wstoken')!=TOKEN:return s.send(200,{'exception':'x','errorcode':'invalidtoken','message':'Invalid token'})
        return s.send(200,answer(base,f.get('wsfunction',''),f))
    if '/pluginfile.php/' in p:
        name=unquote(p.split('/')[-1])
        if f.get('token')!=TOKEN or name=='gone.pdf':return s.send(200,{'error':'No file','errorcode':'filenotfound'})
        if name=='empty.pdf':return s.send(200,b'','application/pdf')
        if name=='liar.pdf':return s.send(200,b'<html>Please sign in</html>','text/html')
        if name=='odd.ipynb':return s.send(200,b'{"a": 1}')
        if name.endswith('ipynb'):return s.send(200,JUPYTER.encode())
        if name.endswith('png'):
            import base64;return s.send(200,base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='),'image/png')
        return s.send(200,pdf,'application/pdf') if name.endswith('pdf') else s.send(200,b'zip','application/zip')
    s.send(404,b'')
