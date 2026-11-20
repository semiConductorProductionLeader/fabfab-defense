package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import org.junit.jupiter.api.Test;

class GodotReplayVerifierTest {
    @Test
    void parseFindsResultLine() throws Exception {
        ReplayVerifier.Result r = GodotReplayVerifier.parse("""
                Godot Engine v4.7.2 - https://godotengine.org
                VERIFY_RESULT {"data_hash":123,"fast_boss_kills":1,"final_hash":99,"outcome":2,"turns":600,"wave":7}
                """);
        assertEquals(new ReplayVerifier.Result(2, 7, 1, 123, 99, 600), r);
        assertEquals(List.of(), r.units(), "옛 결과(units 없음)");
    }

    /** 213 §3: 자리별 쓴 유닛 */
    @Test
    void parseReadsUnits() throws Exception {
        ReplayVerifier.Result r = GodotReplayVerifier.parse("""
                VERIFY_RESULT {"data_hash":1,"fast_boss_kills":0,"final_hash":2,"outcome":1,"turns":3,"wave":4,"units":[["silicon","alloy"],[]]}
                """);
        assertEquals(List.of(List.of("silicon", "alloy"), List.of()), r.units());
    }

    @Test
    void parseErrorsAndMissing() {
        IOException e = assertThrows(IOException.class, () -> GodotReplayVerifier.parse("x\nVERIFY_ERROR turns\n"));
        assertEquals("replay error: turns", e.getMessage());
        assertThrows(IOException.class, () -> GodotReplayVerifier.parse("Godot Engine\n"));
    }

    @Test
    void timeoutKillsProcess() throws Exception {
        Path sh = Files.createTempFile("fake-godot", ".sh");
        Files.writeString(sh, "#!/bin/sh\nsleep 10\n");
        sh.toFile().setExecutable(true);
        try {
            GodotReplayVerifier v = new GodotReplayVerifier(sh.toString(), Path.of("."), 300);
            long t0 = System.currentTimeMillis();
            IOException e = assertThrows(IOException.class, () -> v.verify("{}"));
            assertEquals("replay timed out after 300ms", e.getMessage());
            assertEquals(true, System.currentTimeMillis() - t0 < 5000);
        } finally {
            Files.deleteIfExists(sh);
        }
    }

    /** 실제 Godot 재생 한 번 (GODOT 환경 변수 또는 macOS 기본 위치에 있을 때만) */
    @Test
    void realGodotReplaysBotRecording() throws Exception {
        String bin = System.getenv("GODOT");
        if (bin == null) {
            bin = "/Applications/Godot.app/Contents/MacOS/Godot";
        }
        Path rec = Path.of("../client/assets/replays/partner_bot.json");
        assumeTrue(Files.isExecutable(Path.of(bin)) && Files.exists(rec), "Godot 없음");
        assumeTrue(Files.isDirectory(Path.of("../client/.godot")), "클라이언트 --import 안 됨");
        GodotReplayVerifier v = new GodotReplayVerifier(bin, Path.of("../client"), 120_000);
        ReplayVerifier.Result r = v.verify(Files.readString(rec));
        assertEquals(11, r.wave()); // 294 §9: 적 체력이 낮아져 같은 6000턴에 한 웨이브 더 감
        assertEquals(6000, r.turns());
        // 289 §1: 서버가 셈한 데이터 해시가 Godot 재생의 data_hash와 같아야 판 버전 검사가 맞는다
        assertEquals(DataHash.of(Path.of("../client/data")), r.dataHash());
    }

