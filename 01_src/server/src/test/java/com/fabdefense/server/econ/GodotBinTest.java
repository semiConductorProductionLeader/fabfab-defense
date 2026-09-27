package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.*;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** econ.godot-bin 찾기: IDE에서 띄운 서버는 셸 PATH가 없어 기본값 "godot"을 못 찾는다 → 보상 검증이 늘 실패했다 */
class GodotBinTest {
    @TempDir
    Path tmp;

    Path exe(Path dir, String name) throws Exception {
        Files.createDirectories(dir);
        Path p = Files.createFile(dir.resolve(name));
        p.toFile().setExecutable(true);
        return p;
    }

    @Test
    void pathWithSlashIsUsedAsIs() {
        assertEquals("/x/Godot", GodotReplayVerifier.resolveBin("/x/Godot", "", List.of()));
    }

    @Test
    void nameIsFoundOnPath() throws Exception {
        Path g = exe(tmp.resolve("bin"), "godot");
        assertEquals(g.toString(), GodotReplayVerifier.resolveBin("godot", "/nope:" + tmp.resolve("bin"), List.of()));
    }

    @Test
    void notOnPathFallsBackToInstalledApp() throws Exception {
        Path app = exe(tmp.resolve("Godot.app/Contents/MacOS"), "Godot");
        assertEquals(app.toString(),
                GodotReplayVerifier.resolveBin("godot", "/nope", List.of(tmp.resolve("missing"), app)));
    }

    @Test
    void nothingFoundKeepsConfigured() {
        assertEquals("godot", GodotReplayVerifier.resolveBin("godot", "/nope", List.of(tmp.resolve("missing"))));
        assertFalse(GodotReplayVerifier.found("godot", "/nope"));
    }
}
