# 구현사항 264 — AdMob 보상형 광고 (11l) v0.1
> 작성일: 2026-10-03
> 상위 문서:
> - `02_요구사항/03_성장_수익화` §6 (광고 보상 다섯 자리·하루 횟수·광고 건너뛰기)
> - `13_메타` §10 (`AdService`·`FakeAds` — 이번에 인터페이스를 넓힘)
> - `15_로비_화면` §7 (광고 흐름), `119` (웨이퍼 광고), `213` (판 보상 2배), `221_일일상점_새로고침_10q` (새로 고침 광고 차례)
> - `37` §4·§6 (meta 요청 `ad_reward`·`daily_refresh` — 이번에 `nonce`를 더함)
> - `215_실제_결제_연동_10n` §2-3 (광고 건너뛰기 혜택), §8 (사용자 체크리스트 형식)
> - `223_스토어_출시_자료` §2 (개인정보 처리방침·데이터 보안 답 — "광고 없음"이 바뀜)
> - `240_계정_삭제_10z` §2 (삭제 표 — 이번에 `ad_views` 줄을 더함)
> - `248` (게이트웨이 Caddy — 이번에 공개 경로 하나를 더함), `262_플레이_기록_오류_보고_11k` (이벤트 이름 표 — 이번에 `ad`를 더함)
>
> 범위: `FakeAds` 자리에 **진짜 Google AdMob 보상형 동영상 광고**를 안드로이드·iOS에 넣는다. 광고 자리·규칙은 그대로다.

---

## 0. 개발자 요청

> FakeAds를 실제 AdMob 보상형 동영상 광고로 바꾼다 (안드로이드·iOS). 지금 광고 자리 다섯 곳(무료 상자·골드·웨이퍼·일일 상점 새로 고침·결과 2배)과 규칙, 광고 건너뛰기 구매는 그대로.
> 광고 id는 설정에서 (디버그 = 구글 테스트 id, 출시 = 프로젝트 설정 — 지금은 비어 있음, 비어도 죽지 않고 "볼 수 없음").
> 보상 위조를 막을 수 있으면 서버 측 확인(SSV). 옛 앱 버전도 깨지지 않게.
> EEA·영국 동의(UMP), iOS ATT 창은 띄우지 않음, 아동 대상 설정, 개인정보 처리방침·데이터 보안 답 갱신, app-ads.txt 준비.

## 1. 범위

| 이번 (11l) | 하지 않음 |
|---|---|
| 플러그인: Poing Studios `godot-admob-plugin` v5.1.0을 `addons/admob`에 넣음 (§2) | 배너·전면·앱 오프닝·네이티브 광고, 미디에이션(다른 광고망) |
| 우리 내보내기 플러그인 `addons/fab_ads` — 디버그·출시에 맞는 앱 id, 출시 id가 비면 SDK를 빼고 내보냄 (§3) | 광고 수익·eCPM 분석 (AdMob 콘솔에서 본다) |
| 클라이언트 `AdService` 넓힘 + `AdMobAds`·`UnavailableAds` + 플랫폼 고르기 (§4) | iOS ATT 창·IDFA (§9 D6, 다시 볼 수 있음) |
| 불러오는 중 표시·실패 안내·"볼 수 없음" 버튼·광고 중 게임 소리 끄기 (§5) | 판 안에서 보는 광고 (판 안 광고 버튼은 지금도 없다) |
| 동의(UMP) + 설정의 "광고 개인정보 설정" (§6) | 웹(HTML5)·데스크톱 광고 |
| 서버 측 확인(SSV): 공개 주소·서명 확인·`ad_views` 표·지급 문 (§7) | SSV를 지금 바로 강제 (기본은 기록만 — §7-5 호환 규칙) |
| 플레이 기록 이벤트 `ad` (§8) | |
| 스토어·처리방침·데이터 보안 답·계정 삭제 안내·app-ads.txt (§10) | 사이트 올리기 (`publish_site.sh`는 개발자가) |

## 2. 플러그인 고르기

**Poing Studios `godot-admob-plugin` v5.1.0** (MIT, 2026-09-13 릴리스, Godot 4.7.2까지 시험됨).

| 견줌 | Poing v5.1.0 | 우리가 직접 (fab_billing·fab_social_auth처럼) |
|---|---|---|
| 안드로이드 | GMA Next-Gen SDK `ads-mobile-sdk:1.4.0` AAR (v2 플러그인, Gradle 빌드) | Kotlin 플러그인 새로 |
| iOS | 정적 xcframework(엔진 4.7.2로 빌드) + SPM `GoogleMobileAds 13.9.0`·`UMP 3.1.0` | Swift GDExtension 새로 (지금 `fab_social_auth_ios`에 붙임) |
| UMP·SSV 옵션·아동 설정 | 있음 | 새로 |
| 유지 | 계속 릴리스됨 | 우리 몫 |

**고른 이유**: 보상형·UMP·SSV(`ServerSideVerificationOptions`)·`RequestConfiguration`을 다 감싸고 4.7.2용 바이너리가 있다. iOS 쪽은 godot-cpp를 쓰지 않는 정적 라이브러리라 우리 GDExtension(`fab_social_auth_ios`)과 겹치지 않는다.

