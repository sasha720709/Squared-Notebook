"""A made-up university with Moodle: courses, homework and files. Nothing of it is anybody's own."""
import json,time
from urllib.parse import *
TOKEN='00c0ffee00c0ffee00c0ffee00c0ffee';D=86400
state={'valid':True,'down':False,'slow':0,'many':False,'graded':False,'slides':0,'regrade':False,'twice':False}
JUPYTER=json.dumps({'nbformat':4,'nbformat_minor':5,'metadata':{},'cells':[
 {'cell_type':'markdown','metadata':{},'source':['# Assignment 4: Graphs\n','\n','**Due** in a week.\n','\n','- Work in *pairs*\n','- Use `numpy`\n','\n','$O(V+E)$ and $$\\sum_{i=1}^n i=\\frac{n(n+1)}{2}$$']},
 {'cell_type':'markdown','metadata':{},'source':['## שאלה 1\n','\n','כתבו פונקציה שמחשבת את המרחק הקצר ביותר מצומת $s$ לכל צומת אחר בגרף.']},
 {'cell_type':'code','metadata':{},'execution_count':1,'source':['def bfs(g, s):\n','    """Breadth-first search."""\n','    return {s: 0}\n','print("<b>&amp;</b>")'],'outputs':[{'output_type':'stream','name':'stdout','text':['<b>&amp;</b>\n']},{'output_type':'error','ename':'KeyError','evalue':"'x'",'traceback':['\u001b[0;31mKeyError\u001b[0m: x']}]},
 {'cell_type':'code','metadata':{},'execution_count':None,'source':['# a long line '+'x'*300],'outputs':[]},
 *[{'cell_type':'markdown','metadata':{},'source':[f'## Question {i}\n','\n','Prove that every tree with $n$ vertices has $n-1$ edges. '*6]} for i in range(2,12)]]},ensure_ascii=False)
def marked():
    """A copy that the teacher wrote on: one typed note in it, as Moodle's own page for drawing makes it."""
    out=b'%PDF-1.4\n';at=[]
    say=b'BT /F 20 Tf 70 740 Td (Homework 1, my solution) Tj ET'
    for n,o in enumerate([b'<</Type/Catalog/Pages 2 0 R>>',b'<</Type/Pages/Kids[3 0 R]/Count 1>>',b'<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 4 0 R/Resources<</Font<</F 5 0 R>>>>/Annots[6 0 R'+(b' 7 0 R' if state['twice'] else b'')+b']>>',b'<</Length %d>>stream\n'%len(say)+say+b'\nendstream',b'<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>',b'<</Type/Annot/Subtype/Text/Rect[300 500 320 520]/Contents(This step needs a reason)/Name/Comment/F 4>>']+([b'<</Type/Annot/Subtype/Text/Rect[300 300 320 320]/Contents(This step needs a reason)/Name/Comment/F 4>>'] if state['twice'] else []),1):
        at.append(len(out));out+=b'%d 0 obj'%n+o+b'endobj\n'
    x=len(out);n=len(at)+1;return out+b'xref\n0 %d\n0000000000 65535 f \n'%n+b''.join(b'%010d 00000 n \n'%a for a in at)+b'trailer<</Size '+b'%d'%n+b'/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF'%x
