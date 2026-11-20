# 서버 배포 (구현사항 248 — 238을 바꿈, 276 관리형 DB로 바꾸기)

**게이트웨이 한 대(Caddy) → 노드 여러 대(게임 서버 + 보상 검증용 헤드리스 Godot)**, AWS Lightsail 서울.
배포는 **GitHub Actions**: `main`에 푸시하면 테스트 → 서버 이미지(GHCR) → 노드마다 드레인 뒤 새 이미지로 (판을 끊지 않는다).

```
앱 ── wss://api.<도메인>/ws ──────────▶ 게이트웨이 (고정 IP, 80·443만 열림)
                                          ├─ /ws          → 준비된 노드 중 연결이 적은 곳
                                          ├─ /ws/n/<노드> → 그 노드만 (판이 사는 노드로 옮길 때·재접속·판 결과)
                                          └─ 그 밖·/admin → 404
노드 n1, n2 … (8080은 사설 IP에만)  ──▶  DB (노드 하나: n1의 컨테이너 / 둘 이상: 관리형 PostgreSQL)
```
- 두 사람이 다른 노드에 붙어도 서버가 `redirect`로 한 노드에 모은다 (248 §5). 한 판은 늘 한 노드에서 돈다.
- 노드가 하나일 때도 같은 구성이다 (그때 게이트웨이의 헬스 체크는 `/healthz` — 드레인 중에도 메타·재접속은 받고 새 판만 `DRAINING`).
- 238의 한 대 구성(`compose.prod.yaml`·`Caddyfile`·`local_check.sh`·`upload.sh`)은 남아 있다 — 이미지·재생 확인용. 운영은 아래.

> **지금 (2026-11-13):** `fab-gateway` + 노드 **`fab-n3`(2GB) 하나** + 관리형 PostgreSQL 17 `fab-db`. 334 2단계로 `fab-n2`(4GB)에서 갈아탔다 (§9-1). 그 전(2026-10-09)에 §8·§9를 마쳐 `fab-n1`은 지웠다 (마지막 스냅샷 `fab-n1-final-20261009`, 옛 컨테이너 DB 덤프는 맥 `~/.config/fabfab/n1-old-container-db-20261009.dump`). 아래 보기의 `fab-n1`은 **노드 하나를 뜻하는 이름**이다 — 지금은 `fab-n3`로 읽는다 (`admin.sh` 기본 `ADMIN_HOST`·`db_tunnel.sh` 기본 `NODE_HOST`도 `fab-n3`).
> **알람 (2026-10-09):** Lightsail 알람 `fab-db-free-storage-low` — `fab-db` 여유 공간 8GB 미만이면 메일(`rlaxodn5235@gmail.com`, Lightsail 연락처). 보기: `aws --profile fab lightsail get-alarms`. 차면: 플레이 기록 보관(`TELEMETRY_RETENTION_DAYS`, 기본 90일)을 줄이거나 스냅샷 → 큰 DB 플랜으로 새로 만들기 (DB 용량은 그 자리에서 못 늘린다).

> **⚠ 4GB 노드는 `.env`에 `SERVER_MEM_LIMIT=3200m`이 꼭 있어야 한다** (287 §5). 없으면 서버 컨테이너가 기본 1200m(2GB 노드 + DB 컨테이너 몫)에 묶여 4GB를 쓰지 못한다. 배포(`rollout.sh`)·`switch_db.sh`가 기계 메모리 ≥ 3.5GB인데 이 줄이 없으면 경고를 낸다.

## 0. 맥에서 먼저 확인 (선택, 도커 필요)
```bash
01_src/deploy/local_check.sh           # 한 대: 이미지 → healthz·HTTPS·/admin 막힘·릴레이·맥=리눅스 재생
01_src/deploy/local_cluster_check.sh   # 게이트웨이 + 노드 둘 + PostgreSQL: 라우팅·노드를 넘는 협동 판·릴레이·드레인·rollout
01_src/deploy/switch_db_check.sh       # 노드 컨테이너 DB → TLS 빈 PostgreSQL(17·16)로 바꾸기·되돌리기·백업 (276, §8 연습)
```
둘 다 끝나면 모두 내리고 볼륨을 지운다. 호스트 8080은 쓰지 않는다.

## 1. 준비 (한 번) — AWS Lightsail 서울 (콘솔 메뉴 이름은 바뀔 수 있다)

### 1-1. 인스턴스 (리전 서울 `ap-northeast-2`, Linux/Unix, OS만 Ubuntu 24.04)
| 이름 | 크기 | 방화벽 (IPv4) |
|---|---|---|
| `fab-gateway` | 1GB **$7** (동시 판이 수백이 되면 2GB $12) | 22(가능하면 내 IP만) · 80 · 443 |
| `fab-n1` | 비공개 테스트 2GB **$12** / 출시 4GB **$24** | 22만 (8080은 열지 않는다 — 게이트웨이는 사설 IP로 닿는다) |
| `fab-n2` … | 노드를 늘릴 때 `fab-n1`과 같게 | 22만 |
- 게이트웨이에만 **고정 IP**(Static IP)를 붙인다. 노드는 공인 IP가 필요 없다 (SSH는 게이트웨이를 거친다).
- 각 인스턴스의 **사설 IP**(Private IPv4)를 적어 둔다 — 노드 목록에 쓴다. 같은 리전·같은 계정의 Lightsail끼리 사설 IP로 닿는다.
- 노드 방화벽의 22도 닫고 싶으면: 게이트웨이에서만 들어가므로 콘솔의 "제한"에 게이트웨이 사설 IP만 둔다 (Lightsail이 사설 흐름에 방화벽을 적용하는지는 확인 필요 — 248 §2-1. 8080은 compose가 사설 IP에만 묶으므로 방화벽과 관계없이 공인 주소로 닿지 않는다).

### 1-2. 도메인
A 레코드 `api.<도메인>` → **게이트웨이 고정 IP**. 인증서는 게이트웨이 Caddy가 자동으로 받는다 (DNS가 먼저 맞아야 한다).

### 1-3. DB (248 §2-3)
- **노드 하나(비공개 테스트):** `fab-n1`의 `db` 컨테이너 (`.env`의 `COMPOSE_PROFILES=local-db`). 따로 만들 것 없음.
- **노드 둘 이상·출시:** **관리형 데이터베이스** PostgreSQL(17이 있으면 17, 없으면 16), 서울, Standard 가장 작은 것($15, 이중화 $30), 마스터 사용자 `fab`, 첫 DB `fabdefense`, **공개 모드 끔**. 모든 노드 `.env`의 `DB_URL=jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require`, `COMPOSE_PROFILES` 줄은 지운다. **이미 컨테이너 DB로 돌고 있으면 §8 순서대로 바꾼다** (빈 DB로 시작, 데이터는 옮기지 않음. `.env`는 스크립트가 바꾼다).

### 1-4. Docker (게이트웨이·노드 모두, 사용자 `ubuntu`)
```bash
curl -fsSL https://get.docker.com | sudo sh && sudo usermod -aG docker $USER   # 다시 로그인
```

### 1-5. 배포용 SSH 키 (새로 만든다 — Lightsail 기본 키와 따로)
맥에서:
```bash
ssh-keygen -t ed25519 -N '' -C fab-deploy -f ~/.ssh/fab_deploy
```
`~/.ssh/fab_deploy.pub` 내용을 **게이트웨이와 모든 노드**의 `~/.ssh/authorized_keys`에 한 줄 더한다 (Lightsail 브라우저 SSH 또는 기본 키로 들어가서).
호스트 키 줄 (GitHub 비밀값 `DEPLOY_KNOWN_HOSTS`로 넣는다):
```bash
ssh-keyscan -t ed25519 <게이트웨이 고정 IP> > /tmp/fab_known_hosts
ssh -i ~/.ssh/fab_deploy ubuntu@<게이트웨이 고정 IP> 'ssh-keyscan -t ed25519 <n1 사설 IP> <n2 사설 IP>' >> /tmp/fab_known_hosts
cat /tmp/fab_known_hosts     # 이 줄들을 비밀값으로. 맥에서도 쓰려면 ~/.ssh/known_hosts에 더한다
```
(`ssh-keyscan` 값은 콘솔의 브라우저 SSH에서 `sudo cat /etc/ssh/ssh_host_ed25519_key.pub`와 같은지 한 번 대조하면 더 안전하다.)

