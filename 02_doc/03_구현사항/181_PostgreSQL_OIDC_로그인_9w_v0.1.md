# 구현사항 181 — PostgreSQL 운영 설정과 구글·애플 로그인 연결 (9w) v0.1
> 작성일: 2026-09-27
> 상위 문서:
> - `25_서버` §1 (출시 준비: 소셜 로그인 연결), `29_계정` (게스트 계정·저장소·hello)
> - `37_서버_재화_리플레이검증` (서버 기준 프로필), `17`·`147` (가짜 구현 먼저, 실제 SDK는 콘솔 등록 뒤)
> - `02_요구사항/03_성장_수익화` §9 (서버 저장), `04_화면` §2 (설정)

---

## 0. 개발자 요청

> "우리 db도 사용해야될텐데 … 우리 oauth도 만들어야돼 구글이랑 애플로그인 연동하려면" / "oidc가 나을려나?"
> 제안("PostgreSQL 운영 설정 + 구글·애플 OIDC 로그인 연동")에 "ㅇㅇ 그렇게하자".

- 게스트 계정에 **구글·애플 계정을 붙여** 기기를 바꾸거나 다시 설치해도 진행을 되찾는다.
- 운영 서버는 **PostgreSQL**을 쓴다 (개발은 지금처럼 H2 파일).

## 1. 범위

| 이번 (9w) | 다음 |
|---|---|
| 서버: PostgreSQL 운영 설정(환경 변수), 실제 PostgreSQL로 저장소 테스트 | 실제 서버·DB 만들기 (클라우드 콘솔, 개발자) |
| 서버: 구글·애플 ID 토큰(OIDC) 검증, 계정 연결·계정 바꾸기 요청 | 연결 끊기, 계정 삭제 (스토어 필수 — 출시 전 따로. **240에서 만듦**) |
| 서버: 기기 키 여러 개 (다른 기기가 로그아웃되지 않게) | |
| 클라이언트: `SocialAuth` 인터페이스 + 개발용 가짜, 설정의 계정 줄, 계정 바꾸기 확인 | 실제 네이티브 플러그인 (안드로이드 Credential Manager, iOS AuthenticationServices) — 콘솔 등록 뒤 |

## 2. 방식 — OIDC ID 토큰을 서버가 검증

- 앱이 기기의 로그인 창(구글: Credential Manager "Sign in with Google", 애플: Sign in with Apple)에서 **ID 토큰(JWT)** 을 받아 서버로 보낸다.
- 서버가 제공자의 공개 키(JWKS)로 서명을 검사하고, 아래 값을 확인한다.

| 제공자 | `iss` | JWKS | `aud` |
|---|---|---|---|
| `google` | `https://accounts.google.com` 또는 `accounts.google.com` | `https://www.googleapis.com/oauth2/v3/certs` | 설정 `auth.google-client-ids` 중 하나 (Credential Manager의 서버 클라이언트 id = 웹 클라이언트 id) |
| `apple` | `https://appleid.apple.com` | `https://appleid.apple.com/auth/keys` | 설정 `auth.apple-client-ids` 중 하나 (iOS 번들 id) |

- 공통 검사:
  - 서명 알고리즘은 RS256만 받는다.
  - `exp`가 지나지 않았다 (시계 오차 60초).
  - `sub`는 비지 않았고 255자 이하다.
  - `nonce`가 서버가 이 계정에 준 값과 같다 (§4).
- 계정은 **`(제공자, sub)`** 로만 알아본다. 이메일·이름은 받지도 저장하지도 않는다.
- 공개 키는 가져와서 캐시한다 (nimbus-jose-jwt `JWKSourceBuilder`). 토큰 검사는 Lobby 잠금 밖에서 한다 (네트워크).
- **가짜 토큰 (개발):** `auth.fake-tokens`가 켜져 있으면 `fake:<sub>:<nonce>` 모양의 토큰을 서명 없이 받는다 (결제의 `econ.fake-receipts`와 같은 방식, 37 §3). 운영 설정에서는 끈다.
  - 실제 클라이언트 id가 설정된 제공자는 가짜 토큰을 받지 않는다. 가짜 sub로 진짜 외부 계정을 가로채지 못하게 한다 (최종 리뷰 I1).
- 제공자의 클라이언트 id가 비어 있으면 그 제공자는 꺼져 있다 (`PROVIDER_OFF`). 단, 가짜 토큰이 켜져 있으면 가짜 토큰은 받는다.

## 3. 저장소 (29 §3에 더함)

