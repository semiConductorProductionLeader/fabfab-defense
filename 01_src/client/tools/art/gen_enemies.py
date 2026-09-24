#!/usr/bin/env python3
"""적 캐릭터 생성 → 걷기 4방향 → 시트 (구현사항 35 §2, 31 §3).
사용: gen_enemies.py <id>[=<character_id>] ...   (enemy_chars.json의 설명으로 만든다. =id를 주면 이미 만든 캐릭터를 이어받는다)
한 종이 끝날 때마다 pack_enemy_sheet.py로 시트를 만들고 바로 characters.json을 고친다."""
import json,os,re,subprocess,sys,time
import threading
from concurrent.futures import ThreadPoolExecutor
_rec_lock=threading.Lock()
HERE=os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0,HERE)
from pixellab import call as _call
def call(name,args):
    # 동시 작업 한도(Tier 2: 10개)에 걸리거나 네트워크가 끊기면 자리가 날 때까지 다시 시도한다
    for _ in range(180):
        try: m=_call(name,args)
        except (OSError,IndexError) as e:  # URLError·타임아웃은 OSError, 빈 응답은 IndexError
            print(name,"다시 시도:",type(e).__name__,flush=True); time.sleep(60); continue
        t=text(m)
        # 429(생성) 또는 "need N job slots"(애니메이션, 본문 끝에 붙음). \b로 id 속 "429"(예: 3b7a-429c)는 빼낸다
        if not re.search(r"\b429\b",t[:200]) and "job slots" not in t: return m
        time.sleep(60)
    raise RuntimeError("429 계속: "+name)
DIRS=["south","east","north","west"]
def text(m): return "\n".join(c.get("text","") for c in m.get("result",{}).get("content",[]))
def status(cid):
    return text(call("get_character",{"character_id":cid,"include_preview":False}))
def walk_ready(s):
    m=re.search(r"^\s+walk\s+—.*$",s,re.M)
    if not m: return False
    lines=s[m.start():].splitlines()[1:5]
    return all(re.match(r"\s+(south|east|north|west): https",l) for l in lines)
def ensure_walk(cid,limit=5400):
    """걷기 4방향이 다 나올 때까지: 진행 중이면 기다리고, 없거나 실패·일부만 있으면 다시 큐에 넣는다.
    (동시 작업 한도에 걸려 큐에 못 들어갔거나 "returned no frames"로 실패한 경우, 2026-09-25)"""
    t0=time.time()
    while time.time()-t0<limit:
        s=status(cid)
        if walk_ready(s): return
        busy=re.search(r"^\s+walk\(\w+\): (?!Generation failed)",s,re.M) or not s.startswith("status: completed")
        if not busy:
            if re.search(r"^\s+walk\s+—",s,re.M):
                call("delete_animation",{"character_id":cid,"animation_type":"walk"})
            call("animate_character",{"character_id":cid,"template_animation_id":"walk","directions":DIRS})
            print(cid,"걷기 큐",flush=True)
        time.sleep(30)
    raise TimeoutError("%s: 걷기 시간 초과"%cid)
def record(eid,cid):
    """시트를 묶은 바로 뒤에 적는다: 도중에 멈춰도 시트와 characters.json이 어긋나지 않는다"""
    p=os.path.join(HERE,"characters.json")
    with _rec_lock:
        with open(p) as f: rec=json.load(f)
        rec[eid]=cid
        with open(p,"w") as f: json.dump(rec,f,indent=1); f.write("\n")
def one(arg,spec):
    eid,_,cid=arg.partition("=")
    if not cid:
        args=dict(spec["common"]); args.update(description=spec["enemies"][eid]+spec["suffix"],name="cute_"+eid,size=spec["size"].get(eid,48))
        cid=re.search(r"^id: (\S+)",text(call("create_character",args)),re.M).group(1)
        print(eid,"character",cid,flush=True)
        # 템플릿 걷기는 생성 중에도 큐에 넣을 수 있다 (생성이 끝나면 돈다)
        call("animate_character",{"character_id":cid,"template_animation_id":"walk","directions":DIRS})
    ensure_walk(cid)
    subprocess.run([sys.executable,os.path.join(HERE,"pack_enemy_sheet.py"),eid,cid],check=True)
    record(eid,cid)
    print("DONE",eid,cid,flush=True)
    return eid,cid
def main():
    spec=json.load(open(os.path.join(HERE,"enemy_chars.json")))
    def safe(a):
        try: return one(a,spec)
        except Exception as e:
            print("FAIL",a,e,flush=True); return None
    with ThreadPoolExecutor(10) as ex:
        done=[d for d in ex.map(safe,sys.argv[1:]) if d]
    print("done",done)
if __name__=="__main__": main()
