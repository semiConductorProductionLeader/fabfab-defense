#!/usr/bin/env python3
"""images.json 의 이미지를 PixelLab(항목의 tool, 기본 create_image_pixen)으로 만들고 내려받는다 (구현사항 31 §4·§5·§6, 33 §7).
create_map_object 항목은 get_map_object로 조회한다.
사용: gen_images.py [out 경로 일부 ...]   (인자가 있으면 그 글자가 들어간 항목만, 기존 파일도 다시 만든다)
결과 작업 id는 generated.json 에 남긴다 (pixellab_assets.md 기록용)."""
import json,os,re,subprocess,sys,time
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from pixellab import call
HERE=os.path.dirname(os.path.abspath(__file__))
ROOT=os.path.normpath(os.path.join(HERE,"..",".."))
def text(m): return "\n".join(c.get("text","") for c in m.get("result",{}).get("content",[]))
def submit(tool,args):
    while True:
        t=text(call(tool,args))
        jid=re.search(r"^(?:job_id|id): (\S+)",t,re.M)
        if jid: return jid.group(1)
        print("  wait slot:",t.splitlines()[0][:80] if t else "?",flush=True); time.sleep(30)
def main():
    items=json.load(open(os.path.join(HERE,"images.json")))
    sel=sys.argv[1:]
    if sel: items=[i for i in items if any(s in i["out"] for s in sel)]
    else: items=[i for i in items if not os.path.exists(os.path.join(ROOT,i["out"]))]
    gen_path=os.path.join(HERE,"generated.json")
    gen=json.load(open(gen_path)) if os.path.exists(gen_path) else {}
    tools={i["out"]:i.get("tool","create_image_pixen") for i in items}
    jobs={i["out"]:submit(tools[i["out"]],i["args"]) for i in items}
    print("submitted",len(jobs),flush=True)
    while jobs:
        for out,jid in list(jobs.items()):
            if tools[out]=="create_map_object": t=text(call("get_map_object",{"object_id":jid}))
            else: t=text(call("get_image",{"job_id":jid}))
            if "status: completed" in t:
                url=re.search(r"^download: (\S+)",t,re.M).group(1)
                dst=os.path.join(ROOT,out); os.makedirs(os.path.dirname(dst),exist_ok=True)
                subprocess.run(["curl","-sf","--retry","6","--retry-all-errors","-o",dst,url],check=True)
                gen[out]={"job_id":jid,"tool":tools[out]}
                print("done",out,flush=True); del jobs[out]
            elif "failed" in t:
                print("FAILED",out,t[:200],flush=True); del jobs[out]
        json.dump(gen,open(gen_path,"w"),indent=1,sort_keys=True)
        if jobs: time.sleep(15)
if __name__=="__main__": main()
