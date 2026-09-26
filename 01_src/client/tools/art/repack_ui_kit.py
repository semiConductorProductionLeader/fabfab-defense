#!/usr/bin/env python3
"""raw_ui/의 원본을 모두 다시 9분할 스킨으로 줄이고 여백을 assets/sprites/ui/skin/kit.json에 쓴다 (구현사항 63 §3-2).
UiTheme가 kit.json을 읽는다. 사용: repack_ui_kit.py
버튼(btn_*)은 159단계부터 make_jelly_buttons.py가 그린다 — 여기서는 건너뛰고 kit.json의 그 줄을 그대로 둔다."""
import json,os,subprocess,sys
HERE=os.path.dirname(os.path.abspath(__file__))
SKIN=os.path.normpath(os.path.join(HERE,"..","..","assets/sprites/ui/skin"))
kit=json.load(open(os.path.join(HERE,"ui_kit.json")))
old=json.load(open(os.path.join(SKIN,"kit.json")))
out={n:m for n,m in old.items() if n.startswith("btn_")}
for n,it in kit["items"].items():
    if n.startswith("btn_"): continue
    r=subprocess.run([sys.executable,os.path.join(HERE,"pack_ui_kit.py"),os.path.join(HERE,"raw_ui",n+".png"),os.path.join(SKIN,n+".png")]+[str(v) for v in it.get("crop",[])]+(["--k=%d" % it["k"]] if "k" in it else []),capture_output=True,text=True,check=True)
    m=json.loads(r.stdout); out[n]={"side":m["side"],"top":m["top"],"bottom":m["bottom"]}; print(n,m)
json.dump(out,open(os.path.join(SKIN,"kit.json"),"w"),indent=1,sort_keys=True)
kit["margins"]={n:m for n,m in out.items() if not n.startswith("btn_")}; json.dump(kit,open(os.path.join(HERE,"ui_kit.json"),"w"),indent=1,ensure_ascii=False)
