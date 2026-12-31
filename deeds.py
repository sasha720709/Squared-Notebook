"""A made-up AI that uses the app: what it is asked for in plain words becomes a call of one of the app's tools. And its answer in the form of each company."""
import json,re,time
TEXT=r'''\section*{Summary of the lecture}
Breadth-first search finds shortest paths in $O(V+E)$.
\begin{tabular}{|l|c|r|}
\hline
\textbf{Search} & \textbf{Queue} & \textbf{Time} \\
\hline
BFS & first in, first out & $O(V+E)$ \\
Dijkstra & by distance & $O(E\log V)$ \\
\hline
\end{tabular}
\subsection*{משפט}
לכל צומת $v$ מתקיים $d[v]=\delta(s,v)$.
\begin{enumerate}
\item Put $s$ in the queue.
\item Take $u$ out and look at each edge $(u,v)$.
\end{enumerate}
\[ T(n)=2T(n/2)+n \]
'''
FIGURE='''\\begin{svg}<svg width="300" viewBox="0 0 300 160" xmlns="http://www.w3.org/2000/svg"><circle cx="60" cy="80" r="22" fill="none" stroke="#1a1a1a" stroke-width="2"/><text x="60" y="86" text-anchor="middle" font-size="16">s</text><line x1="82" y1="80" x2="216" y2="80" stroke="#1a1a1a" stroke-width="2"/><circle cx="238" cy="80" r="22" fill="none" stroke="#1a1a1a" stroke-width="2"/><text x="238" y="86" text-anchor="middle" font-size="16">v</text></svg>\\end{svg}
'''
def there(all_):
    """Everything that the app told of: name to tag."""
    return {n:t for t,n in re.findall(r'\[(\w+)\] (?:folder|document|notebook) “([^”]*)”',all_)}
def like(name,all_):
    names=there(all_);name=name.strip(' .!?“”"');return next(((names[n],n) for n in names if n.lower()==name.lower()),None) or next(((names[n],n) for n in names if name.lower() in n.lower()),None) or ('n999',name)
def plan(ask,all_,tools):
    """(text, [(tool, input)]) for the first answer to a question, or None if it is no errand."""
    a=ask.strip();m=lambda p:re.search(p,a,re.I|re.S)
    def one(p):
        x=m(p);return like(x[1],all_) if x else None
    out=[]
    if x:=m(r'(?:delete|throw away) (.+)'):
        items=[like(n,all_) for n in re.split(r' and |, ',x[1])];out=[('trash',{'items':[{'item':t,'title':n} for t,n in items]})]
    elif x:=m(r'rename (.+?) to (.+)'):t,n=like(x[1],all_);out=[('arrange',{'changes':[{'item':t,'title':n,'name':x[2].strip(' .')}]})]
    elif x:=m(r'move (.+?) to (.+)'):t,n=like(x[1],all_);out=[('arrange',{'changes':[{'item':t,'title':n,'folder':[x[2].strip(' .')]}]})]
    elif x:=m(r'give (.+?) a (\w+) cover'):t,n=like(x[1],all_);out=[('arrange',{'changes':[{'item':t,'title':n,'cover':'waves' if 'waves' in json.dumps(tools) else 'dots','colour':x[2].lower()}]})]
    elif x:=m(r'pin (.+)'):t,n=like(x[1],all_);out=[('arrange',{'changes':[{'item':t,'title':n,'pin':True}]})]
    elif x:=m(r'make a folder (.+)'):out=[('arrange',{'folders':[[x[1].strip(' .')]]})]
    elif x:=m(r'(?:make|new) a? ?(whiteboard|canvas|notebook) (?:called )?(.+)'):out=[('new',{'name':x[2].strip(' .'),'kind':x[1].lower(),'open':True})]
    elif m(r'tidy up'):out=[('tidy',{'wish':'by subject'})]
    elif x:=m(r'put the (.+?) in the bar'):out=[('customize',{'buttons':[{'button':n.strip().replace(' ','_'),'do':'put'} for n in re.split(r',| and ',x[1])]})]
    elif x:=m(r'take the (.+?) out of the bar'):out=[('customize',{'buttons':[{'button':x[1].replace(' ','_'),'do':'remove'}]})]
    elif m(r'i need a ruler'):out=[('customize',{'buttons':[{'button':'ruler','do':'put'}]})]
    elif m(r'get rid of the tabs'):out=[('customize',{'settings':{'tabs':False}})]
    elif m(r'like it was'):out=[('customize',{'back':True})]
    elif m(r'two rows'):out=[('customize',{'layout':'two_rows'})]
    elif m(r'make it dark'):out=[('customize',{'settings':{'light_or_dark':'dark'}})]
    elif m(r'what.*homework'):out=[('courses',{})]
    elif x:=m(r'get homework (\d+)'):out=[('fetch',{'homework':int(x[1])})]
    elif m(r'write a summary'):out=[('write',{'name':'Summary','text':TEXT+(FIGURE if 'svg' in json.dumps(tools).lower() else ''),'title':'Lecture 5','lines':'Algorithms\nDana Levi'})]
    elif x:=m(r'type up (.+)'):t,n=like(x[1],all_);out=[('transcribe',{'item':t if t!='n999' else 'this','name':'Typed up'})]
    elif m(r'where is the mistake'):out=[('point',{'places':[{'left':200,'top':200,'right':420,'bottom':300,'words':'This sign is wrong: it has to be +','kind':'mistake'},{'left':500,'top':600,'right':700,'bottom':700,'words':'וזה נכון','kind':'right'}]})]
    elif m(r'add a page'):out=[('page',{'do':'add_after'})]
    elif x:=one(r'^(?:open|show(?: me)?) (.+)'):out=[('open',{'item':x[0]})]
    elif m(r'use a tool that is not there'):out=[('explode',{'all':True})]
    names=[t.get('name') for t in tools]
    # In a notebook the open one has no tag: it is "this".
    if 'page' in names:out=[(n,json.loads(json.dumps(i).replace('"n999"','"this"'))) for n,i in out]
    return ('',out) if out and (out[0][0] in names or out[0][0]=='explode') else None
