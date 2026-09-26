# 구현계획 182 — 9w단계 PostgreSQL 운영 설정과 구글·애플 로그인 연결 v0.1
> 작성일: 2026-09-27
> 스펙: `181_PostgreSQL_OIDC_로그인_9w` (상위: 25 §1, 29, 37, 요구사항 03 §9·04 §2)
> 브랜치: `feat/oidc-login`

---

## 작업

1. **의존성:** `nimbus-jose-jwt`(구현), `postgresql`(실행), `embedded-postgres`(테스트).
2. **저장소:** `identities`·`account_keys` 표, `AccountStore` 메서드(메모리·JDBC). H2와 내장 PostgreSQL에서 같은 테스트. 테스트 먼저.
3. **Accounts:** 기기 키로도 `verify`, `addDeviceKey`(10개 제한). 테스트 먼저.
4. **토큰 검사:** `auth/IdTokenVerifier`, `auth/OidcVerifier`(nimbus, 가짜 토큰), `auth/AuthProperties`. 로컬 RSA·JWKS 테스트 먼저.
5. **SocialLogin + Lobby:** nonce·표(메모리), `auth` 메시지 status·nonce·link·switch. LobbyTest 먼저.
6. **운영 설정:** `application.yml`의 `auth.*`, `application-prod.yml`.
7. **클라이언트:** `SocialAuth`·`FakeSocialAuth`, `ServerMeta.auth`, MetaContext, 설정 계정 줄, 로비 확인·알림, 글자. 테스트 먼저.
8. **마무리:**
   - 클라이언트, 서버(`--rerun`), 끝에서 끝 테스트.
   - opus 최종 리뷰와 고침.
   - `00_문서목록`, 요구사항 04 §2, 29·25 문구.
   - main 병합 (main이 움직였는지 먼저 본다).

## 판단 기록

- 스펙 181 §7의 판단을 따른다.
- **내장 PostgreSQL:** Docker가 없어 zonky `embedded-postgres`로 실제 PostgreSQL 14에서 저장소 테스트를 돌린다. 이 맥(arm64) 바이너리를 더했다.
- **nimbus에 불변 Set을 넘기지 않는다:** `DefaultJWTClaimsVerifier`가 `contains(null)`을 불러 `Set.of`는 NPE가 난다. `HashSet`으로 넘긴다.
- **auth 요청은 병렬이 아니다:** 로그인 창은 요청 사이(nonce 답 뒤)에 열리므로 대기열을 막지 않는다.
- **계정 줄이 있을 때만 설정 창을 키운다:** 로컬 모드·출시 빌드(플러그인 없음)는 원래 배치 그대로다.

## 최종 리뷰

opus 새 에이전트가 브랜치 전체를 봤다. Critical 없음, Important 3.

- **I1 (고침):** 가짜 토큰이 켜진 서버에 실제 클라이언트 id도 있으면 `fake:<남의 sub>:<내 nonce>`로 남의 계정을 가져올 수 있었다.
  - 실제 설정이 있는 제공자는 가짜 토큰을 받지 않는다.
  - 테스트: `OidcVerifierTest.fakeTokensRefusedForConfiguredProvider`.
- **I2 (고침):** 판 결과(`match_result`, 병렬)를 기다리는 동안 계정을 바꾸면 보상이 버린 게스트로 가고, 옛 계정 프로필이 새 계정 화면을 덮었다. 남은 `profile_get`도 같다 (다시 받기가 그것에 합쳐진다).
  - `ServerMeta.can_switch()`가 거짓이면 바꾸지 않고 실패한다.
  - 테스트: `test_server_meta.test_can_switch_only_without_profile_requests`, `test_meta_context.test_switch_refused_while_requests_pending`.
- **I3 (고침):** 판 중에 바꾸면 나가기 제재는 새 계정, 판 기록은 옛 계정으로 갈라졌다.
  - 서버가 `IN_MATCH`로 거절한다.
  - 테스트: `LobbyAuthTest.switchRefusedInMatch`.

미룬 Minor:

- M1: 내장 PostgreSQL 바이너리가 맥 arm64만이라 리눅스 CI·인텔 맥에서는 그 테스트가 실패한다. CI를 붙일 때 linux-amd64를 더한다.
- M2: switch 답이 끊겨 못 받으면 표는 쓰였고 키 하나가 남는다. 다시 연결하면 되고, 남은 키는 10개 한도에서 밀려난다.
- M3: 연결 버튼을 빨리 두 번 누르면 첫 nonce가 덮여 첫 시도가 BAD_TOKEN. 연결 중 버튼을 막는다.
- M4: 바꾼 직후 다시 받기 전까지 `linked`·`mails`가 옛 계정 값이다. 열려 있던 매칭 연결은 다시 붙을 때까지 옛 계정이다.
- M5: 시간이 지난 뒤 온 switch 답은 계정 정보는 저장하지만 프로필을 다시 받지 않는다.
- M6: 시계가 뒤로 가면 새 기기 키가 가장 오래된 것으로 정렬돼 바로 지워질 수 있다.
- M7: 공개 키 서버 장애도 `BAD_TOKEN`, DB 예외는 `auth` 밖으로 나간다 (연결 오류로 끝난다).
- M8: nonce 받기마다 만료 정리가 맵 전체를 돈다.
- M9: 원래 게스트에 다른 제공자가 붙어 있었으면 그 제공자로 그 게스트에 다시 들어갈 수 있다 (스펙 문구 "다시 쓸 방법은 없다"의 예외).
- 판단 안 함 (실제 플러그인 때): 애플·일부 구글 흐름은 nonce의 SHA-256을 토큰에 싣는다. 플러그인을 붙일 때 서버 비교를 맞춘다.