**위험과 막는 법**:
- Poing 편집기 플러그인(`admob.gd`)은 바이너리가 없으면 편집기·헤드리스에서 **내려받기**를 한다 → 켜지 않는다. 바이너리는 저장소에 넣고(약 7.7MB), 내보내기 등록은 우리 `fab_ads`가 한다 (§3).
- Poing 안드로이드 내보내기는 `res://android/build/build.gradle`에 `play-services-ads` 빼기 블록을 덧붙이고, iOS 내보내기는 Godot 4.8 미만에서 `admob_spm/Package.swift`를 만들고 `project.pbxproj`를 고친다. 둘 다 내보내기 때마다 같은 결과(이미 있으면 그대로)라 받아들인다.
- Poing 런타임 클래스(`MobileAds` 등)는 스크립트를 불러오는 순간 정적 변수로 네이티브 싱글턴을 찾고, 편집기(헤드리스 테스트 포함)에서는 가짜 노드를 루트에 붙인다 → 우리 코드는 Poing 클래스 이름을 직접 쓰지 않고, **싱글턴이 있을 때만** 스크립트를 `load()`한다 (`AdMobSdk`, §4-3). `CrashReport`(262)와 같은 방식.

**넣는 것만**: `plugin.cfg`·`LICENSE`·`gdscript/src`(미디에이션 extras 포함 — 다른 파일이 참조)·`internal`(내보내기·mock·version·services·handlers)·`android/bin/{package.gd, ads/}`·`ios/bin/{package.gd, ads/}`. 빼는 것: sample·docs·skills·csharp·assets·translations, 미디에이션 바이너리. `.gitignore`의 `/bin` 줄은 지운다 (바이너리를 저장소에 둠).

## 3. 내보내기 (`addons/fab_ads`)

`project.godot [editor_plugins]`에 `res://addons/fab_ads/plugin.cfg`를 더한다 (fab_billing·fab_social_auth와 나란히). Poing의 `admob.gd`는 켜지 않는다.

### 3-1. 프로젝트 설정 (새 `[fabdefense]` 키)

| 키 | 뜻 | 지금 값 |
|---|---|---|
| `fabdefense/ads/android_app_id` | 출시 안드로이드 앱 id `ca-app-pub-…~…` | `ca-app-pub-8624014654298499~4427808433` |
| `fabdefense/ads/android_rewarded` | 출시 안드로이드 보상형 광고 단위 id `ca-app-pub-…/…` | `ca-app-pub-8624014654298499/1973035488` |
| `fabdefense/ads/ios_app_id` | 출시 iOS 앱 id | `ca-app-pub-8624014654298499~2295875244` |
| `fabdefense/ads/ios_rewarded` | 출시 iOS 보상형 광고 단위 id | `ca-app-pub-8624014654298499/3417385227` |

> 2026-10-03 바뀜 (개발자가 AdMob 안드로이드 앱·보상형 단위를 만듦): 안드로이드 출시 id를 넣었다. 앱 id·단위 id는 앱 안에 그대로 들어가는 공개 값이라 비밀이 아니다. 안드로이드 앱은 "지원되는 스토어에 등록되지 않음"(아직 게시 전)으로 만들었고 파트너 입찰은 꺼져 있다. 같은 날 iOS 앱·단위도 만들어 넣었다 (마찬가지로 스토어 미등록·파트너 입찰 꺼짐). 값을 다시 비우면 §3-2 규칙대로 그 플랫폼 출시 빌드에는 SDK가 들어가지 않고 "광고 없음"이 된다 (테스트로 확인).

> 2026-11-07 바뀜 2 (안드로이드 AdMob 앱 바꿈, 1.0.3 코드 11): 옛 안드로이드 앱 `~6171455353`(단위 `/1749080332`)은 "광고 게재 제한됨"이었다 — 스토어 미등록이라 app-ads.txt 확인을 못 받는다. 그런데 Play 등록정보는 이미 같은 계정의 다른 AdMob 앱 `~4427808433`("팹팹 디펜스: 협동 디펜스", 게시 뒤 AdMob이 저절로 만든 것)에 연결돼 있고, 등록정보 하나는 AdMob 앱 하나에만 연결된다. 그래서 옛 앱을 연결하지 않고 `~4427808433`에 보상형 단위 `/1973035488`(이름 `rewarded`, 리워드 1 "Reward", 서버 측 확인 URL 같은 주소 — 확인 통과, 게재빈도·최소 eCPM 기본)을 새로 만들어 안드로이드 출시 id를 바꿨다. 1.0.2 이하 앱은 옛 단위를 계속 쓰므로 서버 `ADS_SSV_AD_UNITS`에 옛 단위도 남긴다 (§11-3). iOS는 그대로 (11/07 App Store 연결).

어느 빌드가 어느 id를 쓰나:

| 빌드 | 내보내기 | id |
|---|---|---|
| 편집기 실행·헤드리스 테스트 | — | SDK 없음 → FakeAds (서버 없으면 늘 FakeAds) |
| 안드로이드 `build_android.sh`·`run_android.sh` (Gradle 디버그) | `--export-debug` | 구글 테스트 id |
| 안드로이드 에뮬레이터 프리셋 | `--export-debug` (Gradle 아님) | SDK 없음 → FakeAds |
| 안드로이드 `build_release.sh` (aab) | `--export-release` | 진짜 id |
| iOS `build_ios.sh`·`run_ios.sh` | `--export-debug` | 구글 테스트 id |
| iOS `upload_testflight.sh` (TestFlight·App Store) | `--export-release` | 진짜 id |

디버그 빌드는 이 값을 보지 않고 **구글 테스트 id**를 쓴다 (개발자 폰에서 자기 진짜 광고를 보지 않게 — 출시 id가 있어도 디버그는 늘 테스트 id) (`FabAdsConfig`, 코드 상수 — 구글이 공개한 값이라 비밀이 아니다):

