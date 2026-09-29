#!/usr/bin/env python3
"""효과음 만들기 (구현사항 256 §4): assets/audio/sound_list.json의 효과음을 ElevenLabs Sound Effects API로 만든다.

배경음은 만들지 않는다 — 개발자가 Suno로 만들어 assets/audio/bgm/<자리>.mp3로 넣는다 (256 §0).
표준 라이브러리만 쓴다. 키: 환경 변수 ELEVENLABS_API_KEY, 없으면 ~/.config/fabfab/elevenlabs.env 의
한 줄 ELEVENLABS_API_KEY=... (키는 절대 출력하지 않는다).

  python3 tools/gen_sfx.py --dry-run        # 부르지 않고 만들 목록·길이 합·어림 크레딧
  python3 tools/gen_sfx.py                  # 파일이 없는 효과음만 만든다
  python3 tools/gen_sfx.py --only ui_tap,coin   # 그 id만 (있어도 다시)
  python3 tools/gen_sfx.py --force          # 모두 다시
"""
import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

CLIENT = Path(__file__).resolve().parent.parent
LIST = CLIENT / "assets" / "audio" / "sound_list.json"
SFX_DIR = CLIENT / "assets" / "audio" / "sfx"
BGM_DIR = CLIENT / "assets" / "audio" / "bgm"
KEY_ENV = "ELEVENLABS_API_KEY"
KEY_FILE = Path.home() / ".config" / "fabfab" / "elevenlabs.env"
URL = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128"
MODEL = "eleven_text_to_sound_v2"
## 길이를 정하면 초당 40크레딧 (ElevenLabs 도움말, 2026-09-29)
CREDITS_PER_SEC = 40
MIN_SEC, MAX_SEC = 0.5, 30.0
DEFAULT_INFLUENCE = 0.5


def load_list() -> dict:
    with open(LIST, encoding="utf-8") as f:
        return json.load(f)


def sfx_path(sid: str) -> Path:
    return SFX_DIR / f"{sid}.mp3"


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
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    part = sfx_path(sid).with_suffix(".mp3.part")
    part.write_bytes(data)
    part.replace(sfx_path(sid))


def main() -> int:
    ap = argparse.ArgumentParser(description="ElevenLabs로 효과음 만들기 (구현사항 256 §4)")
    ap.add_argument("--dry-run", action="store_true", help="부르지 않고 목록·길이 합·어림 크레딧만")
    ap.add_argument("--only", default="", help="이 id만 (쉼표로 여럿, 있어도 다시)")
    ap.add_argument("--force", action="store_true", help="있는 파일도 모두 다시")
    a = ap.parse_args()
    sl = load_list()
    sfx: dict = sl["sfx"]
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
            print("ok")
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
