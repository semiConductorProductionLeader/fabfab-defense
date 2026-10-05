# 게임 서버 이미지 (구현사항 238 §2). 빌드 맥락은 01_src/:
#   docker build -f deploy/Dockerfile -t fabdefense-server .
# 판 끝 보상 검증이 클라이언트 코드를 헤드리스 Godot으로 재생하므로(37 §3) Godot과 클라이언트 프로젝트를 함께 넣는다.
# x86_64(Lightsail)·arm64(Oracle 무료 티어) 둘 다 빌드된다 (TARGETARCH로 Godot 빌드를 고른다).
# 305 §4: 기반 이미지는 digest로 고정 (태그는 읽기용), Godot zip은 sha256 확인. 올리는 법은 README §2-5
ARG GODOT_VERSION=4.7.2
ARG GODOT_SHA256_X86_64=cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4
ARG GODOT_SHA256_ARM64=5dd0d86405cf7e8adf79fb6377b38ba682a2846cb378ffe5364f38c01ad29b9d

FROM eclipse-temurin:25-jdk@sha256:8c0a84ea11c8f6ed52600fc19f1040121f2a162998e9f50a5faebbbad9172dcc AS build
WORKDIR /src
COPY server/gradlew server/settings.gradle server/build.gradle ./
COPY server/gradle ./gradle
RUN ./gradlew --no-daemon -q help
COPY server/src ./src
RUN ./gradlew --no-daemon -q bootJar -x test && cp build/libs/$(ls build/libs | grep -v plain | head -1) /app.jar

FROM debian:bookworm-slim@sha256:3783cc01769c7b2b1b83a5c5ad96c815348e28ed7da68e2e3687004faa906251 AS godot
ARG GODOT_VERSION
ARG GODOT_SHA256_X86_64
ARG GODOT_SHA256_ARM64
ARG TARGETARCH
RUN apt-get update && apt-get install -y --no-install-recommends curl unzip ca-certificates && rm -rf /var/lib/apt/lists/*
RUN set -eux; case "$TARGETARCH" in amd64) a=x86_64; sum=$GODOT_SHA256_X86_64 ;; arm64) a=arm64; sum=$GODOT_SHA256_ARM64 ;; *) echo "지원하지 않는 아키텍처 $TARGETARCH" >&2; exit 1 ;; esac; \
    curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.$a.zip"; \
    echo "$sum  /tmp/godot.zip" | sha256sum -c -; \
    unzip -q /tmp/godot.zip -d /tmp/g; mv /tmp/g/Godot_v* /godot; chmod +x /godot

FROM eclipse-temurin:25-jre@sha256:fcd7fd7b387f94bb2ac461478a7436ad8e349924c374ea8313919624dceae636
RUN apt-get update && apt-get install -y --no-install-recommends curl fontconfig && rm -rf /var/lib/apt/lists/* \
    && useradd -m -u 10001 fab
COPY --from=godot /godot /usr/local/bin/godot
COPY --from=build /app.jar /app/server.jar
COPY --chown=fab:fab client /app/client
COPY server/tools/send_mail.sh /app/send_mail.sh
USER fab
# 가져오기를 한 번 해 두면(.godot/) 재생 때마다 하지 않는다. 경고(안드로이드·iOS 전용 플러그인 등)는 괜찮다
RUN godot --headless --path /app/client --import >/tmp/import.log 2>&1 || (tail -30 /tmp/import.log; exit 1)
WORKDIR /app
ENV GODOT=/usr/local/bin/godot \
    ECON_CLIENTDIR=/app/client \
    ECON_DATADIR=/app/client/data \
    SPRING_PROFILES_ACTIVE=prod \
    JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=50 -XX:+ExitOnOutOfMemoryError"
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s --start-period=40s CMD curl -fs http://127.0.0.1:8080/healthz || exit 1
ENTRYPOINT ["java", "-jar", "/app/server.jar"]