def after(results,ask,tools):
    """What it says once the tools have answered, or the next call."""
    said=' '.join(results)
    names=[t.get('name') for t in tools]
    if 'mend' in names and re.search(r'write a summary|type up',ask,re.I) and 'mended' not in said.lower() and (x:=re.search(r'[Ii]ts tag is (\w+)',said)) and len(results)==1:
        return '',[('mend',{'item':x[1],'edits':[{'old':'Put $s$ in the queue.','new':'Put $s$ into the queue first.'}]})]
    if re.search(r'homework',ask,re.I) and 'courses' in names and not 'get homework' in ask.lower():return 'You have homework open: '+re.sub(r'\s+',' ',said)[:180],[]
    return 'It is done.',[]
def claude(text,calls,n=0):
    yield {'type':'message_start','message':{}};at=0
    if text:
        yield {'type':'content_block_start','index':0,'content_block':{'type':'text','text':''}}
        for i in range(0,len(text),40):yield {'type':'content_block_delta','index':0,'delta':{'type':'text_delta','text':text[i:i+40]}}
        yield {'type':'content_block_stop','index':0};at=1
    for i,(name,given) in enumerate(calls):
        yield {'type':'content_block_start','index':at+i,'content_block':{'type':'tool_use','id':f'toolu_{n}_{i}','name':name,'input':{}}};j=json.dumps(given,ensure_ascii=False)
        for k in range(0,len(j),300):yield {'type':'content_block_delta','index':at+i,'delta':{'type':'input_json_delta','partial_json':j[k:k+300]}}
        yield {'type':'content_block_stop','index':at+i}
    yield {'type':'message_delta','delta':{'stop_reason':'tool_use' if calls else 'end_turn'}};yield {'type':'message_stop'}
def openai(text,calls,n=0):
    yield {'type':'response.created','response':{}}
    yield {'type':'response.output_item.done','item':{'type':'reasoning','id':f'rs_{n}','summary':[],'encrypted_content':'abc'}}
    if text:
        for i in range(0,len(text),40):yield {'type':'response.output_text.delta','delta':text[i:i+40]}
        yield {'type':'response.output_item.done','item':{'type':'message','role':'assistant','content':[{'type':'output_text','text':text}]}}
    for i,(name,given) in enumerate(calls):yield {'type':'response.output_item.done','item':{'type':'function_call','call_id':f'call_{n}_{i}','name':name,'arguments':json.dumps(given,ensure_ascii=False)}}
    yield {'type':'response.completed','response':{'status':'completed'}}
def asked(messages):
    """The last question in words, and what the tools have said since."""
    ask,results='',[]
    for m in messages:
        c=m['content'];parts=[{'type':'text','text':c}] if isinstance(c,str) else c
        if m['role']!='user':continue
        words=([p['text'] for p in parts if p['type']=='text' and p.get('text','').strip()] or [''])[-1];done=[p for p in parts if p['type']=='tool_result']
        if done:results+=[' '.join(x.get('text','') for x in p['content'] if isinstance(x,dict)) if isinstance(p.get('content'),list) else str(p.get('content')) for p in done]
        elif words.strip():ask,results=words,[]
    return re.sub(r'^My question: ','',ask.strip()),results