| | 앱 id | 보상형 단위 |
|---|---|---|
| 안드로이드 | `ca-app-pub-3940256099942544~3347511713` | `ca-app-pub-3940256099942544/5224354917` |
| iOS | `ca-app-pub-3940256099942544~1458002511` | `ca-app-pub-3940256099942544/1712485313` |

광고 단위는 플랫폼마다 **하나** (다섯 자리 모두 같은 단위, 자리는 SSV `custom_data`로 구분 — §9 D2).

### 3-2. 내보내기 플러그인

`export_plugin.gd`가 세 개를 등록한다:
1. Poing `main_export_plugin.gd` 그대로 (`plugin.cfg`를 pck에 넣음 — Poing 런타임이 버전을 읽는다).
2. `AndroidExport` (Poing 안드로이드 내보내기를 상속): 앱 id를 §3-1 규칙으로 바꾸고(`_get_setting` 덮어씀 — 매니페스트 `APPLICATION_ID` 메타데이터는 내보내기 때 정해지므로, 그 내보내기의 디버그/출시 값을 보고 디버그 내보내기는 테스트 앱 id, 출시 내보내기는 진짜 앱 id를 넣는다. 테스트로 확인), **이 내보내기에 SDK를 넣을지**를 정한다 — Gradle 빌드가 아니거나(에뮬레이터 프리셋) 출시인데 앱 id가 비면 라이브러리·의존성·매니페스트·Gradle 고치기를 모두 빈 것으로.
3. `IosExport` (Poing iOS 내보내기를 상속): 같은 규칙. `Info.plist`의 `GADApplicationIdentifier`도 내보내기 때 정해지므로 디버그 내보내기는 테스트 앱 id, 출시 내보내기는 진짜 앱 id (테스트로 확인). 넣지 않을 때는 `_export_begin`을 그냥 끝낸다 (프레임워크·C++ 초기화·plist·SPM 모두 없음).

"넣지 않음"이면 앱에 AdMob 싱글턴이 없다 → 런타임이 `UnavailableAds`를 고른다 (§4-2). 그래서 출시 id가 비어도 앱은 죽지 않는다.

### 3-3. 넣는 것 (켜졌을 때)

- **안드로이드**: AAR 두 개(`poing-godot-admob-ads`·`-core`, 디버그/출시) + Maven `com.google.android.libraries.ads.mobile.sdk:ads-mobile-sdk:1.4.0`·`androidx.constraintlayout:constraintlayout:2.2.0`. 매니페스트 `<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" …>`. 권한 `com.google.android.gms.permission.AD_ID`·`ACCESS_NETWORK_STATE`·`INTERNET`은 AAR 매니페스트에서 합쳐진다. minSdk 24 (지금 프리셋과 같음).
- **iOS**: `poing-godot-admob-ads.{debug,release}.xcframework`, 시스템 프레임워크 `JavaScriptCore`·`AppTrackingTransparency`(SDK가 링크만 함 — 우리는 부르지 않는다), 링커 `-ObjC`, SPM 두 패키지, plist `GADApplicationIdentifier` + `SKAdNetworkItems` 50개. **`NSUserTrackingUsageDescription`은 넣지 않는다** (§9 D6).
- 프리셋 걸러내기: 안드로이드 프리셋 `addons/admob/ios/*` 빼기, iOS 프리셋 `addons/admob/android/*` 빼기, 에뮬레이터 프리셋은 `addons/admob/android/*`·`addons/admob/ios/*` 빼기. 서버 이미지(`Dockerfile.dockerignore`)는 `client/addons/admob/android`·`client/addons/admob/ios`를 뺀다 (서버는 GDScript만 검사에 씀).

## 4. 클라이언트 — 광고 서비스

### 4-1. `AdService` (13 §10을 넓힘)

```
signal finished(kind: String, rewarded: bool)   # 그대로
signal loading(on: bool)                        # 광고를 기다리는 동안 true
var last_code := ""                             # 마지막 finished(false)의 까닭
func available() -> bool                        # 이 기기에서 광고를 보여 줄 수 있나 (기본 true)
func start() -> void                            # 앱 시작 때 한 번: 동의 → SDK 시작 → 미리 불러오기
func set_verification(user_id, custom_data)     # 다음 show_rewarded에 실을 SSV 값
func show_rewarded(kind) -> void
func cancel_load() -> void                      # 기다리는 중이면 그만 — finished(kind, false), CANCELLED
func privacy_options_required() -> bool          # 설정에 "광고 개인정보 설정"을 보이나
func show_privacy_options() -> void
func tick(delta_sec) -> void                    # MetaContext.advance가 매 프레임 부른다
```

까닭 코드 (`AdService.CANCELLED` 등): `CANCELLED`(끝까지 안 봄·닫음) · `NO_FILL`(채울 광고 없음) · `FAILED`(불러오기·보여 주기 실패) · `TIMEOUT`(15초 안에 못 불러옴) · `UNAVAILABLE`(이 기기에 광고 없음).

- `FakeAds`: 지금처럼 바로 `finished(kind, true)`. `fail_next`는 `CANCELLED`, 새 `fail_code`로 다른 까닭을 흉내, `unavailable = true`면 `available() == false`. 받은 `set_verification` 값을 `verification`에 남긴다 (테스트용).
- `UnavailableAds`: `available() == false`, `show_rewarded`는 바로 `finished(kind, false)` + `UNAVAILABLE`.
- `AdMobAds` (§4-3).

### 4-2. 고르기 — `AdService.for_platform(has_server)`

