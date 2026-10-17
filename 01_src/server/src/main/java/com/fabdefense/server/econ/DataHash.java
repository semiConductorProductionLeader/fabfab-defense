package com.fabdefense.server.econ;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;

/**
 * 클라이언트 데이터 해시 (구현사항 289 §1, 클라이언트 DataFiles.data_hash): 데이터 파일 9개를 이 순서로 바이트 그대로
 * FNV-1a 32비트 (StateHasher.add_bytes). 판 버전은 Economy.VERSION_PREFIX + 이 값.
 */
public final class DataHash {
    /** 클라이언트 DataFiles.FILES 순서 그대로 */
    public static final List<String> FILES = List.of("units.json", "recipes.json", "enemies.json", "waves.json",
            "rules.json", "map_fig8.json", "map_solo.json", "skills.json", "meta.json");
    static final long OFFSET = 2166136261L;
    static final long PRIME = 16777619L;
    static final long MASK32 = 0xFFFFFFFFL;

    private DataHash() {
    }

    /** 파일이 없으면 UncheckedIOException */
    public static long of(Path dataDir) {
        long h = OFFSET;
        for (String f : FILES) {
            byte[] bytes;
            try {
                bytes = Files.readAllBytes(dataDir.resolve(f));
            } catch (IOException e) {
                throw new UncheckedIOException("data file " + f, e);
            }
            for (byte b : bytes) {
                h ^= b & 0xFF;
                h = (h * PRIME) & MASK32;
            }
        }
        return h;
    }

    /** 파일 이름 → 바이트 (FILES 이름이 모두 있어야 한다) */
    public static long of(Map<String, byte[]> files) {
        long h = OFFSET;
        for (String f : FILES) {
            for (byte b : files.get(f)) {
                h ^= b & 0xFF;
                h = (h * PRIME) & MASK32;
            }
        }
        return h;
    }

    public static String version(Path dataDir) {
        return Economy.VERSION_PREFIX + of(dataDir);
    }
}
