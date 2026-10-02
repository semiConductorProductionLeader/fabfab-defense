# 구현사항 265 — 구현 계획 11l단계: AdMob 보상형 광고 v0.1
> 작성일: 2026-10-03
> 상위 문서: `264_AdMob_보상형_광고_11l` (이 계획의 스펙), `13` §10, `221`, `223`, `240`, `248`, `262`
>
> 가지: `feat/admob` (main에서). 끝나면 병합 커밋을 가지에 만들고 main은 빨리 감기로 옮긴다. 원격에 올리지 않는다 (올리면 운영 배포).

---

## 순서

1. **문서:** 264 스펙·265 계획, 문서 목록(표·번호 예약), 13 §10·221·223·240·262에 바뀜 메모.
2. **플러그인 넣기:** Poing v5.1.0 릴리스 zip(플러그인·android-template-v4.7.2·ios-template-v4.7.2)에서 264 §2 "넣는 것만"을 `addons/admob`에. `.gitignore` `/bin` 지움. `addons/fab_ads`(plugin.cfg·export_plugin.gd·`FabAdsConfig`), `project.godot` 켜기·`[fabdefense] ads/*` 빈 값, 프리셋 걸러내기, `Dockerfile.dockerignore`.
3. **클라이언트 서비스:** `AdService` 넓힘, `FakeAds`·`UnavailableAds`·`AdMobAds`·`AdMobSdk`, `for_platform`. GUT `test_ads.gd`.
4. **MetaContext:** 고르기·`start`·`tick`, `ad_usable`·nonce·`ad_fail_code`·`ad_loading`, 서버 요청 nonce, `AD_PENDING` 다시 보내기, 거절 코드, `ad` 이벤트, `Telemetry.NAMES`. `Sfx.ad_pause`. GUT.
5. **화면:** 상점 카드·새로 고침·웨이퍼 창·결과 2배 "광고 없음", 실패 안내 글자, 로비 기다림 창, 설정 "광고 개인정보 설정", 글자 3개 언어. GUT.
6. **서버:** `ads` 묶음 (`AdsProperties`·`AdMobKeys`·`AdMobSsv`·`AdMobSsvController`·`AdViewStore`·`AdViewGate`·`AdGate`), `MetaOp.nonce`, `Economy` 문 세 곳, `WsConfig`, 설정 파일, `PlayEvents.NAMES`, 계정 삭제·매일 지우기. JUnit.
7. **배포·스토어:** 게이트웨이 Caddyfile 경로, `deploy/README.md`·`prod.env.example`, `app-ads.txt`, 처리방침 3개 언어·데이터 보안 답·계정 삭제 안내·플레이 콘솔 안내·스토어 글·`check_store.py`(있으면).
8. **확인:** GUT·서버 테스트(`--rerun`)·e2e, 안드로이드 `--export-pack` + Gradle 디버그 APK(서명은 디버그 키), iOS Xcode 프로젝트 내보내기 + 서명 없는 `xcodebuild`. 전체 diff 리뷰·고침. 병합 커밋.

## 결과

(끝나면 적는다)