def said(base,id,now):
    """How a homework that was handed in stands: graded with words and a marked copy, perfect without words, a word instead of a number, words alone, or not yet."""
    one=lambda area,*n:{'area':area,'files':[file(base,x) for x in n]};mine=[{'type':'file','fileareas':[one('submission_files','my solution.pdf')]}]
    comments=lambda t:{'type':'comments','editorfields':[{'name':'comments','text':t}]}
    back={51:{'gradefordisplay':('91.00' if state['regrade'] else '87.00')+'&nbsp;/&nbsp;100.00','gradeddate':now-2*D,'plugins':[comments('<p>Question 2: the base case is missing.</p><p>שאלה 3: יפה מאוד.</p>'),{'type':'editpdf','fileareas':[one('download','marked.pdf'),one('combined','combined.pdf')]}]},
      52:{'gradefordisplay':'100.00 / 100.00','gradeddate':now-3*D,'plugins':[comments('')]},
      53:{'gradefordisplay':'לא הוגש','gradeddate':now-3*D,'plugins':[]},
      54:{'gradefordisplay':'-','gradeddate':now-4*D,'plugins':[comments('Please come to my office hour. '*40)]},
      55:{'gradefordisplay':'95,50 / 100,00','gradeddate':now-40*D,'plugins':[]}}.get(id) if state['graded'] else None
    return {'lastattempt':{'submission':{'status':'submitted' if id==14 or id in(51,52,54,55) and state['graded'] else 'new','plugins':mine if id in(51,52,54,55) else []}},'warnings':[],**({'feedback':back} if back else {})}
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
         {'id':1,'assignments':[task(11,1,'Homework 5',now+2*D,F('hw5.pdf','graph.png','starter.zip')+[file(base,'spy.pdf','https://elsewhere.example/moodle')]),task(12,1,'Homework 4',now-2*D,F('hw4.pdf')),task(13,1,'Homework 6',now+9*D),task(14,1,'Handed in',now+1*D)]+([task(51,1,'Homework 1',now-20*D,F('hw1.pdf')),task(52,1,'Homework 2',now-15*D,F('hw2.pdf')),task(53,1,'Homework 3',now-12*D,F('hw3.pdf')),task(54,1,'Essay',now-10*D),task(55,1,'Homework 0',now-50*D,F('hw0.pdf'))] if state['graded'] else [])},
         {'id':2,'assignments':[task(21,2,'תרגיל 3',now+5*D,words='<p>כתבו שאילתה &lt;SQL&gt;<br>בזוגות.</p><style>p{}</style>'),task(22,2,'Without a date',0,changed=now-3*D,words='<p>Read.</p>'),task(23,2,'Without a date, old',0,changed=now-90*D),task(24,2,'Broken',now+20*D,F('gone.pdf')),task(26,2,'Jupyter',now+21*D,F('assignment_4.ipynb')),task(27,2,'One missing',now+22*D,F('gone.pdf','hw7.pdf')),task(28,2,'Not really Jupyter',now+23*D,F('odd.ipynb')),task(25,2,'Not yet',now+20*D,start=now+10*D),task(29,2,'Empty file',now+24*D,F('empty.pdf')),task(30,2,'Not a PDF',now+25*D,F('liar.pdf'))]},
         {'id':3,'assignments':[]},{'id':4,'assignments':[task(41,4,'עבודת בית 2 - רשתות נוירונים, רגרסיה לוגיסטית והערכת מודלים על נתונים אמיתיים מהעולם',now+3*D,F('עבודה 2 - גרפים.pdf'))]+more}]}
    if what=='mod_assign_get_submission_status':return said(base,int(f.get('assignid') or 0),now)
    if what=='core_course_get_contents':
        if f.get('courseid')=='2' and state['slides']:
            new=lambda i,n,t,days:{'id':600+i,'name':t,'modname':'resource','contents':[dict(file(base,n),timemodified=now-days*D)]}
            all=[new(1,'Lecture 6.pdf','Lecture 6: Joins',1),new(2,'Lecture 7.pptx','Lecture 7 - Indexes',0),new(3,'הרצאה 8.pdf','הרצאה 8: טרנזקציות',0),new(4,'syllabus.pdf','Syllabus',0),new(5,'Lecture 1.pdf','Lecture 1',30),new(6,'gone.pdf','Lecture 9',0)]+[new(10+i,f'Lecture {20+i}.pdf',f'Lecture {20+i}',0) for i in range(8)]
            return [{'id':9,'name':'Lectures','modules':all[:6 if state['slides']==1 else 14]}]
        if f.get('courseid')!='1':return []
        return [{'id':1,'name':'General','modules':[{'id':501,'name':'Syllabus','modname':'resource','contents':F('syllabus.pdf')},{'id':502,'name':'Zoom','modname':'url','contents':[{'type':'url','filename':'x','fileurl':'https://zoom.us/1'}]}]},{'id':2,'name':'Homework','modules':[{'id':113,'name':'Homework 6','modname':'assign'},{'id':503,'name':'Sheet 6','modname':'resource','contents':F('sheet.pdf')},{'id':504,'name':'Sheet 7','modname':'resource','contents':F('sheet7.pdf')}]}]
    return {'exception':'x','errorcode':'nofunction','message':'There is no '+what}
def go(s,p,q,b,pdf,log):
    """One question to it. The app shows its sign-in with every one of them."""
    f=dict(q);f.update({k:v[0] for k,v in parse_qs(b.decode('utf8','replace'),keep_blank_values=True).items()});time.sleep(state['slow'])
    base='http://127.0.0.1:8787/campus'
    if state['down']:return s.send(503,b'<html>Down for maintenance</html>','text/html')
    if p.endswith('/service-nologin.php'):return s.send(200,[{'error':False,'data':{'wwwroot':base,'sitename':'Northfield University','enablemobilewebservice':1,'typeoflogin':1,'showloginform':1,'identityproviders':[]}}])
    if p.endswith('/login/token.php'):return s.send(200,{'token':TOKEN} if f.get('username')=='dana' and f.get('password')=='right & good+1' else {'error':'Invalid login, please try again','errorcode':'invalidlogin'})
    if p.endswith('/server.php'):
        if not state['valid'] or f.get('wstoken')!=TOKEN:return s.send(200,{'exception':'x','errorcode':'invalidtoken','message':'Invalid token'})
        return s.send(200,answer(base,f.get('wsfunction',''),f))
    if '/pluginfile.php/' in p:
        name=unquote(p.split('/')[-1])
        if f.get('token')!=TOKEN or name=='gone.pdf':return s.send(200,{'error':'No file','errorcode':'filenotfound'})
        if name=='marked.pdf':return s.send(200,marked(),'application/pdf')
        if name.endswith('pptx'):return s.send(200,open('/tmp/night/files/Lecture 5.pptx','rb').read(),'application/vnd.openxmlformats-officedocument.presentationml.presentation')
        if name=='empty.pdf':return s.send(200,b'','application/pdf')
        if name=='liar.pdf':return s.send(200,b'<html>Please sign in</html>','text/html')
        if name=='odd.ipynb':return s.send(200,b'{"a": 1}')
        if name.endswith('ipynb'):return s.send(200,JUPYTER.encode())
        if name.endswith('png'):
            import base64;return s.send(200,base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='),'image/png')
        return s.send(200,pdf,'application/pdf') if name.endswith('pdf') else s.send(200,b'zip','application/zip')
    s.send(404,b'')