1. 서버가 없으면 (`network/server_url` 빈 값·헤드리스 테스트) → `FakeAds` (지금 그대로).
2. 싱글턴 `PoingGodotAdMob`이 있고 이 빌드의 보상형 단위 id가 있으면 → `AdMobAds`.
3. 디버그 빌드 (편집기 실행·에뮬레이터 프리셋·SDK 없는 디버그 내보내기) → `FakeAds` (개발 중 흐름 확인용).
4. 그 밖 (출시 빌드인데 id가 비었거나 SDK가 없음) → `UnavailableAds`.

`MetaContext.use_server`가 고른다 (IapService처럼). `App.boot`이 `ctx.ads.start()`를 부른다 (CrashReport 뒤).

### 4-3. `AdMobAds` — 동작

`AdMobAds`는 흐름(상태·시간·지급 판단)만 갖고, Poing 호출은 얇은 `AdMobSdk`가 한다 (테스트는 가짜 sdk를 넣는다).

- **시작 (`start`)**: 동의 정보 갱신(`ConsentInformation.update`, 미성년 동의 나이 표시 없음) → 동의 창이 필요하고(`REQUIRED`) 창이 있으면 불러와 보여 줌 → 동의 상태가 `NOT_REQUIRED`·`OBTAINED`면 요청 설정(§6-2) 후 `MobileAds.initialize` → 끝나면 광고 하나를 **미리 불러온다**. 동의 갱신이 실패하면(네트워크) 동의가 남아 있는 상태면 그대로 시작, 아니면 다음 `show_rewarded` 때 다시 해 본다.
- **미리 불러오기**: 한 번에 하나. 불러온 광고는 55분 뒤 버리고 다시 (구글 권장 1시간 안). 실패하면 다음 요청 때.
- **`show_rewarded(kind)`**: 불러 둔 광고가 있으면 바로 보여 준다. 없으면 `loading(true)` → 불러오기(SDK가 안 켜졌으면 시작부터) → 15초 안에 오면 보여 줌, 아니면 `TIMEOUT`. 불러오기 실패는 오류 코드로 `NO_FILL`(안드로이드 3·iOS 1) 또는 `FAILED`.
- **보여 줄 때**: `set_verification` 값을 `ServerSideVerificationOptions`(user_id·custom_data)로 싣고 `show`. 보여 주기 시작(`showed`)에 게임 소리를 끈다 (§5-3).
- **지급 판단**: SDK의 `on_user_earned_reward`가 왔을 때만 `rewarded = true`. 광고가 닫히면(`dismissed`) 보상 신호가 늦게 올 수 있어(iOS·안드로이드 순서 다름) **0.5초 기다린 뒤** `finished(kind, earned)`. 보여 주기 실패면 `FAILED`. 닫히면 소리를 되돌리고 다음 광고를 미리 불러온다.
- `cancel_load()`: 불러오는 중이면 기다림을 끝낸다 (`CANCELLED`). 불러오기 자체는 계속해서 다음 번에 쓴다.

### 4-4. `MetaContext` (15 §7·221 흐름을 고침)

- `ad_usable() -> bool` = `profile.ad_free or ads.available()`. 화면 버튼이 이것을 본다 (§5-1).
- `show_ad(kind)`: 지금 검사에 더해 `ad_usable()`이 아니면 false. 광고를 실제로 보여 줄 때 **nonce**(16바이트 난수 → 32자 16진수)를 새로 만들어 `ads.set_verification(계정 id, "<kind>.<nonce>")` 후 `show_rewarded`. 계정 id가 없으면(게스트 연결 전) user_id는 빈 값 — 서버가 nonce 줄로 계정을 맞춘다 (§7-3).
- 서버 요청에 nonce를 싣는다: `ad_reward {kind, nonce}`, `ad_reward {kind: double_reward, match_id, nonce}`, 광고로 한 `daily_refresh {day, refresh, nonce}`. 광고 건너뛰기·무료 차례는 nonce 없음.
- 서버가 `AD_PENDING`(SSV가 아직 안 옴, §7-5 강제 때만)이면 2초 뒤 같은 요청을 다시, 최대 5번 (`advance`가 센다). 끝내 안 되면 실패.
- 서버가 `AD_PENDING`·`AD_UNVERIFIED`·`AD_USED`로 거절하면 `ad_fail_code = "UNVERIFIED"`로 두고 `ad_finished(kind, false, [])` (화면이 안내 — §5-2).
- `ad_fail_code`: 마지막 실패 까닭 (광고 쪽 `last_code` 또는 서버 거절). `ad_fail_text()`가 안내 글자 키를 준다.
- `ad_loading` 신호를 내보낸다 (`ads.loading` 그대로) — 로비가 기다림 창을 띄운다.
- 판 화면에서는 광고를 판이 끝난 뒤(결과 2배)에만 부른다. 협동 판은 이미 끝난 뒤라 상대와 상관없다 (§9 D9).

## 5. 화면

### 5-1. "볼 수 없음" (`ad_usable() == false`)

| 자리 | 모양 |
|---|---|
| 상점 무료 상자·골드 카드 | 버튼 잠김, 글자 `AD_UNAVAILABLE_SHORT` ("광고 없음"), 광고 아이콘 없음. 남은 횟수 표시는 그대로 |
| 웨이퍼 창 광고 버튼 | 같음 |
| 일일 상점 새로 고침 (광고 차례) | 같음 (무료 차례는 그대로 됨) |
| 결과 화면 2배 버튼 | 같음 (`can_double` 대신 잠김 + 글자) |

