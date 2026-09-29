---
name: android-build
description: 팹팹 디펜스 안드로이드 빌드 — 플레이스토어용 서명 AAB(릴리스), 기기용·에뮬레이터용 디버그 APK, 에뮬레이터 설치·실행·캡처. "aab 빌드", "스토어 빌드", "안드로이드 빌드", "에뮬레이터에서 돌려봐" 같은 요청에 쓴다.
---

# 안드로이드 빌드

스펙: `02_doc/03_구현사항/17_다국어_안드로이드_v0.1.md` §4 (디버그 APK), `147_스토어_배포_준비_9e_v0.1.md` (릴리스 AAB·서명).
모든 명령은 `01_src/client/`에서 실행한다.

## 지킬 것

- **서명 비밀을 보지 않는다.** `01_src/signing/upload.env`·`upload.keystore`를 cat·read·출력하지 않는다. 스크립트가 환경 변수로만 Godot에 넘긴다.
- 업로드 키는 사용자가 직접 만든다 (`tools/make_upload_key.sh`). 키가 없으면 대신 만들지 말고 사용자에게 `! 01_src/client/tools/make_upload_key.sh` 실행을 안내한다.
- 사용자의 Godot 에디터를 끄지 않는다. 빌드는 헤드리스 Godot를 따로 띄운다.
- 앱 패키지는 `com.factoryjam.fabfabdefense` (세 프리셋 공통, 스토어에 올리면 못 바꾼다). `tests/data/test_export_presets.gd`가 지킨다.
- 원격 저장소가 없다. 푸시 얘기는 하지 않는다.

Godot 경로: `build_release.sh`는 `/Applications/Godot*.app`을 찾는다. `build_android.sh`는 기본값이 `/Applications/Godot.app`이므로 없으면 `GODOT="$(ls -d /Applications/Godot*.app | head -1)/Contents/MacOS/Godot"`를 앞에 붙인다.

## 1. 스토어용 AAB (릴리스)

```bash
tools/build_release.sh          # 현재 버전 코드 그대로
tools/build_release.sh --bump   # 버전 코드 +1 (세 프리셋 모두). 콘솔에 이미 올린 코드면 반드시
```

- 프리셋 `Android Release` (Gradle 빌드, AAB, arm64-v8a + armeabi-v7a).
- 결과: `build/android/fabdefense-<버전이름>-<버전코드>.aab` (약 59MB).
- 끝에 `서명 확인: jar verified …`가 나와야 한다. 자체 서명 인증서 경고는 업로드 키라 정상.
- 안드로이드 빌드 템플릿(`android/build`, gitignore)이 없으면 스크립트가 알아서 설치한다.
- 확인: `unzip -p build/android/<파일>.aab base/manifest/AndroidManifest.xml | strings | grep factoryjam`
- `--bump`는 `export_presets.cfg`를 바꾸므로 커밋한다 (작은 수정 → main에 바로 커밋).
- 버전 이름(`version/name`)을 올릴 때는 세 프리셋 모두 같게 고친다 (테스트가 확인).

## 2. 디버그 APK

```bash
tools/build_android.sh            # 실기기용 → build/android/fabdefense-debug.apk (Vulkan)
tools/build_android.sh emulator   # 에뮬레이터용 → build/android/fabdefense-emulator.apk (GL 호환)
```

에뮬레이터는 Vulkan 화면 출력이 실패하므로 반드시 `emulator` 빌드를 쓴다.

## 3. 에뮬레이터에서 실행·캡처

```bash
~/Library/Android/sdk/platform-tools/adb devices   # emulator-5554 등이 떠 있어야 한다
tools/run_android.sh [캡처 폴더] [APK]              # 설치 → 실행 → 8초 뒤 launch.png
```

- 캡처는 `build/android/captures/launch.png`에 남는다. 사용자에게 보일 때는 SendUserFile로 보낸다.
- 내보낸 APK는 기본으로 운영 서버(`server_url.template`, `wss://api.factoryjamgames.com/ws`)에 붙는다. `SERVER_URL=offline`이면 가짜 매칭(녹화된 동료)으로 협동·튜토리얼·혼자 하기가 된다. 에뮬레이터에서 호스트 서버는 `ws://10.0.2.2:<포트>/ws`. 8080은 사용자의 다른 프로세스가 쓰고 있으니 건드리지 않는다.

## 스토어 자료

- 스크린샷: `tools/store_screens.sh [ko en ja]` → `01_src/store/screens/<lang>/` (1080×1920 5장).
- 검사: `python3 tools/check_store.py` (글자 수·그림 규격).
- 콘솔 입력 순서: `01_src/store/play_console_guide.md`.
- 소개 페이지·개인정보처리방침(GitHub Pages): `tools/publish_site.sh` (`--dry-run`은 올리지 않고 폴더만). 방침 주소 `…github.io/fabfab-privacy/privacy/`.

## 끝나고

- 테스트: `01_src/client/run_tests.sh` ("Parse Error"·"Failing" 확인).
- 사용자에게 한국어로 결과 파일 경로·버전·서명 확인 결과를 알린다.