### 1-6. 노드 준비 (노드마다 한 번)
```bash
ssh -i ~/.ssh/fab_deploy -J ubuntu@<게이트웨이 IP> ubuntu@<노드 사설 IP>
mkdir -p ~/fab/node/secrets && cd ~/fab/node
nano .env          # 01_src/deploy/node/node.env.example 내용을 붙여 넣고 채운다
chmod 600 .env
```
- `NODE_ID`: `n1`, `n2` … (게이트웨이 목록·비밀값 `DEPLOY_NODES`의 이름과 같게)
- `NODE_BIND`: **이 노드의 사설 IP**
- `DB_PASSWORD`(`openssl rand -base64 24`), `ADMIN_TOKEN`(`openssl rand -hex 24` — **비우면 드레인을 못 해서 배포가 멈춘다**), 로그인 클라이언트 id는 예시 그대로
- `SERVER_IMAGE`는 비워 두거나 예시 그대로 — 첫 배포가 채운다
- `ADMIN_PORT=8081` — 운영자 페이지용 관리 포트 (258, 이 기계 `127.0.0.1`에만 공개). 없어도 8081
- **`SERVER_MEM_LIMIT`**: 2GB 노드는 비워 둔다(기본 1200m). **4GB 노드는 `SERVER_MEM_LIMIT=3200m`** (287 §5)
- `secrets/`: 구글 결제 서비스 계정 JSON·애플 로그인 키 `apple_signin.p8` (맥에서 `scp -J` 로 보낸다). 권한은 배포가 맞춘다 (305 §5, `secure_node.sh`): 폴더 `2750`·파일 `640`, 무리 `10001`(서버 컨테이너 사용자 — 읽을 수 있어야 한다, `sudo -n`으로 바꾼다). 손으로: `sudo chgrp -R 10001 secrets && sudo chmod 2750 secrets && chmod 640 secrets/*`. 남(other)은 읽지 못한다.
- `ADMIN_TOKEN`은 **32자 이상** (305 §6 — 짧으면 서버가 관리 포트(운영자 페이지)를 열지 않고 로그에 `관리 포트 끔: ADMIN_TOKEN이 n자`). 드레인(8080)은 그대로 된다.
- 배포마다 `secure_node.sh`가 `.env`·`.env.*`·`backup.env` `600`, `backups/` `700`(파일 `600`), `secrets/`를 위처럼 맞추고 백업 cron(§1-8)을 맞춘다. 서비스는 다시 시작하지 않는다.
- 노드 폴더의 `compose.yaml`은 배포가 올린다.

### 1-7. 게이트웨이 준비
```bash
ssh -i ~/.ssh/fab_deploy ubuntu@<게이트웨이 IP>
mkdir -p ~/fab/gateway && printf 'DOMAIN=api.<도메인>\n' > ~/fab/gateway/.env
```
나머지(`compose.yaml`·`Caddyfile`·`gen_nodes.sh`·`nodes.caddy`·`NODES=` 줄)는 배포가 만든다.

### 1-8. 기계 밖 암호화 백업 (305 §2 — 한 번, 맥에서)
Lightsail 버킷(서울, `small_1_0` 월 $1, 비공개) + 그 버킷에만 쓰는 접근 키 + age 키. 값은 화면에 띄우지 않고 노드 `backup.env`로 바로 보낸다.
**`.env`가 아니라 `backup.env`인 까닭:** `.env`의 줄은 모두 서버 컨테이너 환경 변수가 된다 — 버킷 키를 서버에 두지 않는다.
```bash
export AWS_PROFILE=fab AWS_REGION=ap-northeast-2
B=fabfab-db-backups-$(openssl rand -hex 3)
aws lightsail create-bucket --bucket-name "$B" --bundle-id small_1_0 >/dev/null
# 접근 키: 비밀 키는 이때 한 번만 나온다 — 화면 대신 노드 backup.env로
aws lightsail create-bucket-access-key --bucket-name "$B" --output json \
  | python3 -c 'import json,sys; k=json.load(sys.stdin)["accessKey"]; print("BACKUP_S3_ACCESS_KEY_ID="+k["accessKeyId"]); print("BACKUP_S3_SECRET_ACCESS_KEY="+k["secretAccessKey"])' \
  | ssh -F ~/.ssh/fab_config fab-n1 'umask 077; cat >> ~/fab/node/backup.env'
# age 키: 개인키는 맥에만 (+ 오프라인 사본), 노드에는 공개키만
AGE=$(cd 01_src/deploy && . ./backup_lib.sh && bk_age)
umask 077; mkdir -p ~/.config/fabfab; "$(dirname "$AGE")/age-keygen" -o ~/.config/fabfab/backup.key 2>/dev/null
printf 'BACKUP_S3_BUCKET=%s\nBACKUP_S3_REGION=ap-northeast-2\nBACKUP_AGE_RECIPIENT=%s\nBACKUP_SCHEDULE=15 19 * * *\n' \
  "$B" "$("$(dirname "$AGE")/age-keygen" -y ~/.config/fabfab/backup.key)" \
  | ssh -F ~/.ssh/fab_config fab-n1 'umask 077; cat >> ~/fab/node/backup.env'
ssh -F ~/.ssh/fab_config fab-n1 'cut -d= -f1 ~/fab/node/backup.env'    # 이름만 본다
```
- **`~/.config/fabfab/backup.key`는 오프라인에도 한 벌** (암호 관리자·USB 등). 이것을 잃으면 버킷의 백업을 아무도 풀 수 없다. 노드에는 두지 않는다.
- 다음 배포가 `secure_node.sh`로 crontab을 `BACKUP_SCHEDULE` 한 줄(`… ./backup.sh … # fab-backup`)로 맞춘다 (19:15 UTC = 한국 04:15). 노드가 여럿이면 `BACKUP_SCHEDULE`은 한 노드의 `backup.env`에만.
- 버킷 보관: 매일 `daily/` 14개, 주마다(그 ISO 주 첫 백업) `weekly/` 8개 (`BACKUP_KEEP_DAILY`·`BACKUP_KEEP_WEEKLY`). 노드 로컬 `backups/`는 평문 덤프 7개 (`KEEP`).
- 접근 키를 바꾸려면: 콘솔 → 스토리지 → 버킷 → 권한 → 접근 키 (둘까지) — 새 키를 위처럼 넣고 `backup.env`의 옛 두 줄을 지운 뒤 옛 키를 지운다.
- 맥에서 미리 시험: `01_src/deploy/backup_check.sh` (도커 — 가짜 S3·일회용 DB, 2~3분).

## 2. GitHub 저장소 (비공개)
1. 비공개 저장소를 만들고 이 저장소를 올린다 (`01_src/signing/`·`.env`·`*.p8`은 `.gitignore`로 빠진다 — 올리기 전에 `git status`로 한 번 더 본다).
2. **Settings → Environments → New environment `production`**. Deployment branches는 `main`만. **Required reviewers·대기 시간은 두지 않는다** (305 §1 — 혼자 운영하며 `main` 푸시가 곧 배포 승인이다. 바뀌면 그때 켠다).
3. **Settings → Secrets and variables → Actions** (환경 `production`의 비밀값으로 넣는다):

| 이름 | 값 |
|---|---|
| `DEPLOY_SSH_KEY` | `~/.ssh/fab_deploy` (개인 키 파일 내용 전부) |
| `DEPLOY_KNOWN_HOSTS` | 1-5의 `/tmp/fab_known_hosts` 내용 |
| `DEPLOY_GATEWAY` | `ubuntu@<게이트웨이 고정 IP>` |
| `DEPLOY_NODES` | `n1=<n1 사설 IP>` (둘이면 `n1=10.0.0.11 n2=10.0.0.12`) |
| `DEPLOY_DOMAIN` | `api.<도메인>` (배포 뒤 게이트웨이 → 노드 길 확인, 선택) |
| `GHCR_PULL_USER`·`GHCR_PULL_TOKEN` | 내 GitHub 사용자 이름 · **classic PAT, `read:packages`만** (노드가 비공개 이미지를 받는다). 없으면 노드마다 한 번 `docker login ghcr.io` 해 둔다 |
| `SLACK_WEBHOOK_URL` | (선택, **저장소** 비밀값 — 환경 `production` 아님) 슬랙 Incoming Webhook URL. 있으면 `notify` 일이 배포 결과(커밋·판 데이터 버전·테스트/이미지/배포 결과·로그 링크)를 보낸다. 없으면 건너뛴다 (248 §9-2 바뀜 1, 2026-10-09). **같은 값을 노드 `.env`에도** 넣으면 운영 알림(결제·환불·아침 요약·백업 실패, 315 — §7 "슬랙 알림")이 켜진다 |

- `ADMIN_TOKEN`·DB 비밀번호는 **GitHub에 두지 않는다** (노드 `.env`에만).
- `DEPLOY_GATEWAY`·`DEPLOY_NODES`가 없으면 배포 단계는 건너뛰고 이미지만 올린다 — 인스턴스를 만들기 전 푸시도 초록.
4. **Settings → Actions → General → Workflow permissions**: 기본(읽기)이면 된다. 이미지 올리기는 워크플로가 `packages: write`를 스스로 받는다.

### 2-5. 고정 값 올리기 (305 §1·§4)
액션·이미지·내려받는 파일은 바뀌지 않는 값으로 고정했다 (태그는 바뀔 수 있다). 올릴 때는 새 값을 재서 같은 커밋에 바꾼다 — `DeployFilesTest.supplyChainIsPinned`가 모양을 본다.
- **액션** (`.github/workflows/*.yml`, `uses: 소유자/이름@<커밋 40자> # vX.Y.Z`): `gh api repos/<소유자>/<이름>/commits/<태그> --jq .sha` (태그가 가리키는 커밋).
- **이미지** (`Dockerfile`의 `FROM`, compose 셋의 `postgres`·`caddy`, `backup_lib.sh`의 `amazon/aws-cli`): `docker buildx imagetools inspect <이미지:태그>`의 `Digest:` → `<이미지:태그>@sha256:…`. 이미지 줄이 바뀌면 다음 배포에서 그 컨테이너를 **한 번 다시 만든다** — 게이트웨이 caddy는 열린 WebSocket이 끊기고(앱은 다시 붙는다), 노드 db는 몇 초 멈춘다. 판이 없는 때에.
- **Godot** (`ci.yml`의 `GODOT_SHA256`, `Dockerfile`의 `GODOT_SHA256_X86_64`·`GODOT_SHA256_ARM64`): 공식 릴리스의 `SHA512-SUMS.txt`와 대조한 뒤 `shasum -a 256 Godot_v<버전>-stable_linux.<arch>.zip`.
- **Gradle** (`gradle-wrapper.properties`의 `distributionSha256Sum`): https://gradle.org/release-checksums/ 의 바이너리 값. `./gradlew wrapper --gradle-version …`이 값을 지우면 다시 넣는다.
- **age** (`backup_lib.sh`의 `bk_age_sum`): 릴리스 tar.gz를 받아 `shasum -a 256`.

