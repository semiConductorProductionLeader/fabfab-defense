package com.fabdefense.server.econ;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.concurrent.TimeUnit;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 헤드리스 Godot으로 클라이언트 시뮬레이션을 그대로 다시 돌린다 (37 §5).
 * godot --headless --path client-dir -s res://tools/verify_replay.gd -- &lt;녹화 파일&gt; → VERIFY_RESULT {json}
 */
public final class GodotReplayVerifier implements ReplayVerifier {
    private static final ObjectMapper JSON = JsonMapper.builder().build();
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

    @Override
    public Result verify(String recordingJson) throws Exception {
        Path in = Files.createTempFile("fd-replay-", ".json");
        Path out = Files.createTempFile("fd-replay-", ".out");
        Process proc = null;
        try {
            Files.writeString(in, recordingJson, StandardCharsets.UTF_8);
            proc = new ProcessBuilder(godotBin, "--headless", "--path", clientDir.toString(), "-s",
                    "res://tools/verify_replay.gd", "--", in.toAbsolutePath().toString())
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

    /** 출력에서 VERIFY_RESULT 줄을 찾는다. VERIFY_ERROR·없음은 예외 */
    static Result parse(String output) throws IOException {
        for (String line : output.split("\\R")) {
            if (line.startsWith(RESULT)) {
                JsonNode r = JSON.readTree(line.substring(RESULT.length()));
                return new Result(r.get("outcome").intValue(), r.get("wave").longValue(),
                        r.get("fast_boss_kills").longValue(), r.get("data_hash").longValue(),
                        r.get("final_hash").longValue(), r.get("turns").longValue());
            }
            if (line.startsWith(ERROR)) {
                throw new IOException("replay error: " + line.substring(ERROR.length()));
            }
        }
        throw new IOException("no VERIFY_RESULT in replay output");
    }
}
