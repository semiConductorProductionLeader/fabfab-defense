# 구현사항 276 — 11q: 관리형 PostgreSQL로 바꿀 준비 (노드 4GB 바꾸기 포함) v0.1
> 작성일: 2026-10-03
> 상위 문서:
> - `01_배경` D7 (호스팅: 출시는 Lightsail 서울, 노드 4GB + 관리형 PostgreSQL)
> - `238_서버_배포_준비_10y` §6 (백업)·§12·§13 (DB 분리, `local-db` 프로필, Lightsail 관리형 `sslmode=require`)
> - `248_게이트웨이_노드_CICD_11d` §2-3 (DB)·§4-5 (드레인)·§8-2 (`rollout.sh`)·§10 (배포 파일)
> - `250_여러_노드_공유_상태_11e` (노드 둘이 겹치는 동안의 한계)
> - `181_PostgreSQL_OIDC_로그인_9w` §6 (`DB_URL`·`DB_USER`·`DB_PASSWORD`)
>
> 범위: 지금 운영(게이트웨이 1 + 노드 `n1` 2GB, DB는 노드 안 컨테이너)을 **출시 구성(노드 4GB + Lightsail 관리형 PostgreSQL)** 으로 바꾸는 스크립트·안내. 개발자가 콘솔에서 DB와 4GB 인스턴스만 만들면 나머지는 안내대로 따라 하면 되게 한다. 실제 서버·클라우드는 이 단계에서 건드리지 않는다.

---

## 0. 개발자 요청·결정
- 출시 전 "관리형 PostgreSQL로 이전 준비". 콘솔에서 만드는 것(관리형 DB·4GB 인스턴스)만 개발자가 하고, 나머지는 문서·스크립트대로.
- **출시 전이라 데이터 이전 안 함 (사용자 결정 2026-10-03), 출시 뒤 옮길 일이 생기면 그때 이전 절차를 따로 쓴다.**
  - 관리형 DB는 **빈 DB로 시작**한다. 표는 서버가 켜질 때 만든다 (§1).
  - 따라서 기기는 바꾼 뒤 **새 게스트**가 된다 (테스터의 진행·재화·로그인 연결이 처음부터). 지금 운영 DB에는 테스터·봇 데이터뿐이다.
  - 옛 컨테이너 DB 볼륨은 바로 지우지 않고 한동안 둔다 (§3-5) — 되돌리기와 "혹시 필요한 기록"용.
  - 처음에는 덤프·복원·행 수 비교로 옮기는 스크립트를 만들어 리허설(17·16)까지 통과했으나, 이 결정으로 뺐다 (277 결과에 기록). 출시 뒤 이전 절차를 쓸 때 참고.

## 1. 지금 확인한 것 (코드는 이미 됨)
- 서버는 `DB_URL`·`DB_USER`·`DB_PASSWORD`만 본다 (`application-prod.yml`, 181 §6). 주소·포트·DB 이름·`sslmode`는 모두 `DB_URL` 안: `jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require`. PostgreSQL JDBC 드라이버는 이미 실행 의존성. **서버 코드는 바꾸지 않는다.**
- **스키마는 서버가 켜질 때 만든다:** 마이그레이션 도구(Flyway 등)는 없고, 저장소 빈의 생성자(`JdbcAccountStore`·`JdbcClusterStore`·`AdViewStore`·`PlayEventStore`)가 `CREATE TABLE IF NOT EXISTS`·`CREATE INDEX IF NOT EXISTS`·`ALTER TABLE … ADD COLUMN IF NOT EXISTS`를 차례로 실행한다. 빈 DB면 표 18개(280 쿠폰 뒤로는 20개 — `coupons`·`coupon_redemptions`, `switch_db_check.sh`도 20)(`accounts`·`profiles`·`purchases`·`mails`·`identities`·`account_keys`·`match_audits`·`match_queue`·`cluster_nodes` 등)가 생기고, 이미 있으면 그대로 쓴다. 실패하면 서버가 뜨지 않아 `/readyz`가 200이 되지 않는다.
  - 그래서 새 DB에 필요한 것은 **붙는 사용자가 `public` 스키마에 표를 만들 수 있는 것**뿐이다. Lightsail 마스터 사용자로 마스터 DB(`fabdefense`, 그 사용자가 소유자)에 붙으면 된다 (PostgreSQL 15부터 `public`의 CREATE는 DB 소유자만 — 소유자이므로 됨). 스크립트가 미리 `has_schema_privilege`로 본다.
  - 리허설(§6)에서 슈퍼유저가 아닌 소유자 사용자 + 빈 DB로 서버가 표 18개를 만들고 뜨는 것을 17·16 둘 다 확인.
