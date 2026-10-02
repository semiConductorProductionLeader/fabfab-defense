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

- 끝남 (2026-10-03, `feat/admob` 브랜치에 병합 커밋까지). 원격에 올리지 않았다.
- 테스트: 클라이언트 GUT 1972 (142 스크립트, 전부 통과 — 전 1933에서 +39), 서버 JUnit 561 (전부 통과, `--rerun`, 전 539에서 +22), e2e `e2e_coop.sh` 통과 (헤드리스라 FakeAds).
- 내보내기 확인:
  - 안드로이드 Gradle 디버그 APK: 매니페스트 앱 id = 구글 테스트 id, `AD_ID` 권한, dex에 `PoingGodotAdMob`·GMA Next-Gen·UMP.
  - 안드로이드 출시 AAB: 버리는 임시 키로 서명해 내보냄 → 매니페스트 앱 id = 진짜 id (`…~6171455353`), iOS 바이너리 없음. 에뮬레이터 APK: 앱 id·`AD_ID` 없음 (FakeAds).
  - iOS Xcode 프로젝트(복사본에서 `export_project_only`): 디버그 plist = 테스트 id, 출시 plist = 진짜 id (`…~2295875244`), SKAdNetwork 50개, `NSUserTrackingUsageDescription` 없음, `admob_spm` SPM 패키지. 출시 프로젝트를 서명 없이 `xcodebuild` → BUILD SUCCEEDED (앱 Info.plist·바이너리에 GoogleMobileAds).
- 계획과 달라진 것:
  - 실제 id가 중간에 와서 넣었다 (안드로이드·iOS 앱·보상형 단위, 스토어 미등록·파트너 입찰 꺼짐). 디버그 내보내기는 늘 테스트 id — 내보내기 규칙을 `addons/fab_ads/export_rules.gd`로 빼서 테스트한다 (`EditorExportPlugin`은 편집기 밖에서 만들 수 없음).
  - 서버 연결은 `WsConfig`가 아니라 새 `ads/AdsConfig`(@Configuration)가 `Economy.setAdGate`를 부른다 (WsConfig를 키우지 않으려고). `AdGate` 인터페이스는 `econ` 쪽에 둔다 (econ이 ads를 모르게).
  - 지급 문은 `check`(지급 전) + `claim`(지급 뒤, 같은 계정 잠금 안, 실패면 `AD_USED`로 프로필을 버림) 둘로 나눴다 — 하루 횟수가 끝나 DENIED인 요청은 nonce를 쓰지 않는다.
  - 처리방침: 광고를 미리 불러오므로 "광고를 보지 않으면 구글로 안 간다"고 쓰지 않았다 (§10에 적음).
  - 노드 env 예시(`node/node.env.example`)에도 `ADS_SSV_*`를 넣었다 (게이트웨이 노드 배포가 이것을 쓴다).
- 확인 못 한 것: 실제 기기에서 테스트 광고 보기·UMP 동의 창(기기 없음/사람 확인 필요), 실제 구글 SSV 콜백(배포 뒤 AdMob 콘솔 "확인"), 진짜 서명 키로 만든 출시 빌드, 스토어 양식 입력·app-ads.txt 올리기 (사용자 할 일 264 §11).
