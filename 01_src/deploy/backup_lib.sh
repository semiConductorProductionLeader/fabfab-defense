# backup.sh·restore.sh가 같이 쓰는 함수 (구현사항 305 §2). 직접 돌리지 않는다 — source로 읽는다.
# 비밀 값은 찍지 않는다: 키는 환경 변수로만 넘기고(docker run -e 이름), 로그에는 이름·크기·객체 이름만.

# 305 §4-2: 일회용 컨테이너 이미지는 digest로 고정 (태그는 읽기용). 올리는 법 README §2-5
BK_PG_IMAGE_DEFAULT="postgres:17-alpine@sha256:b0f9560a2de083e2cc7382e75f808c7381a32852a7ec49117deedb300e552b24"
BK_AWS_IMAGE_DEFAULT="amazon/aws-cli:2.37.9@sha256:92de75724b6a746951f0e8b915d86bbccd7cb55aff96cd0cb4f7017272160780"
# 305 §2-2: age v1.3.2 공식 릴리스 tar.gz의 sha256 (2026-10-05에 받아 잼). 다른 플랫폼은 AGE=<경로>
BK_AGE_VERSION="v1.3.2"
bk_age_sum() {
  case "$1" in
    linux-amd64) echo cbe24006683f8eb669266162894b9a522a1af52f2665fbc63a4bb032ed26ac10 ;;
    linux-arm64) echo 6b8dc4333c53a5a57c9e5834e3a48f92605d7154014cd07269ff3327db5d37f4 ;;
    darwin-arm64) echo e2020b073c44f692685a24d6abc378817eb81ffaaf49fd0531ef8565f767f2f5 ;;
    *) return 1 ;;
  esac
}

bk_ts() { date '+%F %T'; }

# 파일에서 KEY= 값 (마지막 줄, CR·바깥 따옴표 벗김). 파일이 없거나 줄이 없으면 빈 값
bk_file_val() {
  local key=$1 file=$2 v
  [ -f "$file" ] || return 0
  v=$({ grep -E "^$key=" "$file" 2>/dev/null || true; } | tail -1 | cut -d= -f2- | tr -d '\r')
  case "$v" in
    \"*\") v=${v#\"}; v=${v%\"} ;;
    \'*\') v=${v#\'}; v=${v%\'} ;;
  esac
  printf '%s' "$v"
}

# BACKUP_* 값: backup.env가 먼저, 없으면 .env (305 §2-3)
bk_conf() {
  local v
  v=$(bk_file_val "$1" backup.env)
  [ -n "$v" ] || v=$(bk_file_val "$1" .env)
  printf '%s' "${v:-${2:-}}"
}

# 슬랙 알림 (구현사항 315 §6). $1 = 글. 웹훅(bk_conf SLACK_WEBHOOK_URL)이 없으면 아무것도 안 한다.
# URL은 curl 설정(-K -)의 표준 입력으로만 넘긴다 — ps·로그에 안 나온다. 본문은 임시 파일(600) --data-binary @파일.
# 실패해도 경고 한 줄뿐 (호출한 쪽의 종료 코드를 바꾸지 않는다)
bk_slack() {
  local hook body
  hook=$(bk_conf SLACK_WEBHOOK_URL)
  [ -n "$hook" ] || return 0
  case "$hook" in https://*) ;; *) echo "$(bk_ts) 경고: SLACK_WEBHOOK_URL이 https://가 아니라 알리지 않음" >&2; return 0 ;; esac
  mkdir -p backups
  body=$(mktemp backups/.slack.XXXXXX) || { echo "$(bk_ts) 경고: 슬랙 알림 실패 (임시 파일)" >&2; return 0; }
  chmod 600 "$body"
  printf '{"text":%s}' "$(printf '%s' "$1" | bk_json_str)" > "$body"
  if ! printf 'url = "%s"\n' "$hook" | curl -fsS -m 15 -o /dev/null -K - -H 'Content-Type: application/json' --data-binary "@$body"; then
    echo "$(bk_ts) 경고: 슬랙 알림 실패" >&2
  fi
  rm -f "$body"
  return 0
}

# 표준 입력을 JSON 문자열(따옴표 포함)로 — 역슬래시·따옴표·줄바꿈·탭만 바꾼다
bk_json_str() {
  local s
  s=$(cat; printf x); s=${s%x}
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}
  s=${s//$'\r'/\\r}
  s=${s//$'\t'/\\t}
  printf '"%s"' "$s"
}

bk_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'; else shasum -a 256 "$1" | awk '{print $1}'; fi
}

# 파일 권한 숫자 (리눅스·맥)
bk_mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1" 2>/dev/null || echo ""; }

