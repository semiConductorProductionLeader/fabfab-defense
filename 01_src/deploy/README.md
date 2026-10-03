# 서버 배포 (구현사항 248 — 238을 바꿈)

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

## 0. 맥에서 먼저 확인 (선택, 도커 필요)
```bash
01_src/deploy/local_check.sh           # 한 대: 이미지 → healthz·HTTPS·/admin 막힘·릴레이·맥=리눅스 재생
01_src/deploy/local_cluster_check.sh   # 게이트웨이 + 노드 둘 + PostgreSQL: 라우팅·노드를 넘는 협동 판·릴레이·드레인·rollout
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
- **노드 둘 이상·출시:** **관리형 데이터베이스** PostgreSQL 17, 서울, Standard 가장 작은 것($15, 이중화 $30), 마스터 사용자 `fab`, 첫 DB `fabdefense`, **공개 모드 끔**. 모든 노드 `.env`의 `DB_URL=jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require`, `COMPOSE_PROFILES` 줄은 지운다.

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
- `secrets/`: 구글 결제 서비스 계정 JSON·애플 로그인 키 `apple_signin.p8` (맥에서 `scp -J` 로 보낸다, `chmod 644` — 서버는 uid 10001로 돈다)
- 노드 폴더의 `compose.yaml`은 배포가 올린다.

### 1-7. 게이트웨이 준비
```bash
ssh -i ~/.ssh/fab_deploy ubuntu@<게이트웨이 IP>
mkdir -p ~/fab/gateway && printf 'DOMAIN=api.<도메인>\n' > ~/fab/gateway/.env
```
나머지(`compose.yaml`·`Caddyfile`·`gen_nodes.sh`·`nodes.caddy`·`NODES=` 줄)는 배포가 만든다.

## 2. GitHub 저장소 (비공개)
1. 비공개 저장소를 만들고 이 저장소를 올린다 (`01_src/signing/`·`.env`·`*.p8`은 `.gitignore`로 빠진다 — 올리기 전에 `git status`로 한 번 더 본다).
2. **Settings → Environments → New environment `production`**. (선택) Required reviewers에 나를 넣으면 배포 전 승인을 받는다. Deployment branches는 `main`만.
3. **Settings → Secrets and variables → Actions** (환경 `production`의 비밀값으로 넣는다):

| 이름 | 값 |
|---|---|
| `DEPLOY_SSH_KEY` | `~/.ssh/fab_deploy` (개인 키 파일 내용 전부) |
| `DEPLOY_KNOWN_HOSTS` | 1-5의 `/tmp/fab_known_hosts` 내용 |
| `DEPLOY_GATEWAY` | `ubuntu@<게이트웨이 고정 IP>` |
| `DEPLOY_NODES` | `n1=<n1 사설 IP>` (둘이면 `n1=10.0.0.11 n2=10.0.0.12`) |
| `DEPLOY_DOMAIN` | `api.<도메인>` (배포 뒤 게이트웨이 → 노드 길 확인, 선택) |
| `GHCR_PULL_USER`·`GHCR_PULL_TOKEN` | 내 GitHub 사용자 이름 · **classic PAT, `read:packages`만** (노드가 비공개 이미지를 받는다). 없으면 노드마다 한 번 `docker login ghcr.io` 해 둔다 |

- `ADMIN_TOKEN`·DB 비밀번호는 **GitHub에 두지 않는다** (노드 `.env`에만).
- `DEPLOY_GATEWAY`·`DEPLOY_NODES`가 없으면 배포 단계는 건너뛰고 이미지만 올린다 — 인스턴스를 만들기 전 푸시도 초록.
4. **Settings → Actions → General → Workflow permissions**: 기본(읽기)이면 된다. 이미지 올리기는 워크플로가 `packages: write`를 스스로 받는다.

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
1. 관리형 PostgreSQL로 옮긴다 (노드 둘부터, 1-3). 옮기는 날: 모든 노드 `.env`의 `DB_URL`을 바꾸고 `COMPOSE_PROFILES` 줄을 지운 뒤 배포(또는 `docker compose up -d`). 테스트 데이터를 옮기려면 `backup.sh` 덤프를 `pg_restore`로.
2. 새 인스턴스 `fab-n2` → 1-4·1-5(키·호스트 키 줄 더함)·1-6 (`NODE_ID=n2`).
3. GitHub 비밀값 `DEPLOY_NODES`에 `n2=<사설 IP>`를 더하고, `DEPLOY_KNOWN_HOSTS`에 호스트 키 줄을 더한다.
4. Actions → Deploy → Run workflow. 게이트웨이는 설정을 **다시 읽기만** 한다 (열린 판은 끊기지 않는다).
- 여러 노드에서 아직 남은 일(경제 잠금·다른 노드 연결 로그아웃·판 장부)은 `250` — 노드를 늘리기 전에 확인한다.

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
- **백업** (노드 하나·`db` 컨테이너일 때, 하루 한 번): `crontab -e` →
  `15 4 * * * cd $HOME/fab/node && ./backup.sh >> backups/backup.log 2>&1` (`backup.sh`는 배포가 노드 폴더에 올린다).
  되살리기: `docker compose exec -T db pg_restore -U fab -d fabdefense --clean < backups/<파일>.dump`. 백업은 가끔 맥으로도 받아 둔다.
  관리형 DB는 Lightsail 자동 백업(7일, 시점 복구).
- **운영자 페이지** (258, 맥에서): `01_src/deploy/admin.sh` → 브라우저에 우편 쓰기·확인·보내기·목록·지우기 페이지가 열린다 (지표 칸(262), 결제·환불 보기 칸 — 최근 회수·계정 결제(268), 보기만). **Ctrl-C로 터널을 닫는다.**
  - 하는 일: `ssh -L 127.0.0.1:9080:127.0.0.1:8081 fab-n1`(터널) → 노드 `.env`의 `ADMIN_TOKEN`을 셸 변수로만 읽음(화면에 안 나온다) → `http://127.0.0.1:9080/admin/#t=…`를 연다 (페이지가 주소에서 토큰을 곧바로 지우고 이 탭에만 둔다).
  - 노드 관리 포트 `ADMIN_PORT`(기본 8081)는 노드 compose가 **그 기계 `127.0.0.1`에만** 공개한다 — 게이트웨이·인터넷에서는 닿지 않는다. `/admin/**`만 받고 토큰도 필요하다. 노드 `.env`에 `ADMIN_PORT`가 없어도 compose가 8081을 쓴다 (배포 한 번이면 켜진다).
  - SSH 설정은 `~/.ssh/fab_config`의 `fab-n1` (바꾸려면 `SSH_CONFIG`·`ADMIN_HOST`, 맥 쪽 포트 `LOCAL_PORT`, 노드 포트 `REMOTE_PORT`). 없으면 이렇게 만든다:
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
  - 노드가 여럿이어도 한 노드면 된다 (우편은 DB). 다른 노드로: `ADMIN_HOST=fab-n2`.
  - 개발 서버에서: `cd 01_src/server && ADMIN_TOKEN=dev-token ADMIN_PORT=8081 ./gradlew bootRun` 다음 `LOCAL=1 01_src/deploy/admin.sh` (토큰은 `ADMIN_TOKEN` 환경 변수나 `01_src/server/.env`).
