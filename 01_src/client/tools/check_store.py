#!/usr/bin/env python3
"""플레이스토어 등록 자료 검사 (구현사항 147 §5).

  python3 tools/check_store.py [스토어 폴더 (기본 01_src/store)]

- listing_<lang>.md: 앱 이름 ≤30자, 짧은 설명 ≤80자, 자세한 설명 ≤4000자, 출시 노트 ≤500자 (비어 있으면 안 됨)
- icon_512.png 512×512, feature_<lang>.png 1024×500
- screens/<lang>/: 2~8장, 모두 1080×1920 (Play 폰 비율 제한 2:1 이하)
- privacy_policy.html·terms.html·refund_policy.html·delete_account.html: 세 언어 절이 있다 (CONTACT_EMAIL·[[자리표시]]는 경고만, 223 §3)
- 세 쪽 맨 아래 사업자 정보(id="biz")의 사업자 줄이 모두 같다 (주소를 바꿀 때 한 쪽만 고치지 않게)
문제가 있으면 모두 적고 종료 코드 1.
"""
import re
import sys
from pathlib import Path

from PIL import Image

LANGS = ["ko", "en", "ja"]
LIMITS = {"앱 이름": 30, "짧은 설명": 80, "자세한 설명": 4000, "출시 노트": 500}
SCREEN = (1080, 1920)
## 사이트에 올리는 법적 고지 쪽 (publish_site.sh: /privacy/ /terms/ /refund/ /delete/ — 240 §4)
PAGES = ["privacy_policy.html", "terms.html", "refund_policy.html", "delete_account.html"]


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
    biz = {}
    for name in PAGES:
        pp = store / name
        if not pp.exists():
            errs.append("%s 없음" % name)
            continue
        html = pp.read_text(encoding="utf-8")
        for lang in LANGS:
            if 'id="%s"' % lang not in html:
                errs.append("%s: %s 절 없음" % (name, lang))
        if "CONTACT_EMAIL" in html:
            warns.append("%s: CONTACT_EMAIL을 연락처 이메일로 바꿔야 올릴 수 있음" % name)
        if "[[" in html:
            warns.append("%s: 채우지 않은 자리표시 [[…]]가 있음" % name)
        m = re.search(r'<p class="biz" id="biz">(.*?)<a href="mailto:', html, re.S)
        if m is None:
            errs.append("%s: 사업자 정보(id=\"biz\") 없음" % name)
        else:
            biz[name] = m.group(1).strip()
    if len(set(biz.values())) > 1:
        errs.append("사업자 정보가 쪽마다 다름: %s" % ", ".join(sorted(biz)))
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