## 3. 배포
- **자동:** `main`에 푸시 → Actions `Deploy`: `CI`(서버 테스트·클라이언트 GUT·e2e) → 이미지 `ghcr.io/<소유자>/<저장소>-server:<커밋>`·`:latest` (linux/amd64, `:latest`는 main에서만) → `rollout.sh gateway` → `rollout.sh nodes`.
- **수동:** Actions → Deploy → Run workflow (`drain_timeout` 초, `no_drain`, `skip_rollout`). PR은 `CI`만 돈다 (가지 푸시만으로는 돌지 않는다 — PR 없이 보려면 Actions → CI → Run workflow).
- 노드 하나의 순서 (`rollout.sh`, 248 §8-2): 새 이미지 받기 → **드레인**(`/readyz` 503, 새 판을 안 받음, 기다리던 사람은 다른 노드로, **친구를 기다리던 방은 닫고 방장에게 "방을 다시 만들어 주세요"**) → 그 노드의 판·끝난 판의 결과·방이 0이 될 때까지 → 20초 더 기다린 뒤 다시 보고 → 새 이미지로 다시 만듦 → `/readyz` 200 → 밖에서 `wss://<도메인>/ws/n/<노드>` 악수 101. 실패하면 거기서 멈추고 뒤 노드는 옛 버전 그대로.
- 판은 최대 약 55분이라, 판이 도는 중 배포하면 노드마다 그만큼 걸릴 수 있다 (노드마다 최대 `DRAIN_TIMEOUT` 3600초, Actions는 전체 270분(`ROLLOUT_BUDGET`)을 노드 수로 나눠 줄인다). 급하면 `drain_timeout`을 줄인다 (그 노드의 남은 판은 잃는다). 결과를 안 보내고 떠난 판은 2분 뒤 기다리지 않는다.
- **중단해도 드레인이 남지 않는다:** 작업을 취소하거나 실패하면 `rollout.sh`가 바꾸던 노드의 드레인을 푼다. 그래도 남았으면(노드가 닿지 않았음) 노드 폴더에서 `./drain.sh DELETE`.
- **처음 한 번 — 드레인이 없는 옛 이미지(248 전)에서 올릴 때:** 옛 서버에는 `/admin/drain`이 없어 드레인 시작이 실패하고 멈춘다. 그때는 수동 실행에서 `no_drain`을 켜고 한 번 (맥에서는 `NO_DRAIN=1`) — 드레인 없이 바로 바꾸므로 그 노드의 판은 잃는다. 판이 없는 때에 한다.
- **맥에서 직접** (같은 스크립트):
  ```bash
  GATEWAY=ubuntu@<게이트웨이 IP> NODES="n1=10.0.0.11" SSH_KEY=~/.ssh/fab_deploy DOMAIN=api.<도메인> \
    IMAGE=ghcr.io/<소유자>/<저장소>-server:<커밋> 01_src/deploy/rollout.sh nodes
  ```
  게이트웨이 설정만: `… 01_src/deploy/rollout.sh gateway`.

## 4. 노드 더하기 (수평 확장)
1. 관리형 PostgreSQL로 바꾼다 (노드 둘부터, 1-3) — **§8** (`switch_db.sh`). 노드를 큰 것으로 바꾸는 것은 **§9**. (2026-10-09부터 운영은 관리형 + `NODE_ID=n2` — 노드 이름이 있는 모드라 매칭 대기표도 이미 DB다. 노드를 더해도 도는 코드 길은 같다.)
2. 새 인스턴스 (지금 없는 이름, 예: `fab-n3`) → 1-4·1-5(키·호스트 키 줄 더함)·1-6 (`NODE_ID=n3`). `.env`·`secrets/`는 §9의 2처럼 있는 노드에서 `scp -3`·`tar`로 복사하고 `NODE_ID`·`NODE_BIND`만 고친다 (`SERVER_MEM_LIMIT` 줄 확인). **`backup.env`는 복사하지 않는다** — 백업은 한 노드만 (§1-8).
   - **빠른 길 — 있는 노드의 스냅샷에서 만들기:** Docker·배포 키·`.env`·`secrets/`가 이미 있다. 출시 때 뜬 것: `fab-n2-launch-20261012` — **2026-11-13 지움 (334 1단계)**, 다시 쓰려면 지금 노드에서 새로 뜬다 (콘솔 → 스냅샷 → 새 인스턴스 만들기, 서울·4GB, 방화벽 22만; CLI `AWS_PROFILE=fab aws lightsail create-instances-from-snapshot --instance-snapshot-name fab-n2-launch-20261012 --instance-names fab-n3 --availability-zone ap-northeast-2a --bundle-id medium_3_0`). 그 뒤 서버 코드가 많이 바뀌어도 상관없다 — 배포가 이미지를 새로 받는다. `.env`에 새 설정 줄이 생겼으면 그것만 맞춘다. 새 인스턴스에서 `NODE_ID`·`NODE_BIND`만 고치고, **`backup.env`를 지우고 `crontab -e`로 `# fab-backup` 줄도 지운다** (`secure_node.sh`는 `BACKUP_SCHEDULE`이 없으면 cron을 건드리지 않아 복제된 줄이 남는다). 호스트 키는 새 인스턴스에서 새로 받는다.
3. GitHub 비밀값 `DEPLOY_NODES`에 **새 노드를 맨 앞에** 더한다: `"n3=<n3 사설 IP> n2=<n2 사설 IP>"`. `DEPLOY_KNOWN_HOSTS`에 호스트 키 줄을 더한다.
   - 까닭: 배포는 목록 차례로 노드를 바꾸고, 바꾸는 노드는 판이 끝날 때까지(최대 약 55분) 드레인한다. 있는 노드가 앞이면 그동안 새 판을 받을 노드가 없다 (새 노드는 아직 안 켜짐 — 노드 하나일 때 배포와 같다). 새 노드가 앞이면 새 노드가 먼저 켜지고, 있는 노드를 비우는 동안 새 판은 새 노드로 간다.
4. Actions → Deploy → Run workflow. 게이트웨이는 설정을 **다시 읽기만** 한다 (열린 판은 끊기지 않는다). 아직 안 켜진 노드는 게이트웨이 헬스 체크(`/readyz`)가 빼므로 그사이 연결은 있는 노드로 간다.
   - **있는 노드를 아예 건드리지 않으려면** (맥에서, §3 맨 아래 모양): `NODES="n3=… n2=…" … rollout.sh gateway` → `NODES="n3=… n2=…" IMAGE=<지금 운영 이미지> … rollout.sh nodes n3` (뒤 인자 = 그 노드만). 그다음 비밀값을 3처럼 맞춰 둔다.
- 노드마다 따로였던 상태(계정 잠금·다른 노드 연결 로그아웃·판 장부·구글 무효 구매 조회)는 **317**로 DB에 옮겼다 — 노드를 늘려도 같은 계정·같은 판을 어느 노드가 받아도 된다. 새 표(`node_events`·`match_book`)는 서버가 켜질 때 스스로 만든다 (`CREATE TABLE IF NOT EXISTS`). 구글 무효 구매 조회는 노드 하나가 임대로 맡으므로 `.env`에서 끌 것 없음.

## 5. 확인
```bash
curl https://api.<도메인>/healthz                                       # ok (받을 노드가 하나라도 있음)
curl -o /dev/null -w '%{http_code}\n' https://api.<도메인>/admin/mail   # 404
cd 01_src/server && tools/load_test.sh relay --pairs 5 --turns 200 --url wss://api.<도메인>/ws   # 첫 배포 직후 한 번 (봇 계정이 생긴다)
```
노드 안에서 (`ssh -J ubuntu@<게이트웨이> ubuntu@<노드 사설 IP>`, `cd ~/fab/node`):
```bash
docker compose logs -f server
./drain.sh GET   # 드레인 상태·판 수 (rollout.sh가 올려 둔다. 토큰은 컨테이너 안에서만 — ps에 안 나온다)
sudo ss -ltnp | grep 8081   # 관리 포트는 127.0.0.1:8081에만 (사설·공인 IP에 없어야 한다, 258)
```

## 6. 클라이언트
`01_src/client/project.godot`의 `network/server_url.template`(내보낸 앱만 — 에디터·테스트는 빈 `server_url`)에 `wss://api.<도메인>/ws`를 넣고 커밋한다 (노드 주소는 앱이 서버 답을 보고 스스로 붙인다, 25 §6). 지금 값: `wss://api.factoryjamgames.com/ws`.
`tools/build_release.sh`는 이 값이 비면 멈춘다.

