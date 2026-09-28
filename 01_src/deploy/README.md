# 서버 배포 (구현사항 238)

서버 한 대에 `caddy`(HTTPS) → `server`(게임 서버 + 보상 검증용 헤드리스 Godot)를 docker compose로 올린다. **AWS Lightsail 서울**. DB는 비공개 테스트 동안 같은 기계의 `db` 컨테이너, 출시부터 **Lightsail 관리형 PostgreSQL** (238 §13).
밖에 열리는 것은 80·443뿐이다. 클라이언트 주소는 `wss://<도메인>/ws`.

## 0. 맥에서 먼저 확인 (선택)
```bash
01_src/deploy/local_check.sh     # 이미지 빌드 → 띄우기 → healthz·HTTPS·/admin 막힘·릴레이 5판·맥=리눅스 재생 → 내림
```

## 1. 준비 (한 번) — AWS Lightsail 서울 (238 §13)
콘솔 메뉴 이름은 바뀔 수 있다. 막히면 Lightsail 문서에서 같은 이름을 찾는다.

1. **도메인**: 게임 서버용 이름 하나 (예: `api.<도메인>`). Lightsail DNS 영역이나 쓰는 등록 업체의 DNS 어느 쪽이든 된다.
2. **인스턴스** (리전 서울 `ap-northeast-2`, Linux/Unix, OS만 Ubuntu 24.04):
   - 비공개 테스트: **2GB (월 $12, 트래픽 3TB 포함)** — DB도 이 안의 컨테이너(`COMPOSE_PROFILES=local-db`).
   - 출시: **4GB (월 $24, 트래픽 4TB 포함)** — JVM + 보상 검증 Godot 2개가 같이 뜰 때 여유. 인스턴스 스냅샷으로 2GB에서 올려도 된다.
   - **고정 IP**(Static IP)를 붙인다 (붙어 있으면 무료).
   - 네트워킹 방화벽(IPv4): 22(SSH — 가능하면 내 IP만), 80, 443. 나머지는 닫는다.
3. **(출시) 관리형 데이터베이스**: PostgreSQL 17, 서울, **Standard 가장 작은 것 (월 $15)**. 이중화가 필요하면 High Availability(월 $30).
   - 마스터 사용자 이름 `fab`, 비밀번호는 길고 무작위로, 첫 DB 이름 `fabdefense`.
   - **공개 모드 끔**(Public mode off) — 같은 리전의 Lightsail 인스턴스에서만 붙는다.
   - 자동 백업은 기본으로 켜져 있다 (7일, 시점 복구).
   - 엔드포인트를 `.env`의 `DB_URL`에: `jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require`
   - 비공개 테스트 동안은 만들지 않는다 — 돈을 아낀다.
4. **DNS**: A 레코드 `api.<도메인>` → 고정 IP. (인증서는 Caddy가 자동으로 받는다 — DNS가 먼저 맞아야 한다)
5. **Docker 설치** (인스턴스에서, 사용자 `ubuntu`):
   ```bash
   curl -fsSL https://get.docker.com | sudo sh && sudo usermod -aG docker $USER   # 다시 로그인
   ```
6. **SSH 키**: Lightsail 콘솔에서 기본 키(.pem)를 받아 `chmod 400` 하고 `~/.ssh/config`에 호스트로 적어 두면 `upload.sh`가 편하다.

## 2. 올리기
맥에서 (원격 저장소가 없어서 rsync로 보낸다. 서명 비밀·빌드·개발 DB·.env는 보내지 않는다):
```bash
01_src/deploy/upload.sh ubuntu@<고정 IP>
```
VM에서 (처음 한 번):
```bash
cd ~/fab/deploy
cp prod.env.example .env && nano .env        # DOMAIN, DB_*(테스트는 그대로·출시는 관리형 DB), DB_PASSWORD(openssl rand -base64 24), ADMIN_TOKEN, 로그인 클라이언트 id
mkdir -p secrets && chmod 755 secrets        # 구글 결제 서비스 계정 JSON과 애플 로그인 키 apple_signin.p8을 여기에 (scp로 따로 보낸다)
find secrets -type f -exec chmod 644 {} +      # 서버는 fab 사용자(uid 10001)로 돈다
docker compose -f compose.prod.yaml up -d --build
```
다시 올릴 때: 맥에서 `upload.sh` → VM에서 `docker compose -f compose.prod.yaml up -d --build` (DB·인증서·.env는 그대로).

## 3. 확인
```bash
curl https://<도메인>/healthz                 # ok
curl -o /dev/null -w '%{http_code}\n' https://<도메인>/admin/mail   # 404 (밖에서는 막힘)
docker compose -f compose.prod.yaml logs -f server
```
맥에서 릴레이 몇 판 (운영 DB에 봇 계정이 판 수 × 2개 생긴다 — 첫 배포 직후 한 번만):
```bash
cd 01_src/server && tools/load_test.sh relay --pairs 5 --turns 200 --url wss://<도메인>/ws
```

