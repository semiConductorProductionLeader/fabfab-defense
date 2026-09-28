# 서버 배포 (구현사항 238)

서버 한 대에 `caddy`(HTTPS) → `server`(게임 서버 + 보상 검증용 헤드리스 Godot)를 docker compose로 올린다. DB는 비공개 테스트 동안 같은 기계의 `db` 컨테이너, 출시부터 **네이버 클라우드 Cloud DB for PostgreSQL** (238 §12).
밖에 열리는 것은 80·443뿐이다. 클라이언트 주소는 `wss://<도메인>/ws`.

## 0. 맥에서 먼저 확인 (선택)
```bash
01_src/deploy/local_check.sh     # 이미지 빌드 → 띄우기 → healthz·HTTPS·/admin 막힘·릴레이 5판·맥=리눅스 재생 → 내림
```

## 1. 준비 (한 번) — 네이버 클라우드 (238 §12)
콘솔 메뉴 이름은 바뀔 수 있다. 막히면 네이버 클라우드 가이드에서 같은 이름을 찾는다.

1. **도메인**: 게임 서버용 이름 하나 (예: `api.<도메인>`). 네이버 클라우드 Global DNS나 쓰는 등록 업체의 DNS 어느 쪽이든 된다.
2. **VPC** (한국 리전): 서브넷 둘 — **공개**(게임 서버), **비공개**(출시 때 Cloud DB).
3. **ACG(방화벽)**
   - 게임 서버 ACG: 들어오는 22(SSH, 내 IP만), 80, 443.
   - (출시) DB ACG: 들어오는 5432는 **게임 서버 ACG에서만**.
4. **서버**: 공개 서브넷, Ubuntu 24.04, **2 vCPU·4GB 이상** 권장 (JVM + 보상 검증 Godot 프로세스 2개). 비공개 테스트만이면 2GB도 된다.
   - **공인 IP**를 붙인다.
5. **(출시) Cloud DB for PostgreSQL**: 비공개 서브넷, DB 이름 `fabdefense`, 사용자 `fab`, 자동 백업 켜기. 비공개 접속 도메인을 `.env`의 `DB_URL`에 쓴다.
   - 비공개 테스트 동안은 만들지 않는다 — 서버 안 db 컨테이너(`COMPOSE_PROFILES=local-db`)로 돈을 아낀다.
6. **DNS**: A 레코드 `api.<도메인>` → 공인 IP. (인증서는 Caddy가 자동으로 받는다 — DNS가 먼저 맞아야 한다)
7. **Docker 설치** (서버에서):
   ```bash
   curl -fsSL https://get.docker.com | sudo sh && sudo usermod -aG docker $USER   # 다시 로그인
   ```

## 2. 올리기
맥에서 (원격 저장소가 없어서 rsync로 보낸다. 서명 비밀·빌드·개발 DB·.env는 보내지 않는다):
```bash
01_src/deploy/upload.sh <사용자>@<공인 IP>
```
VM에서 (처음 한 번):
```bash
cd ~/fab/deploy
cp prod.env.example .env && nano .env        # DOMAIN, DB_*(테스트는 그대로·출시는 Cloud DB), DB_PASSWORD(openssl rand -base64 24), ADMIN_TOKEN, 로그인 클라이언트 id
mkdir -p secrets && chmod 755 secrets        # 구글 결제 서비스 계정 JSON을 여기에 (scp로 따로 보낸다)
chmod 644 secrets/*.json                     # 서버는 fab 사용자(uid 10001)로 돈다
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
  (`--list`, `--delete <id>`도 같은 식. 토큰은 컨테이너 환경에 이미 있다)
- **정식 출시 뒤**: `.env`의 `IAP_GOOGLE_TEST_PURCHASES=false` → `up -d`.
- **테스트 DB → 출시 Cloud DB** (238 §12): `.env`에서 `COMPOSE_PROFILES` 줄을 지우고 `DB_URL`을 Cloud DB 비공개 주소로 바꾼 뒤 `up -d`. 테스트 데이터는 옮기지 않는 것이 기본(새로 시작). 옮겨야 하면 `backup.sh` 덤프를 `pg_restore`로 Cloud DB에 넣는다.
- **백업**: `backup.sh`는 서버 안 db 컨테이너일 때만 덤프한다. Cloud DB는 콘솔의 자동 백업(보관 일수 설정)을 쓴다.