## 7. 운영 (노드 안, `~/fab/node`)
- **백업** (305 §2, 하루 한 번): cron은 배포가 `backup.env`의 `BACKUP_SCHEDULE`로 맞춘다 (§1-8, `crontab -l`의 `# fab-backup` 줄). `backup.sh`: 덤프(`.env`의 `DB_URL`로 컨테이너·관리형을 고른다) → 목차 검사 → 로컬 `backups/` 7개 → age 암호화 → 버킷 `daily/`(+`weekly/`) → 크기 확인 → 보관 정리. 한 줄씩 `backups/backup.log`에 남는다. 버킷 설정이 없으면 `기계 밖 백업 꺼짐` 줄과 함께 로컬만, 버킷은 있는데 `BACKUP_AGE_RECIPIENT`가 없으면 실패한다(평문은 올리지 않는다).
  손으로: `./backup.sh`, 버킷 목록: `./restore.sh list`. Lightsail 관리형 DB의 자동 백업(7일, 시점 복구)은 **DB를 지우면 같이 지워지므로** 이 백업을 따로 둔다 (276 §4, §8-4).
  - 맥에서 확인: `ssh -F ~/.ssh/fab_config fab-n1 'tail -3 ~/fab/node/backups/backup.log'`.
- **운영자 페이지** (258, 맥에서): `01_src/deploy/admin.sh` → 브라우저에 우편 쓰기·확인·보내기·목록·지우기 페이지가 열린다 (지표 칸(262), 결제·환불 보기 칸 — 최근 회수·계정 결제(268), 보기만, 쿠폰(280)·앱 버전(291)·계정 진행(295) 탭). **Ctrl-C로 터널을 닫는다.**
  - 하는 일: `ssh -L 127.0.0.1:9080:127.0.0.1:8081 fab-n1`(터널) → 노드 `.env`의 `ADMIN_TOKEN`을 셸 변수로만 읽음(화면에 안 나온다) → `http://127.0.0.1:9080/admin/#t=…`를 연다 (페이지가 주소에서 토큰을 곧바로 지우고 이 탭에만 둔다).
  - 노드 관리 포트 `ADMIN_PORT`(기본 8081)는 노드 compose가 **그 기계 `127.0.0.1`에만** 공개한다 — 게이트웨이·인터넷에서는 닿지 않는다. `/admin/**`만 받고 토큰도 필요하다. 노드 `.env`에 `ADMIN_PORT`가 없어도 compose가 8081을 쓴다 (배포 한 번이면 켜진다).
  - SSH 설정은 `~/.ssh/fab_config`의 `fab-n3`(지금 노드; 기본 `ADMIN_HOST`) (바꾸려면 `SSH_CONFIG`·`ADMIN_HOST`, 맥 쪽 포트 `LOCAL_PORT`, 노드 포트 `REMOTE_PORT`). 없으면 이렇게 만든다:
    ```
    Host fab-gateway
      HostName <게이트웨이 고정 IP>
      User ubuntu
      IdentityFile ~/.ssh/fab_deploy
    Host fab-n1
      HostName <n1 사설 IP>
      User ubuntu
      IdentityFile ~/.ssh/fab_deploy
      ProxyJump fab-gateway
    ```
  - 노드가 여럿이어도 한 노드면 된다 (우편은 DB). 다른 노드로: `ADMIN_HOST=fab-n<번호>`.
  - 개발 서버에서: `cd 01_src/server && ADMIN_TOKEN=$(openssl rand -hex 24) ADMIN_PORT=8081 ./gradlew bootRun` (32자 이상이어야 관리 포트가 열린다, 305 §6) 다음 `LOCAL=1 01_src/deploy/admin.sh` (토큰은 `ADMIN_TOKEN` 환경 변수나 `01_src/server/.env`).
  - **계정 진행 탭** (295 — 개발·시험 계정용): `admin.sh`로 연 페이지 → **계정 진행** 탭 → 계정 ID(앱 설정 화면의 계정 ID) "보기" → 요약(재화·등급 평균 레벨·전설·패스·권리·결제 수). **진행 초기화**(처음 상태 — 재화·카드·레벨·설비·패스 경험치·출석이 사라지고, 로그인 연결·닉네임·결제 기록·광고 건너뛰기·스타터 팩·이번 시즌 프리미엄·받은 우편·튜토리얼 보상 받음은 남는다) 또는 프리셋(무과금 7·30·60·120일, 과금 30·90일)을 골라 **프리셋 적용**. 확인 창에서 계정 ID를 다시 쳐야 단추가 켜진다. 되돌릴 수 없다 — 산 다이아도 사라지니 실제 유저 계정에는 쓰지 않는다. 앱이 켜져 있으면 바로 바뀐다 (다른 노드에 붙은 앱은 다음 요청에서). 서버 로그 `admin progress reset|preset account …`.
    - 프리셋 값 다시 만들기 (데이터·경제 점검이 바뀌면 — 클라이언트 테스트 `test_admin_presets`가 알려 준다): `cd 01_src/client && /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tools/gen_admin_presets.gd` → `01_src/server/src/main/resources/admin/presets.json`을 커밋하고 배포.
- **운영자 우편 (셸)** (179): `docker compose exec -T server /app/send_mail.sh /dev/stdin < 우편.json` — 한 노드에서만 (DB에 쓴다).
- **계정 삭제 요청** (240): `docker compose exec -T server sh -c 'curl -s -X DELETE -H "X-Admin-Token: $ADMIN_TOKEN" localhost:8080/admin/accounts/<계정 ID>'`. 요청 메일 주소로 확인 답장을 받은 뒤 지우고, 7일 안에 끝냈다고 답장한다.
- **애플 토큰 폐기** (244): 노드마다 `secrets/apple_signin.p8` (권한은 배포가 `640`·무리 10001로, §1-6) → 배포 또는 `docker compose up -d`. 로그 `애플 토큰 폐기: 켬`.
- **광고 확인(SSV)** (264 §7): AdMob 콘솔 → 앱 → 광고 단위(안드로이드·iOS 보상형 둘 다) → "서버 측 확인" → URL `https://api.<도메인>/ads/admob/ssv` → "확인"을 눌러 200을 본다 — 게이트웨이가 노드 묶음으로 넘긴다. `.env`의 `ADS_SSV_MODE`(기본 `log`)·`ADS_SSV_AD_UNITS`(광고 단위 id 두 개). 시작 로그 `광고 확인(SSV): log 방식`, 콜백이 오면 `ad_views` 줄, 콜백보다 먼저 지급하면 `ad granted before SSV callback` (log 방식에서 이 줄이 드물고 옛 앱(0.9.0 이하)이 거의 없으면 `enforce`로). 서명이 틀린 콜백은 403 + `AdMob SSV: 서명 확인 실패`.
- **웹 쿠폰** (280 §3-6): 사이트 `/coupon/` 쪽이 `https://api.<도메인>/coupon/redeem`을 부른다 — 게이트웨이가 노드 묶음으로 넘긴다. `.env`의 `COUPON_WEB_ORIGINS`(기본 `https://factoryjamgames.com,https://www.factoryjamgames.com` — 사이트 주소가 바뀌면 고친다), 끄려면 `COUPON_WEB_ENABLED=false`(앱 쿠폰은 그대로). 시작 로그 `쿠폰: 웹 요청 켬`, 쓰면 `coupon <코드> redeemed by <계정> via web`. 쿠폰은 운영자 페이지 "쿠폰" 탭에서 만든다.
- **환불 회수** (246): 애플은 앱스토어 커넥트 → 앱 → 앱 정보 → App Store Server Notifications에서 **Production·Sandbox 서버 URL 모두** `https://api.<도메인>/iap/apple/notifications`, **버전 2** — 게이트웨이가 노드 묶음으로 넘긴다. 확인: 샌드박스 환불 또는 "테스트 알림" 뒤 로그 `apple notification TEST`. 구글은 플레이 콘솔 → 사용자 및 권한에서 서비스 계정에 **"재무 데이터 보기"** 권한이 있어야 하고(246 §9, 없으면 401), 서버가 `IAP_GOOGLE_VOIDED_POLL_MS`(기본 3시간)마다 무효 구매를 조회한다 — 로그 `구글 무효 구매 조회: 켬`, `google voided poll: n voided`. **노드가 둘 이상이면 조회는 n1만** (다른 노드 `.env`는 `IAP_GOOGLE_VOIDED_POLL_MS=0`, 250 §3-1). 회수는 `purchase revoked …`, 같은 계정 환불이 3번을 넘으면 `refund review …` 경고(자동 정지 없음 — 보고 판단).
  운영자 도구 (한 노드에서, 토큰은 컨테이너 환경에 있다 — 명령줄에 나오지 않게 `sh -c` 안에서 쓴다):
  ```bash
  A='docker compose exec -T server sh -c'
  $A 'curl -s -H "X-Admin-Token: $ADMIN_TOKEN" "localhost:8080/admin/purchases?account=<계정 ID>"'       # 결제·회수·환불 횟수
  $A 'curl -s -H "X-Admin-Token: $ADMIN_TOKEN" localhost:8080/admin/purchases/refunds'                      # 최근 회수 100줄 (모든 계정, 268)
  $A 'curl -s -X POST -H "X-Admin-Token: $ADMIN_TOKEN" -d "{\"tx\":\"<거래 키>\",\"reason\":\"chargeback\"}" localhost:8080/admin/purchases/revoke'
  $A 'curl -s -X POST -H "X-Admin-Token: $ADMIN_TOKEN" -d "{\"tx\":\"<거래 키>\"}" localhost:8080/admin/purchases/restore'
  $A 'curl -s -X POST -H "X-Admin-Token: $ADMIN_TOKEN" localhost:8080/admin/purchases/google-poll'  # 구글 조회 곧바로
  ```
