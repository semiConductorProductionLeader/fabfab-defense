"""타이틀 웃는 건물 눈 감은 조각 (구현사항 47 §3): 원본 눈을 몸 색으로 덮고 ^ ^ 모양 감은 눈을 그린다.

사용: python3 tools/art/make_title_blinks.py → assets/sprites/bg/title/blink_<i>.png, blinks.json
"""
import json
from collections import deque
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/sprites/bg/title_bg.png"
OUT = ROOT / "assets/sprites/bg/title"
# 얼굴마다 두 눈의 대략 가운데 (그림 좌표, 확대 격자로 잼)
FACES = [[(250, 374), (276, 374)], [(320, 505), (347, 505)], [(250, 540), (277, 540)]]
DARK = 80


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def eye_box(px, W, H, cx, cy):
    """가운데 근처 가장 어두운 칸에서 어두운 칸을 번져 눈 덩어리의 상자를 찾는다"""
    best = min(((x, y) for x in range(cx - 5, cx + 6) for y in range(cy - 5, cy + 6)), key=lambda p: lum(px[p]))
    seen = {best}
    q = deque([best])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in seen and 0 <= n[0] < W and 0 <= n[1] < H and lum(px[n]) < DARK:
                seen.add(n)
                q.append(n)
    xs = [p[0] for p in seen]
    ys = [p[1] for p in seen]
    return min(xs), min(ys), max(xs) + 1, max(ys) + 1, px[best]


def main():
    src = Image.open(SRC).convert("RGBA")
    W, H = src.size
    px = src.load()
    OUT.mkdir(parents=True, exist_ok=True)
    meta = []
    for i, eyes in enumerate(FACES):
        boxes = [eye_box(px, W, H, x, y) for x, y in eyes]
        x0 = min(b[0] for b in boxes) - 1
        y0 = min(b[1] for b in boxes) - 1
        x1 = max(b[2] for b in boxes) + 1
        y1 = max(b[3] for b in boxes) + 1
        patch = src.crop((x0, y0, x1, y1))
        pp = patch.load()
        for bx0, by0, bx1, by1, ink in boxes:
            body = px[bx0 - 1, (by0 + by1) // 2]
            for y in range(by0, by1):
                for x in range(bx0, bx1):
                    pp[x - x0, y - y0] = body
            # ^ 모양 감은 눈 (두 줄 두께): 가운데 줄 위로 볼록
            w = bx1 - bx0
            mid = (by0 + by1) // 2
            for t in range(2):
                for x in range(2, w - 2):
                    pp[bx0 + x - x0, mid - 1 + t - y0] = ink
                for x in (1, w - 2):
                    pp[bx0 + x - x0, mid + t - y0] = ink
                for x in (0, w - 1):
                    pp[bx0 + x - x0, mid + 1 + t - y0] = ink
        name = f"blink_{i}"
        patch.save(OUT / f"{name}.png")
        meta.append({"name": name, "x": x0, "y": y0, "w": x1 - x0, "h": y1 - y0})
        print(meta[-1], [b[:4] for b in boxes])
    (OUT / "blinks.json").write_text(json.dumps({"blinks": meta}, indent=1) + "\n")


if __name__ == "__main__":
    main()
