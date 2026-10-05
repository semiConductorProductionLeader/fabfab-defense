#!/usr/bin/env python3
"""유닛 캐릭터 생성 → 남쪽 공격 애니메이션(v3 직접 설명) → 정지·공격 시트 (구현사항 73 §2·§3).
사용: gen_units.py <id>[=<character_id>] ...   (unit_chars.json의 설명으로 만든다. =id를 주면 이미 만든 캐릭터를 이어받는다)
한 종이 끝날 때마다 pack_unit_sheet.py로 시트를 만들고 바로 unit_characters.json을 고친다."""
import json, os, re, subprocess, sys, threading, time
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from gen_enemies import call, text, status
ANIM = "attack"
_lock = threading.Lock()


def record(uid, cid):
    p = os.path.join(HERE, "unit_characters.json")
    with _lock:
        rec = json.load(open(p)) if os.path.exists(p) else {}
        rec[uid] = cid
        with open(p, "w") as f:
            json.dump(rec, f, indent=1, sort_keys=True); f.write("\n")


def attack_ready(s):
    m = re.search(r"^\s+%s\s+—.*\n\s+south: https" % ANIM, s, re.M)
    return bool(m)


def wait(cid, done, what, limit=5400):
    t0 = time.time()
    while time.time() - t0 < limit:
        s = status(cid)
        if done(s): return s
        if "failed" in s.lower() and what == "character": raise RuntimeError("%s 실패" % cid)
        time.sleep(30)
    raise TimeoutError("%s: %s 시간 초과" % (cid, what))


def one(arg, spec, units):
    uid, _, cid = arg.partition("=")
    u = units[uid]
    if not cid:
        args = dict(spec["common"])
        args.update(description=spec["units"][uid] + spec["grade_suffix"][u["grade"]] + spec["suffix"], name="unit_" + uid)
        cid = re.search(r"^id: (\S+)", text(call("create_character", args)), re.M).group(1)
        print(uid, "character", cid, flush=True)
    s = wait(cid, lambda s: s.startswith("status: completed"), "character")
    if not attack_ready(s):
        if re.search(r"^\s+%s\s+—" % ANIM, s, re.M):
            call("delete_animation", {"character_id": cid, "animation_type": ANIM})
        call("animate_character", {"character_id": cid, "mode": "v3", "animation_name": ANIM, "directions": ["south"],
                                   "action_description": spec.get("attack_by_unit", {}).get(uid, spec["attack"][str(u["attack_type"])]),
                                   "frame_count": spec["frame_count"]})
        print(uid, "attack 큐", flush=True)
        wait(cid, attack_ready, "attack")
    subprocess.run([sys.executable, os.path.join(HERE, "pack_unit_sheet.py"), uid, cid, ANIM], check=True)
    record(uid, cid)
    print("DONE", uid, cid, flush=True)
    return uid


def main():
    spec = json.load(open(os.path.join(HERE, "unit_chars.json")))
    units = {u["id"]: u for u in json.load(open(os.path.join(HERE, "..", "..", "data", "units.json")))}
    def safe(a):
        try: return one(a, spec, units)
        except Exception as e:
            print("FAIL", a, e, flush=True); return None
    with ThreadPoolExecutor(6) as ex:
        done = [d for d in ex.map(safe, sys.argv[1:]) if d]
    print("done", len(done), done)


if __name__ == "__main__": main()