- **정식 출시 뒤**: 노드마다 `.env`의 `IAP_GOOGLE_TEST_PURCHASES=false` → 배포.
- **드레인만 풀기** (배포가 드레인을 남겼을 때): `./drain.sh DELETE`.
- **컨테이너 한도** (287 §5): 모든 서비스가 권한 없음(`cap_drop: ALL`, `no-new-privileges`)·프로세스 수·메모리 한도·로그 회전(10MB × 5)으로 돈다. 서버·Caddy는 읽기 전용 파일 시스템이고 쓰는 곳은 tmpfs(`/tmp`, 서버 `/home/fab`)뿐이다 — 컨테이너 안에 파일을 남기지 않는다. 메모리 한도는 `.env`의 `SERVER_MEM_LIMIT`(기본 1200m, **4GB 노드 3200m**)·`DB_MEM_LIMIT`(512m)·`CADDY_MEM_LIMIT`(한 대 256m, 게이트웨이 768m). 서버가 힙을 넘으면 곧바로 끝나고(`ExitOnOutOfMemoryError`) `restart`가 다시 띄운다 — `docker compose ps`의 재시작 수·`docker inspect --format '{{.State.OOMKilled}}'`로 본다.
- **연결·요청 제한** (287 §1·§2): IP당 연결 256·노드 4000, 연결마다 초당 메시지(릴레이 40·그 밖 10, ping은 세지 않음), IP당 등록 시간당 300, hello 10초. 넘으면 로그 `rate limited connection closed`. 바꾸려면 `.env`에 `GAME_MAX_CONNECTIONS_PER_IP`·`GAME_MAX_CONNECTIONS`·`GAME_REQUEST_RATE`·`GAME_REGISTER_PER_IP_HOUR` 등 (0 = 끔).
- **⚠ IPv6(AAAA 레코드)를 열기 전에** (287 §9): 게이트웨이 Caddy는 도커 브리지 네트워크(`ports: 80:80`)라, 도커 IPv6가 꺼진 지금 IPv6로 온 연결은 도커 프록시를 거쳐 **모두 같은 사설 주소로** 보인다 → 모든 IPv6 사용자가 IP 열쇠 하나를 나눠 써 IP당 연결(256)·등록(시간당 300)·쿠폰 한도에 한꺼번에 걸린다. AAAA를 더하려면 먼저 게이트웨이 compose의 caddy를 `network_mode: host`로 바꾸거나(그때 `ports`는 지운다) 도커 데몬 IPv6 + `ip6tables`를 켜서 진짜 주소가 넘어오는지 본다 (`docker compose logs caddy`의 `remote_ip`). 지금은 A 레코드만.
- **게이트웨이** (`~/fab/gateway`): `docker compose logs caddy` (오류만 남긴다). 설정을 손으로 바꾸면 `./gen_nodes.sh && docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile`.
- **슬랙 알림** (315, 선택): 노드 `.env`에 `SLACK_WEBHOOK_URL=`(GitHub 비밀값과 같은 웹훅) 한 줄 → 배포(또는 `docker compose up -d`). 비면 모두 꺼진다 (시작 로그 `운영 슬랙 알림: 끔`). 켜지면 — 서버: 실제 결제마다 `💳 결제 <상품> (<스토어>) <기준가> · 계정 <앞 4자>…` (샌드박스·구글 테스트는 안 보내고 요약에 "테스트"로만), 환불 회수 `↩️ 환불 회수 …`, 매일 09:00 KST `☀️ 아침 요약` 6줄(어제 계정·판·결제·광고·서버 — 노드가 여럿이어도 DB `app_settings`의 `ops.digest_sent` 줄을 먼저 잡은 노드 하나만). `backup.sh`: 실패하면 `🔥 백업 실패 (<호스트>) — <까닭>`, 일요일(UTC) 성공은 `✅ 백업 정상 (주간, …)`. 결제·환불만 다른 채널로 받으려면 `SLACK_WEBHOOK_URL_SALES=`(선택, 비면 기본 웹훅). 웹훅 값은 로그·`ps`에 나오지 않는다. **서버 다운 알림은 여기 없다** — 바깥 가동 감시(UptimeRobot 등)로 `https://api.<도메인>/healthz`를 본다.
- **운영 기록** (305 §3): 운영자 페이지의 바꾸는 요청(우편·쿠폰·앱 버전·결제 회수·계정 진행·드레인…)은 모두 DB `admin_audit`에 한 줄씩 남는다 (언제·노드·무엇·대상·결과·토큰 지문 — 토큰 값은 남기지 않는다). 운영자 페이지 **운영 기록** 탭에서 최근 것부터 본다 (보기만).

### 7-3. 배포가 잘못됐을 때 되돌리기 (`node/rollback.sh`, 30초)
노드에는 최근 서버 이미지가 남아 있다 (배포가 지우지 않는다). 노드 폴더에서:
```bash
ssh -F ~/.ssh/fab_config fab-n3 'cd ~/fab/node && ./rollback.sh'      # 남은 이미지 목록 (* = 지금 것, 1 = 가장 최근)
ssh -F ~/.ssh/fab_config fab-n3 'cd ~/fab/node && ./rollback.sh 2'    # 그 이미지로 서버만 다시 만든다 → readyz
```
드레인 없이 바로 바꾼다 (잘못된 서버를 기다릴 이유가 없다 — 그 사이 판은 잃는다). 되돌린 뒤 **main을 고쳐 다시 배포**해야 한다 — 다음 배포가 잘못된 이미지를 다시 올린다. DB는 그대로다 (지금까지 배포는 표를 더하기만 하므로 옛 서버도 돈다. 표를 바꾸는 배포면 그 스펙의 되돌리기를 본다).
배포는 지켜보는 사람이 있을 때 한다 (새벽 창이면 맥과 세션을 켜 두고 시각을 정해 한다) — 자동 배포 창은 두지 않는다 (2026-10-09 판단: 문제가 나도 되돌릴 사람이 없다).

### 7-2. 운영 DB에 맥에서 붙기 (`db_tunnel.sh`)
관리형 DB는 공개 모드가 꺼져 있어 Lightsail 안에서만 닿는다. `01_src/deploy/db_tunnel.sh` → 노드 `.env`의 `DB_URL`에서 엔드포인트를 읽고 게이트웨이(`fab-gw`)를 거쳐 맥 `127.0.0.1:15432`로 터널을 열며, 비밀번호(`~/.config/fabfab/fab-db.password`)를 클립보드에 복사한다 (화면에 안 찍힘). DataGrip 등에서 Host `127.0.0.1`, Port `15432`, DB `fabdefense`, User `fab`, 비밀번호 붙여넣기, `sslmode=require`. **운영 DB다 — 보기만 할 땐 읽기 전용으로 연다.** Ctrl-C로 터널을 닫는다 (`LOCAL_PORT`·`NODE_HOST`·`JUMP_HOST`로 바꿀 수 있다).

### 7-1. 되살리기 (305 §2-4, `restore.sh`)
개인키는 맥에만 있으므로 **암호문을 맥으로 받아 맥에서 푼다**. 먼저 늘 scratch(일회용 DB, 포트 없음)로 확인한다:
```bash
ssh -F ~/.ssh/fab_config fab-n1 'cd ~/fab/node && ./restore.sh fetch latest' > /tmp/fab.age   # latest-weekly 또는 객체 이름도
01_src/deploy/restore.sh restore /tmp/fab.age            # 맥: 풀고 → scratch DB → 표마다 줄 수 → 치움 (--keep이면 남김)
```
진짜로 되살릴 때 (판이 없는 때, 백업 뒤의 쓰기는 사라진다는 것을 안 뒤에):
1. 맥에서 풀어 평문 덤프를 노드로 (개인키는 노드로 보내지 않는다):
   ```bash
   AGE=$(cd 01_src/deploy && . ./backup_lib.sh && bk_age)
   "$AGE" -d -i ~/.config/fabfab/backup.key /tmp/fab.age | ssh -F ~/.ssh/fab_config fab-n1 'umask 077; cat > ~/fab/node/backups/restore.dump'
   ```
2. **노드 db 컨테이너에 덮어쓰기:** 노드에서 `./drain.sh POST` → `./drain.sh GET`으로 판 0 → `docker compose stop server` → `./restore.sh restore backups/restore.dump --target container` ('restore'를 친다 — 표마다 줄 수가 나온다) → `docker compose up -d server` → `./drain.sh GET`(드레인은 새 서버에서 풀려 있다).
3. **관리형 DB (빈 새 DB에):** 콘솔에서 새 DB를 만들고 노드에서 `read -rs PGPASSWORD; export PGPASSWORD PGUSER=fab` → `./restore.sh restore backups/restore.dump --target 'postgresql://<엔드포인트>:5432/fabdefense?sslmode=require'` → 노드마다 `.env` `DB_URL` → 배포.
4. 끝나면 `backups/restore.dump`·`/tmp/fab.age`를 지운다.
- 로컬 평문 덤프(`backups/fab-*.dump`)도 `restore.sh restore <파일>`로 같다 (풀기 없이).
- 맥에서 미리 연습: `01_src/deploy/backup_check.sh`.