- **운영자 우편 (셸)** (179): `docker compose exec -T server /app/send_mail.sh /dev/stdin < 우편.json` — 한 노드에서만 (DB에 쓴다).
- **계정 삭제 요청** (240): `docker compose exec -T server sh -c 'curl -s -X DELETE -H "X-Admin-Token: $ADMIN_TOKEN" localhost:8080/admin/accounts/<계정 ID>'`. 요청 메일 주소로 확인 답장을 받은 뒤 지우고, 7일 안에 끝냈다고 답장한다.
- **애플 토큰 폐기** (244): 노드마다 `secrets/apple_signin.p8` (`chmod 644`) → 배포 또는 `docker compose up -d`. 로그 `애플 토큰 폐기: 켬`.
- **광고 확인(SSV)** (264 §7): AdMob 콘솔 → 앱 → 광고 단위(안드로이드·iOS 보상형 둘 다) → "서버 측 확인" → URL `https://api.<도메인>/ads/admob/ssv` → "확인"을 눌러 200을 본다 — 게이트웨이가 노드 묶음으로 넘긴다. `.env`의 `ADS_SSV_MODE`(기본 `log`)·`ADS_SSV_AD_UNITS`(광고 단위 id 두 개). 시작 로그 `광고 확인(SSV): log 방식`, 콜백이 오면 `ad_views` 줄, 콜백보다 먼저 지급하면 `ad granted before SSV callback` (log 방식에서 이 줄이 드물고 옛 앱(0.9.0 이하)이 거의 없으면 `enforce`로). 서명이 틀린 콜백은 403 + `AdMob SSV: 서명 확인 실패`.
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
- **게이트웨이** (`~/fab/gateway`): `docker compose logs caddy` (오류만 남긴다). 설정을 손으로 바꾸면 `./gen_nodes.sh && docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile`.
