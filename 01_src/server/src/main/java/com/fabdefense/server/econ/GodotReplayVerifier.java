package com.fabdefense.server.econ;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.io.File;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 헤드리스 Godot으로 클라이언트 시뮬레이션을 그대로 다시 돌린다 (37 §5).
 * godot --headless --path client-dir -s res://tools/verify_replay.gd -- &lt;녹화 파일&gt; → VERIFY_RESULT {json}
 */
public final class GodotReplayVerifier implements ReplayVerifier {
    private static final ObjectMapper JSON = JsonMapper.builder().build();
    private static final Logger log = LoggerFactory.getLogger(GodotReplayVerifier.class);
    /** PATH에 없을 때 찾아볼 설치 위치 (IDE에서 띄운 서버는 셸 PATH를 못 받는다) */
    static final List<Path> INSTALLED = List.of(Path.of("/Applications/Godot.app/Contents/MacOS/Godot"),
            Path.of("/usr/local/bin/godot"), Path.of("/usr/bin/godot"));
    static final String RESULT = "VERIFY_RESULT ";
    static final String ERROR = "VERIFY_ERROR ";

    private final String godotBin;
    private final Path clientDir;
    private final long timeoutMs;

    public GodotReplayVerifier(String godotBin, Path clientDir, long timeoutMs) {
        this.godotBin = godotBin;
        this.clientDir = clientDir;
        this.timeoutMs = timeoutMs;
    }

    /** 설정값(econ.godot-bin)을 실제 실행 파일로. 못 찾으면 경고를 남긴다 — 그대로면 모든 판 보상이 VERIFY_UNAVAILABLE */
    public static GodotReplayVerifier fromConfig(String godotBin, Path clientDir, long timeoutMs) {
        String path = System.getenv("PATH");
        String bin = resolveBin(godotBin, path == null ? "" : path, INSTALLED);
        if (!found(bin, path == null ? "" : path)) {
            log.warn("보상 검증용 Godot을 찾지 못했다: econ.godot-bin={} — GODOT 환경 변수나 econ.godot-bin에 실행 파일 경로를 넣는다."
                    + " 이대로면 판 보상이 모두 '보상을 확인하지 못했습니다'가 된다", godotBin);
        } else if (!bin.equals(godotBin)) {
            log.info("econ.godot-bin={}이 PATH에 없어 {}을 쓴다", godotBin, bin);
        }
        return new GodotReplayVerifier(bin, clientDir, timeoutMs);
    }

    /** 경로(/ 포함)면 그대로, 이름이면 PATH에서, 없으면 설치 위치에서. 아무 데도 없으면 설정값 그대로 */
    static String resolveBin(String configured, String pathEnv, List<Path> installed) {
        if (configured.contains("/")) {
            return configured;
        }
        for (String dir : pathEnv.split(File.pathSeparator)) {
            if (!dir.isEmpty() && Files.isExecutable(Path.of(dir, configured))) {
                return Path.of(dir, configured).toString();
            }
        }
        for (Path p : installed) {
            if (Files.isExecutable(p)) {
                return p.toString();
            }
        }
        return configured;
    }

    /** 실행할 수 있는 파일인지 (경로면 그 파일, 이름이면 PATH) */
    static boolean found(String bin, String pathEnv) {
        return !resolveBin(bin, pathEnv, List.of()).equals(bin) || (bin.contains("/") && Files.isExecutable(Path.of(bin)));
    }

    @Override
    public Result verify(String recordingJson) throws Exception {
        return verify(recordingJson, null);
    }

    /** dataDir가 있으면 verify_replay.gd에 --data-dir=를 준다 (329 §3-3) */
    @Override
    public Result verify(String recordingJson, Path dataDir) throws Exception {
        Path in = Files.createTempFile("fd-replay-", ".json");
        Path out = Files.createTempFile("fd-replay-", ".out");
        Process proc = null;
        try {
            Files.writeString(in, recordingJson, StandardCharsets.UTF_8);
            proc = new ProcessBuilder(command(in, dataDir))
                    .redirectErrorStream(true)
                    .redirectOutput(out.toFile())
                    .start();
            if (!proc.waitFor(timeoutMs, TimeUnit.MILLISECONDS)) {
                proc.destroyForcibly();
                proc.waitFor(5, TimeUnit.SECONDS);
                throw new IOException("replay timed out after " + timeoutMs + "ms");
            }
            return parse(Files.readString(out, StandardCharsets.UTF_8));
        } finally {
            // 끼어들기(서버 종료) 등으로 나가도 Godot 프로세스를 남기지 않는다
            if (proc != null && proc.isAlive()) {
                proc.destroyForcibly();
            }
            Files.deleteIfExists(in);
            Files.deleteIfExists(out);
        }
    }

    /** Godot 실행 줄. 데이터 폴더는 녹화 파일 뒤에 --data-dir=&lt;절대 경로&gt; */
    List<String> command(Path recording, Path dataDir) {
        List<String> cmd = new ArrayList<>(List.of(godotBin, "--headless", "--path", clientDir.toString(), "-s",
                "res://tools/verify_replay.gd", "--", recording.toAbsolutePath().toString()));
        if (dataDir != null) {
            cmd.add("--data-dir=" + dataDir.toAbsolutePath());
        }
        return cmd;
    }

    /** [[id…], …] → 자리별 목록. 없거나 모양이 다르면 빈 목록 (213 §3: 쓴 유닛 없이) */
    static List<List<String>> units(JsonNode u) {
        List<List<String>> out = new ArrayList<>();
        if (u == null || !u.isArray()) {
            return out;
        }
        for (JsonNode seat : u) {
            List<String> ids = new ArrayList<>();
            if (seat.isArray()) {
                for (JsonNode id : seat) {
                    if (id.isString()) {
                        ids.add(id.asString());
                    }
                }
            }
            out.add(ids);
        }
        return out;
    }

    /** 출력에서 VERIFY_RESULT 줄을 찾는다. VERIFY_ERROR·없음은 예외 */
    static Result parse(String output) throws IOException {
        for (String line : output.split("\\R")) {
            if (line.startsWith(RESULT)) {
                JsonNode r = JSON.readTree(line.substring(RESULT.length()));
                return new Result(r.get("outcome").intValue(), r.get("wave").longValue(),
                        r.get("fast_boss_kills").longValue(), r.get("data_hash").longValue(),
                        r.get("final_hash").longValue(), r.get("turns").longValue(), units(r.get("units")));
            }
            if (line.startsWith(ERROR)) {
                throw new IOException("replay error: " + line.substring(ERROR.length()));
            }
        }
        throw new IOException("no VERIFY_RESULT in replay output");
    }
}
