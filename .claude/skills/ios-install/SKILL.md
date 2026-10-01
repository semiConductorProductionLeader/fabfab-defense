---
name: ios-install
description: 팹팹 디펜스를 연결된 아이폰(또는 아이패드)에 최신 코드로 빌드·설치·실행한다. "아이폰에 설치해줘", "폰에 새 버전 넣어줘", "기기에서 돌려볼래", "iOS 빌드" 같은 요청에 쓴다.
---

# 아이폰 설치

스펙: `02_doc/03_구현사항/17_다국어_안드로이드_v0.1.md` §4-1 (iOS 디버그 IPA), 서버 주소 넣기는 `25` §6.
사용자는 안드로이드 폰이 없다. 실기기 확인은 아이폰 13 mini로 한다 (팀 DSA4DYT4R4, 번들 `com.factoryjam.fabfabdefense`).

## 순서

1. **어느 코드를 넣을지 정한다.** 기본은 `main`. 본 폴더(`/Users/xodn5235/Work/01.realtime_defense`)가 `main`이면 거기서 빌드한다.
   특정 작업 브랜치를 보고 싶다고 하면 그 워크트리의 `01_src/client`에서 돌린다 (새 워크트리면 `--import`는 스크립트가 해 준다).
   다른 세션의 커밋 안 된 변경이 본 폴더에 있으면 그것도 빌드에 들어간다는 점을 알린다.
2. **실행:**
   ```bash
   cd <폴더>/01_src/client && tools/run_ios.sh            # 아이폰, 운영 서버 (wss://api.factoryjamgames.com/ws)
   cd <폴더>/01_src/client && tools/run_ios.sh iPad       # 아이패드
   LOCAL=1 tools/run_ios.sh                              # 맥에서 켠 서버 (ws://<맥 LAN IP>:8080/ws)
   NO_SERVER=1 tools/run_ios.sh                          # 서버 없이 (가짜 매칭)
   SERVER_URL=ws://<ip>:8080/ws tools/run_ios.sh         # 서버 주소 직접
   ```
   - 기기 ID와 (LOCAL=1일 때) 맥 LAN IP(`en0`)는 스크립트가 찾는다. 서버 쪽 변경을 폰에서 보려면 main을 origin에 푸시해 배포된 뒤이거나 LOCAL=1. 빌드 1~2분 → timeout 600000으로 돌린다.
   - LOCAL=1인데 8080에 서버가 없으면 경고만 한다. 서버를 대신 켜거나 끄지 않는다 (사용자·다른 세션의 프로세스일 수 있다).
3. **실패할 때:**
   - 기기를 못 찾음 → USB 연결·잠금 해제·"이 컴퓨터 신뢰"를 사용자에게 부탁한다.
   - 실행만 실패 (설치는 됨) → 폰이 잠겨 있다. 잠금을 풀고 앱을 직접 열라고 한다.
   - 서명 오류 → Xcode 계정 로그인 상태를 사용자에게 확인하게 한다. 인증서·프로필을 대신 지우지 않는다.

## 원격 설치 (TestFlight)

폰이 맥에 연결돼 있지 않으면 (밖에 들고 나감 등) TestFlight로 올린다:
```bash
cd 01_src/client && tools/upload_testflight.sh   # 정식 빌드(운영 서버) → App Store Connect 업로드, 10~30분 뒤 폰 TestFlight 앱에서 설치
```
- App Store Connect API 키(`~/.appstoreconnect/private_keys/AuthKey_Q6775K4M2W.p8`)를 쓴다. 키 파일 내용은 절대 열지 않는다.
- 정식 빌드라 `dev_server.txt`를 읽지 않는다 → 항상 운영 서버. 서버 변경이 있으면 먼저 푸시(배포)한다.
- 앱 스토어에 올리는 외부 작업이다: 사용자가 원할 때만.

## 끝나고

사용자에게 한국어로: 어느 브랜치(커밋)를 넣었는지, 서버 주소, 서버가 켜져 있었는지를 짧게 알린다.
빌드 결과물(`build/`)은 gitignore라 커밋할 것 없다.
