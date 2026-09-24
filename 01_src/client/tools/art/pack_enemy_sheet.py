#!/usr/bin/env python3
"""PixelLab 캐릭터의 걷기 애니메이션을 적 시트로 만든다 (구현사항 31 §3-1).
사용: pack_enemy_sheet.py <enemy_id> <character_id> [animation_name=walk]
결과: assets/sprites/enemies/enemy_<id>_walk.png  (행: 남·동·북·서, 열: 프레임)"""
import io,os,re,subprocess,sys
from PIL import Image
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from pixellab import call
ORDER=["south","east","north","west"]
def fetch(u):
    # 파이썬 urllib는 이 저장소 CDN에서 403/525가 나서 curl을 쓴다
    data=subprocess.run(["curl","-sf","--retry","4","--retry-all-errors",u],capture_output=True,check=True).stdout
    return Image.open(io.BytesIO(data)).convert("RGBA")
def main():
    eid,cid=sys.argv[1],sys.argv[2]
    anim=sys.argv[3] if len(sys.argv)>3 else "walk"
    m=call("get_character",{"character_id":cid,"include_preview":False})
    text="\n".join(c.get("text","") for c in m["result"]["content"])
    lines=text.splitlines()
    # "  walk — 4 dir ..." 다음 줄들이 방향별 프레임 URL
    start=next(i for i,l in enumerate(lines) if re.match(r"\s+%s\s+—"%re.escape(anim),l))
    urls={}
    for l in lines[start+1:]:
        mm=re.match(r"\s+(south|east|north|west): (.*)",l)
        if not mm: break
        urls[mm.group(1)]=[u.strip() for u in mm.group(2).split(",")]
    missing=[d for d in ORDER if d not in urls]
    if missing: sys.exit("방향 없음: %s"%missing)
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(8) as ex:
        frames={d:list(ex.map(fetch,urls[d])) for d in ORDER}
    n=min(len(v) for v in frames.values())
    size=frames["south"][0].width
    sheet=Image.new("RGBA",(size*n,size*4),(0,0,0,0))
    for r,d in enumerate(ORDER):
        for c in range(n):
            sheet.paste(frames[d][c],(c*size,r*size))
    root=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","..","assets","sprites","enemies")
    os.makedirs(root,exist_ok=True)
    out=os.path.join(root,"enemy_%s_walk.png"%eid)
    sheet.save(out)
    print(out, sheet.size, "frames", n)
if __name__=="__main__": main()
