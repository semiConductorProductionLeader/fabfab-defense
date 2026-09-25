#!/usr/bin/env python3
"""UI 부품 한 벌(구현사항 63 §3)을 PixelLab create_ui_asset으로 만들고 9분할 스킨으로 줄인다.
사용: gen_ui_kit.py [이름 ...]   (인자가 없으면 없는 것만)
원본은 tools/art/raw_ui/, 결과는 assets/sprites/ui/skin/<이름>.png, 작업 id는 ui_kit.json의 jobs."""
import base64,json,os,re,subprocess,sys,time
HERE=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,HERE)
from pixellab import call
ROOT=os.path.normpath(os.path.join(HERE,"..",".."))
REPO=os.path.normpath(os.path.join(ROOT,"..",".."))
def text(m): return "\n".join(c.get("text","") for c in m.get("result",{}).get("content",[]))
def main():
    kit=json.load(open(os.path.join(HERE,"ui_kit.json")))
    names=sys.argv[1:] or [n for n in kit["items"] if not os.path.exists(os.path.join(ROOT,"assets/sprites/ui/skin",n+".png"))]
    style=base64.b64encode(open(os.path.join(REPO,kit["style"]),"rb").read()).decode()
    piece=[{"id":"p","kind":"rounded_rect","x":24,"y":24,"w":464,"h":464,"radius":48}]
    raw=os.path.join(HERE,"raw_ui"); os.makedirs(raw,exist_ok=True)
    jobs={}
    for n in names:
        it=kit["items"][n]
        kind=it.get("kind")
        d=(kit[kind].format(c=it["c"]) if kind in ("button","bar") else it["desc"])+kit["common"]
        st=style if "style" not in it else base64.b64encode(open(os.path.join(HERE,it["style"]),"rb").read()).decode()
        # 막대(109 §3)는 가로로 긴 알약: 688×384 (16:9, 조각 좌표 512×288)
        wh=it.get("size",[384,384])
        args={"description":d,"width":wh[0],"height":wh[1],"no_background":False,"style_image_base64":st,"pieces":it.get("pieces",piece),"name":"kit_"+n}
        while True:
            t=text(call("create_ui_asset",args)); m=re.search(r"(?:ui_asset_id|id): (\S+)",t)
            if m: jobs[n]=m.group(1); break
            print("wait slot",t[:80],flush=True); time.sleep(30)
        print("submitted",n,flush=True)
    kit.setdefault("jobs",{})
    while jobs:
        for n,j in list(jobs.items()):
            t=text(call("get_ui_asset",{"ui_asset_id":j}))
            if "completed" in t:
                url=re.search(r"^image: (\S+)",t,re.M).group(1)
                src=os.path.join(raw,n+".png")
                subprocess.run(["curl","-sf","--retry","6","-o",src,url],check=True)
                dst=os.path.join(ROOT,"assets/sprites/ui/skin",n+".png")
                r=subprocess.run([sys.executable,os.path.join(HERE,"pack_ui_kit.py"),src,dst]+[str(v) for v in it.get("crop",[])]+(["--k=%d" % it["k"]] if "k" in it else []),capture_output=True,text=True)
                print("done",n,r.stdout.strip(),r.stderr.strip()[-200:],flush=True)
                if r.returncode==0: kit.setdefault("margins",{})[n]=json.loads(r.stdout)
                kit["jobs"][n]=j; del jobs[n]
            elif "failed" in t.lower(): print("FAILED",n,t[:200],flush=True); del jobs[n]
        json.dump(kit,open(os.path.join(HERE,"ui_kit.json"),"w"),indent=1,ensure_ascii=False)
        if jobs: time.sleep(15)
if __name__=="__main__": main()