## 4. 클라이언트
`01_src/client/project.godot`의 `network/server_url`에 `wss://<도메인>/ws`를 넣고 커밋한다.
`tools/build_release.sh`는 이 값이 비면 멈춘다 (가짜 결제·가짜 매칭으로 출시되지 않게).

## 5. 운영
- **백업** (VM, 하루 한 번): `crontab -e` →
  `15 4 * * * cd $HOME/fab/deploy && ./backup.sh >> backups/backup.log 2>&1`
  되살리기: `docker compose -f compose.prod.yaml exec -T db pg_restore -U fab -d fabdefense --clean < backups/<파일>.dump`
  백업은 가끔 맥으로도 받아 둔다 (`scp`): VM 디스크가 망가지면 같이 사라진다.
- **운영자 우편** (179): `docker compose -f compose.prod.yaml exec -T server /app/send_mail.sh /dev/stdin < 우편.json`
- **계정 삭제 요청** (240, 메일로 온 앱 밖 요청): `docker compose -f compose.prod.yaml exec -T server sh -c 'curl -s -X DELETE -H "X-Admin-Token: $ADMIN_TOKEN" localhost:8080/admin/accounts/<계정 ID>'` → `{"deleted":…}`면 끝, 404면 없는 계정. 먼저 요청 메일 주소로 확인 답장을 받은 뒤 지우고(계정 ID만으로 남이 요청하는 것을 막는다), 7일 안에 끝냈다고 답장한다.
  (`--list`, `--delete <id>`도 같은 식. 토큰은 컨테이너 환경에 이미 있다)
- **애플 토큰 폐기** (244): Sign in with Apple 키(Key ID `H63J7UCGSY`, 팀 `DSA4DYT4R4` — 서버 기본값)의 `.p8`을 `secrets/apple_signin.p8`에 둔다 (맥에서 `scp 01_src/signing/apple_signin.p8 <VM>:~/fab/deploy/secrets/`, `chmod 644`) → `up -d`. 키를 새로 만들면 `.env`의 `AUTH_APPLE_KEY_ID`를 바꾼다. 로그에 `애플 토큰 폐기: 켬`이 보이면 된다. 계정 삭제 때 `apple token revoked n/m`이 찍힌다.
- **환불 회수** (246): 애플은 앱스토어 커넥트 → 앱 → 앱 정보 → App Store Server Notifications에서 **Production·Sandbox 서버 URL 모두** `https://<도메인>/iap/apple/notifications`, **버전 2**. 확인: 샌드박스 환불 또는 "테스트 알림" 뒤 로그 `apple notification TEST`. 구글은 서버가 `IAP_GOOGLE_VOIDED_POLL_MS`(기본 3시간)마다 무효 구매를 조회한다 — 로그 `구글 무효 구매 조회: 켬`, `google voided poll: n voided`. 회수는 `purchase revoked …`, 같은 계정 환불이 3번을 넘으면 `refund review …` 경고(자동 정지 없음 — 보고 판단).
  운영자 도구 (토큰은 컨테이너 환경에 있다):
  ```bash
  A='docker compose -f compose.prod.yaml exec -T server sh -c'
  $A 'curl -s -H "X-Admin-Token: $ADMIN_TOKEN" "localhost:8080/admin/purchases?account=<계정 ID>"'       # 결제·회수·환불 횟수
  $A 'curl -s -X POST -H "X-Admin-Token: $ADMIN_TOKEN" -d "{\"tx\":\"<거래 키>\",\"reason\":\"chargeback\"}" localhost:8080/admin/purchases/revoke'
  $A 'curl -s -X POST -H "X-Admin-Token: $ADMIN_TOKEN" -d "{\"tx\":\"<거래 키>\"}" localhost:8080/admin/purchases/restore'
  $A 'curl -s -X POST -H "X-Admin-Token: $ADMIN_TOKEN" localhost:8080/admin/purchases/google-poll'  # 구글 조회 곧바로
  ```
- **정식 출시 뒤**: `.env`의 `IAP_GOOGLE_TEST_PURCHASES=false` → `up -d`.
- **테스트 DB → 출시 관리형 DB** (238 §13): `.env`에서 `COMPOSE_PROFILES` 줄을 지우고 `DB_URL`을 관리형 DB 엔드포인트로 바꾼 뒤 `up -d`. 테스트 데이터는 옮기지 않는 것이 기본(새로 시작). 옮겨야 하면 `backup.sh` 덤프를 `pg_restore`로 관리형 DB에 넣는다.
- **백업**: `backup.sh`는 서버 안 db 컨테이너일 때만 덤프한다. 관리형 DB는 Lightsail 자동 백업(7일, 시점 복구)을 쓴다.