## 8. 관리형 DB로 바꾸기 (276 — 노드 안 컨테이너 DB → Lightsail 관리형 PostgreSQL, 빈 DB로 시작)
지금 `fab-n1`의 `db` 컨테이너를 쓰고 있을 때 한 번. **노드를 4GB로 바꾸기(§9) 전에 먼저** 한다 — 새 노드가 처음부터 관리형 DB를 쓰면 노드 바꾸기는 멈춤 없이 된다.
관리형 DB로 바꾸면 노드 안 DB 컨테이너(512m)가 빠진다 — 2GB 노드는 `SERVER_MEM_LIMIT`를 그대로(기본 1200m) 두고, **4GB 노드라면 `.env`에 `SERVER_MEM_LIMIT=3200m`** (`switch_db.sh`가 없으면 경고).
**데이터는 옮기지 않는다** (출시 전, 2026-10-03 결정): 새 DB는 비어 있고 표는 서버가 켜질 때 만든다. 바꾼 뒤 기기는 **새 게스트**가 된다 (테스터 진행·재화·로그인 연결이 처음부터).
맥에서 미리 연습해 볼 수 있다: `01_src/deploy/switch_db_check.sh` (도커, 이미지 빌드 포함 5~10분 — 같은 스크립트로 바꾸기·되돌리기·백업까지 PostgreSQL 17·16 둘 다).

### 8-1. 콘솔에서 (내 몫)
1. Lightsail → **데이터베이스 → 만들기**: 서울(`ap-northeast-2`), PostgreSQL **가장 높은 메이저**(17이 있으면 17, 없으면 16), **Standard 가장 작은 것($15)**, 이름 `fab-db`.
   - 로그인: 마스터 사용자 이름 `fab`, 비밀번호는 **직접 정한다** — `openssl rand -hex 20` (Lightsail은 `/ " @`·공백을 못 쓰고, compose는 `$`를 바꿔 읽는다).
   - 마스터 데이터베이스 이름 `fabdefense`.
   - **공개 모드는 끈 채로** (기본). 같은 리전 Lightsail 인스턴스만 닿는다.
2. 다 만들어지면 **엔드포인트**(예: `ls-…….ap-northeast-2.rds.amazonaws.com`)를 적는다. 자동 백업이 켜져 있는지(기본), 유지 관리 창이 새벽인지 본다 (예: 한국 04:00 = UTC 19:00).

### 8-2. 노드에서 — 넣기와 검사 (바꾸는 것 없음)
배포가 노드 폴더에 `switch_db.sh`를 올려 둔다 (§3 배포 한 번 뒤. 없으면 맥에서 `scp -J ubuntu@<게이트웨이> 01_src/deploy/switch_db.sh ubuntu@<n1 사설 IP>:fab/node/`).
```bash
ssh -J ubuntu@<게이트웨이 IP> ubuntu@<n1 사설 IP>
cd ~/fab/node
nano .env      # 맨 끝에 세 줄 더함 (기존 DB_* 줄은 그대로 둔다)
#   NEW_DB_URL=jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require
#   NEW_DB_USER=fab
#   NEW_DB_PASSWORD=<8-1에서 정한 비밀번호>
./switch_db.sh check
```
`check`가 보이는 것: 새 DB에 TLS로 붙음, 새 DB 버전(15 이상), `public`에 표 만들기 권한, 새 DB가 비었는지. 비밀번호는 보이지 않는다. 멈추면 글을 보고 고친 뒤 다시 (엔드포인트·비밀번호·공개 모드·리전).

### 8-3. 바꾸기 (손님이 적은 때)
```bash
./switch_db.sh run          # 'switch'를 쳐서 시작
```
1. 드레인 — 새 판을 안 받고, 지금 판·친구 방이 0이 될 때까지 기다린다 (최대 `DRAIN_TIMEOUT` 3600초, 판이 없으면 20초. 317 뒤 `open_results`는 늘 0 — 판 결과는 DB 장부라 어느 노드나 받는다).
2. `.env` 바꿈 (전 것은 `.env.before-switch-<시각>`): `COMPOSE_PROFILES` 줄 지움, `DB_URL`·`DB_USER`·`DB_PASSWORD` = 새 값, `NEW_DB_*` 줄 지움.
3. 서버 다시 만듦 → 빈 DB에 표를 만들고 `/readyz` 200 → 새 DB에 서버 연결·표가 보임. **여기서 안 되면 저절로 옛 DB로 되돌린다.**
- 서버가 꺼져 있는 시간은 몇십 초. 앱은 잠깐 끊겼다가 다시 붙고 새 게스트가 된다.
- `DOMAIN=api.factoryjamgames.com ./switch_db.sh run`이면 끝에 밖에서 `/healthz`도 본다. 맥에서 따로: `curl https://api.<도메인>/healthz`.
- `db` 컨테이너와 볼륨은 그대로 남는다 (되돌리기용 — 서버는 더 쓰지 않는다).
- 손으로 해도 같다: `.env`를 위처럼 고침 → `./drain.sh POST`, 판이 0이 될 때까지 → `docker compose up -d --force-recreate server` → `docker compose exec -T server curl -fs localhost:8080/readyz`.

### 8-4. 바꾼 뒤
- 앱으로 한 판 (새 게스트로 시작, 로그인 연결, 판 보상). 운영자 페이지(`admin.sh`)가 열리는지 (지표는 0부터).
- 하루쯤 지나 콘솔 → `fab-db` → 스냅샷 → **수동 스냅샷** 하나 (`fab-db-first`). 수동 스냅샷은 지울 때까지 남는다 (GB·월 $0.05).
- 백업 cron은 그대로 둔다 — `backup.sh`가 이제 관리형 DB를 덤프한다 (`.env`의 `DB_URL`로 고름). 한 번 손으로 `./backup.sh` 돌려 `백업 (관리형 …)` 줄을 본다.
- (선택, 더 단단히) 인증서 검증: `curl -fsSo secrets/rds-global-bundle.pem https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem && chmod 644 secrets/rds-global-bundle.pem` → `.env`의 `DB_URL` 끝을 `?sslmode=verify-full&sslrootcert=/run/secrets/rds-global-bundle.pem`로 → 배포(또는 판이 없을 때 `docker compose up -d`). 안 붙으면 `require`로 되돌린다.

### 8-5. 되돌리기 · 옛 DB 치우기
- **곧바로 문제가 보이면:** `./switch_db.sh rollback` ('rollback'을 친다) — 드레인 → `.env`를 바꾸기 전으로(지금 것은 `.env.after-switch-<시각>`) → `db` 컨테이너로 다시 켬. **바꾼 뒤 새 DB에 쓰인 것(새 계정·보상·결제)은 옛 DB에 없다** — 바꾼 직후에만 쓴다. 새 DB는 그대로 남으므로, 고친 뒤 다시 `./switch_db.sh run` 하면 그 데이터로 이어진다.
- **관리형 DB 되살리기:** 콘솔의 시점 복구(7일 안, 새 DB가 생긴다 → 엔드포인트가 바뀌므로 노드마다 `.env` `DB_URL` → 배포), 또는 버킷 백업을 빈 새 DB에 `restore.sh … --target postgresql://…` (§7-1).
- **옛 컨테이너 DB는 바로 지우지 않는다.** 한동안(권장 2주, 적어도 §9 노드 바꾸기 때까지) 두고 되돌리기·테스터 기록 확인에 쓴다. 치울 때:
  1. 마지막 덤프: `docker compose --profile local-db exec -T db pg_dump -U fab -d fabdefense -Fc > backups/old-container-db.dump` → 맥으로 받아 둔다 (`scp -F ~/.ssh/fab_config fab-n1:fab/node/backups/old-container-db.dump .`).
  2. `docker compose --profile local-db stop db && docker compose --profile local-db rm -f db`
  3. 며칠 뒤 문제없으면 볼륨: `docker volume ls`에서 `node_pgdata`를 보고 `docker volume rm node_pgdata` (지우면 되돌릴 수 없다). 노드를 §9로 바꾸고 `fab-n1`을 지우면 인스턴스와 함께 사라지므로 1만 하면 된다.

