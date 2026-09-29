#!/usr/bin/env python3
"""효과음 만들기 (구현사항 256 §4): assets/audio/sound_list.json의 효과음을 ElevenLabs Sound Effects API로 만든다.

받은 mp3는 tools/sfx_raw/<id>.mp3에 두고 (Godot가 보지 않는 곳, .gdignore), 크기를 맞춘 게임용 파일을
assets/audio/sfx/<id>.wav로 쓴다 (256 바뀜 1): 한 채널로, 앞뒤 무음 잘라 내고, 가장 큰 소리를 -1dB로, 끝을 짧게 흐림.
짧은 소리는 ElevenLabs가 -30dB 가까이 작게 주기도 해서 그대로는 소리마다 크기가 제각각이다. 디코딩은 macOS afconvert.

배경음은 만들지 않는다 — 개발자가 Suno로 만들어 assets/audio/bgm/<자리>.mp3로 넣는다 (256 §0).
표준 라이브러리만 쓴다. 키: 환경 변수 ELEVENLABS_API_KEY, 없으면 ~/.config/fabfab/elevenlabs.env 의
한 줄 ELEVENLABS_API_KEY=... (키는 절대 출력하지 않는다).

  python3 tools/gen_sfx.py --dry-run        # 부르지 않고 만들 목록·길이 합·어림 크레딧
  python3 tools/gen_sfx.py                  # 파일이 없는 효과음만 만든다
  python3 tools/gen_sfx.py --only ui_tap,coin   # 그 id만 (있어도 다시)
  python3 tools/gen_sfx.py --force          # 모두 다시
  python3 tools/gen_sfx.py --process        # 부르지 않고 sfx_raw의 mp3를 모두 다시 맞춰 wav로
"""
import argparse
import json
import math
import os
import struct
import subprocess
import tempfile
import wave
import sys
import urllib.error
import urllib.request
from pathlib import Path

CLIENT = Path(__file__).resolve().parent.parent
LIST = CLIENT / "assets" / "audio" / "sound_list.json"
SFX_DIR = CLIENT / "assets" / "audio" / "sfx"
RAW_DIR = CLIENT / "tools" / "sfx_raw"
BGM_DIR = CLIENT / "assets" / "audio" / "bgm"
KEY_ENV = "ELEVENLABS_API_KEY"
KEY_FILE = Path.home() / ".config" / "fabfab" / "elevenlabs.env"
URL = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128"
MODEL = "eleven_text_to_sound_v2"
## 길이를 정하면 초당 40크레딧 (ElevenLabs 도움말, 2026-09-29)
CREDITS_PER_SEC = 40
MIN_SEC, MAX_SEC = 0.5, 30.0
DEFAULT_INFLUENCE = 0.5
## 크기 맞춤 (256 바뀜 1)
PEAK_DB = -1.0
## 받은 소리가 이보다 작으면 거의 무음(잡음만 키우게 된다) — 실패로 보고 다시 만든다
QUIET_DB = -30.0
## 가장 큰 소리의 이 비율(-34dB) 아래는 무음으로 보고 앞뒤를 잘라 낸다.
## 처음엔 1%(-40dB)였으나 받은 소리의 바닥 잡음이 그 언저리라 꼬리가 1초 내내 남았다 (256 바뀜 3)
SILENCE = 0.02
HEAD_KEEP = 0.002
TAIL_KEEP = 0.06
FADE_OUT = 0.04


def load_list() -> dict:
    with open(LIST, encoding="utf-8") as f:
        return json.load(f)


def sfx_path(sid: str) -> Path:
    return SFX_DIR / f"{sid}.wav"


def raw_path(sid: str) -> Path:
    return RAW_DIR / f"{sid}.mp3"


def shape(frames: list, rate: int) -> list:
    """한 채널 16비트 표본 → 앞뒤 무음 잘라 내고 가장 큰 소리 PEAK_DB, 끝 FADE_OUT 흐림"""
    peak = max((abs(x) for x in frames), default=0)
    if peak == 0:
        raise RuntimeError("소리가 없다 (무음)")
    th = peak * SILENCE
    a = next(i for i, x in enumerate(frames) if abs(x) > th)
    b = len(frames) - next(i for i, x in enumerate(reversed(frames)) if abs(x) > th)
    a = max(0, a - int(rate * HEAD_KEEP))
    b = min(len(frames), b + int(rate * TAIL_KEEP))
    gain = 32767 * 10 ** (PEAK_DB / 20) / peak
    out = [x * gain for x in frames[a:b]]
    fade = min(len(out), int(rate * FADE_OUT))
    for k in range(fade):
        out[len(out) - fade + k] *= 1.0 - (k + 1) / fade
    return [max(-32768, min(32767, int(round(x)))) for x in out]


def process(sid: str) -> str:
    """sfx_raw/<id>.mp3 → assets/audio/sfx/<id>.wav (크기 맞춤). 돌려주는 값: 한 줄 요약"""
    with tempfile.TemporaryDirectory() as tmp:
        dec = Path(tmp) / "d.wav"
        subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16", str(raw_path(sid)), str(dec)], check=True,
                       capture_output=True)
        with wave.open(str(dec)) as w:
            ch, rate, n = w.getnchannels(), w.getframerate(), w.getnframes()
            d = struct.unpack(f"<{n * ch}h", w.readframes(n))
    mono = [sum(d[i * ch:(i + 1) * ch]) / ch for i in range(n)]
    before = 20 * math.log10(max(abs(x) for x in mono) / 32768) if any(mono) else -99.0
    if before < QUIET_DB:
        raise RuntimeError(f"받은 소리가 너무 작다 ({before:.1f}dB) — --only {sid} 로 다시 만든다")
    out = shape(mono, rate)
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    part = sfx_path(sid).with_suffix(".wav.part")
    with wave.open(str(part), "wb") as o:
        o.setnchannels(1)
        o.setsampwidth(2)
        o.setframerate(rate)
        o.writeframes(struct.pack(f"<{len(out)}h", *out))
    part.replace(sfx_path(sid))
    return f"{before:.1f}dB → {PEAK_DB:.0f}dB, {len(out) / rate:.2f}s"


