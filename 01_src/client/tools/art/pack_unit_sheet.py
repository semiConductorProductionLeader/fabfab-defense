#!/usr/bin/env python3
"""PixelLab 캐릭터(남쪽)를 유닛 정지 그림 + 공격 시트로 만든다 (구현사항 73 §3).
사용: pack_unit_sheet.py <unit_id> <character_id> <attack_animation> [out_dir]
결과: <grade>/unit_<id>_sheet.png (정사각 SIDE 48), unit_<id>_sheet_attack.png (3열 2행, 5프레임, 칸마다 SIDE)
자르기 창: 정지 그림 내용의 가로 가운데·아랫변(발 아래 1px)에 맞춘 SIDE×SIDE. 공격 프레임도 같은 창으로 잘라 캐릭터가 제자리에 선다."""
import io, json, os, re, subprocess, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pixellab import call

HERE = os.path.dirname(os.path.abspath(__file__))
UNITS = os.path.join(HERE, "..", "..", "assets", "sprites", "units")
GRADE_DIRS = ["common", "uncommon", "rare", "unique", "legendary"]
SIDE = 48
FRAMES = 5


def fetch(u):
    # 파이썬 urllib는 이 저장소 CDN에서 403/525가 나서 curl을 쓴다
    data = subprocess.run(["curl", "-sf", "--retry", "4", "--retry-all-errors", u], capture_output=True, check=True).stdout
    return Image.open(io.BytesIO(data)).convert("RGBA")


def urls(cid, anim):
    m = call("get_character", {"character_id": cid, "include_preview": False})
    text = "\n".join(c.get("text", "") for c in m["result"]["content"])
    still = re.search(r"^\s+south: (https://\S+/rotations/south\.png\S*)", text, re.M).group(1)
    lines = text.splitlines()
    start = next(i for i, l in enumerate(lines) if re.match(r"\s+%s\s+—" % re.escape(anim), l))
    mm = re.match(r"\s+south: (.*)", lines[start + 1])
    # 2026-11 PixelLab 답이 프레임 주소를 틀 하나로 준다: ".../south/{i}.png?t=… (i=0..6)" (345 — 전에는 쉼표 목록)
    tpl = re.match(r"(\S*\{i\}\S*) \(i=(\d+)\.\.(\d+)\)", mm.group(1).strip())
    if tpl:
        return still, [tpl.group(1).replace("{i}", str(i)) for i in range(int(tpl.group(2)), int(tpl.group(3)) + 1)]
    return still, [u.strip() for u in mm.group(1).split(",")]


def pick(n):
    """n 프레임에서 고르게 5개 (처음·끝 포함)"""
    return [round(i * (n - 1) / (FRAMES - 1)) for i in range(FRAMES)]


def window(still):
    """정지 그림 내용 상자의 가로 가운데, 아랫변 + 1px 에 맞춘 SIDE 창 (캔버스 밖은 투명)"""
    x0, y0, x1, y1 = still.getbbox()
    cx = (x0 + x1) // 2
    return (cx - SIDE // 2, y1 + 1 - SIDE, cx - SIDE // 2 + SIDE, y1 + 1)


def crop(img, box):
    out = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 0))
    out.alpha_composite(img, (-box[0], -box[1]))
    return out


def pack(uid, grade, still, frames, out_dir=UNITS):
    box = window(still)
    d = os.path.join(out_dir, GRADE_DIRS[grade])
    os.makedirs(d, exist_ok=True)
    still_img = crop(still, box)
    sheet = Image.new("RGBA", (SIDE * 3, SIDE * 2), (0, 0, 0, 0))
    for i, f in enumerate(pick(len(frames))):
        fr = frames[f]
        # 애니메이션 캔버스가 정지 그림보다 크면 가운데끼리 맞춘다
        ox, oy = (fr.width - still.width) // 2, (fr.height - still.height) // 2
        fbox = (box[0] + ox, box[1] + oy, box[2] + ox, box[3] + oy)
        # 창 위로 넘치는 프레임(뛰어오르기)은 넘친 만큼 내려 위 1px을 비운다 (구현사항 81 §2, 7x 리뷰 I-2)
        bb = fr.getbbox()
        if bb and bb[1] < fbox[1] + 1:
            dy = fbox[1] + 1 - bb[1]
            fbox = (fbox[0], fbox[1] - dy, fbox[2], fbox[3] - dy)
        sheet.alpha_composite(crop(fr, fbox), ((i % 3) * SIDE, (i // 3) * SIDE))
    # 둘 다 만든 뒤 저장한다 (도중에 멈춰 정지·공격이 다른 캐릭터가 되지 않게)
    still_img.save(os.path.join(d, "unit_%s_sheet.png" % uid))
    sheet.save(os.path.join(d, "unit_%s_sheet_attack.png" % uid))
    return box


def main():
    uid, cid, anim = sys.argv[1:4]
    out_dir = sys.argv[4] if len(sys.argv) > 4 else UNITS
    grades = {u["id"]: u["grade"] for u in json.load(open(os.path.join(HERE, "..", "..", "data", "units.json")))}
    still_u, frame_us = urls(cid, anim)
    still = fetch(still_u)
    frames = [fetch(u) for u in frame_us]
    x0, y0, x1, y1 = still.getbbox()
    print(uid, "content", (x1 - x0, y1 - y0), "window", pack(uid, grades[uid], still, frames, out_dir), "frames", len(frames), frames[0].size)


if __name__ == "__main__":
    main()
