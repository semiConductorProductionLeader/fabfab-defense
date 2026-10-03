#!/usr/bin/env python3
"""플레이스토어 등록 자료 검사 (구현사항 147 §5).

  python3 tools/check_store.py [스토어 폴더 (기본 01_src/store)]

- listing_<lang>.md: 앱 이름 ≤30자, 짧은 설명 ≤80자, 자세한 설명 ≤4000자, 출시 노트 ≤500자 (비어 있으면 안 됨)
- icon_512.png 512×512, feature_<lang>.png 1024×500
- screens/<lang>/: 2~8장, 모두 1080×1920 (Play 폰 비율 제한 2:1 이하)
- privacy_policy.html·terms.html·refund_policy.html·delete_account.html·coupon.html: 세 언어 절이 있다 (CONTACT_EMAIL·[[자리표시]]는 경고만, 223 §3)
- 세 쪽 맨 아래 사업자 정보(id="biz")의 사업자 줄이 모두 같다 (주소를 바꿀 때 한 쪽만 고치지 않게)
- app_store_guide.md (앱 스토어, 구현사항 270 §2): 언어 절(`## ko —` …)마다 이름 2~30자, 부제 ≤30자, 프로모션 텍스트 ≤170자,
  설명 ≤4000자, 키워드 ≤100자(쉼표 구분·공백 없음·겹침 없음·이름 단어를 품지 않음), 이 버전의 새로운 기능 ≤4000자.
  다른 플랫폼 이름(구글·안드로이드·Play 스토어 …)이 없다 (지침 2.3.10)
- screens_ios/iphone/<lang>/ 1242×2688 (6.5", 개발자 요청), screens_ios/ipad/<lang>/ 2064×2752(또는 2048×2732), 1~10장
- iap_review/<상품 id>.png 8장 (640×920 이상)
문제가 있으면 모두 적고 종료 코드 1. `--counts`면 앱 스토어 칸 글자 수 표(마크다운)만 찍는다.
"""
import re
import sys
from pathlib import Path

from PIL import Image

LANGS = ["ko", "en", "ja"]
LIMITS = {"앱 이름": 30, "짧은 설명": 80, "자세한 설명": 4000, "출시 노트": 500}
SCREEN = (1080, 1920)
## 사이트에 올리는 쪽 (publish_site.sh: /privacy/ /terms/ /refund/ /delete/ — 240 §4, /coupon/ — 280 §6)
PAGES = ["privacy_policy.html", "terms.html", "refund_policy.html", "delete_account.html", "coupon.html"]
## 앱 스토어 칸 (270 §2): (최소, 최대) 글자
APPLE_LIMITS = {"이름": (2, 30), "부제": (0, 30), "프로모션 텍스트": (0, 170), "설명": (10, 4000),
                "키워드": (1, 100), "이 버전의 새로운 기능": (1, 4000)}
APPLE_ONE_LINE = ("이름", "부제", "키워드")
## 다른 플랫폼 이름 (App Store 심사 지침 2.3.10)
OTHER_PLATFORM = re.compile(r"google|android|play\s*store|구글|안드로이드|플레이\s*스토어|グーグル|アンドロイド|プレイストア", re.I)
IOS_SCREENS = {"iphone": [(1242, 2688)], "ipad": [(2064, 2752), (2048, 2732)]}
IAP_IDS = ["starter_pack", "diamonds_s", "diamonds_m", "diamonds_l", "diamonds_xl", "diamonds_xxl", "ad_free", "pass_premium"]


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


def apple_sections(text):
    """app_store_guide.md → {lang: {칸: 본문}} (`## ko — …` 아래 `### 칸`)."""
    out, lang, cur = {}, None, None
    for line in text.splitlines():
        if line.startswith("## "):
            m = re.match(r"## (ko|en|ja) —", line)
            lang = m.group(1) if m else None
            cur = None
            if lang:
                out[lang] = {}
        elif line.startswith("### ") and lang:
            cur = line[4:].strip()
            out[lang][cur] = []
        elif lang and cur is not None:
            out[lang][cur].append(line)
    return {lg: {k: "\n".join(v).strip() for k, v in d.items()} for lg, d in out.items()}


def check_apple(store, errs):
    p = store / "app_store_guide.md"
    if not p.exists():
        errs.append("app_store_guide.md 없음")
        return
    secs = apple_sections(p.read_text(encoding="utf-8"))
    for lang in LANGS:
        sec = secs.get(lang)
        if sec is None:
            errs.append("app_store_guide.md: '## %s —' 절 없음" % lang)
            continue
        for name, (lo, hi) in APPLE_LIMITS.items():
            body = sec.get(name, "")
            if not lo <= len(body) <= hi:
                errs.append("app_store_guide.md %s: '%s' %d자 (%d~%d)" % (lang, name, len(body), lo, hi))
            if name in APPLE_ONE_LINE and "\n" in body:
                errs.append("app_store_guide.md %s: '%s'는 한 줄이어야 함" % (lang, name))
            m = OTHER_PLATFORM.search(body)
            if m:
                errs.append("app_store_guide.md %s: '%s'에 다른 플랫폼 이름 '%s'" % (lang, name, m.group(0)))
        kw = sec.get("키워드", "")
        if re.search(r"\s", kw):
            errs.append("app_store_guide.md %s: 키워드에 공백" % lang)
        words = kw.split(",")
        if "" in words:
            errs.append("app_store_guide.md %s: 키워드에 빈 칸(쉼표 두 번)" % lang)
        low = [w.casefold() for w in words]
        if len(set(low)) != len(low):
            errs.append("app_store_guide.md %s: 키워드가 겹침" % lang)
        name_words = [w.casefold() for w in re.split(r"[\s:：]+", sec.get("이름", "")) if len(w) >= 2]
        for w in low:
            for nw in name_words:
                if nw in w:
                    errs.append("app_store_guide.md %s: 키워드 '%s'에 이름 단어 '%s'" % (lang, w, nw))


def apple_counts(store):
    secs = apple_sections((store / "app_store_guide.md").read_text(encoding="utf-8"))
    rows = ["| 칸 | 한도 | ko | en | ja |", "|---|---|---|---|---|"]
    for name, (_lo, hi) in APPLE_LIMITS.items():
        rows.append("| %s | %d | %s |" % (name, hi, " | ".join(str(len(secs.get(lg, {}).get(name, ""))) for lg in LANGS)))
    return "\n".join(rows)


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
    check_apple(store, errs)
    for dev, ok_sizes in IOS_SCREENS.items():
        for lang in LANGS:
            shots = sorted((store / "screens_ios" / dev / lang).glob("*.png"))
            if not 1 <= len(shots) <= 10:
                errs.append("screens_ios/%s/%s: %d장 (1~10장)" % (dev, lang, len(shots)))
            for s in shots:
                got = Image.open(s).size
                if got not in ok_sizes:
                    errs.append("%s 크기 %s (기대 %s)" % (s.relative_to(store), got, ok_sizes[0]))
    for pid in IAP_IDS:
        ip = store / "iap_review" / ("%s.png" % pid)
        if not ip.exists():
            errs.append("iap_review/%s.png 없음" % pid)
        else:
            w, h = Image.open(ip).size
            if w < 640 or h < 920:
                errs.append("iap_review/%s.png 크기 %s (640×920 이상)" % (pid, (w, h)))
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
    args = [a for a in sys.argv[1:] if a != "--counts"]
    store = Path(args[0]) if args else Path(__file__).resolve().parents[2] / "store"
    if "--counts" in sys.argv[1:]:
        print(apple_counts(store))
        return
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