def read_key() -> str:
    key = os.environ.get(KEY_ENV, "").strip()
    if key:
        return key
    if KEY_FILE.is_file():
        for line in KEY_FILE.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line.startswith("export "):
                line = line[len("export "):]
            if line.startswith(KEY_ENV + "="):
                v = line.split("=", 1)[1].strip().strip('"').strip("'")
                if v:
                    return v
    return ""


def body_of(entry: dict, style: str) -> dict:
    text = entry["prompt"] if not style else f'{entry["prompt"]}, {style}'
    return {
        "text": text,
        "duration_seconds": min(MAX_SEC, max(MIN_SEC, float(entry["sec"]))),
        "prompt_influence": float(entry.get("influence", DEFAULT_INFLUENCE)),
        "model_id": MODEL,
    }


def pick(sfx: dict, only: list, force: bool) -> list:
    if only:
        missing = [i for i in only if i not in sfx]
        if missing:
            sys.exit(f"gen_sfx: 목록에 없는 id: {', '.join(missing)}")
        return list(only)
    return [i for i in sfx if force or not sfx_path(i).exists()]


def generate(sid: str, body: dict, key: str) -> None:
    req = urllib.request.Request(URL, data=json.dumps(body).encode("utf-8"), method="POST", headers={
        "xi-api-key": key, "Content-Type": "application/json", "Accept": "audio/mpeg"})
    with urllib.request.urlopen(req, timeout=120) as res:
        data = res.read()
    if len(data) < 256:
        raise RuntimeError(f"응답이 너무 짧다 ({len(data)} bytes)")
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    part = raw_path(sid).with_suffix(".mp3.part")
    part.write_bytes(data)
    part.replace(raw_path(sid))


def main() -> int:
    ap = argparse.ArgumentParser(description="ElevenLabs로 효과음 만들기 (구현사항 256 §4)")
    ap.add_argument("--dry-run", action="store_true", help="부르지 않고 목록·길이 합·어림 크레딧만")
    ap.add_argument("--only", default="", help="이 id만 (쉼표로 여럿, 있어도 다시)")
    ap.add_argument("--force", action="store_true", help="있는 파일도 모두 다시")
    ap.add_argument("--process", action="store_true", help="부르지 않고 sfx_raw의 mp3를 모두 다시 맞춰 wav로")
    a = ap.parse_args()
    sl = load_list()
    sfx: dict = sl["sfx"]
    if a.process:
        ids = [i for i in sfx if raw_path(i).exists()]
        for sid in ids:
            print(f"{sid:14s} {process(sid)}")
        print(f"끝: {len(ids)}개 맞춤. 다음: Godot --headless --path . --import")
        return 0
    style: str = sl.get("style", "")
    only = [s.strip() for s in a.only.split(",") if s.strip()]
    todo = pick(sfx, only, a.force)
    total = sum(min(MAX_SEC, max(MIN_SEC, float(sfx[i]["sec"]))) for i in todo)
    all_sec = sum(float(e["sec"]) for e in sfx.values())
    if a.dry_run:
        print(f"효과음 목록 {len(sfx)}개 (길이 합 {all_sec:.1f}초), 이번에 만들 것 {len(todo)}개:")
        for i in todo:
            print(f"  {i:14s} {float(sfx[i]['sec']):4.1f}s  {sfx[i]['prompt']}")
        print(f"만들 길이 합 {total:.1f}초 → 어림 {int(round(total * CREDITS_PER_SEC))} 크레딧 (초당 {CREDITS_PER_SEC})")
        print("배경음 (만들지 않음 — Suno로 만들어 넣는다, 256 §0):")
        for bid, e in sl.get("bgm", {}).items():
            have = "있음" if (BGM_DIR / f"{bid}.mp3").exists() else "없음"
            print(f"  {bid:8s} {e['sec']}s  [{have}] {BGM_DIR.relative_to(CLIENT)}/{bid}.mp3")
            print(f"           {e['prompt']}")
        return 0
    if not todo:
        print("gen_sfx: 만들 효과음이 없다 (모두 있음). 다시 만들려면 --only id 또는 --force")
        return 0
    key = read_key()
    if not key:
        print(f"gen_sfx: ElevenLabs API 키가 없다. 환경 변수 {KEY_ENV}를 두거나,\n"
              f"  파일 {KEY_FILE} 에 한 줄로 {KEY_ENV}=<키> 를 넣는다 (chmod 600 권장).", file=sys.stderr)
        return 2
    fails = 0
    for n, sid in enumerate(todo, 1):
        print(f"[{n}/{len(todo)}] {sid} ({sfx[sid]['sec']}s) … ", end="", flush=True)
        try:
            generate(sid, body_of(sfx[sid], style), key)
            print("ok, " + process(sid))
        except urllib.error.HTTPError as e:
            fails += 1
            detail = e.read()[:300].decode("utf-8", "replace")
            print(f"실패 HTTP {e.code}: {detail}")
            if e.code == 401:
                print("gen_sfx: 키가 맞지 않는다 (401). 멈춘다.", file=sys.stderr)
                return 1
        except Exception as e:  # noqa: BLE001 — 한 개가 실패해도 다음으로
            fails += 1
            print(f"실패: {e}")
    print(f"끝: {len(todo) - fails}개 만듦, 실패 {fails}. 다음: Godot --headless --path . --import 로 들여온다")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