광고 건너뛰기 보유자는 늘 쓸 수 있다 (광고를 보지 않으므로).

### 5-2. 기다림·실패 안내

- 로비: `ad_loading(true)`면 `BusyOverlay`("광고 불러오는 중…" `BUSY_AD`, 다른 기다림 창처럼 10초 뒤 닫기 버튼, 다시 시도 없음). 닫기 = `ads.cancel_load()`. `ad_loading(false)`면 닫는다.
- 판 결과 화면: 지금처럼 2배 버튼이 기다림 모양 (결과 창 `waiting`) — 기다림 창을 따로 띄우지 않는다.
- 실패 안내(토스트), 까닭에 따라:

| 까닭 | 글자 키 |
|---|---|
| `CANCELLED` | `AD_NOT_FINISHED` (지금 그대로) |
| `NO_FILL`·`FAILED`·`TIMEOUT` | `AD_LOAD_FAILED` "광고를 불러오지 못했어요. 잠시 뒤 다시 해 주세요" |
| `UNAVAILABLE` | `AD_UNAVAILABLE` "지금은 광고를 볼 수 없어요" |
| `UNVERIFIED` (서버 거절) | `AD_CHECK_FAILED` "광고 확인이 늦어지고 있어요. 잠시 뒤 다시 해 주세요" |

### 5-3. 광고 중 소리

광고가 화면을 덮는 동안 (`showed` ~ `dismissed`) `Sfx.ad_pause(true)`: 마스터 버스를 끄고 배경음 재생을 멈춘다. 끝나면 전의 상태로 되돌린다 (설정에서 꺼 둔 소리를 켜지 않는다). 안드로이드는 광고가 다른 액티비티라 앱이 멈추지만, iOS는 앱이 계속 돌아 꼭 필요하다.

### 5-4. 글자 (ko · en · ja)

| 키 | ko | en | ja |
|---|---|---|---|
| `BUSY_AD` | 광고 불러오는 중… | Loading ad… | 広告を読み込み中… |
| `AD_LOAD_FAILED` | 광고를 불러오지 못했어요. 잠시 뒤 다시 해 주세요 | Couldn't load an ad. Please try again later. | 広告を読み込めませんでした。しばらくしてからもう一度お試しください |
| `AD_UNAVAILABLE` | 지금은 광고를 볼 수 없어요 | Ads aren't available right now | 現在、広告はご利用いただけません |
| `AD_UNAVAILABLE_SHORT` | 광고 없음 | No ads | 広告なし |
| `AD_CHECK_FAILED` | 광고 확인이 늦어지고 있어요. 잠시 뒤 다시 해 주세요 | Ad check is taking a while. Please try again shortly. | 広告の確認に時間がかかっています。しばらくしてからもう一度お試しください |
| `AD_PRIVACY` | 광고 개인정보 설정 | Ad privacy settings | 広告のプライバシー設定 |

## 6. 동의·아동·추적

### 6-1. UMP (EEA·영국·스위스)

- 앱 시작 때 `AdMobAds.start`가 동의 정보를 갱신하고, 필요하면 구글 동의 창(AdMob 콘솔 "개인정보 보호 및 메시지"에서 만든 GDPR 메시지)을 띄운다. 창 글·언어는 콘솔에서 정한다.
- 설정 창: `ads.privacy_options_required()`면 라이선스 버튼 옆에 "광고 개인정보 설정" 버튼 → `show_privacy_options()`. 필요 없는 지역(한국·일본·미국 등)은 버튼이 없다.
- 동의를 거부해도 광고는 나온다 (구글이 제한 광고로). 지급 규칙은 같다.

### 6-2. 요청 설정 (`RequestConfiguration`)

- `tag_for_child_directed_treatment = FALSE`: 이 게임의 대상은 13세 이상(스토어 대상 연령, §10)이고 아동 대상 앱이 아니다.
- `max_ad_content_rating = "PG"`: 예상 등급(GRAC 12·PEGI 7·ESRB E10+)에 맞춰 성인·청소년 이상 광고를 막는다.
- `tag_for_under_age_of_consent`는 지정 안 함.

### 6-3. 추적 (ATT)

iOS ATT 창을 띄우지 않고 IDFA를 쓰지 않는다. App Store "추적" 답은 "아니요". 광고는 맞춤형이 아닌 광고·SKAdNetwork 기여로 나간다. 수익이 기대보다 많이 낮으면 다시 본다 (§9 D6).

## 7. 서버 측 확인 (SSV)

### 7-1. 흐름

1. 클라이언트가 광고를 보여 주기 전에 `custom_data = "<kind>.<nonce>"`, `user_id = 계정 id`를 싣는다 (§4-4).
2. 사용자가 끝까지 보면 구글이 **우리 서버로** `GET https://api.factoryjamgames.com/ads/admob/ssv?ad_network=…&ad_unit=…&custom_data=…&key_id=…&reward_amount=…&reward_item=…&timestamp=…&transaction_id=…&user_id=…&signature=…`를 보낸다 (받지 못하면 구글이 몇 번 다시).
3. 서버가 서명을 확인하고 `ad_views`에 nonce 줄을 적는다.
4. 클라이언트가 `ad_reward`·`daily_refresh`에 nonce를 실어 보내면 서버가 그 줄을 보고 지급한다 (§7-5 방식).

### 7-2. 서명 확인 (`AdMobSsv`)