## 9. 노드 2GB → 4GB 바꾸기 (§8 뒤에, 멈춤 없이)
새 4GB 인스턴스를 **노드로 더하고**(§4 흐름), 옛 `n1`을 **드레인해 뺀다**. 새 노드 이름은 `n2` (겹치는 동안 이름이 달라야 게이트웨이가 가른다 — 이름에 뜻은 없다).
1. **콘솔 (내 몫):** 인스턴스 `fab-n2` — 서울, Ubuntu 24.04, **4GB $24**, 방화벽 22만. 사설 IP를 적는다.
2. **노드 준비** — §1-4 Docker, §1-5 배포 키(`authorized_keys`에 더하고 호스트 키 줄을 `DEPLOY_KNOWN_HOSTS`·맥 `~/.ssh/known_hosts`에), §1-6:
   - 맥 `~/.ssh/fab_config`에 `fab-n2` 항목(§7 운영자 페이지의 `fab-n1`과 같은 모양, `HostName <n2 사설 IP>`)을 먼저 더한다. 그러면 `.env`·`secrets/`를 화면에 띄우지 않고 n1 → n2로 바로 복사할 수 있다:
     ```bash
     ssh -F ~/.ssh/fab_config fab-n2 'mkdir -p ~/fab/node/secrets'
     scp -3 -F ~/.ssh/fab_config fab-n1:fab/node/.env fab-n2:fab/node/.env
     ssh -F ~/.ssh/fab_config fab-n1 'cd ~/fab/node && sudo -n tar -cf - secrets' | ssh -F ~/.ssh/fab_config fab-n2 'cd ~/fab/node && tar -xf -'
     ```
     (`secrets/`는 무리 10001·`640`이라 그대로 `scp`하면 권한이 바뀌어 읽기가 막힐 수 있어 `tar`로. 권한은 n2 첫 배포의 `secure_node.sh`가 맞춘다.)
   - n2에서 `.env`의 **`NODE_ID=n2`, `NODE_BIND=<n2 사설 IP>`** 만 고친다 (`nano`, `chmod 600 .env` — `secrets/` 권한은 배포가 맞춘다). `DB_*`는 n1과 같은 관리형 값, `COMPOSE_PROFILES` 줄이 없는지 본다.
   - **⚠ `SERVER_MEM_LIMIT=3200m` 줄을 꼭 더한다** (287 §5: n1에서 복사한 `.env`에는 없다. 없으면 서버가 기본 1200m에 묶인다 — 배포 로그에 경고. 힙은 그 50%).
   - 구글 무효 구매 조회는 `n2`에서 켠다 (`IAP_GOOGLE_VOIDED_POLL_MS` 그대로) — `n1`을 곧 뺀다. 겹치는 동안 두 노드가 같은 구매를 보더라도 회수는 한 번만 된다 (조건부 저장, 276 §5).
3. **GitHub 비밀값:** `DEPLOY_NODES="n1=<n1 사설 IP> n2=<n2 사설 IP>"`, `DEPLOY_KNOWN_HOSTS`에 n2 줄.
4. **배포:** Actions → Deploy → Run workflow → 게이트웨이가 n1·n2 목록으로 다시 읽고(열린 판은 그대로), n1·n2 차례로 새 이미지. 확인: `curl https://api.<도메인>/healthz`, 노드 n2 안에서 `./drain.sh GET`, 밖에서 `/ws/n/n2` 악수는 배포 로그의 `게이트웨이 → n2 악수 101`.
5. **n1 빼기:**
   - n1에서 `./drain.sh POST` → `./drain.sh GET`을 가끔 보며 `matches`·`open_results`·`rooms`가 0이 될 때까지 (최대 약 1시간, 새 판·새 연결은 n2로 간다).
   - 비밀값 `DEPLOY_NODES="n2=<n2 사설 IP>"` → Deploy 한 번 (게이트웨이 목록에서 n1이 빠진다. 앱이 기억한 `n1`은 248 §7-3 규칙으로 잊히고 `/ws`로 간다).
   - n1에서 `docker compose stop server` (드레인이 끝났으므로 잃는 것 없음). 백업은 n2로 옮긴다: n1 `backup.env`를 n2로 (`scp -3`, 위처럼), n1 `backup.env`의 `BACKUP_SCHEDULE` 줄을 지우고 `crontab -e`로 `# fab-backup` 줄을 지운다 — n2는 다음 배포가 cron을 맞춘다 (§1-8).
   - 맥의 `~/.ssh/fab_config`에 `fab-n2`를 더하고 운영자 페이지는 `ADMIN_HOST=fab-n2 01_src/deploy/admin.sh` (또는 설정의 `fab-n1` 항목을 n2 IP로).
6. **며칠 뒤:** n1의 `backups/`와 옛 컨테이너 DB 덤프(§8-5의 1)를 맥으로 받아 두고, n1 스냅샷 하나 → 인스턴스 `fab-n1` 지우기. CLI: `AWS_PROFILE=fab aws lightsail create-instance-snapshot --instance-name fab-n1 --instance-snapshot-name fab-n1-final-<날짜>` → `available`이 되면 `aws lightsail delete-instance --instance-name fab-n1` (고정 IP는 게이트웨이에만 있으니 남는 과금 없음). 2026-10-09에 했다.
- 겹치는 동안(드레인 시간)도 317 뒤에는 노드 둘이 같은 상태를 본다 (계정 잠금은 DB 줄, 로그아웃·프로필은 `node_events`, 판 장부는 `match_book`). 다만 **317 전 이미지와 뒤 이미지가 섞인 동안**(처음 317을 올리는 배포의 드레인 시간)은 옛 노드가 DB 장부를 모르므로 250의 한계가 잠깐 있다 — 잃는 쓰기는 없다.

### 9-1. 노드 4GB → 2GB (334 2단계 — 2026-11-13에 함, 멈춤 없이, 맥에서)
§9의 거꾸로. 출시 스냅샷은 디스크(80GB)가 2GB 묶음(60GB)보다 커서 못 쓴다 — **새 인스턴스**로.
1. `AWS_PROFILE=fab aws lightsail create-instances --instance-names fab-n3 --availability-zone ap-northeast-2a --blueprint-id ubuntu_24_04 --bundle-id small_3_0 --key-pair-name LightsailDefaultKeyPair` → `put-instance-public-ports --port-infos fromPort=22,toPort=22,protocol=tcp` (기본 방화벽은 80도 연다). 호스트 키는 `get-instance-access-details --protocol ssh`의 `hostKeys`(ed25519)로 맥 `~/.ssh/fab_known_hosts`에 — 처음 보는 키를 믿지 않아도 된다. `~/.ssh/fab_config`에 `fab-n3`.
2. 기본 키(`~/.ssh/lightsail_default.pem`)로 한 번 들어가 `fab_deploy.pub`을 `authorized_keys`에 → §1-4 Docker.
3. n2 → n3 복사 (화면에 안 띄움, 파이프): `.env`·`backup.env`·`~/.docker/config.json`(GHCR 읽기 로그인)·`secrets/`(`sudo -n tar`). n3 `.env`: `NODE_ID=n3`, `NODE_BIND=<n3 사설 IP>`, **`SERVER_MEM_LIMIT` 줄 지움** (2GB 기본 1200m).
4. `NODES="n3=<n3> n2=<n2>" … rollout.sh gateway` → `… IMAGE=<지금 운영 이미지> rollout.sh nodes n3` (n2는 그대로; 백업 cron이 n3에 생긴다).
5. n2: `crontab`의 `# fab-backup` 줄·`backup.env`의 `BACKUP_SCHEDULE` 지움 → `./drain.sh POST` → `GET`이 모두 0 → `NODES="n3=<n3>" … rollout.sh gateway` → `docker compose stop server`.
6. GitHub 비밀값 `DEPLOY_NODES="n3=<n3>"`, `DEPLOY_KNOWN_HOSTS` = 게이트웨이 줄 + n3 줄 (`gh secret set … --env production < 파일`). n2 인스턴스를 지운다 (개발자 확인 — 2026-11-13 같은 밤 지움). 맥 `~/.ssh/fab_config`·`fab_known_hosts`에서 n2 줄도 지운다.

## 10. 판 버전 (`ECON_ACCEPTED_VERSIONS`, 289 §1-2)

서버는 자기가 가진 클라이언트 데이터의 해시로 판 버전(`p<PROTOCOL>-<숫자>`, 1.0.10까지 `p6-`, 1.0.11부터 `p7-` — 345 §6)을 정한다. 모르는 버전 앱은 판을 시작하지 못한다(`UPDATE_REQUIRED`).

**329 뒤 (데이터 장부):** 노드는 켜질 때 자기 데이터 묶음을 DB 표 `data_sets`에 넣고, 장부에 있는 버전 가운데 **이 코드가 재생할 수 있는 `PROTOCOL`**(같은 것, 그리고 `Economy.REPLAYABLE_PROTOCOLS` — 1.0.11 서버는 6·7, 345 §6) 버전은 모두 "현재"로 받는다 (그 버전 데이터로 재생 확인, 329 §3-2). 그래서 **서버가 한 번이라도 그 데이터로 켜졌던 버전은 `ECON_ACCEPTED_VERSIONS`가 필요 없다** — 데이터만 바꾸는 배포는 §12. 아래는 서버가 아직 모르는 버전일 때만 쓴다: (1) 앱이 서버보다 먼저 새 데이터를 싣고 나갈 때(심사 빌드 — 되도록 서버를 그 데이터로 먼저 배포한다), (2) `PROTOCOL`을 올리는 출시에서 새 코드가 옛 앞머리를 같은 판으로 재생할 수 없을 때 (`REPLAYABLE_PROTOCOLS`에 없음 — 옛 앱 버전을 넣는다. 1.0.11은 해당 없음).