```sql
-- 연결된 외부 계정. 한 외부 계정은 한 게임 계정에만, 한 게임 계정은 제공자마다 하나만
CREATE TABLE IF NOT EXISTS identities (
  provider VARCHAR(16) NOT NULL, subject VARCHAR(255) NOT NULL,
  account_id VARCHAR(16) NOT NULL, created_at BIGINT NOT NULL,
  PRIMARY KEY (provider, subject));
CREATE UNIQUE INDEX IF NOT EXISTS identities_account ON identities (account_id, provider);

-- 계정의 추가 기기 키 (계정 바꾸기로 들어온 기기). accounts.secret_hash는 처음 기기의 키
CREATE TABLE IF NOT EXISTS account_keys (
  account_id VARCHAR(16) NOT NULL, secret_hash VARCHAR(64) NOT NULL, created_at BIGINT NOT NULL,
  PRIMARY KEY (account_id, secret_hash));
```

- **244에서 더함:** `identities.apple_refresh VARCHAR(1024)` (애플 리프레시 토큰, 계정 삭제 때 폐기 — `ALTER TABLE … ADD COLUMN IF NOT EXISTS`로 옛 DB에도). `link`에 선택 값 `auth_code`(애플 인가 코드, 1024자 이하) — 244 §4.
- `hello` 로그인(29 §4)은 `accounts.secret_hash` **또는** `account_keys`의 어느 키와 맞으면 된다 (상수 시간 비교).
- 기기 키는 계정마다 **최근 10개**만 둔다. 더 들어오면 오래된 것부터 지운다 (그 기기는 다음 접속에 `AUTH_FAILED` → 새 게스트, 29 §5).
- SQL은 H2·PostgreSQL 공통 문법만 쓴다. 테스트가 실제 PostgreSQL(내장 PostgreSQL)에서도 같은 저장소 테스트를 돌린다.

## 4. 프로토콜 (p3 그대로, 메시지 더함)

로그인한 연결만 보낼 수 있다 (없으면 `AUTH_REQUIRED`, hello 전이면 `BAD_REQUEST`).

```
→ {t: "auth", id, op: "status"}
← {t: "auth_result", id, ok: true, linked: ["google", …]}

→ {t: "auth", id, op: "nonce"}
← {t: "auth_result", id, ok: true, nonce: "<64 hex>"}

→ {t: "auth", id, op: "link", provider: "google"|"apple", id_token: "<JWT>"}
← {t: "auth_result", id, ok: true, linked: [...]}
← {t: "auth_result", id, ok: false, code: "LINKED_ELSEWHERE", ticket: "<32 hex>"}
← {t: "auth_result", id, ok: false, code: "PROVIDER_OFF" | "BAD_TOKEN" | "ALREADY_LINKED"}

→ {t: "auth", id, op: "switch", ticket}
← {t: "auth_result", id, ok: true, account_id, secret}
← {t: "auth_result", id, ok: false, code: "BAD_TICKET" | "IN_MATCH"}
```

- **nonce:** 계정마다 하나. 10분 동안 쓸 수 있고, `link` 한 번에 (맞든 틀리든) 없어진다. 새로 받으면 앞의 것은 버린다. 계정에 묶여 있어 로그인 창을 보는 동안 연결이 끊겨도 된다 (ServerMeta는 쉬면 연결을 닫는다).
- **link:**
  1. 토큰 검사 (§2). 실패면 `BAD_TOKEN`.
  2. 그 외부 계정이 이미 이 계정에 붙어 있으면 성공.
  3. 다른 계정에 붙어 있으면 `LINKED_ELSEWHERE`와 **계정 바꾸기 표(ticket)** 를 준다.
  4. 아무 데도 안 붙어 있으면 붙인다. 이 계정에 같은 제공자의 다른 외부 계정이 이미 있으면 `ALREADY_LINKED`.
  5. 동시에 두 기기가 붙이려 하면 DB 제약이 하나만 받는다. 진 쪽은 다시 읽어 3이나 4로 답한다.
