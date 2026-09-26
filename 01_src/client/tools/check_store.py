#!/usr/bin/env python3
"""플레이스토어 등록 자료 검사 (구현사항 147 §5).

  python3 tools/check_store.py [스토어 폴더 (기본 01_src/store)]

- listing_<lang>.md: 앱 이름 ≤30자, 짧은 설명 ≤80자, 자세한 설명 ≤4000자, 출시 노트 ≤500자 (비어 있으면 안 됨)
- icon_512.png 512×512, feature_<lang>.png 1024×500
- screens/<lang>/: 2~8장, 모두 1080×1920 (Play 폰 비율 제한 2:1 이하)
- privacy_policy.html: 세 언어 절이 있다 (CONTACT_EMAIL은 올리기 전에 개발자가 채우므로 경고만)
문제가 있으면 모두 적고 종료 코드 1.
"""
import sys
from pathlib import Path

from PIL import Image

LANGS = ["ko", "en", "ja"]
LIMITS = {"앱 이름": 30, "짧은 설명": 80, "자세한 설명": 4000, "출시 노트": 500}
SCREEN = (1080, 1920)


def sections(text):
    """'## 제목' 아래 본문 (앞뒤 빈 줄 제거)."""
    out, cur = {}, None
    for line in text.splitlines():
        if line.startswith("## "):
            cur = line[3:].strip()
            out[cur] = []
        elif cur is not None:
            out[cur].append(line)
    return {k: "\n".join(v).strip() for k, v in out.items()}


def check(store):
    errs, warns = [], []

    def size_is(path, want):
        if not path.exists():
            errs.append("%s 없음" % path.name)
            return
        got = Image.open(path).size
        if got != want:
            errs.append("%s 크기 %s (기대 %s)" % (path.relative_to(store), got, want))

    for lang in LANGS:
        p = store / ("listing_%s.md" % lang)
        if not p.exists():
            errs.append("%s 없음" % p.name)
        else:
            sec = sections(p.read_text(encoding="utf-8"))
            for name, limit in LIMITS.items():
                body = sec.get(name, "")
                if body == "":
                    errs.append("%s: '%s' 비어 있음" % (p.name, name))
                elif len(body) > limit:
                    errs.append("%s: '%s' %d자 > %d" % (p.name, name, len(body), limit))
                if name in ("앱 이름", "짧은 설명") and "\n" in body:
                    errs.append("%s: '%s'는 한 줄이어야 함" % (p.name, name))
        size_is(store / ("feature_%s.png" % lang), (1024, 500))
        shots = sorted((store / "screens" / lang).glob("*.png"))
        if not 2 <= len(shots) <= 8:
            errs.append("screens/%s: %d장 (2~8장)" % (lang, len(shots)))
        for s in shots:
            size_is(s, SCREEN)
    size_is(store / "icon_512.png", (512, 512))
    pp = store / "privacy_policy.html"
    if not pp.exists():
        errs.append("privacy_policy.html 없음")
    else:
        html = pp.read_text(encoding="utf-8")
        for lang in LANGS:
            if 'id="%s"' % lang not in html:
                errs.append("privacy_policy.html: %s 절 없음" % lang)
        if "CONTACT_EMAIL" in html:
            warns.append("privacy_policy.html: CONTACT_EMAIL을 연락처 이메일로 바꿔야 올릴 수 있음")
    return errs, warns


def main():
    store = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "store"
    errs, warns = check(store)
    for w in warns:
        print("경고:", w)
    for e in errs:
        print("문제:", e)
    if errs:
        sys.exit(1)
    print("스토어 자료 이상 없음 →", store)


if __name__ == "__main__":
    main()
