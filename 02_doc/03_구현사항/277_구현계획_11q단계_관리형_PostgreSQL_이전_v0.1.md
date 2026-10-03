# 구현사항 277 — 구현 계획 11q단계 (관리형 PostgreSQL 이전 준비) v0.1
> 작성일: 2026-10-03
> 상위 문서: `276_관리형_PostgreSQL_이전_11q`
> 가지: 워크트리 가지 (병합은 개발자)

---

## 범위 바뀜 (진행 중, 사용자 결정 2026-10-03)
- 처음 계획: 컨테이너 DB 데이터를 덤프·복원으로 옮기는 `migrate_db.sh`(행 수·시퀀스 비교) + 리허설 `migrate_check.sh`.
- 바뀜: **출시 전이라 데이터 이전 안 함** — 관리형 DB는 빈 DB로 시작, 표는 서버가 켜질 때 만든다 (276 §0). 출시 뒤 옮길 일이 생기면 그때 이전 절차를 따로 쓴다.
- 그래서 `migrate_db.sh`·`migrate_check.sh`는 지우고 `switch_db.sh`(노드를 관리형으로 바꾸기·되돌리기)·`switch_db_check.sh`(빈 TLS PostgreSQL로 서버가 뜨는지)로 줄였다. 옛 컨테이너 DB 볼륨은 한동안 두고 치운다 (276 §3-5).
- 지운 이전 스크립트도 지우기 전 리허설은 통과했다 (PostgreSQL 17·16 대상: 덤프 → 한 트랜잭션 복원(`--no-owner --no-acl`) → 행 수·시퀀스 같음 → 바꾸기·되돌리기·백업, 출력에 비밀번호 없음). 17 덤프를 16에 넣으려면 `SET transaction_timeout` 줄을 빼야 했다. 출시 뒤 이전 절차를 쓸 때 참고 (이 가지의 커밋에는 없다).

## 작업
1. `01_src/deploy/switch_db.sh` — `check`·`run`·`rollback` (276 §3).
2. `backup.sh` — `DB_URL`로 컨테이너·관리형 고르기, 관리형은 일회용 `postgres` 컨테이너의 `pg_dump` (276 §4).
3. `rollout.sh` — 노드 폴더에 `switch_db.sh`도 올린다.
4. `node/node.env.example` — `NEW_DB_*` 안내, `sslmode` 설명·`verify-full` 선택, 비밀번호는 `openssl rand -hex 20`.
5. `switch_db_check.sh` + `switch-check/node.override.yaml` — 맥 리허설 (276 §6).
6. `README.md` — §0 리허설 줄, §1-3 DB 줄, §4 노드 더하기 1번을 §8로, §7 백업, **§8 관리형 DB로 바꾸기**, **§9 노드 2GB → 4GB**.
7. `DeployFilesTest` 검사 (276 §9) → `./gradlew test`.
8. 문서: 238 §13·248 §2-3·배경 D7에 "276에서 더함", 문서 목록 276·277.

## 판단 기록
- 서버 코드는 바꾸지 않는다 — `DB_URL` 하나로 이미 되고, 스키마는 저장소 생성자의 `CREATE TABLE IF NOT EXISTS`로 빈 DB에도 만들어진다 (276 §1).
- TLS 기본 `require`, `verify-full`은 선택 (276 §2).
- Lightsail이 PostgreSQL 17을 아직 안 줄 수 있다. 빈 DB라 버전 맞추기 문제는 없고(서버 JDBC는 둘 다 됨), 리허설을 17·16 둘 다로 한다. `backup.sh`는 서버 메이저가 `pg_dump`보다 높으면 멈춘다.
- `switch_db.sh`의 새 DB 검사: TLS(`pg_stat_ssl`), 버전 15 이상, `public` CREATE 권한 — 빈 DB에서 서버가 뜨는 데 필요한 것만.
- 바꾼 뒤 확인은 `/readyz` + 새 DB의 JDBC 연결 + `accounts`·`profiles` 표가 생겼나. 안 되면 덫이 `.env`를 되살려 옛 DB로.
- 새 DB에 표가 이미 있으면(되돌린 뒤 다시 `run`) 그대로 쓴다 — 멈추지 않는다.
- DB 먼저, 노드는 그다음 (276 §5). 새 노드 이름 `n2`.
- 옛 볼륨은 권장 2주 두고 마지막 덤프를 받은 뒤 지운다 (지우는 것은 개발자).
- 8080은 건드리지 않는다: 리허설은 빈 포트, `127.0.0.1`만.
- 다음 번호는 278.

## 결과
- `switch_db_check.sh` (PostgreSQL 17·16): 모두 통과. 확인한 것 — `sslmode` 없으면 `check`가 멈춤, `check`가 바꾸는 것 없음, `run` 뒤 `.env` 바뀜(프로필·`NEW_DB_*` 없음, 600, 전 것 남음), **서버가 빈 DB에 표 18개를 만들고 4초 안에 `/readyz`**, 계정 0, 서버 연결 모두 TLS, 바꾼 뒤 봇 판은 새 DB에만, `backup.sh`가 `db` 컨테이너가 살아 있어도 관리형을 고르고 덤프가 읽힘, `rollback` 뒤 옛 DB·옛 데이터, 다시 `run`(표 있음) 됨, 출력에 비밀번호·토큰 없음.
  - 첫 실행에서 프로젝트 네트워크 두 개가 남았다 (새 DB 컨테이너가 붙은 채 `compose down`). 새 DB 컨테이너를 먼저 지우게 고치고, 남은 것이 있으면 실패로 보게 했다 → 다시 돌려 통과.
- `bash -n`·`shellcheck -S warning`: `switch_db.sh`·`switch_db_check.sh`·`backup.sh` 깨끗.
- 서버 `./gradlew test` 통과 (`DeployFilesTest`에 276 검사).
- 실제 노드·게이트웨이·Lightsail은 건드리지 않았다 (콘솔 일은 276 §7, 개발자).