- 노드 compose: `db`는 `local-db` 프로필에만, `server`는 `db`에 `required: false` (238 §12). `.env`의 `COMPOSE_PROFILES=local-db` 줄을 지우면 `db`를 띄우지 않고 기다리지도 않는다.
- 판단 — 주소를 `DB_HOST`·`DB_PORT`·`DB_NAME`·`DB_SSLMODE`로 나누지 않는다: 한 값(`DB_URL`)이면 노드마다 같은 줄을 붙여 넣으면 되고, 이미 운영 중인 `.env`와 서버 설정을 바꾸지 않아도 된다. 스크립트는 `DB_URL`을 읽어 나눈다.

## 2. TLS (판단 기록)
- **기본은 `sslmode=require`** (238 §13 그대로): 연결은 암호화되고, 인증서는 검증하지 않는다. PostgreSQL JDBC는 `require`에서 인증서를 보지 않는다 (`verify-ca`·`verify-full`만 본다).
  - 까닭: DB는 **공개 모드 끔** — 같은 계정·같은 리전의 Lightsail 사설망에서만 닿는다. 중간자 공격은 AWS 안쪽이 뚫려야 가능하다. 인증서 파일을 노드마다 두고 갱신을 챙기는 일(잘못되면 모든 노드가 DB에 못 붙음)보다 득이 작다.
- **선택 — `verify-full`** (더 단단히): Lightsail DB 인증서는 RDS CA로 서명되고 CN이 엔드포인트다. 노드 `secrets/`에 RDS 묶음을 두고 `DB_URL` 끝을 `?sslmode=verify-full&sslrootcert=/run/secrets/rds-global-bundle.pem`로 하면 서버(컨테이너의 `/run/secrets`)와 스크립트의 psql(같은 폴더를 같은 경로로 붙임)이 같은 값으로 검증한다.
  - 묶음: `curl -fsSo secrets/rds-global-bundle.pem https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem` (`chmod 644`).
  - `switch_db.sh check`가 이 값으로 붙어 보면 검증까지 확인된다. 처음에는 `require`로 하고, 바꾼 뒤 옮겨 가는 것을 권한다 (바꿀 때는 `.env` 한 줄 → 배포).
- 스크립트는 `sslmode`가 `require`·`verify-ca`·`verify-full`이 아니면 멈춘다 (관리형 DB로 평문 연결 금지). 붙은 뒤 `pg_stat_ssl`로 이 연결이 실제로 TLS인지 본다.

## 3. 노드를 관리형 DB로 바꾸기 — `01_src/deploy/switch_db.sh` (노드 폴더 `~/fab/node`에서)
### 3-1. 입력
- 개발자가 노드 `.env`에 **직접** 세 줄을 더한다 (비밀번호가 다른 곳을 지나지 않게):
  ```
  NEW_DB_URL=jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require
  NEW_DB_USER=fab
  NEW_DB_PASSWORD=<콘솔에서 정한 비밀번호>
  ```