- **switch (계정 바꾸기):**
  - 표는 그것을 받은 계정에서만, 10분 동안, 한 번만 쓸 수 있다.
  - 서버가 대상 계정에 **새 기기 키**를 만들어 `account_id`·`secret`으로 돌려준다.
  - 이 연결의 로그인은 곧바로 대상 계정으로 바뀐다 (대기열·방에서 먼저 뺀다).
  - 판 중인 연결은 바꾸지 않는다: `IN_MATCH` (표는 남는다). 나가기 제재와 판 기록이 두 계정으로 갈라지지 않게 한다 (최종 리뷰 I3).
  - 원래 게스트 계정은 지우지 않는다 (다시 쓸 방법은 없다).
  - **252 메모:** 로그아웃(기기만, 서버 요청 없음) 뒤 같은 구글·애플로 다시 로그인하면 이 흐름(새 게스트 → link → `LINKED_ELSEWHERE` → switch)으로 원래 계정에 새 기기 키가 하나 더 생긴다. 로그아웃한 기기의 옛 키는 서버에 남고 10개 규칙(§3)으로 밀려난다.
- nonce와 표는 서버 메모리에만 둔다. 서버를 다시 켜면 사라지고, 앱이 처음부터 다시 한다.
- 값 검사: `provider`는 두 값 중 하나, `id_token`은 8192자 이하, `ticket`은 64자 이하 글자. 틀리면 `BAD_REQUEST`.

## 5. 클라이언트

- **`SocialAuth` (src/net):** 기기 로그인 창을 여는 인터페이스.
  - `providers() -> Array`: 이 기기에서 쓸 수 있는 제공자.
  - `sign_in(provider, nonce, cb)`: `cb(ok, id_token)`.
  - 기본 구현은 제공자가 없다. 실제 플러그인이 없는 출시 빌드에서는 계정 줄이 보이지 않는다.
- **`FakeSocialAuth`:** 디버그 빌드용. `providers()`는 `["google", "apple"]`, 토큰은 `fake:<sub>:<nonce>` (sub 기본 `dev`, 테스트가 바꾼다).
- **`ServerMeta.auth(op, args, cb)`:** meta 요청처럼 대기열로 보내고 `auth_result`를 id로 받는다. 병렬이 아니다.
- **MetaContext:**
  - `can_link()`: 서버 모드이고 제공자가 있다.
  - `linked: Array`, `signal account_changed`.
  - `refresh_account()`: `status`로 `linked`를 채운다.
  - `link_social(provider, cb)`: `nonce` → `SocialAuth.sign_in` → `link`. `cb({ok, code, ticket})`. 로그인 창을 닫으면 `code = "CANCELLED"`.
  - `switch_account(ticket, cb)`: 성공이면 새 계정 정보를 `AccountStore`에 저장하고 프로필·우편·연결 상태를 다시 받는다. `cb(ok)`.
    - 프로필을 싣고 올 요청(`meta`(우편 목록 빼고)·`profile_get`)이 남아 있으면 보내지 않고 실패한다 (`ServerMeta.can_switch`). 그 답이 새 계정을 덮고, 판 결과 보상이 버린 게스트로 가기 때문이다 (최종 리뷰 I2).
- **설정 창 (15 §5):**
  - `can_link()`이면 "계정" 줄에 제공자 버튼을 둔다. iOS는 애플·구글 둘, 안드로이드는 구글 하나 (애플 심사: 다른 소셜 로그인을 넣으면 애플 로그인도 넣는다).
  - 버튼 글: 연결 전 "구글로 연결" / 연결 뒤 "구글 연결됨" (누를 수 없음).
    - 2026-10-13 바뀜 (201 §8): 애플은 연결 전 "Apple로 로그인" (애플 HIG 검은 버튼 `AppleSignInButton`) / 연결 뒤 "Apple 연결됨".
  - 누르면 로비가 `link_social`을 부른다.
    - 성공: 알림 "계정을 연결했어요".
    - `LINKED_ELSEWHERE`: 확인 창 "이 계정에 저장된 진행이 있어요. 그 진행으로 바꿀까요? 지금 기기의 게스트 진행은 사라져요." → 확인이면 `switch_account`, 끝나면 알림 "계정을 바꿨어요".
    - `CANCELLED`: 아무것도 안 한다.
    - 그 밖: 알림 "연결하지 못했어요".

## 6. 운영 설정

- `application-prod.yml` (실행: `SPRING_PROFILES_ACTIVE=prod`):
  - `spring.datasource.url/username/password` ← `DB_URL`, `DB_USER`, `DB_PASSWORD` (예: `jdbc:postgresql://<호스트>:5432/fabdefense`)
  - `auth.fake-tokens: false`, `econ.fake-receipts: false`
