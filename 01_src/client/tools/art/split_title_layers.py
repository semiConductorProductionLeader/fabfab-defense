"""타이틀 그림을 층으로 나눈다 (구현사항 47 §2): 하늘(띠 색만) / 구름 조각들 / 공장 마을(하늘 투명).

사용: python3 tools/art/split_title_layers.py [--preview <폴더>]
  입력 assets/sprites/bg/title_bg.png → 출력 assets/sprites/bg/title/
  sky.png, town.png, cloud_<i>.png, clouds.json ({"clouds": [{"name", "x", "y", "w", "h"}]})
"""
import json
import sys
from collections import Counter, deque
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/sprites/bg/title_bg.png"
OUT = ROOT / "assets/sprites/bg/title"
# 하늘 띠 색 (위에서 아래로) + 띠 사이 점무늬 색
BANDS = [(123, 154, 227), (132, 170, 228), (138, 191, 232), (148, 213, 234), (166, 237, 234)]
DITHER = [(142, 159, 224), (157, 163, 220), (162, 210, 241), (128, 197, 231), (144, 220, 233), (114, 167, 213)]
SKY_COLORS = set(BANDS + DITHER)
BRIGHT = 110
# 굴뚝 입구: 안쪽이 밝아 하늘로 번진다 → 이 칸들 안에서는 하늘 색만 하늘로 친다
CHIMNEYS = [(36, 205, 60, 266), (68, 208, 90, 222), (128, 246, 164, 266), (166, 290, 194, 306),
            (246, 236, 282, 254), (288, 238, 324, 256), (318, 390, 352, 412)]
# 해와 겹친 구름은 움직이지 않는다 (뒤에 가려진 해를 그릴 수 없음)
SUN = (0, 0, 80, 70)
MIN_CLOUD = 40
# 이 줄보다 아래로 내려온 구름 조각은 건물 사이로 보이는 먼 구름이라 하늘에 그대로 둔다
CLEAR_SKY_BOTTOM = 200


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def in_rect(x, y, r):
    return r[0] <= x < r[2] and r[1] <= y < r[3]


def sky_mask(px, W, H):
    def ok(x, y):
        c = px[x, y]
        if lum(c) <= BRIGHT:
            return False
        if any(in_rect(x, y, r) for r in CHIMNEYS):
            return c in SKY_COLORS
        return True
    m = [[False] * W for _ in range(H)]
    q = deque()
    for x in range(W):
        if ok(x, 0):
            m[0][x] = True
            q.append((x, 0))
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < W and 0 <= ny < H and not m[ny][nx] and ok(nx, ny):
                m[ny][nx] = True
                q.append((nx, ny))
    return m


def components(cells, W, H, conn8=True):
    """cells[y][x]가 참인 칸의 이어진 덩어리들 (8방향)"""
    seen = [[False] * W for _ in range(H)]
    steps = [(dx, dy) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if (dx or dy) and (conn8 or not (dx and dy))]
    out = []
    for y in range(H):
        for x in range(W):
            if not cells[y][x] or seen[y][x]:
                continue
            comp = []
            q = deque([(x, y)])
            seen[y][x] = True
            while q:
                cx, cy = q.popleft()
                comp.append((cx, cy))
                for dx, dy in steps:
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < W and 0 <= ny < H and cells[ny][nx] and not seen[ny][nx]:
                        seen[ny][nx] = True
                        q.append((nx, ny))
            out.append(comp)
    return out


def close_piece(comp, box, town_set, rgb, W, H):
    """최종 리뷰 I-1: 하늘 점무늬 색과 같은 구름·비행선 칸이 하늘에 남지 않게,
    바로 옆(8방향) 점무늬 색 칸과 조각 안에 갇힌 칸을 조각에 넣는다"""
    cells = set(comp)
    for x, y in comp:
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                n = (x + dx, y + dy)
                if 0 <= n[0] < W and 0 <= n[1] < H and n not in town_set and rgb[n] in DITHER:
                    cells.add(n)
    x0, y0 = min(p[0] for p in cells) - 1, min(p[1] for p in cells) - 1
    x1, y1 = max(p[0] for p in cells) + 2, max(p[1] for p in cells) + 2
    outside = {(x0, y0)}
    q = deque(outside)
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if x0 <= n[0] < x1 and y0 <= n[1] < y1 and n not in cells and n not in outside:
                outside.add(n)
                q.append(n)
    for y in range(max(0, y0), min(H, y1)):
        for x in range(max(0, x0), min(W, x1)):
            if (x, y) not in cells and (x, y) not in outside and (x, y) not in town_set:
                cells.add((x, y))
    return list(cells)