- 버전 알기: `01_src/server/tools/data_version.sh <출시 커밋·태그>` (인자 없으면 지금 트리). 서버 시작 로그 `보상 무결성: 서버 판 버전 …`에도 나온다.
- **서버를 먼저 올릴 때:** 노드 `.env`에 `ECON_ACCEPTED_VERSIONS=<지금 스토어 앱 버전>` → 배포. 옛 앱이 거의 없어지면(몇 주) 빼고 다시 배포.
- **앱이 먼저 나갈 때 (심사 빌드 포함):** 서버 `.env`에 새 앱 버전을 먼저 넣고 배포 → 그다음 심사 제출. 서버를 새 데이터로 올릴 때 값을 이전 출시 버전으로 바꾼다.
- 여러 개는 쉼표. 받는 이전 버전 판은 바로 지급하고 재생 확인은 하지 않는다 — 오래 두지 않는다.
- **`PROTOCOL`을 올리는 출시 (예: 1.0.11 = p7, 전설 전기차 345 §8):** 새 코드가 옛 앞머리를 같은 판·같은 해시로 재생하면(고정 자료 시험으로 확인, 345 §6) 그 앞머리를 `Economy.REPLAYABLE_PROTOCOLS`에 두고 **`ECON_ACCEPTED_VERSIONS` 없이** 간다 — 1.0.11은 이 길이다. ① 배포 전에 장부에 스토어 앱 판 버전 줄이 있는지 본다 (`select version, created_at, seen_at from data_sets order by created_at`, §7-2 읽기 전용) — 1.0.10 = `data_version.sh 2a07afe9` → `p6-721301699`. 있으면 그대로 ②. 없으면 그 버전은 지금도 `ECON_ACCEPTED_VERSIONS`로 받고 있을 것이니 값을 그대로 둔다 (그 앱의 오늘의 도전은 전처럼 `UPDATE_REQUIRED`). ② 서버 배포 (p7 코드) — 1.0.10은 판·재생 확인·오늘의 도전이 배포 전과 같다. ③ 1.0.11 심사 제출. ④ 스토어에 나오면 앱 버전 정책 `latest`를 1.0.11로 (§11). ⑤ 1.0.10을 끊을 때는 `min`만 올린다. 옛 앞머리 값을 `ECON_ACCEPTED_VERSIONS`에 넣어도 서버 시작 경고는 나지 않는다 (`p<n>-`, n ≤ 지금 PROTOCOL이면 정상).
- **옛 앱 카드 풀 (345 §7-3):** 서버는 요청한 앱이 아는 유닛(장부에 그 판 버전이 있으면 그 데이터의 `units.json`, 없으면 이 노드 데이터에서 `since_protocol` ≤ 앞머리) 밖의 유닛을 상자·우편·판 보상(보류 판의 뒤 재생 지급 포함) 무작위 카드에서 뺀다 — 1.0.10은 전기차 카드를 받지 않는다 (그림 없는 카드가 생기지 않게).

## 11. 앱 버전 정책 — 업데이트 안내 (291)

앱이 켜지면 서버가 `welcome`으로 플랫폼마다 **강제(min)**·**권장(latest)** 버전을 준다. 앱의 마케팅 버전(`config/version`)이 min보다 낮으면 닫을 수 없는 업데이트 화면, latest보다 낮으면 실행마다 한 번 닫을 수 있는 창 (스토어로 가는 버튼). 이 안내는 291이 들어간 앱부터 보인다.

- **바꾸는 곳:** 운영자 페이지(`admin.sh`) **앱 버전** 탭. DB(`app_settings`)에 저장 — 재배포해도 남고 모든 노드가 같은 값 (다른 노드는 30초 안에). 이미 켜진 앱은 다음 연결부터.
- **처음 값:** 노드 `.env`의 `APP_MIN_VERSION_IOS`·`APP_LATEST_VERSION_IOS`·`APP_MIN_VERSION_ANDROID`·`APP_LATEST_VERSION_ANDROID` (비면 정책 없음, 모양 `1.0.2`, 틀리거나 min > latest면 서버가 시작하지 않는다). 운영자 페이지 값이 이기고, "환경 변수 값으로 되돌리기"로 이 값으로 돌아간다.

**앱 출시 때 순서**

1. 출시 빌드 전에 `project.godot`의 `config/version`, 안드로이드 프리셋 `version/name`, iOS 프리셋 `application/short_version`을 **같은 새 버전**으로 올린다 (클라이언트 테스트가 셋이 같은지 본다). 스토어 출시마다 올린다 — 빌드 번호는 비교에 쓰지 않는다.
2. 클라이언트 데이터를 바꾼 출시면 §10대로 `ECON_ACCEPTED_VERSIONS`를 먼저 (심사 빌드가 판을 시작할 수 있게).
3. **스토어에서 새 버전이 실제로 열리면** 그 플랫폼의 **latest**를 새 버전으로. 두 스토어 심사 시점이 달라 플랫폼마다 따로. 열리기 전에 올리면 업데이트를 눌러도 옛 버전만 보인다.
4. **min은 옛 앱을 꼭 막아야 할 때만** (서버가 옛 데이터·프로토콜을 더 받지 않음, 심각한 버그·결제 문제). 그 스토어에 열린 버전보다 높게 두지 않는다. **§10의 `ECON_ACCEPTED_VERSIONS`에서 옛 판 버전을 뺄 때는 같은 때 min을 새 데이터가 든 첫 앱 버전으로** — 옛 앱이 판 시작에서 `UPDATE_REQUIRED`를 받기 전에 타이틀에서 업데이트 화면을 본다 (291 앱은 `UPDATE_REQUIRED`도 같은 화면).
- 판 버전(데이터 해시, 서버가 판을 받을지)과 앱 버전(마케팅 버전, 앱이 안내할지)은 다른 축이다.

## 12. 데이터만 바꾸는 배포 — 데이터 핫 업데이트 (329)

숫자만 바꾼 밸런스 조정(`01_src/client/data/*.json`)은 스토어 업데이트 없이 **서버 배포만으로** 나간다. 노드가 `welcome.data`로 자기 판 버전을 알리고, 앱(1.1부터)이 meta `data_get`으로 묶음을 받아 해시·검사를 거쳐 저장한 뒤 **다음 로비(또는 다음 실행)부터** 쓴다. 1.0 앱은 옛 데이터 그대로 판을 한다 (장부 — 재생 확인도 옛 데이터로). 판 중에는 바꾸지 않는다.

1. `data/*.json`을 고치고 GUT·밸런스 측정.
2. `01_src/client/tools/hot_data_check.sh <스토어 빌드 커밋>` → `HOT_DATA_OK <앱 판 버전> -> <새 판 버전>` + `HOT_DATA_TESTS ok`. 그 커밋을 임시 작업 트리로 꺼내 **그 앱의 코드로** 검사와 데이터 시험을 돌린다 (1~2분). 두 스토어 빌드 커밋이 다르면 둘 다 본다. `HOT_DATA_REJECT <까닭>`이면 그 앱이 받지 않거나 바르게 쓰지 못한다 (새 유닛·상자·상품·맵 바뀜·유닛 등급·값 종류 바뀜·키 빠짐·개수/합 시험 실패 등 — 스토어 업데이트가 필요한 변경). 이 기능이 없는 커밋(1.0)이면 그렇다고 알린다.
3. 커밋 → main 푸시 (= 배포, §3). `ECON_ACCEPTED_VERSIONS`는 넣지 않는다. 롤링 배포 중 옛 노드도 장부를 5초 안에 다시 읽어 새 버전 판·묶음을 받는다.
4. 확인: 노드 시작 로그 `데이터 장부: 이 노드 <버전> (묶음 N자), 장부 버전 [...]`. 장부 표: §7-2로 붙어 `select version, created_at, seen_at from data_sets order by created_at` (읽기 전용).
5. 같은 날: 확률·상자 표가 바뀌었으면 `publish_site.sh` (325), 바뀐 내용은 운영자 우편으로 알림.
- **되돌리기:** 옛 데이터 커밋으로 다시 배포 (또는 §7-3 `rollback.sh`). 노드가 옛 버전을 알리면 앱은 다음 로비에서 그 데이터로 바꾼다 — 앱에 든 데이터와 같으면 받은 저장을 지우고 앱 데이터로.
- 앱이 받지 못했거나(서버에 없음) 검사에 걸리면 그 실행에서는 다시 묻지 않고 지금 데이터로 계속한다 (닿지 않음·서버 오류는 다음 연결에 다시). 저장한 데이터로 켜다 로비까지 못 가면 다음 실행은 앱 데이터로, 그 버전은 그 앱 버전 동안 받지 않는다 (329 §4-6) — 그런 일이 보이면(오류 보고) 데이터를 고쳐 새 버전으로 다시 배포한다.
- 장부 줄은 지우지 않는다 (옛 앱이 계속 쓴다). 다른 버전 재생용으로 노드가 `/tmp/fd-data/<pid>/<버전>/`(tmpfs)에 풀어 둔다.
- **개발:** 개발 서버(H2 `server-data/`)도 장부를 쓴다. `data/`를 고친 뒤 개발 서버를 다시 켜지 않으면, 에디터 앱이 서버의 옛 데이터를 받아 다음 로비부터 그것으로 한다 (기능 그대로 — 데이터를 고쳤으면 서버도 다시 켠다). 앱이 받은 데이터는 `user://data_cache/`, 앱 데이터가 바뀌면 켤 때 스스로 지운다.