- 서명할 내용 = 받은 쿼리 문자열의 `signature=` 앞까지 (`&` 빼고, 디코딩하지 않은 그대로). 구글은 `signature`·`key_id`를 마지막 두 자리에 둔다.
- `signature`: URL-safe Base64 → DER ECDSA. `key_id`로 공개 키를 골라 `SHA256withECDSA`로 확인.
- 공개 키: `https://www.gstatic.com/admob/reward/verifier-keys.json` (`{"keys":[{"keyId":…, "pem":…, "base64":…}]}`) — `AdMobKeys`가 받아 24시간 둔다. 모르는 `key_id`면 다시 받되 1분에 한 번까지.
- 서명이 맞지 않거나 키가 없으면 → 403 (구글은 다시 보내지 않는다 — 우리 쪽 문제는 로그로).
- 서명이 맞으면 → 늘 200. `custom_data`가 우리 형식이 아니거나 `user_id`가 없으면 (AdMob 콘솔의 "확인 URL" 시험) 적지 않고 200.
- `ad_unit`이 허용 목록(`ads.ssv-ad-units`)에 없으면 적지 않고 200 + 경고 로그 (다른 사람의 AdMob 앱이 우리 주소로 콜백을 보내 nonce를 만드는 것을 막음). 목록이 비면 기록 방식에서는 모두 받는다.

### 7-3. 표 `ad_views` (H2·PostgreSQL 같은 SQL)

| 열 | 뜻 |
|---|---|
| `nonce VARCHAR(40)` PK | 클라이언트 nonce |
| `account_id VARCHAR(16)` | SSV `user_id` 또는 지급한 계정 |
| `kind VARCHAR(32)` | 광고 자리 |
| `created_at BIGINT` | 처음 적은 때 (ms) |
| `ssv_at BIGINT DEFAULT 0` | 구글 콜백이 온 때 (0 = 아직) |
| `claimed_at BIGINT DEFAULT 0` | 지급한 때 (0 = 아직) |
| `tx VARCHAR(80) DEFAULT ''` | 구글 `transaction_id` |

- 30일(`ads.retention-days`) 지난 줄은 매일 지운다. 계정을 지우면 그 계정 줄도 지운다 (240 §2 표).
- 같은 nonce에 다른 계정·다른 자리로 콜백·지급이 오면 받지 않는다.

### 7-4. 지급 문 (`AdGate`, `Economy`에 끼움)

| op | 문을 보는 때 |
|---|---|
| `ad_reward` (free_box·gold·wafers) | 하루 횟수 검사를 지난 뒤, 지급 전 |
| `ad_reward` double_reward | 판·보상 검사를 지난 뒤, `grantAd` 전 (이미 2배면 문 없이 같은 답) |
| `daily_refresh` | 이번 새로 고침이 광고 차례일 때만 (무료 차례·광고 건너뛰기 아님) |

광고 건너뛰기 보유자는 문을 보지 않는다. 지급하면 그 nonce 줄에 `claimed_at`을 적는다 (같은 nonce 두 번 = `AD_USED`).

### 7-5. 방식 (`ads.ssv-mode`, 환경 변수 `ADS_SSV_MODE`) — 호환 규칙

| 방식 | nonce 없음 (옛 앱 ≤ 0.9.0) | nonce 있음, 콜백 아직 | 콜백 있음 | 이미 씀 |
|---|---|---|---|---|
| `off` | 지급 | 지급 (적지 않음) | 지급 | 지급 |
| `log` (**기본**) | 지급 | 지급 + 줄 적음 (나중에 콜백이 와 짝 맞춤 — 콜백 없이 지급한 수를 로그로 본다) | 지급 | `AD_USED` |
| `enforce` | `AD_UNVERIFIED` | `AD_PENDING` (클라이언트가 2초마다 5번 다시) | 지급 | `AD_USED` |

- **호환 규칙**: 지금은 `log`. 운영자 지표(262 앱 버전 분포)에서 0.9.0 이하가 거의 사라지고, 로그에서 "콜백 없이 지급"이 드물 때 `enforce`로 바꾼다. `enforce`에는 `ADS_SSV_AD_UNITS`(출시 광고 단위 id 두 개, 쉼표)가 꼭 있어야 한다 — 비면 서버가 시작하지 않는다.
- 옛 서버 + 새 앱: 옛 서버는 모르는 `nonce` 필드를 무시한다 (MetaOp가 쓰는 필드만 읽음).

### 7-6. 공개 주소

- 컨트롤러 `GET /ads/admob/ssv` (노드 공개 포트, 인증 없음 — 서명이 인증).
- 게이트웨이 Caddyfile에 `handle /ads/admob/ssv { reverse_proxy { import pool } }` (`/iap/apple/notifications`와 같은 식).
- AdMob 콘솔 광고 단위 → "서버 측 확인" URL = `https://api.factoryjamgames.com/ads/admob/ssv`.

## 8. 플레이 기록 이벤트 `ad` (262 §3 표에 더함)

| n | k | k2 | v |
|---|---|---|---|
| `ad` | 자리 (`free_box`·`gold`·`wafers`·`shop_refresh`·`double_reward`) | `rewarded`·`cancelled`·`no_fill`·`failed`·`timeout`·`unavailable`·`skip`(광고 건너뛰기) | 누름부터 끝까지 ms |

**336에서 바뀜:** 까닭을 아는 실패는 k2 `failed_consent`(동의 정보를 못 받음)·`failed_load_<코드>`·`failed_show_<코드>`·`failed_busy` (`AdService.last_detail`).

서버 `PlayEvents.NAMES`·클라이언트 `Telemetry.NAMES`에 `ad`를 더한다. 광고 id·기기 id는 싣지 않는다. 옛 서버는 모르는 이름을 버린다.

