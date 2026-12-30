# Compares the public copies of Qwen on Hugging Face and ModelScope.
import json,urllib.request as u,urllib.error,time
def get(url,h={}):
    try:
        with u.urlopen(u.Request(url,headers={"User-Agent":"curl/8",**h}),timeout=60) as a: return a.status,a.geturl(),dict(a.headers),a.read()
    except urllib.error.HTTPError as e: return e.code,url,dict(e.headers),e.read(300)
    except Exception as e: return 0,url,{},repr(e).encode()
for m in ["mlx-community/Qwen3.5-2B-MLX-4bit","mlx-community/Qwen3.5-0.8B-MLX-4bit"]:
    print("=====",m)
    s,_,_,b=get(f"https://huggingface.co/api/models/{m}"); j=json.loads(b); sha=j["sha"]; print("HF",s,sha,(j.get("cardData")or{}).get("license"))
    hf={f["path"]:(f["size"],(f.get("lfs")or{}).get("oid")) for f in json.loads(get(f"https://huggingface.co/api/models/{m}/tree/{sha}")[3])}
    for p,v in hf.items(): print("  HF",p,*v)
    base=f"https://www.modelscope.cn/api/v1/models/{m}/repo"
    s,_,_,b=get(base+"/files?Revision=master&Recursive=false"); print("MS",s)
    try: fs=json.loads(b)["Data"]["Files"]
    except Exception: print("  ",b[:300]); continue
    for f in fs: p=f["Path"]; print("  MS",p,f["Size"],f.get("Sha256"),"SAME" if p in hf and hf[p][0]==f["Size"] and (not hf[p][1] or hf[p][1]==f.get("Sha256")) else "DIFF")
    for a,b in [(0,999),(1000000,16999999)]:
        t=time.time(); s,g,h,d=get(base+"?Revision=master&FilePath=model.safetensors",{"Range":f"bytes={a}-{b}"}); print("  PIECE",s,g.split("?")[0],{k:v for k,v in h.items() if k.lower()=="content-range"},len(d),round(time.time()-t,1),"s")