- 선택 환경 변수: `DRAIN_TIMEOUT`(판이 끝나길 기다리는 최대 초, 기본 3600)·`DRAIN_GRACE`(기본 20)·`READY_TIMEOUT`(기본 180)·`PG_NET`(psql 컨테이너의 도커 네트워크, 기본 `bridge`)·`PG_CLIENT_IMAGE`(기본 `postgres:17-alpine`)·`DOMAIN`(있으면 끝에 `https://<DOMAIN>/healthz`).
- 손으로 해도 같다 (스크립트는 실수를 막는 검사와 되돌리기를 더할 뿐): `.env`에서 `COMPOSE_PROFILES=local-db` 줄을 지우고 `DB_*` 세 줄을 새 값으로 → `./drain.sh POST`, 판이 끝나길 기다림 → `docker compose up -d --force-recreate server` → `/readyz`·`/healthz`.

### 3-2. 명령
| 명령 | 하는 일 |
|---|---|
| `check` (= `run --dry-run`) | **아무것도 바꾸지 않는다.** `.env` 값 모양(지금 `DB_URL`이 `db` 컨테이너인지, `COMPOSE_PROFILES`가 비었거나 `local-db`인지, `NEW_DB_*` 셋), 새 DB에 TLS로 붙음(`pg_stat_ssl`), 새 DB 버전(15 이상), `public`에 표 만들기 권한, 새 DB가 비었나(표가 있으면 "그대로 씀")를 보인다 |
| `run [--yes] [--no-drain]` | §3-3 |
| `rollback [--yes] [--no-drain]` | §3-4 |
- 비밀번호는 출력하지 않는다 ("설정됨"만). psql에는 `PGPASSWORD` 환경 변수로만 넘긴다 (`docker run -e PGPASSWORD` — 값이 명령줄에 없다). `set -x`를 쓰지 않는다. 비밀번호에 `$`가 있으면 멈춘다 (compose가 `.env`의 `$`를 바꿔 읽는다).
- psql은 노드에 깔지 않고 일회용 컨테이너(`PG_CLIENT_IMAGE`)로 쓴다. 노드 폴더의 `secrets/`를 `/run/secrets`로 붙인다 (`verify-full`의 `sslrootcert` 경로가 서버와 같게).
- `DB_URL`은 `jdbc:`를 떼면 libpq 주소(`postgresql://호스트:포트/DB?sslmode=…`)다. 물음표 뒤는 `sslmode`·`sslrootcert`만 받는다 (그 밖은 JDBC 전용일 수 있어 멈춤).

### 3-3. `run` 순서
1. `check`의 검사를 모두 한다. 하나라도 틀리면 멈춘다 (아무것도 안 바뀜).
2. 확인: 터미널에서 `switch`를 쳐야 넘어간다 (`--yes`면 넘어감).
3. **드레인** (`drain.sh POST`): 새 판을 안 받고 `matches`·`open_results`·`rooms`가 0이 될 때까지 (`rollout.sh`와 같은 셈, 최대 `DRAIN_TIMEOUT`). 판 중인 손님의 보상이 옛 DB에 다 쓰인 뒤 바꾼다. 끊기면(Ctrl-C·SSH 끊김) 드레인을 풀고 끝난다. 드레인이 없는 옛 서버면 `--no-drain`.
4. **`.env` 바꾸기:** 지금 `.env`를 `.env.before-switch-<시각>`(권한 600)으로 두고, `COMPOSE_PROFILES` 줄을 지우고, `DB_URL`·`DB_USER`·`DB_PASSWORD`를 `NEW_DB_*` 값으로, `NEW_DB_*` 줄은 지운다.
5. **다시 켬:** `docker compose up -d --force-recreate server` → 노드 안 `/readyz` 200 (서버가 빈 DB에 표를 만들고 뜸, 최대 `READY_TIMEOUT`) → 새 DB의 `pg_stat_activity`에 서버 연결(JDBC)이 있는지 → `accounts`·`profiles` 표가 생겼는지 → (`DOMAIN`이 있으면) `https://<DOMAIN>/healthz` ok.
   - 5에서 안 되면 **저절로 되돌린다:** `.env`를 되살리고 서버를 옛 DB로 다시 켠다.