## 9. 판단 기록

- **D1 플러그인**: Poing v5.1.0 (§2). 바이너리는 저장소에 넣는다 (내려받기 없음). 올릴 때는 `addons/admob`을 통째로 새 릴리스로 바꾸고 §2 "넣는 것만"을 다시 따른다.
- **D2 광고 단위 하나**: 플랫폼마다 보상형 단위 하나. 자리별 보고가 필요하면 단위를 나누고 `fabdefense/ads/*_rewarded`를 자리별 표로 바꾼다 (다시 볼 수 있음).
- **D3 출시 id가 빈 출시 빌드**: SDK를 넣지 않고 버튼을 "광고 없음"으로 잠근다. 광고 건너뛰기 보유자만 받을 수 있다. 이 상태로 스토어에 내면 안 된다 (§11 체크리스트). 지금은 두 플랫폼 모두 id가 있어 이 상태가 아니다 (§3-1). 비우면 다시 이 상태 — 테스트로 지킨다.
- **D4 디버그 빌드**: 기기에 SDK가 있으면 테스트 광고(구글 테스트 id)로 진짜 흐름, SDK가 없으면 FakeAds.
- **D5 SSV 기본 `log`**: 옛 앱(nonce 없음)과 콜백 지연을 깨지 않으려고. 강제는 §7-5 규칙대로 나중에.
- **D6 ATT 없음**: 262와 같은 방침 (추적 없음). 다시 볼 때: `NSUserTrackingUsageDescription` + ATT 요청을 동의 뒤에, App Store 추적 답 바꿈.
- **D7 아동**: 아동 대상 아님(`FALSE`), 최대 등급 PG.
- **D8 app-ads.txt**: 스토어 개발자 웹사이트를 `https://factoryjamgames.com`으로 바꾸고 `https://factoryjamgames.com/app-ads.txt`에 둔다 (지금 웹사이트 `…github.io/fabfab-privacy/`는 하위 경로라 루트에 둘 수 없음). 파일 원본은 `01_src/store/app-ads.txt`.
- **D9 협동**: 광고는 판 밖(로비)과 판이 끝난 뒤(결과 2배)에만. 판 안 광고 버튼은 만들지 않는다.
- **D10 미리 불러오기**: 앱 시작 때 하나. 데이터·메모리가 조금 들지만 누르자마자 나오게.
- **D11 실패 때 횟수**: 광고를 끝까지 못 보면 횟수를 쓰지 않는다 (지금 그대로 — 서버에 요청하지 않음).

## 10. 스토어·개인정보 (223을 고침)

- 개인정보 처리방침 (`privacy_policy.html`, ko·en·ja): "광고 없음" → Google AdMob 보상형 광고. 구글이 모으는 것 (IP 주소로 대략적 위치, 광고 id(안드로이드 광고 ID·앱 세트 ID), 기기 정보, 광고 상호작용, 진단), 목적 (광고 보여 주기·측정·부정 방지), 앱 시작 때 광고 하나를 미리 불러오므로 광고를 보지 않아도 구글로 갈 수 있음(§9 D10), 우리 서버가 받는 것 (구글이 보내는 SSV 콜백: 계정 id·일회용 번호·광고 단위·거래 id, 30일 보관), EEA 동의·설정의 "광고 개인정보 설정", 국외 이전(미국, Google LLC), 처리 위탁 표에 Google. 시행일 2026-10-03.
- 데이터 보안 답 (`data_safety_answers.md`): 광고 포함 "예", AD_ID "예". 플레이: 기기 또는 기타 ID·대략적 위치·앱 상호작용·진단 — 수집·**공유**(광고·분석·부정 방지), 전송 중 암호화. App Store: 대략적 위치·기기 ID·제품 상호작용·광고 데이터·기타 진단 — 제3자 광고·분석, 사용자와 연결 안 됨(기기 ID는 연결 안 됨), **추적 안 함**.
- 계정 삭제 안내 (`delete_account.html`): 지우는 것에 "광고 확인 기록(30일 보관)" 더함, 구글이 가진 광고 자료는 구글 정책을 따름.
- 플레이 콘솔 안내 (`play_console_guide.md`): 광고 "예", AD_ID 권한 "예 — 광고".
- 스토어 글 (`listing_*.md`): "광고 보상은 지금은 광고를 보지 않고 바로 받아요" 줄을 고침.
- `app-ads.txt` (`01_src/store/app-ads.txt`): `google.com, pub-8624014654298499, DIRECT, f08c47fec0942fa0` — factoryjamgames.com 루트에 올린다.

## 11. 사용자가 할 일 (체크리스트)

1. **AdMob 계정·앱**: 안드로이드·iOS 앱 — **끝남** (2026-10-03, 둘 다 스토어 미등록으로 만듦 → 게시 뒤 AdMob에서 스토어 연결, 파트너 입찰 꺼짐).
2. **광고 단위**: 안드로이드·iOS 보상형 단위 — **끝남**. 배포 뒤 각 단위 → "서버 측 확인" → URL `https://api.factoryjamgames.com/ads/admob/ssv` → "확인" 눌러 200을 봄 — **끝남** (2026-10-03, 운영 로그에 서명 확인된 시험 콜백 3번).
3. **id 넣기** (`01_src/client/project.godot` `[fabdefense]`):
   - 안드로이드 `ads/android_app_id`·`ads/android_rewarded` — **끝남**
   - iOS `ads/ios_app_id`·`ads/ios_rewarded` — **끝남**
   - 서버 `prod.env`: `ADS_SSV_AD_UNITS=ca-app-pub-8624014654298499/1973035488,ca-app-pub-8624014654298499/1749080332,ca-app-pub-8624014654298499/3417385227` (안드로이드 1.0.3~·안드로이드 ~1.0.2·iOS, `prod.env.example`에 넣어 둠, 지금은 `ADS_SSV_MODE=log` — enforce 때 옛 안드로이드 단위는 옛 앱이 거의 없어지면 뺀다)
