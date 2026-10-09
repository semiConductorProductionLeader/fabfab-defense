#!/bin/bash
# 게임 소개·업데이트 소식·도감·개발사 + 약관을 GitHub Pages 저장소에 올린다 (구현사항 147 §4, 319).
#   /, /updates/, /units/, /about/ (+ /en/…, /ja/…), /site.css, /sitemap.xml, /img/units/ → tools/site_gen.py가 게임 데이터·store/site/에서 만든다 (319 §8),
#   /privacy/ → privacy_policy.html, /terms/ → terms.html, /refund/ → refund_policy.html (223 §3), /delete/ → delete_account.html (240 §4), /coupon/ → coupon.html (280 §6),
#   /img/ → 아이콘·대표 그래픽·스크린샷, /app-ads.txt → AdMob 판매자 선언 (264 §11)
# 사이트 도메인은 factoryjamgames.com (CNAME — 옛 github.io 주소는 GitHub가 새 도메인으로 넘긴다). Cloudflare 루트 A 레코드 4개(GitHub Pages)
# 게임 저장소는 올리지 않는다. 페이지 저장소만 따로 clone해서 바꾼다.
# 사용: tools/publish_site.sh [--dry-run]   (--dry-run: 올리지 않고 만든 폴더만 알려 준다 — python3 -m http.server로 열어 본다)
set -euo pipefail
cd "$(dirname "$0")/.."
REPO="${SITE_REPO:-semiConductorProductionLeader/fabfab-privacy}"
STORE="$(cd .. && pwd)/store"
TMP="$(mktemp -d)"
gh repo clone "$REPO" "$TMP" -- -q
find "$TMP" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
mkdir -p "$TMP/privacy" "$TMP/terms" "$TMP/refund" "$TMP/delete" "$TMP/coupon" "$TMP/img"
cp "$STORE/privacy_policy.html" "$TMP/privacy/index.html"
cp "$STORE/terms.html" "$TMP/terms/index.html"
cp "$STORE/refund_policy.html" "$TMP/refund/index.html"
cp "$STORE/delete_account.html" "$TMP/delete/index.html"
cp "$STORE/coupon.html" "$TMP/coupon/index.html"
cp "$STORE/icon_512.png" "$STORE"/feature_*.png "$TMP/img/"
cp -R "$STORE/screens" "$TMP/img/screens"
cp "$STORE/app-ads.txt" "$TMP/app-ads.txt"
echo "${SITE_DOMAIN:-factoryjamgames.com}" > "$TMP/CNAME"
python3 tools/site_gen.py "$TMP"
python3 tools/site_check.py "$TMP"   # 깨진 링크가 있으면 올리지 않는다
if [ "${1:-}" = "--dry-run" ]; then
	echo "만든 폴더: $TMP"
	exit 0
fi
cd "$TMP"
git add -A
if git diff --cached --quiet; then
	echo "바뀐 것 없음"
else
	git -c user.name="factoryjam" -c user.email="rlaxodn5235@gmail.com" commit -q -m "사이트 갱신 $(date +%Y-%m-%d)"
	git push -q origin HEAD
	echo "올림 → https://${SITE_DOMAIN:-factoryjamgames.com}/ (옛 https://$(echo "${REPO%%/*}" | tr '[:upper:]' '[:lower:]').github.io/${REPO#*/}/ 는 넘어감)"
fi
rm -rf "$TMP"