def enclosed_holes(im):
    """투명한 칸 중 조각 가장자리에서 (4방향으로) 닿지 않는 칸"""
    w, h = im.size
    a = im.load()
    empty = [[a[x, y][3] == 0 for x in range(w)] for y in range(h)]
    reach = [[False] * w for _ in range(h)]
    q = deque((x, y) for y in range(h) for x in range(w) if (x in (0, w - 1) or y in (0, h - 1)) and empty[y][x])
    for x, y in q:
        reach[y][x] = True
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and empty[ny][nx] and not reach[ny][nx]:
                reach[ny][nx] = True
                q.append((nx, ny))
    return [(x, y) for y in range(h) for x in range(w) if empty[y][x] and not reach[y][x]]


def row_bands(px, m, W, H):
    rows = []
    last = BANDS[0]
    for y in range(H):
        c = Counter(px[x, y] for x in range(W) if m[y][x] and px[x, y] in BANDS)
        if c:
            last = c.most_common(1)[0][0]
        rows.append(last)
    return rows


def main():
    preview = None
    if "--preview" in sys.argv:
        preview = Path(sys.argv[sys.argv.index("--preview") + 1])
    src = Image.open(SRC).convert("RGBA")
    W, H = src.size
    px = src.load()
    rgb = src.convert("RGB").load()
    m = sky_mask(rgb, W, H)
    bands = row_bands(rgb, m, W, H)
    # 마을 = 하늘이 아닌 칸 중 아래끝에 이어진 덩어리. 나머지(하늘 속에 떠 있는 것)는 구름 후보
    solid = [[not m[y][x] for x in range(W)] for y in range(H)]
    town_set = set()
    for comp in components(solid, W, H):
        if any(y == H - 1 for _, y in comp):
            town_set.update(comp)
    floating = [[(x, y) not in town_set and rgb[x, y] not in SKY_COLORS for x in range(W)] for y in range(H)]
    clouds = []
    for comp in components(floating, W, H):
        xs = [p[0] for p in comp]
        ys = [p[1] for p in comp]
        box = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
        if len(comp) < MIN_CLOUD or box[3] > CLEAR_SKY_BOTTOM:
            continue
        if box[0] < SUN[2] and box[1] < SUN[3]:
            continue
        comp = close_piece(comp, box, town_set, rgb, W, H)
        xs = [p[0] for p in comp]
        ys = [p[1] for p in comp]
        box = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
        clouds.append((box, comp))
    sky = src.copy()
    sp = sky.load()
    town = src.copy()
    tp = town.load()
    for y in range(H):
        for x in range(W):
            if (x, y) in town_set:
                sp[x, y] = bands[y] + (255,)
            else:
                tp[x, y] = (0, 0, 0, 0)
    OUT.mkdir(parents=True, exist_ok=True)
    meta = []
    for i, (box, comp) in enumerate(sorted(clouds, key=lambda c: (c[0][1], c[0][0]))):
        w, h = box[2] - box[0], box[3] - box[1]
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ip = im.load()
        for x, y in comp:
            ip[x - box[0], y - box[1]] = px[x, y]
            sp[x, y] = bands[y] + (255,)
        name = f"cloud_{i}"
        im.save(OUT / f"{name}.png")
        # 가장자리에 잘린 구름은 바깥쪽으로만 움직인다 (-1 왼쪽 끝, 1 오른쪽 끝, 0 없음)
        edge = -1 if box[0] == 0 else (1 if box[2] == W else 0)
        meta.append({"name": name, "x": box[0], "y": box[1], "w": w, "h": h, "edge": edge})
    # 최종 리뷰 I-1: 구름 조각 안에 갇힌 구멍이 없어야 한다 (구멍 = 하늘에 남는 흔적 + 움직이는 구름에 뚫린 자리)
    for c in meta:
        holes = enclosed_holes(Image.open(OUT / f"{c['name']}.png"))
        assert not holes, f"{c['name']} 구멍 {len(holes)}칸"
    # 층을 겹치면 원본과 같아야 한다 (움직이기 전)
    back = sky.copy()
    for c in meta:
        back.alpha_composite(Image.open(OUT / f"{c['name']}.png"), (c["x"], c["y"]))
    back.alpha_composite(town)
    assert back.tobytes() == src.tobytes(), "층 합성이 원본과 다르다"
    sky.save(OUT / "sky.png")
    town.save(OUT / "town.png")
    (OUT / "clouds.json").write_text(json.dumps({"clouds": meta}, indent=1) + "\n")
    print("clouds", len(meta))
    for c in meta:
        print(c)
    if preview:
        preview.mkdir(parents=True, exist_ok=True)
        sky.resize((W * 2, H * 2), Image.NEAREST).save(preview / "sky.png")
        chk = Image.new("RGBA", (W, H), (255, 0, 255, 255))
        chk.alpha_composite(town)
        chk.resize((W * 2, H * 2), Image.NEAREST).save(preview / "town.png")
        cl = Image.new("RGBA", (W, H), (40, 40, 60, 255))
        for c in meta:
            cl.alpha_composite(Image.open(OUT / f"{c['name']}.png"), (c["x"], c["y"]))
        cl.resize((W * 2, H * 2), Image.NEAREST).save(preview / "clouds.png")


if __name__ == "__main__":
    main()
