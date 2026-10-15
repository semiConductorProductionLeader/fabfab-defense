#!/usr/bin/env python3
"""쇼츠 영상 만들기 (구현사항 327). 게임 화면은 tools/capture_shorts.gd가 찍고, 여기서는 자막·표시·끝 카드를 겹친다.

    python3 tools/make_shorts.py [--lang ko[,en,ja]] [--clips legend,boss,slot,late,win] [--seed 7] [--work <폴더>]

1) 녹화 (capture_shorts.gd --make-rec, 헤드리스). <work>/rec_<seed>.json이 있으면 다시 쓴다.
2) 사건 목록 (--scan) → 클립 구간 (clip_ranges — 사람이 턴을 고르지 않는다, 328 판단).
3) 클립마다 촬영 (창, Movie Maker png 프레임 + wav).
4) 자막 PNG (PIL, 게임 글꼴)·끝 카드 → ffmpeg (H.264 + AAC) → ../store/shorts/<clip>_<lang>.mp4
5) ffprobe 검사: 1080×1920·30fps·h264·aac·길이.
설치된 ffmpeg에 drawtext가 없어 글은 그림으로 만든다. 자막 글은 ../store/shorts/captions.json.
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

CLIENT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STORE = os.path.join(os.path.dirname(CLIENT), "store")
OUT = os.path.join(STORE, "shorts")
FONTS = os.path.join(CLIENT, "assets", "fonts")
GODOT = os.environ.get("GODOT", "/Applications/Godot.app/Contents/MacOS/Godot")
CLIPS = ["legend", "boss", "slot", "late", "win"]

W, H = 1080, 1920
FPS = 30
TURN_SEC = 0.05            # LockstepDriver.TURN_USEC
HOOK_SEC = 3.0
MOMENT_SEC = 2.0
END_SEC = 2.5
# 자막 자리: 판 위쪽 (쇼츠 앱의 위 아이콘·아래 설명 글을 피한다)
HOOK_Y = 470
# "확률형 아이템 포함" 자리: 판과 보관함 사이 칩 띠 왼쪽 (쇼츠 오른쪽 버튼 줄을 피한다)
TAG_XY = (24, 1258)
NAVY = (20, 33, 61)
YELLOW = (255, 216, 77)
WHITE = (255, 255, 255)
GREEN = (61, 187, 78)
MOMENT_FILL = {"legend": (255, 159, 28), "boss": (239, 68, 68), "slot": (61, 187, 78)}


def run(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if r.returncode != 0:
        sys.stderr.write(r.stdout[-3000:] + r.stderr[-3000:])
        raise SystemExit("실패: " + " ".join(cmd[:6]))
    return r.stdout


def godot_tool(*args, window=False, movie=None):
    cmd = [GODOT, "--path", CLIENT]
    if not window:
        cmd.append("--headless")
    if movie:
        cmd += ["--write-movie", movie, "--fixed-fps", str(FPS), "--resolution", f"{W}x{H}"]
    return run(cmd + ["-s", "tools/capture_shorts.gd", "--"] + list(args))


# ---------- 클립 구간 (사건 목록에서 규칙으로) ----------

def clip_ranges(scan):
    """클립 id → {from, to, moment(턴 또는 None), ui}. 327 §2.
    ui: 내 명령에 맞춰 슬롯 창·레시피북을 연다 — 판을 보여 주는 클립(boss·late·win)은 끈다 (늦은 판은 슬롯을 자주 돌려 창이 판을 가린다)."""
    ev = scan["events"]
    first = lambda pred: next((e for e in ev if pred(e)), None)
    out = {}
    # legend: 내(플레이어 0) 첫 전설 조합 — 앞 5.5초(유니크 조합과 레시피북)·뒤 9.5초(전설이 싸우는 모습)
    leg = first(lambda e: e["type"] == "combined" and e["player"] == 0 and e["grade"] == 4)
    if leg:
        out["legend"] = {"from": leg["t"] - 110, "to": leg["t"] + 190, "moment": leg["t"], "ui": True}
    # boss: 40웨이브 보스 (없으면 50 앞 마지막 보스) — 경고 앞 1.5초부터 처치 뒤 3.5초 (이모트가 오간다)
    bosses = {e["wave"]: e["t"] for e in ev if e["type"] == "wave" and e["boss"]}
    cleared = {e["wave"]: e["t"] for e in ev if e["type"] == "boss_cleared"}
    cand = [w for w in bosses if w in cleared and w < 50]
    if cand:
        w = 40 if 40 in cand else max(cand)
        out["boss"] = {"from": bosses[w] - 30, "to": cleared[w] + 70, "moment": cleared[w], "ui": False}
    # slot: 내 첫 레어 조합까지 — 초반은 슬롯값이 싸서 3초마다 돌린다. 조합 앞 20초·뒤 2초(레시피북이 닫힌 판), 레어 조합도 레시피북을 연다
    rare = first(lambda e: e["type"] == "combined" and e["player"] == 0 and e["grade"] == 2)
    if rare:
        out["slot"] = {"from": max(0, rare["t"] - 400), "to": rare["t"] + 40, "moment": rare["t"], "ui": True,
                       "recipe_min": 2}
    # late: 41~48웨이브에서 적이 가장 많은 때 — 앞 10초·뒤 8초
    waves = {e["wave"]: e["t"] for e in ev if e["type"] == "wave"}
    if 41 in waves and 49 in waves:
        lo, hi = waves[41] + 200, waves[49] - 160
        busy = [a for a in scan["alive"] if lo <= a[0] <= hi]
        if busy:
            t = max(busy, key=lambda a: a[1])[0]
            out["late"] = {"from": t - 200, "to": t + 160, "moment": None, "ui": False}
    # win: 이긴 판의 마지막 16초 + 결과 창 (도구가 판이 끝난 뒤 3초 더 찍고 닫는다)
    won = first(lambda e: e["type"] == "outcome" and e["outcome"] == 1)
    if won:
        out["win"] = {"from": won["t"] - 320, "to": won["t"] + 200, "moment": None, "ui": False}
    return out


# ---------- 그림 ----------

def font(cap, size):
    return ImageFont.truetype(os.path.join(FONTS, cap["font"]), size)


def fit_font(cap, text, size, max_w, min_size=48):
    while size > min_size and ImageDraw.Draw(Image.new("L", (1, 1))).textlength(text, font=font(cap, size)) > max_w:
        size -= 4
    return font(cap, size)


def jelly_box(text, fnt, fill, fg, stroke=0, pad=(48, 26), radius=40, border=8):
    """게임 젤리 버튼 모양 글 상자 (테두리·아래 그림자·위 밝은 띠). 상자 크기만 한 RGBA."""
    d0 = ImageDraw.Draw(Image.new("L", (1, 1)))
    l, t, r, b = d0.textbbox((0, 0), text, font=fnt, stroke_width=stroke)
    tw, th = r - l, b - t
    bw, bh = tw + pad[0] * 2, th + pad[1] * 2
    shadow = 12
    im = Image.new("RGBA", (bw + border * 2, bh + border * 2 + shadow), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    full = (0, 0, bw + border * 2 - 1, bh + border * 2 - 1)
    d.rounded_rectangle((0, shadow, full[2], full[3] + shadow), radius + border, fill=NAVY + (150,))
    d.rounded_rectangle(full, radius + border, fill=NAVY + (255,))
    inner = (border, border, border + bw - 1, border + bh - 1)
    d.rounded_rectangle(inner, radius, fill=fill + (255,))
    hl = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ImageDraw.Draw(hl).rounded_rectangle((border + 14, border + 8, border + bw - 15, border + bh // 2 - 4), radius - 14,
                                         fill=(255, 255, 255, 60))
    im.alpha_composite(hl)
    d.text((border + pad[0] - l, border + pad[1] - t), text, font=fnt, fill=fg, stroke_width=stroke, stroke_fill=NAVY)
    return im


def frame_with(box, cy, x=None):
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    im.alpha_composite(box, ((W - box.width) // 2 if x is None else x, cy - box.height // 2))
    return im


def hook_png(cap, text, path):
    fnt = fit_font(cap, text, 84, W - 160)
    frame_with(jelly_box(text, fnt, YELLOW, NAVY), HOOK_Y).save(path)


def moment_png(cap, clip, text, path):
    fnt = fit_font(cap, text, 112, W - 180)
    box = jelly_box(text, fnt, MOMENT_FILL.get(clip, YELLOW), WHITE, stroke=6, pad=(56, 30))
    frame_with(box, HOOK_Y).save(path)


def tag_png(cap, path):
    fnt = font(cap, 34)
    d0 = ImageDraw.Draw(Image.new("L", (1, 1)))
    l, t, r, b = d0.textbbox((0, 0), cap["tag"], font=fnt)
    box = Image.new("RGBA", (r - l + 40, b - t + 22), (0, 0, 0, 0))
    d = ImageDraw.Draw(box)
    d.rounded_rectangle((0, 0, box.width - 1, box.height - 1), box.height // 2, fill=NAVY + (215,))
    d.text((20 - l, 11 - t), cap["tag"], font=fnt, fill=WHITE)
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    im.alpha_composite(box, TAG_XY)
    im.save(path)


def end_png(cap, last_frame, path):
    """끝 카드: 마지막 장면을 흐리고 어둡게 + 로고·한 줄·Google Play·App Store·확률형 아이템 표시."""
    bg = Image.open(last_frame).convert("RGB").filter(ImageFilter.GaussianBlur(18))
    bg = ImageEnhance.Brightness(bg).enhance(0.45).convert("RGBA")
    logo = Image.open(os.path.join(STORE, "press", cap["logo"])).convert("RGBA")
    lw = 880
    logo = logo.resize((lw, round(logo.height * lw / logo.width)), Image.LANCZOS)
    bg.alpha_composite(logo, ((W - lw) // 2, 640 - logo.height // 2))
    d = ImageDraw.Draw(bg)

    def center(text, fnt, y, fill):
        w = d.textlength(text, font=fnt)
        d.text(((W - w) / 2, y), text, font=fnt, fill=fill, stroke_width=4, stroke_fill=NAVY)

    center(cap["end_line"], fit_font(cap, cap["end_line"], 54, W - 120), 1000, WHITE)
    cta = jelly_box(cap["end_cta"], fit_font(cap, cap["end_cta"], 76, W - 260), GREEN, WHITE, stroke=5, pad=(64, 30))
    bg.alpha_composite(cta, ((W - cta.width) // 2, 1110))
    center(cap["end_ios"], font(cap, 48), 1110 + cta.height + 34, (220, 228, 240))
    center(cap["tag"], font(cap, 36), 1110 + cta.height + 120, (190, 200, 215))
    bg.convert("RGB").save(path)


# ---------- 합치기·검사 ----------

def compose(shot, clip, rng, cap, out_path, work):
    frames = sorted(f for f in os.listdir(shot) if f.endswith(".png"))
    if len(frames) < FPS * 5 or not os.path.exists(os.path.join(shot, "f.wav")):
        raise SystemExit(f"{clip}: 촬영 프레임이 모자라다 ({len(frames)})")
    dur = len(frames) / FPS
    total = dur + END_SEC
    hook, tag, end = (os.path.join(work, f"{clip}_{n}.png") for n in ("hook", "tag", "end"))
    hook_png(cap, cap["clips"][clip]["hook"], hook)
    tag_png(cap, tag)
    end_png(cap, os.path.join(shot, frames[-1]), end)
    inputs = ["-framerate", str(FPS), "-i", os.path.join(shot, "f%08d.png"), "-i", os.path.join(shot, "f.wav"),
              "-loop", "1", "-framerate", str(FPS), "-t", str(HOOK_SEC), "-i", hook,
              "-i", tag,
              "-loop", "1", "-framerate", str(FPS), "-t", str(END_SEC), "-i", end]
    fc = [f"[2:v]format=rgba,fade=t=out:st={HOOK_SEC - 0.3}:d=0.3:alpha=1[hook]",
          "[0:v][hook]overlay=0:0:eof_action=pass[v1]",
          "[v1][3:v]overlay=0:0[v2]"]
    last = "v2"
    text = cap["clips"][clip].get("moment")
    if text and rng["moment"] is not None:
        mt = (rng["moment"] - rng["from"]) * TURN_SEC
        mom = os.path.join(work, f"{clip}_moment.png")
        moment_png(cap, clip, text, mom)
        inputs += ["-loop", "1", "-framerate", str(FPS), "-t", str(MOMENT_SEC), "-i", mom]
        fc += [f"[5:v]format=rgba,fade=t=in:st=0:d=0.15:alpha=1,fade=t=out:st={MOMENT_SEC - 0.3}:d=0.3:alpha=1,"
               f"setpts=PTS+{mt:.3f}/TB[mom]",
               f"[{last}][mom]overlay=0:0:eof_action=pass[v3]"]
        last = "v3"
    fc += [f"[{last}]format=yuv420p,setsar=1[g]",
           "[4:v]format=yuv420p,setsar=1,fade=t=in:st=0:d=0.3[e]",
           "[g][e]concat=n=2:v=1:a=0[v]",
           f"[1:a]apad,atrim=0:{total:.3f},afade=t=out:st={total - 2.0:.3f}:d=2.0[a]"]
    run(["ffmpeg", "-y", "-loglevel", "error"] + inputs +
        ["-filter_complex", ";".join(fc), "-map", "[v]", "-map", "[a]",
         "-c:v", "libx264", "-preset", "slow", "-crf", "20", "-pix_fmt", "yuv420p", "-r", str(FPS),
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-movflags", "+faststart", out_path])
    return total


def check(path, want_sec):
    info = json.loads(run(["ffprobe", "-v", "error", "-show_entries",
                           "stream=codec_type,codec_name,width,height,r_frame_rate:format=duration", "-of", "json", path]))
    v = next(s for s in info["streams"] if s["codec_type"] == "video")
    a = next((s for s in info["streams"] if s["codec_type"] == "audio"), None)
    dur = float(info["format"]["duration"])
    ok = (v["codec_name"] == "h264" and (v["width"], v["height"]) == (W, H) and v["r_frame_rate"] == f"{FPS}/1"
          and a is not None and a["codec_name"] == "aac" and abs(dur - want_sec) < 0.5 and dur <= 60)
    if not ok:
        raise SystemExit(f"검사 실패 {path}: {info}")
    return dur


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", default="ko")
    ap.add_argument("--clips", default=",".join(CLIPS))
    ap.add_argument("--seed", default="7")
    ap.add_argument("--work", default="")
    a = ap.parse_args()
    caps = json.load(open(os.path.join(OUT, "captions.json"), encoding="utf-8"))
    work = a.work or tempfile.mkdtemp(prefix="shorts_")
    os.makedirs(work, exist_ok=True)
    rec = os.path.join(work, f"rec_{a.seed}.json")
    if not os.path.exists(rec):
        print(godot_tool(f"--make-rec={rec}", f"--seed={a.seed}").strip().splitlines()[-1])
    scan_path = os.path.join(work, f"scan_{a.seed}.json")
    if not os.path.exists(scan_path):
        godot_tool(f"--scan={scan_path}", f"--rec={rec}")
    ranges = clip_ranges(json.load(open(scan_path)))
    for lang in a.lang.split(","):
        cap = caps[lang]
        for clip in a.clips.split(","):
            if clip not in ranges:
                print(f"{clip}: 이 녹화에 장면이 없다 — 건너뜀")
                continue
            rng = ranges[clip]
            shot = os.path.join(work, f"{clip}_{lang}")
            os.makedirs(shot, exist_ok=True)
            for f in os.listdir(shot):
                os.remove(os.path.join(shot, f))
            godot_tool(f"--rec={rec}", f"--from={rng['from']}", f"--to={rng['to']}", f"--locale={lang}",
                       f"--window={W}x{H}", f"--recipe-min={rng.get('recipe_min', 3)}", *([] if rng["ui"] else ["--no-ui"]),
                       window=True, movie=os.path.join(shot, "f.png"))
            out_path = os.path.join(OUT, f"{clip}_{lang}.mp4")
            total = compose(shot, clip, rng, cap, out_path, work)
            dur = check(out_path, total)
            print(f"{os.path.relpath(out_path, os.path.dirname(CLIENT))}  {dur:.1f}초  (턴 {rng['from']}~{rng['to']})")
    print("작업 폴더: " + work)


if __name__ == "__main__":
    main()