# 무리·남이 읽을 수 있으면 경고만 (305 §5). 값은 읽지 않는다
bk_warn_perm() {
  local f m
  for f in "$@"; do
    [ -e "$f" ] || continue
    m=$(bk_mode "$f")
    [ -n "$m" ] || continue
    if [ $((8#$m & 8#077)) -ne 0 ]; then
      echo "경고: $f 권한 $m — 나만 읽게 chmod 600 (305 §5)" >&2
    fi
  done
}

# age 실행 파일 경로. AGE가 있으면 그것, 없으면 캐시에 받은 v1.3.2 (sha256 확인)
bk_age() {
  if [ -n "${AGE:-}" ]; then
    [ -x "$AGE" ] || { echo "AGE=$AGE 를 실행할 수 없다" >&2; return 1; }
    printf '%s' "$AGE"
    return 0
  fi
  local os arch plat sum dir tgz got
  case "$(uname -s)" in Linux) os=linux ;; Darwin) os=darwin ;; *) os=other ;; esac
  case "$(uname -m)" in x86_64|amd64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; *) arch=other ;; esac
  plat="$os-$arch"
  sum=$(bk_age_sum "$plat") || { echo "age를 받을 수 없는 플랫폼 $plat — age를 깔고 AGE=<경로>" >&2; return 1; }
  dir="${XDG_CACHE_HOME:-$HOME/.cache}/fabfab/age-$BK_AGE_VERSION-$plat"
  if [ ! -x "$dir/age/age" ]; then
    mkdir -p "$dir"
    tgz="$dir/age.tar.gz"
    curl -fsSL --max-time 120 -o "$tgz.part" \
      "https://github.com/FiloSottile/age/releases/download/$BK_AGE_VERSION/age-$BK_AGE_VERSION-$plat.tar.gz" \
      || { rm -f "$tgz.part"; echo "age 받기 실패" >&2; return 1; }
    got=$(bk_sha256 "$tgz.part")
    if [ "$got" != "$sum" ]; then
      rm -f "$tgz.part"
      echo "age 받은 파일 sha256이 다르다 ($got) — 멈춤" >&2
      return 1
    fi
    mv "$tgz.part" "$tgz"
    tar -xzf "$tgz" -C "$dir" age/age age/age-keygen
    rm -f "$tgz"
  fi
  printf '%s' "$dir/age/age"
}

# 버킷 설정을 환경 변수로 (값은 이 셸의 환경에만 — docker run -e 이름으로 넘긴다). 버킷이 없으면 1
bk_s3_load() {
  BK_BUCKET=$(bk_conf BACKUP_S3_BUCKET)
  [ -n "$BK_BUCKET" ] || return 1
  [[ "$BK_BUCKET" =~ ^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$ ]] || { echo "BACKUP_S3_BUCKET 모양이 틀림" >&2; return 2; }
  BK_PREFIX=$(bk_conf BACKUP_S3_PREFIX fabdefense/)
  [[ "$BK_PREFIX" =~ ^[A-Za-z0-9._/-]*$ ]] || { echo "BACKUP_S3_PREFIX 모양이 틀림" >&2; return 2; }
  [ -z "$BK_PREFIX" ] || [[ "$BK_PREFIX" == */ ]] || BK_PREFIX="$BK_PREFIX/"
  BK_ENDPOINT=$(bk_conf BACKUP_S3_ENDPOINT)
  [ -z "$BK_ENDPOINT" ] || [[ "$BK_ENDPOINT" =~ ^https?://[A-Za-z0-9.:-]+/?$ ]] || { echo "BACKUP_S3_ENDPOINT 모양이 틀림" >&2; return 2; }
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_DEFAULT_REGION
  AWS_ACCESS_KEY_ID=$(bk_conf BACKUP_S3_ACCESS_KEY_ID)
  AWS_SECRET_ACCESS_KEY=$(bk_conf BACKUP_S3_SECRET_ACCESS_KEY)
  AWS_DEFAULT_REGION=$(bk_conf BACKUP_S3_REGION ap-northeast-2)
  [ -n "$AWS_ACCESS_KEY_ID" ] && [ -n "$AWS_SECRET_ACCESS_KEY" ] \
    || { echo "BACKUP_S3_ACCESS_KEY_ID·BACKUP_S3_SECRET_ACCESS_KEY가 없다 (backup.env)" >&2; return 2; }
  BK_AWS_IMAGE="${AWS_CLI_IMAGE:-$BK_AWS_IMAGE_DEFAULT}"
  return 0
}

# aws CLI (일회용 컨테이너). 첫 인자: 컨테이너 /w에 붙일 폴더 (없으면 -), 나머지는 aws 인자
bk_aws() {
  local mount=$1; shift
  local args=(--rm -i -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_DEFAULT_REGION -e AWS_EC2_METADATA_DISABLED=true)
  [ "$mount" = - ] || args+=(-v "$mount:/w")
  # 시험(backup_check.sh)에서 가짜 S3와 같은 도커 네트워크로
  [ -z "${BACKUP_DOCKER_NET:-}" ] || args+=(--network "$BACKUP_DOCKER_NET")
  [ -z "$BK_ENDPOINT" ] || set -- --endpoint-url "$BK_ENDPOINT" "$@"
  docker run "${args[@]}" "$BK_AWS_IMAGE" "$@"
}

# 접두사 아래 객체 이름들 (한 줄에 하나, 이름 순). 목록을 못 받으면 1
bk_list() {
  local out
  out=$(bk_aws - s3api list-objects-v2 --bucket "$BK_BUCKET" --prefix "$BK_PREFIX$1" \
    --query 'Contents[].Key' --output text < /dev/null) || return 1
  printf '%s\n' "$out" | tr '\t' '\n' | { grep -v -e '^None$' -e '^$' || true; } | LC_ALL=C sort
}