    /**
     * 342 §2-3: 서버가 만든 오늘의 도전 설정(수정자)이 실제 재생에 들어간다 — 아무것도 안 둔 판이 카운터 한도 −30으로 더 일찍 진다.
     * 모르는 수정자 id는 재생 오류 (VerifyReplay.check)
     */
    @Test
    void realGodotReplaysDailyModifiers() throws Exception {
        String bin = System.getenv("GODOT");
        if (bin == null) {
            bin = "/Applications/Godot.app/Contents/MacOS/Godot";
        }
        assumeTrue(Files.isExecutable(Path.of(bin)), "Godot 없음");
        assumeTrue(Files.isDirectory(Path.of("../client/.godot")), "클라이언트 --import 안 됨");
        long day = 20406;
        while (!DailyChallenge.modifiers(day).get(1).equals("tight_counter")) {
            day++;
        }
        java.util.Map<String, Object> config = new java.util.LinkedHashMap<>(DailyChallenge.config(day, TestEcon.DATA, 2));
        GodotReplayVerifier v = new GodotReplayVerifier(bin, Path.of("../client"), 120_000);
        tools.jackson.databind.ObjectMapper json = tools.jackson.databind.json.JsonMapper.builder().build();
        java.util.function.Function<java.util.Map<String, Object>, String> rec = c -> json.writeValueAsString(
                java.util.Map.of("version", 1, "config", c, "final_turn", 100000, "turns", List.of()));
        ReplayVerifier.Result daily = v.verify(rec.apply(config));
        config.remove("modifiers");
        ReplayVerifier.Result plain = v.verify(rec.apply(config));
        assertEquals(true, daily.outcome() != MetaRules.OUTCOME_NONE && plain.outcome() != MetaRules.OUTCOME_NONE);
        assertEquals(true, daily.turns() < plain.turns(), daily.turns() + " < " + plain.turns());
        config.put("modifiers", List.of("no_such_rule"));
        assertThrows(IOException.class, () -> v.verify(rec.apply(config)));
    }

    /** 329 §3-3: 다른 데이터 폴더로 재생 (--data-dir) — 결과의 data_hash가 그 폴더 해시 */
    @Test
    void realGodotReplaysWithOtherDataDir(@org.junit.jupiter.api.io.TempDir Path tmp) throws Exception {
        String bin = System.getenv("GODOT");
        if (bin == null) {
            bin = "/Applications/Godot.app/Contents/MacOS/Godot";
        }
        Path rec = Path.of("../client/assets/replays/partner_bot.json");
        assumeTrue(Files.isExecutable(Path.of(bin)) && Files.exists(rec), "Godot 없음");
        assumeTrue(Files.isDirectory(Path.of("../client/.godot")), "클라이언트 --import 안 됨");
        try (var files = Files.list(Path.of("../client/data"))) {
            for (Path f : files.filter(p -> p.toString().endsWith(".json")).toList()) {
                Files.copy(f, tmp.resolve(f.getFileName()));
            }
        }
        Path rules = tmp.resolve("rules.json");
        String text = Files.readString(rules);
        String changed = text.replaceFirst("\"start_coins\": *([0-9]+)", "\"start_coins\": 1$1");
        assertEquals(false, changed.equals(text), "start_coins를 찾았다");
        Files.writeString(rules, changed);
        GodotReplayVerifier v = new GodotReplayVerifier(bin, Path.of("../client"), 120_000);
        ReplayVerifier.Result r = v.verify(Files.readString(rec), tmp);
        assertEquals(6000, r.turns());
        assertEquals(DataHash.of(tmp), r.dataHash());
        assertEquals(false, DataHash.of(tmp) == DataHash.of(Path.of("../client/data")));
    }

    /**
     * 345 §6 (리뷰 고침): 1.0.10(PROTOCOL 6)의 녹화를 이 코드(PROTOCOL 7)로 그 데이터 폴더를 써서 재생하면 그때 기기가 적은
     * 끝 해시와 같다 — 그래서 p6 장부 줄을 재생할 수 있는 앞머리로 둔다 (Economy.REPLAYABLE_PROTOCOLS)
     */
    @Test
    void realGodotReplaysProtocol6RecordingWithItsData() throws Exception {
        String bin = System.getenv("GODOT");
        if (bin == null) {
            bin = "/Applications/Godot.app/Contents/MacOS/Godot";
        }
        Path p6 = Path.of("../client/tests/fixtures/p6_721301699");
        assumeTrue(Files.isExecutable(Path.of(bin)) && Files.isDirectory(p6), "Godot 없음");
        assumeTrue(Files.isDirectory(Path.of("../client/.godot")), "클라이언트 --import 안 됨");
        String rec = Files.readString(p6.resolve("recording.json"));
        tools.jackson.databind.JsonNode d = tools.jackson.databind.json.JsonMapper.builder().build().readTree(rec);
        GodotReplayVerifier v = new GodotReplayVerifier(bin, Path.of("../client"), 120_000);
        ReplayVerifier.Result r = v.verify(rec, p6);
        assertEquals(721301699L, r.dataHash());
        assertEquals(DataHash.of(p6), r.dataHash());
        assertEquals(d.get("final_turn").longValue(), r.turns());
        assertEquals(d.get("final_hash").longValue(), r.finalHash(), "p6 기기가 적은 끝 해시");
        assertEquals(11, r.wave());
    }
}