- 공통 설정: `auth.google-client-ids: ${AUTH_GOOGLE_CLIENT_IDS:}`, `auth.apple-client-ids: ${AUTH_APPLE_CLIENT_IDS:}` (쉼표로 여럿).
- 비밀값은 환경 변수로만 준다. 저장소에 넣지 않는다.
- PostgreSQL 드라이버는 실행 의존성(`runtimeOnly`)으로 넣는다.
- **로컬 PostgreSQL (추가):** `01_src/server/compose.yaml`(postgres:17, 127.0.0.1만)과 `application-pg.yml`. `docker compose up -d` 뒤 `SPRING_PROFILES_ACTIVE=pg`로 서버를 켜면 개발 설정 그대로 DB만 PostgreSQL이다. 비밀번호는 `PG_PASSWORD`로 바꾼다 (기본값은 로컬 개발용).

## 7. 판단 기록

- **PostgreSQL (MongoDB 아님):** 지금 스키마가 관계형이다. 영수증 한 번만, 외부 계정 하나에 계정 하나, 조건부 프로필 저장이 DB 제약·트랜잭션에 기댄다. SQL은 이미 PostgreSQL과 같이 쓸 수 있게 썼다 (29 §3).
- **클라우드는 정하지 않는다:** 코드는 `DB_URL`만 본다. (**238에서 더함:** 처음에는 서버와 같은 VM의 PostgreSQL 컨테이너 + 매일 백업, 사용자가 늘면 관리형으로 — 238 §1)
  - D7(출시 AWS Lightsail 서울)을 다시 볼 후보: 네이버 클라우드 (Cloud DB for PostgreSQL, 원화·한국어 지원, 도쿄 리전), AWS 서울 (RDS·Aurora PostgreSQL).
  - Aurora는 PostgreSQL 호환판이 있어 MySQL로 바꿀 까닭이 되지 않는다.
  - 구성: 공개 게임 서버 1대 + 비공개 서브넷의 관리형 DB (서버에서만 접속).
- **OIDC ID 토큰 검증 (자체 OAuth 서버 없음):** 구글·애플 둘 다 OIDC ID 토큰을 준다. 서버는 서명·값만 검사하면 되고, 토큰을 받아 오는 OAuth 흐름(리디렉트·클라이언트 비밀)은 필요 없다.
- **구글은 Play 게임즈가 아니라 Credential Manager:** 25 §1은 "Google Play Games"였다. Play 게임즈 v2는 OIDC ID 토큰을 주지 않아(서버 인증 코드 교환 필요) iOS와 같은 방식으로 다룰 수 없다. Credential Manager는 ID 토큰을 바로 준다.
- **계정 바꾸기는 표로:** 충돌 때 다시 로그인 창을 띄우지 않는다. 표는 그 계정에서만 한 번 쓴다.
- **기기 키 여러 개:** 계정 바꾸기가 원래 키를 바꾸면 그 계정을 쓰던 다른 기기가 `AUTH_FAILED` → 새 게스트가 되어 진행이 끊긴 것처럼 보인다.
- **Flyway 미룸:** `CREATE TABLE IF NOT EXISTS`로 표를 더하는 동안은 필요 없다. 기존 열을 바꾸는 첫 변경 때 넣는다.
- **이메일 저장 안 함:** 복구에 필요 없고, 개인정보 처리 범위를 넓히지 않는다 (개인정보 처리방침 그대로).
- **연결 끊기·계정 삭제는 다음:** 계정 삭제는 구글 플레이·애플 모두 요구한다 (계정을 만드는 앱). 출시 전에 따로 한다. (**240에서 만듦:** `auth` `delete`, 설정의 계정 삭제)

## 8. 테스트

- 서버:
  - 저장소: 외부 계정 연결·중복 거부·계정당 제공자 하나, 기기 키·10개 제한 — H2와 **내장 PostgreSQL** 둘 다.
  - 토큰 검사: 테스트가 만든 RSA 키·JWKS로 서명한 토큰. 맞는 토큰, 서명 틀림, iss·aud·exp·nonce 틀림, HS256, 가짜 토큰 켬·끔.
  - Lobby: status·nonce·link(성공·같은 계정·다른 계정 표·ALREADY_LINKED·BAD_TOKEN·nonce 한 번)·switch(새 키로 hello, 원래 키도 되고, 표 한 번·다른 계정 표 거부)·로그인 전 AUTH_REQUIRED·값 검사.
- 클라이언트: ServerMeta `auth` 대기열, MetaContext link·switch(가짜 연결), 설정 창 계정 줄(보임·글·누름), 로비 충돌 확인 → 바꾸기.
- 끝에서 끝: 기존 `e2e_coop.sh` 그대로 통과.