6. `db` 컨테이너와 볼륨은 **그대로 둔다** (`.env`에 프로필이 없어도 이미 떠 있는 컨테이너는 compose가 멈추지 않는다). 다음 할 일(백업·되돌리기·옛 DB 치우기)을 보인다.
- 멈추는 시간: 드레인 기다림(판이 없으면 `DRAIN_GRACE`)을 빼면 서버를 다시 만드는 몇십 초. 그동안 앱은 연결이 끊겼다가 다시 붙고, 새 DB에서 새 게스트가 된다.
- 새 DB에 표가 이미 있으면(전에 `run` 했다가 되돌린 경우 등) 그대로 쓴다 — 서버의 `IF NOT EXISTS`와 같다.

### 3-4. `rollback`
- 가장 최근 `.env.before-switch-*`를 되살려 **옛 컨테이너 DB로** 돌아간다: 확인(`rollback` 치기) → 드레인 → `.env` 되살림(지금 `.env`는 `.env.after-switch-<시각>`로 둠) → `docker compose up -d db`(꺼져 있으면 켬) → 서버 다시 만듦 → `/readyz` → 옛 DB에 서버 연결.
- **잃는 것:** 바꾼 뒤 새 DB에 쓰인 것(새 계정·판 보상·결제)은 옛 DB에 없다. 그래서 되돌리기는 **바꾼 직후 문제가 보일 때** 쓴다. 새 DB는 그대로 남으므로 고친 뒤 다시 `run`하면 그 데이터로 이어진다.

### 3-5. 옛 컨테이너 DB 치우기 (바로 하지 않음)
- 바꾼 뒤 **한동안(권장 2주, 적어도 노드를 4GB로 바꿀 때까지)** `db` 컨테이너와 볼륨(`node_pgdata`)을 둔다. 되돌리기에 쓰고, 테스터 기록이 혹시 필요할 때 본다.
- 치울 때: 마지막으로 옛 DB를 덤프해 맥으로 받아 둔다 (`docker compose --profile local-db exec -T db pg_dump -U fab -d fabdefense -Fc > backups/old-container-db.dump`) → `docker compose --profile local-db stop db && docker compose --profile local-db rm -f db` → 며칠 뒤 문제가 없으면 `docker volume rm node_pgdata` (지우면 되돌릴 수 없다). 노드 `n1`을 통째로 지우는 경우(§5)는 인스턴스와 함께 사라지므로 덤프만 받는다.

## 4. 백업 — `backup.sh`
- **어느 DB를 백업할지 `DB_URL`로 정한다:** 호스트가 `db`면 컨테이너(238 §6 그대로), 아니면 관리형. 바꾼 뒤에도 `db` 컨테이너가 살아 있으므로(§3-5) "컨테이너가 있나"로 고르면 옛 DB를 백업하게 된다 — 바꾼다.
- **관리형도 하루 한 번 덤프한다** (전: "관리형은 자동 백업"이라 하고 끝남). 판단: Lightsail 자동 백업(7일·시점 복구)은 **DB를 지우면 같이 지워진다**. 노드 디스크(그리고 가끔 맥)에 논리 덤프가 따로 있으면 DB를 잘못 지우거나 계정 문제가 생겨도 되살릴 수 있다. 데이터가 작아 몇 초다.
  - `docker run --rm -e PGPASSWORD postgres:17-alpine pg_dump` (`PG_CLIENT_IMAGE`로 바꿈). 먼저 서버 메이저를 보고 **클라이언트보다 높으면 멈춘다** (pg_dump는 서버보다 낮으면 안 된다).
  - 노드가 여럿이면 **한 노드의 cron만** (같은 DB).
