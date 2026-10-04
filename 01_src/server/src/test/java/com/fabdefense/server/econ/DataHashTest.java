package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;

/** 289 §1-2: 배포 도구 tools/data_version.sh가 서버 DataHash와 같은 판 버전을 찍는다 */
class DataHashTest {
    @Test
    void scriptMatchesServerVersion() throws Exception {
        Path script = Path.of("tools/data_version.sh");
        assumeTrue(Files.isExecutable(script) && Files.isExecutable(Path.of("/usr/bin/python3")), "python3 없음");
        Process p = new ProcessBuilder(script.toString()).redirectErrorStream(true).start();
        String out = new String(p.getInputStream().readAllBytes(), StandardCharsets.UTF_8).trim();
        assertEquals(0, p.waitFor(), out);
        assertEquals(DataHash.version(Path.of("../client/data")), out);
    }
}
