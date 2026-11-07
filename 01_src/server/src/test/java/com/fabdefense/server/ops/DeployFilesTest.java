package com.fabdefense.server.ops;

import static org.junit.jupiter.api.Assertions.*;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Test;
import org.yaml.snakeyaml.Yaml;

/**
 * 배포 파일 읽기 검사 (구현사항 248 §13): 워크플로 YAML 모양, 비밀값 이름, rollout.sh가 읽는 환경 변수,
 * 게이트웨이 라우팅, Godot 버전이 한곳과 같음. 실제 실행은 local_cluster_check.sh와 GitHub Actions에서.
 */
class DeployFilesTest {
    static final Path ROOT = Path.of("../..");
    static final Path DEPLOY = ROOT.resolve("01_src/deploy");
    static final Set<String> SECRETS = Set.of("GITHUB_TOKEN", "DEPLOY_SSH_KEY", "DEPLOY_KNOWN_HOSTS", "DEPLOY_GATEWAY",
            "DEPLOY_NODES", "DEPLOY_DOMAIN", "GHCR_PULL_USER", "GHCR_PULL_TOKEN", "SLACK_WEBHOOK_URL");

    static String read(Path p) throws Exception {
        return Files.readString(p);
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> yaml(String name) throws Exception {
        return (Map<String, Object>) new Yaml().load(read(ROOT.resolve(".github/workflows/" + name)));
    }

    /** YAML 1.1은 on을 true로 읽는다 */
    @SuppressWarnings("unchecked")
    static Map<String, Object> on(Map<String, Object> wf) {
        Object v = wf.containsKey("on") ? wf.get("on") : ((Map<Object, Object>) (Map<?, ?>) wf).get(Boolean.TRUE);
        return (Map<String, Object>) v;
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> map(Object o, String key) {
        return (Map<String, Object>) ((Map<String, Object>) o).get(key);
    }

    @Test
    void ciRunsServerClientAndE2e() throws Exception {
        Map<String, Object> ci = yaml("ci.yml");
        Map<String, Object> on = on(ci);
        assertTrue(on.containsKey("pull_request"));
        assertTrue(on.containsKey("workflow_call"), "deploy.yml이 부른다");
        assertFalse(on.containsKey("push"), "PR이 열린 가지가 push·pull_request로 두 번 돌지 않게 (main은 deploy.yml)");
        Map<String, Object> jobs = map(ci, "jobs");
        assertEquals(Set.of("server", "client", "e2e"), jobs.keySet());
        assertEquals(List.of("server", "client"), map(jobs, "e2e").get("needs"));
        String text = read(ROOT.resolve(".github/workflows/ci.yml"));
        assertTrue(text.contains("./gradlew test"));
        assertTrue(text.contains("01_src/client/run_tests.sh"));
        assertTrue(text.contains("01_src/client/tools/e2e_coop.sh"));
    }

    @Test
    void godotVersionIsTheSameEverywhere() throws Exception {
        Matcher m = Pattern.compile("ARG GODOT_VERSION=([0-9.]+)").matcher(read(DEPLOY.resolve("Dockerfile")));
        assertTrue(m.find());
        String v = m.group(1);
        assertEquals(v, map(yaml("ci.yml"), "env").get("GODOT_VERSION"), "CI와 이미지의 Godot이 같아야 재생 결과가 같다");
    }

    @Test
    void deployBuildsAmd64ImageAfterCiThenRollsOut() throws Exception {
        Map<String, Object> d = yaml("deploy.yml");
        assertEquals(List.of("main"), map(on(d), "push").get("branches"));
        Map<String, Object> jobs = map(d, "jobs");
        assertEquals("./.github/workflows/ci.yml", map(jobs, "ci").get("uses"));
        Map<String, Object> image = map(jobs, "image");
        assertEquals("ci", image.get("needs"));
        assertEquals("write", map(image, "permissions").get("packages"));
        String text = read(ROOT.resolve(".github/workflows/deploy.yml"));
        assertTrue(text.contains("platforms: linux/amd64"), "Lightsail은 x86_64");
        assertTrue(text.contains("ghcr.io/${GITHUB_REPOSITORY}-server"));
        assertTrue(text.contains("refs/heads/main\" ]; then echo \"$repo:latest\""), ":latest는 main에서만");
        assertTrue(text.contains("tags: ${{ steps.name.outputs.tags }}"));
        Map<String, Object> rollout = map(jobs, "rollout");
        assertEquals("image", rollout.get("needs"));
        assertEquals("production", rollout.get("environment"));
        assertTrue(String.valueOf(rollout.get("if")).contains("refs/heads/main"));
        assertTrue(text.contains("rollout.sh gateway") && text.contains("rollout.sh nodes"));
    }

    @Test
    void workflowsUseOnlyDocumentedSecretsAndNoAdminToken() throws Exception {
        Set<String> used = new TreeSet<>();
        for (String f : List.of("ci.yml", "deploy.yml")) {
            String text = read(ROOT.resolve(".github/workflows/" + f));
            Matcher m = Pattern.compile("secrets\\.([A-Z0-9_]+)").matcher(text);
            while (m.find()) {
                used.add(m.group(1));
            }
            assertFalse(text.contains("ADMIN_TOKEN"), "드레인은 노드 안의 값으로 (248 §9-3)");
            assertFalse(text.contains("set -x"));
        }
        assertTrue(SECRETS.containsAll(used), "문서(248 §9-3)에 없는 비밀값: " + used);
    }

    /** 워크플로가 rollout.sh에 넘기는 환경 변수는 rollout.sh 머리말에 적힌 것만 */
    @Test
    @SuppressWarnings("unchecked")
    void rolloutEnvMatchesScript() throws Exception {
        StringBuilder header = new StringBuilder();
        StringBuilder body = new StringBuilder();
        for (String line : read(DEPLOY.resolve("rollout.sh")).split("\n")) {
            (line.startsWith("#") ? header : body).append(line).append('\n');
        }
        Map<String, Object> rollout = map(map(yaml("deploy.yml"), "jobs"), "rollout");
        int checked = 0;
        for (Map<String, Object> step : (List<Map<String, Object>>) rollout.get("steps")) {
            if (!String.valueOf(step.get("run")).contains("rollout.sh")) {
                continue;
            }
            for (String k : ((Map<String, Object>) step.get("env")).keySet()) {
                Pattern word = Pattern.compile("(?<![A-Z_])" + k + "(?![A-Z_])");
                assertTrue(word.matcher(header).find(), "rollout.sh 머리말에 없는 변수: " + k);
                assertTrue(word.matcher(body).find(), "rollout.sh에서 쓰이지 않는 변수: " + k);
                checked++;
            }
        }
        assertTrue(checked >= 10);
    }

    /** 248 §8-2: 토큰은 명령줄에 싣지 않는다, 중단하면 드레인을 푼다, 방도 기다린다 */
    @Test
    void rolloutKeepsTokenOffArgvAndUndrainsOnAbort() throws Exception {
        String roll = read(DEPLOY.resolve("rollout.sh"));
        String drain = read(DEPLOY.resolve("node/drain.sh"));
        assertTrue(drain.contains("curl -fsS -K -"), "curl 설정은 표준 입력으로");
        assertFalse(drain.contains("-H \"X-Admin-Token"), "헤더를 명령줄에 싣지 않는다");
        assertFalse(roll.contains("X-Admin-Token"));
        assertTrue(roll.contains("trap cleanup EXIT") && roll.contains("./drain.sh DELETE"));
        assertTrue(roll.contains("num rooms"), "방이 닫힐 때까지");
        assertTrue(roll.contains("NO_DRAIN") && roll.contains("ROLLOUT_BUDGET"));
    }

    @Test
    void gatewayRoutesOnlyGamePathsAndKeepsSockets() throws Exception {
        String caddy = read(DEPLOY.resolve("gateway/Caddyfile"));
        assertTrue(caddy.contains("import nodes.caddy"));
        assertTrue(caddy.contains("import node_routes"));
        assertTrue(caddy.contains("handle /ws {"));
        assertTrue(caddy.contains("handle /healthz {"));
        assertTrue(caddy.contains("handle /iap/apple/notifications {"), "애플 서버 알림 (246)");
        assertTrue(caddy.contains("handle /ads/admob/ssv {"), "AdMob 서버 측 확인 (264 §7-6)");
        assertTrue(caddy.contains("handle /coupon/redeem {"), "웹 쿠폰 (280 §3-6)");
        for (String env : new String[] {"prod.env.example", "node/node.env.example"}) {
            String e = read(DEPLOY.resolve(env));
            assertTrue(e.contains("\nADS_SSV_MODE=log\n"), env);
            assertTrue(e.contains("\nADS_SSV_AD_UNITS=ca-app-pub-8624014654298499/1973035488,"
                    + "ca-app-pub-8624014654298499/1749080332,"
                    + "ca-app-pub-8624014654298499/3417385227\n"), env);
        }
        assertFalse(caddy.contains("/admin {"), "관리자 경로는 넘기지 않는다");
        assertTrue(caddy.contains("respond 404"));
        String gen = read(DEPLOY.resolve("gateway/gen_nodes.sh"));
        assertTrue(gen.contains("lb_policy least_conn"));
        assertTrue(gen.contains("health_uri $health") && gen.contains("health=/readyz"));
        assertTrue(gen.contains("handle /ws/n/$id"));
        assertEquals(2, gen.split("stream_close_delay 1h", -1).length - 1, "묶음·노드 경로 둘 다 다시 읽기에 소켓을 지킨다");
    }

    @Test
    void nodeBindsOnlyPrivateAddress() throws Exception {
        String node = read(DEPLOY.resolve("node/compose.yaml"));
        assertTrue(node.contains("\"${NODE_BIND:?"), "8080은 사설 IP에만");
        assertFalse(node.contains("\"8080:8080\""));
        assertTrue(node.contains("NODE_ID: ${NODE_ID:?"));
        assertFalse(node.contains("build:"), "노드는 GHCR 이미지만");
        String gw = read(DEPLOY.resolve("gateway/compose.yaml"));
        assertTrue(gw.contains("\"80:80\"") && gw.contains("\"443:443\""));
        assertFalse(gw.contains("8080"));
    }

    /** 258 §5·§6: 관리 포트는 노드 호스트 127.0.0.1에만, 게이트웨이는 모른다. 실행기는 토큰을 쓰지 않는다 */
    @Test
    void adminPortOnlyOnNodeLoopback() throws Exception {
        String node = read(DEPLOY.resolve("node/compose.yaml"));
        assertTrue(node.contains("ADMIN_PORT: ${ADMIN_PORT:-8081}"), "컨테이너도 같은 포트로 연다");
        assertTrue(node.contains("\"127.0.0.1:${ADMIN_PORT:-8081}:${ADMIN_PORT:-8081}\""));
        // 관리 포트가 나오는 포트 줄은 모두 127.0.0.1
        for (String line : node.split("\n")) {
            String t = line.trim();
            if (t.startsWith("- \"") && t.contains("ADMIN_PORT")) {
                assertTrue(t.startsWith("- \"127.0.0.1:"), line);
            }
        }
        assertTrue(read(DEPLOY.resolve("node/node.env.example")).contains("\nADMIN_PORT=8081\n"));
        String caddy = read(DEPLOY.resolve("gateway/Caddyfile")) + read(DEPLOY.resolve("gateway/gen_nodes.sh"));
        assertFalse(caddy.contains("8081") || caddy.contains("ADMIN_PORT"), "게이트웨이는 관리 포트를 모른다");
        String sh = read(DEPLOY.resolve("admin.sh"));
        assertTrue(sh.contains("ExitOnForwardFailure=yes"));
        assertTrue(sh.contains("-L \"127.0.0.1:$LOCAL_PORT:127.0.0.1:$REMOTE_PORT\""), "터널은 양쪽 127.0.0.1에만");
        assertTrue(sh.contains("trap cleanup EXIT"));
        assertTrue(sh.contains("#t=$(urlencode \"$tok\")"), "토큰은 주소 조각으로");
        for (String line : sh.split("\n")) {
            String t = line.trim();
            if (t.startsWith("echo") || t.contains("printf '%s\\n'")) {
                assertFalse(t.contains("$token") || t.contains("$tok"), "토큰을 화면에 쓰지 않는다: " + line);
            }
        }
        assertTrue(Files.isExecutable(DEPLOY.resolve("admin.sh")));
        // db_tunnel.sh: 관리형 DB 터널 — 맥 쪽 127.0.0.1에만, 비밀번호는 클립보드로만 (echo에 싣지 않는다)
        String tun = read(DEPLOY.resolve("db_tunnel.sh"));
        assertTrue(tun.contains("ExitOnForwardFailure=yes"));
        assertTrue(tun.contains("-L \"127.0.0.1:$LOCAL_PORT:$host:$port\""), "맥 쪽은 127.0.0.1에만");
        assertTrue(tun.contains("trap cleanup EXIT"));
        assertTrue(tun.contains("| pbcopy"));
        for (String line : tun.split("\n")) {
            String t = line.trim();
            if (t.startsWith("echo")) assertFalse(t.contains("$(") && t.contains("PW_FILE"), "비밀번호를 화면에 쓰지 않는다: " + line);
        }
        assertTrue(Files.isExecutable(DEPLOY.resolve("db_tunnel.sh")));
    }

    /** 276 §3·§4·§9: DB 옮기기·백업 스크립트는 비밀번호를 명령줄·화면에 싣지 않고, 한 트랜잭션 복원·행 수 비교·되돌리기 덫이 있다 */
    @Test
    void switchDbKeepsPasswordOffArgvAndChecksTls() throws Exception {
        // 276: 컨테이너 DB → 관리형(빈 DB, 데이터 이전 없음)
        String sw = read(DEPLOY.resolve("switch_db.sh"));
        String backup = read(DEPLOY.resolve("backup.sh"));
        assertTrue(Files.isExecutable(DEPLOY.resolve("switch_db.sh")));
        assertTrue(Files.isExecutable(DEPLOY.resolve("switch_db_check.sh")));
        for (String sh : new String[] {sw, backup}) {
            assertFalse(sh.contains("set -x"));
            assertTrue(sh.contains("-e PGPASSWORD "), "비밀번호는 환경 변수 이름만 docker에 넘긴다");
            assertFalse(sh.contains("-e PGPASSWORD="), "값을 명령줄에 싣지 않는다");
            for (String line : sh.split("\n")) {
                String t = line.trim();
                if (t.startsWith("log ") || t.startsWith("echo ") || t.startsWith("die ") || t.contains("&& log ")) {
                    assertFalse(t.contains("PGPASSWORD") || t.contains("PASSWORD)") || t.contains("PW_RAW"),
                            "비밀번호를 화면에 쓰지 않는다: " + line);
                }
            }
        }
        assertTrue(sw.contains("require|verify-ca|verify-full)"), "관리형 DB로 평문 연결 금지");
        assertTrue(sw.contains("pg_stat_ssl"), "붙은 연결이 TLS인지 본다");
        assertTrue(sw.contains("has_schema_privilege"), "빈 DB에 서버가 표를 만들 수 있나");
        assertTrue(sw.contains("trap cleanup EXIT") && sw.contains("STAGE=switched"), "실패하면 옛 DB로 되돌린다");
        assertTrue(sw.contains(".env.before-switch-"));
        assertTrue(sw.contains("to_regclass('public.accounts')"), "서버가 빈 DB에 표를 만들었나");
        assertFalse(sw.contains("pg_restore") || sw.contains("pg_dump"), "데이터는 옮기지 않는다 (276 §0)");
        assertTrue(read(DEPLOY.resolve("rollout.sh")).contains("\"$HERE/switch_db.sh\""), "배포가 노드 폴더에 올린다");
        assertTrue(backup.contains("url=$(bk_file_val DB_URL .env)"), "백업할 DB는 DB_URL로 고른다 (컨테이너가 있는지가 아니라)");
        String env = read(DEPLOY.resolve("node/node.env.example"));
        assertTrue(env.contains("NEW_DB_URL=jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require"));
        assertTrue(env.contains("#  DB_URL=jdbc:postgresql://<엔드포인트>:5432/fabdefense?sslmode=require"));
    }

    /** 287 §5-1: compose 셋의 모든 서비스에 로그 회전·권한 없음·프로세스·메모리 한도, server·caddy는 읽기 전용 + tmpfs */
    @Test
    @SuppressWarnings("unchecked")
    void composeServicesAreHardened() throws Exception {
        int seen = 0;
        for (String f : List.of("node/compose.yaml", "gateway/compose.yaml", "compose.prod.yaml")) {
            Map<String, Object> c = (Map<String, Object>) new Yaml().load(read(DEPLOY.resolve(f)));
            Map<String, Object> services = map(c, "services");
            for (Map.Entry<String, Object> e : services.entrySet()) {
                String where = f + " " + e.getKey();
                Map<String, Object> s = (Map<String, Object>) e.getValue();
                Map<String, Object> logging = map(s, "logging");
                assertEquals("json-file", logging.get("driver"), where);
                assertEquals(Map.of("max-size", "10m", "max-file", "5"), logging.get("options"), where);
                assertEquals(List.of("no-new-privileges:true"), s.get("security_opt"), where);
                assertEquals(List.of("ALL"), s.get("cap_drop"), where);
                assertTrue(s.get("pids_limit") instanceof Integer, where);
                assertTrue(String.valueOf(s.get("mem_limit")).matches("\\$\\{[A-Z_]+_MEM_LIMIT:-[0-9]+m}"), where);
                switch (e.getKey()) {
                    case "server" -> {
                        assertNull(s.get("cap_add"), where);
                        assertEquals(true, s.get("read_only"), where);
                        List<String> tmpfs = (List<String>) s.get("tmpfs");
                        assertTrue(tmpfs.stream().anyMatch(t -> t.startsWith("/tmp:")), where);
                        assertTrue(tmpfs.stream().anyMatch(t -> t.startsWith("/home/fab:")), "Godot 사용자 폴더 " + where);
                        assertEquals("${SERVER_MEM_LIMIT:-1200m}", s.get("mem_limit"), where);
                    }
                    case "caddy" -> {
                        assertEquals(List.of("NET_BIND_SERVICE"), s.get("cap_add"), where);
                        assertEquals(true, s.get("read_only"), where);
                    }
                    case "db" -> assertEquals(List.of("CHOWN", "DAC_OVERRIDE", "FOWNER", "SETGID", "SETUID"),
                            s.get("cap_add"), where);
                    default -> fail("모르는 서비스 " + where);
                }
                seen++;
            }
        }
        assertEquals(6, seen);
        String docker = read(DEPLOY.resolve("Dockerfile"));
        assertTrue(docker.contains("JAVA_TOOL_OPTIONS=\"-XX:MaxRAMPercentage=50 -XX:+ExitOnOutOfMemoryError\""));
    }

    /** 305 §1·§4: 액션은 커밋 SHA로, Godot zip은 sha256으로, 베이스 이미지는 digest로 고정 */
    @Test
    void supplyChainIsPinned() throws Exception {
        Pattern uses = Pattern.compile("uses:\\s*(\\S+)(.*)");
        int actions = 0;
        for (String wf : List.of("ci.yml", "deploy.yml")) {
            String text = read(ROOT.resolve(".github/workflows/" + wf));
            Matcher m = uses.matcher(text);
            while (m.find()) {
                if (m.group(1).startsWith("./")) {
                    continue;
                }
                assertTrue(m.group(1).matches("[\\w.-]+/[\\w./-]+@[0-9a-f]{40}"), wf + " SHA로 고정: " + m.group(1));
                assertTrue(m.group(2).matches("\\s*# v[0-9.]+"), wf + " 버전 주석: " + m.group());
                actions++;
            }
            int checkouts = text.split("actions/checkout@", -1).length - 1;
            int noCreds = text.split("persist-credentials: false", -1).length - 1;
            assertEquals(checkouts, noCreds, wf + " checkout은 토큰을 남기지 않는다");
        }
        assertTrue(actions >= 8);
        String ci = read(ROOT.resolve(".github/workflows/ci.yml"));
        assertTrue(ci.matches("(?s).*GODOT_SHA256: \"[0-9a-f]{64}\".*"));
        assertEquals(ci.split("curl -fsSL", -1).length - 1, ci.split("sha256sum -c -", -1).length - 1,
                "받은 Godot zip은 모두 sha256 확인");
        String docker = read(DEPLOY.resolve("Dockerfile"));
        for (String line : docker.split("\n")) {
            if (line.startsWith("FROM ")) {
                assertTrue(line.matches("FROM \\S+@sha256:[0-9a-f]{64}( AS \\w+)?"), line);
            }
        }
        assertTrue(docker.contains("ARG GODOT_SHA256_X86_64=") && docker.contains("ARG GODOT_SHA256_ARM64="));
        assertTrue(docker.contains("sha256sum -c"));
        for (String f : List.of("node/compose.yaml", "gateway/compose.yaml", "compose.prod.yaml")) {
            for (String line : read(DEPLOY.resolve(f)).split("\n")) {
                String t = line.trim();
                // 받아 오는 이미지만 (태그가 있는 것). ${SERVER_IMAGE}·여기서 빌드한 fabdefense-server는 뺀다
                if (t.startsWith("image:") && !t.contains("${") && t.indexOf(':', 6) > 0) {
                    assertTrue(t.matches("image: \\S+@sha256:[0-9a-f]{64}.*"), f + " " + t);
                }
            }
        }
        assertTrue(read(ROOT.resolve("01_src/server/gradle/wrapper/gradle-wrapper.properties"))
                .matches("(?s).*distributionSha256Sum=[0-9a-f]{64}.*"));
    }

    /** 305 §2·§5: 백업은 암호화해 버킷에, 키는 backup.env, 되살리기 스크립트, 노드 권한 정리 */
    @Test
    void backupIsEncryptedOffsiteAndNodeIsLockedDown() throws Exception {
        String backup = read(DEPLOY.resolve("backup.sh"));
        String lib = read(DEPLOY.resolve("backup_lib.sh"));
        String restore = read(DEPLOY.resolve("restore.sh"));
        String secure = read(DEPLOY.resolve("node/secure_node.sh"));
        String roll = read(DEPLOY.resolve("rollout.sh"));
        // 7-3 되돌리기: 노드에 같이 가고, 드레인 없이 SERVER_IMAGE만 바꿔 다시 만든다
        String rb = read(DEPLOY.resolve("node/rollback.sh"));
        assertTrue(read(DEPLOY.resolve("rollout.sh")).contains("\"$HERE/node/rollback.sh\""), "rollout이 노드에 보낸다");
        assertTrue(rb.contains("--force-recreate server") && rb.contains("/readyz") && !rb.contains("drain.sh"));
        assertTrue(rb.contains(".env.before-rollback-"));
        assertTrue(Files.isExecutable(DEPLOY.resolve("node/rollback.sh")));
        for (String f : List.of("backup.sh", "restore.sh", "backup_check.sh", "node/secure_node.sh")) {
            assertTrue(Files.isExecutable(DEPLOY.resolve(f)), f);
        }
        assertTrue(backup.contains("umask 077") && restore.contains("umask 077"));
        assertTrue(backup.contains("BACKUP_AGE_RECIPIENT"), "버킷에는 암호문만");
        assertTrue(backup.contains("평문은 올리지 않는다"));
        assertTrue(lib.contains("-e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY"), "키는 이름만 docker에 넘긴다");
        assertTrue(lib.contains("amazon/aws-cli:") && lib.contains("@sha256:"));
        for (String sh : List.of(backup, lib, restore, secure)) {
            assertFalse(sh.contains("set -x"));
            for (String line : sh.split("\n")) {
                String t = line.trim();
                if (t.startsWith("echo ") || t.startsWith("log ") || t.startsWith("die ")) {
                    assertFalse(t.contains("SECRET_ACCESS_KEY") || t.contains("$AWS_"), "키를 화면에 쓰지 않는다: " + line);
                }
            }
        }
        assertTrue(restore.contains("--network none"), "scratch DB는 포트·네트워크 없이");
        assertTrue(restore.contains("서버가 돌고 있다"), "컨테이너 덮어쓰기는 서버를 멈춘 뒤");
        assertTrue(secure.contains("chmod 600") && secure.contains("chmod 2750") && secure.contains("# fab-backup"));
        assertTrue(secure.contains("-lt 32"), "운영자 토큰 길이 경고");
        for (String f : List.of("backup_lib.sh", "restore.sh", "node/backup.env.example", "node/secure_node.sh")) {
            assertTrue(roll.contains("\"$HERE/" + f + "\""), "배포가 노드 폴더에 올린다: " + f);
        }
        assertTrue(roll.contains("./secure_node.sh"));
        String env = read(DEPLOY.resolve("node/backup.env.example"));
        assertTrue(env.contains("\nBACKUP_S3_SECRET_ACCESS_KEY=\n") && env.contains("\nBACKUP_AGE_RECIPIENT=\n"));
        String nodeEnv = read(DEPLOY.resolve("node/node.env.example"));
        assertFalse(nodeEnv.contains("BACKUP_S3_SECRET_ACCESS_KEY"), "버킷 키는 서버 컨테이너 환경(.env)에 두지 않는다");
    }

    /** 315 §6·§7: 백업 실패 슬랙 알림 — 웹훅은 curl 설정의 표준 입력으로만, 화면에 안 쓴다. 선택 환경 변수는 예시·README에 */
    @Test
    void backupSlackNotifyKeepsWebhookOffScreen() throws Exception {
        String backup = read(DEPLOY.resolve("backup.sh"));
        String lib = read(DEPLOY.resolve("backup_lib.sh"));
        assertTrue(lib.contains("hook=$(bk_conf SLACK_WEBHOOK_URL)"), "backup.env 먼저, 없으면 .env");
        assertTrue(lib.contains("| curl -fsS -m 15 -o /dev/null -K - "), "URL은 -K - 표준 입력으로 (ps에 안 나온다)");
        assertTrue(lib.contains("--data-binary \"@$body\""), "본문은 파일로");
        assertTrue(lib.contains("case \"$hook\" in https://*)"), "평문 http://로는 보내지 않는다");
        assertTrue(backup.contains("trap on_exit EXIT"));
        assertTrue(backup.contains("bk_slack \"🔥 백업 실패 ($host) — ${why:-종료 코드 $rc}\""));
        assertTrue(backup.contains("[ \"$(date -u +%u)\" = 7 ]") && backup.contains("✅ 백업 정상 (주간, $host)"));
        for (String sh : List.of(backup, lib)) {
            for (String line : sh.split("\n")) {
                String t = line.trim();
                if (t.startsWith("echo ") || t.startsWith("fail ") || t.contains("bk_slack \"")) {
                    assertFalse(t.contains("$hook") || t.contains("SLACK_WEBHOOK_URL\""), "웹훅을 화면·슬랙에 쓰지 않는다: " + line);
                }
                assertFalse(t.startsWith("curl") && t.contains("$hook"), "URL을 인자로 넘기지 않는다: " + line);
            }
        }
        for (String env : new String[] {"prod.env.example", "node/node.env.example"}) {
            String e = read(DEPLOY.resolve(env));
            assertTrue(e.contains("\n# SLACK_WEBHOOK_URL=\n") && e.contains("\n# SLACK_WEBHOOK_URL_SALES=\n"), env + ": 선택(주석)");
        }
        String readme = read(DEPLOY.resolve("README.md"));
        assertTrue(readme.contains("**슬랙 알림** (315, 선택)") && readme.contains("SLACK_WEBHOOK_URL_SALES"));
        assertTrue(readme.contains("서버 다운 알림은 여기 없다"), "가동 감시는 바깥 (315 §1)");
        String yml = read(ROOT.resolve("01_src/server/src/main/resources/application.yml"));
        assertTrue(yml.contains("webhook: ${SLACK_WEBHOOK_URL:}") && yml.contains("webhook-sales: ${SLACK_WEBHOOK_URL_SALES:}"),
                "같은 이름의 환경 변수, 기본 빈 값");
    }

    /** 317: README가 여러 노드 공유 상태를 250(남은 일)이 아니라 317(한 것)로 가리킨다 */
    @Test
    void readmePointsToSharedStateDoc() throws Exception {
        String readme = read(DEPLOY.resolve("README.md"));
        assertTrue(readme.contains("**317**로 DB에 옮겼다"), "§4 노드 더하기");
        assertTrue(readme.contains("317 뒤에는 노드 둘이 같은 상태를 본다"), "§9 겹치는 동안");
        assertFalse(readme.contains("250을 먼저 한다"), "남은 일이 아니다");
        assertTrue(readme.contains("`open_results`는 늘 0"), "§8 드레인 설명");
    }

    /** 287 §5-2: 운영 설정은 X-Forwarded-*를 믿지 않는다 (AdminGuard 루프백 검사·IP 제한) */
    @Test
    @SuppressWarnings("unchecked")
    void prodIgnoresForwardedHeaders() throws Exception {
        Map<String, Object> prod = (Map<String, Object>) new Yaml()
                .load(read(ROOT.resolve("01_src/server/src/main/resources/application-prod.yml")));
        assertEquals("none", map(prod, "server").get("forward-headers-strategy"));
    }
}
