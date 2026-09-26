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