- 콘솔에서 확인할 것 (§7): 자동 백업 켜짐(기본), 시점 복구 창, 큰 바꿈 전 **수동 스냅샷**(지울 때까지 남음, GB·월 $0.05), DB를 지울 때 "마지막 스냅샷" 고르기.
- 되살리기: 콘솔의 시점 복구(새 DB가 생김 → `DB_URL`을 그것으로), 또는 빈 DB에 `pg_restore --no-owner --no-acl`.

## 5. 노드 2GB → 4GB (`README` §9)
- **순서: 먼저 DB를 바꾸고(§3, 지금 `n1`에서), 그다음 노드를 바꾼다.** 판단: 새 노드가 처음부터 관리형 DB를 쓰면 옛 노드와 새 노드가 같은 DB를 보며 겹쳐 돌 수 있다 → 노드 바꾸기는 멈춤 없이 248 "노드 더하기" 흐름 그대로. 컨테이너 DB로는 두 노드가 같은 DB를 볼 수 없다 (248 §2-3).
- 흐름: 새 인스턴스 `fab-n2`(4GB) → 248 노드 준비 (`NODE_ID=n2`, `DB_*`는 `n1`과 같은 관리형 값, `COMPOSE_PROFILES` 없음, `secrets/` 복사) → `DEPLOY_NODES="n1=… n2=…"` → 배포(게이트웨이 노드 목록 다시 읽음 + n2 첫 배포) → n2 확인 → **n1 빼기:** `n1` 드레인 → 판이 끝나길 기다림 → `DEPLOY_NODES="n2=…"`로 줄여 배포(게이트웨이에서 n1이 빠짐) → n1 서버·db 멈춤 → 며칠 뒤 옛 컨테이너 DB 덤프(§3-5)를 맥으로 받고 스냅샷 하나 남기고 인스턴스 지움.
  - 판단 — 새 노드 이름 `n2` (`n1`을 다시 쓰지 않음): 두 노드가 겹치는 동안 이름이 달라야 게이트웨이가 가른다. 이름은 뜻이 없다. 앱의 기억된 노드(`n1`)는 248 §7-3 규칙으로 잊히고 `/ws`로 간다.
  - 겹치는 동안(드레인 시간, 최대 약 1시간)은 250의 한계(계정 잠금이 노드마다, 다른 노드 연결 로그아웃 안 됨 등)가 잠깐 있다. n1은 드레인 중이라 새 판·새 연결이 거의 n2로 가서 겹침이 작다. 잃는 쓰기는 없다 (250 §1).
  - 구글 무효 구매 조회는 노드 하나만 (250 §3-1): n2는 처음부터 켜고(n1을 곧 뺄 것이므로), 겹치는 동안 두 노드가 같은 구매를 회수하려 해도 `revoked_at IS NULL` 조건부 저장이라 한 번만 된다.
  - `admin.sh`의 `fab-n1` SSH 설정 → `fab-n2`로, 백업 cron은 n2로 옮긴다.

## 6. 맥 리허설 — `01_src/deploy/switch_db_check.sh` (도커 필요)
- 운영 노드와 같은 `node/compose.yaml`·`drain.sh`·`backup.sh`·`switch_db.sh`를 임시 노드 폴더에 두고(호스트 포트는 `127.0.0.1:<빈 포트>`만 — 8080 안 씀), "관리형 DB" 대신 **TLS를 켠 빈 PostgreSQL 컨테이너**(`postgres:<판>`, 데비안 이미지의 자가 서명 인증서, 마스터 사용자는 슈퍼유저가 아닌 `fab`, DB `fabdefense` 소유)를 둔다.
- 확인 (판마다 `TARGET_PG`, 기본 `17 16` 둘 다):
  1. 노드가 `local-db`로 뜸 → 릴레이 봇 2판으로 옛 DB에 데이터를 만든다.
  2. `sslmode` 없는 `NEW_DB_URL`이면 `check`가 멈춘다.
  3. `check` 통과, TLS·권한 확인, `.env` 그대로, 새 DB 비어 있음.
  4. `run --yes`: `.env` 바뀜(`COMPOSE_PROFILES`·`NEW_DB_*` 없음, `DB_URL` = 새 값, 권한 600, `.env.before-switch-*` 남음) → `/readyz` 200 → **서버가 빈 DB에 표 18개를 만듦**, 계정 0 (옮기지 않음) → 서버 연결이 모두 TLS.
  5. 바꾼 뒤 봇 1판 → 새 DB의 계정이 2, 옛 DB는 그대로 (서버가 정말 새 DB를 씀).
  6. `backup.sh` → 관리형을 고름(`db` 컨테이너가 살아 있어도), 덤프가 `pg_restore -l`로 읽힌다.
  7. `rollback --yes` → 옛 DB로 `/readyz` 200, 옛 DB에 서버 연결.
  8. 다시 `run --yes` (새 DB에 표가 있음) → 그대로 써서 뜨고, 새 DB의 계정 2 그대로.
  9. 출력 어디에도 비밀번호·관리 토큰이 없다.