4. **결제·세금**: AdMob "결제" → 지급 정보·세금 정보(미국 세금 W-8BEN 등), 지급 기준액.
5. **app-ads.txt**: 게시자 id `pub-8624014654298499`를 `01_src/store/app-ads.txt`에 넣어 둠 → `https://factoryjamgames.com/app-ads.txt`로 올림 — **끝남** (2026-10-03: 처리방침 사이트(GitHub Pages)를 이 도메인으로 옮김, `publish_site.sh`가 CNAME·app-ads.txt를 넣음, Cloudflare 루트 A 4개 + `www` CNAME, 모두 DNS only — `www`가 없으면 GitHub 인증서가 안 나온다) → 두 스토어의 개발자 웹사이트를 `https://factoryjamgames.com`으로 (남음).
6. **UMP 메시지**: AdMob "개인정보 보호 및 메시지" → GDPR 메시지 만들기 (앱 두 개, 기본 언어 영어 — GDPR 메시지는 유럽 언어만 고를 수 있다, 처리방침 `https://factoryjamgames.com/privacy/`, 동의/동의 안 함/옵션 관리, "동의 안 함" 모든 나라), 게시 — **끝남** (2026-10-03). (미국 주 법·IDFA 설명 메시지는 만들지 않음.) **2026-11-14 (336 §0·§7):** 11/07에 바꾼 안드로이드 앱 `~4427808433`이 이 메시지에 빠져 UMP가 "no form(s) configured" 오류 → 1.0.3부터 안드로이드 광고 0건. AdMob 앱을 바꾸거나 더하면 **GDPR 메시지에도 그 앱을 넣는다.**
7. **스토어 양식**: 플레이 콘솔 — 광고 포함 "예", 광고 ID 선언 "예", 데이터 보안 다시 제출. App Store Connect — 앱 개인정보 다시 (§10). 처리방침 사이트 올리기 (`publish_site.sh`).
8. **폰에서 테스트 광고**: 디버그 빌드(`build_ios.sh`·`build_android.sh`)는 구글 테스트 id로 "Test Ad" 표시 광고가 나온다. 다섯 자리 모두 끝까지 보기·중간에 닫기, 비행기 모드(불러오기 실패), EEA 동의 창은 VPN 또는 테스트 기기 설정으로. 출시 id를 넣은 뒤 자기 광고를 누르지 않는다 (계정 정지 위험) — 테스트 기기 등록 후 확인.
9. **출시 때 enforce로 (289 §11)**: ① `ADS_SSV_AD_UNITS`에 운영 보상형 단위 id ② 각 단위에 SSV 콜백 URL ③ 로그 방식 기간에 `ad_views` 콜백 짝 비율 확인 (nonce 없는 옛 앱이 거의 없을 때) ④ 모든 노드 `.env` `ADS_SSV_MODE=enforce` ⑤ `deploy/prod.env.example`·`deploy/node/node.env.example`·`DeployFilesTest`를 enforce로. enforce 흐름(콜백 → `ad_views` → `AD_PENDING`/지급/`AD_USED`)은 서버 테스트 `AdSsvEnforceFlowTest`로 확인.

## 12. 테스트

| 무엇 | 어디 |
|---|---|
| `FakeAds` 새 기능·`UnavailableAds`·고르기 규칙 | `test_ads.gd` (새) |
| 내보내기 앱 id — 안드로이드 매니페스트·iOS plist: 디버그 내보내기 = 테스트 앱 id, 출시 = 진짜 앱 id, 안드로이드 Gradle 아님 = 아무것도 없음, 출시 id가 비면 아무것도 안 넣음 | `test_ads.gd` |
| `AdMobAds` 흐름 — 미리 불러오기·기다림·시간 넘김·보상 신호 순서·소리 끄기·nonce 싣기 (가짜 sdk) | `test_ads.gd` |
| `MetaContext` — "볼 수 없음"이면 `show_ad` false, nonce 실음, `AD_PENDING` 다시 보내기, 실패 까닭, `ad` 이벤트 | `test_meta_context.gd` |
| 화면 — 버튼 "광고 없음"·잠김, 로비 기다림 창, 실패 안내 글자 | `test_lobby_screens.gd` 등 |
| 내보내기 프리셋 걸러내기·`fab_ads` 켜짐 | `test_export_presets.gd` |
| 서버 — 서명 확인(만든 EC 키)·키 받기, 형식·허용 단위, 표, 문 세 방식, 계정 삭제, 공개 주소·설정 | `ads/AdMobSsvTest`·`AdViewGateTest`·`AdMobSsvHttpTest` |
| 서버 — Economy 세 op 문(가짜 문)·광고 건너뛰기·MetaOp nonce, 이벤트 `ad`, 게이트웨이 경로·env 예시 | `EconomyTest`, `PlayEventsTest`, `DeployFilesTest` |
| 끝에서 끝 | `e2e_coop.sh` (광고는 헤드리스라 FakeAds) |
| 내보내기 확인 | 안드로이드 `--export-pack` + Gradle 디버그 APK, iOS Xcode 프로젝트 내보내기 + 서명 없는 `xcodebuild` |