- 끝나면(오류여도) 컨테이너·볼륨·네트워크·이미지를 지운다.
- CI에서는 돌리지 않는다 (이미지 빌드가 길다).

## 7. 개발자가 콘솔에서 할 일 (README §8-1)
1. **관리형 DB 만들기:** Lightsail → 데이터베이스 → 서울(`ap-northeast-2`), PostgreSQL **가장 높은 메이저(17이 있으면 17, 없으면 16)**, Standard 가장 작은 것($15), 이름 `fab-db`, 마스터 사용자 `fab`, 마스터 DB 이름 `fabdefense`, 비밀번호는 직접(`openssl rand -hex 20` — Lightsail은 `/`·`"`·`@`·공백을 못 쓰고, compose는 `$`를 바꿔 읽는다. 노드 `.env`에만 적는다), **공개 모드 끔**(기본).
2. 만든 뒤 엔드포인트를 적는다. 자동 백업이 켜져 있는지, 유지 관리 창(새벽, 예: 한국 04:00~04:30 = UTC 19:00~19:30)을 본다.
3. 바꾸기 전 수동 스냅샷은 필요 없다 (빈 DB). 바꾼 뒤 하루쯤 지나 하나 찍어 둔다.
4. 노드를 바꿀 때 **4GB 인스턴스** (`fab-n2`, 서울, Ubuntu 24.04, $24).
5. 끝난 뒤 옛 `fab-n1` 지우기 (스냅샷 하나 남김) — 개발자가 정한다.

## 8. 이 단계에서 하지 않는 것
- 옛 컨테이너 DB의 데이터를 관리형으로 옮기기 (§0 결정). 출시 뒤 필요하면 그때 따로 쓴다.
- 실제 DB·인스턴스 만들기, 노드에 SSH로 들어가 바꾸기 (개발자가 정한 때에 안내대로).
- 250의 여러 노드 공유 상태 고치기 (노드를 오래 둘로 둘 때 — 이 단계는 겹침이 잠깐이다).
- 서버 코드 바꾸기 (§1).

## 9. 테스트
- 서버 `DeployFilesTest`에 더함: `switch_db.sh`·`switch_db_check.sh`가 실행 파일, `set -x` 없음, `PGPASSWORD`를 명령줄 값으로 넘기지 않음(`-e PGPASSWORD`만), 로그 줄에 비밀번호 변수 없음, `sslmode` 검사·`pg_stat_ssl`·`has_schema_privilege`·덫·`.env.before-switch-`·표 생성 확인이 있음, `rollout.sh`가 노드 폴더에 `switch_db.sh`를 올림, `backup.sh`가 `DB_URL`로 고름, `node.env.example`에 `NEW_DB_*` 안내와 `sslmode=require`.
- `bash -n`·`shellcheck` (새·바꾼 스크립트).
- `switch_db_check.sh` 통과 (§6).
