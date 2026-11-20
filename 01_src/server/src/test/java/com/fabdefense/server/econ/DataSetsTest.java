package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.store.JdbcDataSetStore;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Base64;
import java.util.Map;
import java.util.zip.Deflater;
import java.util.zip.GZIPInputStream;
import java.util.zip.GZIPOutputStream;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** 329 §2·§3-1·§3-3: 묶음 만들기·풀기, 장부 표(H2 — PostgreSQL은 하위 클래스), 다른 노드 버전 보기, 버전 폴더 풀기 */
class DataSetsTest {
    static final Path REAL = Path.of("../client/data");
    static int db;
    long clock = 1000;

    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:datasets" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        return h2;
    }

    /** 실제 데이터 사본에서 rules.json 숫자 하나를 바꾼 폴더 */
    static Path tweaked(Path tmp) throws IOException {
        Path dir = Files.createDirectories(tmp.resolve("tweaked"));
        for (String f : DataHash.FILES) {
            Files.copy(REAL.resolve(f), dir.resolve(f));
        }
        String rules = Files.readString(dir.resolve("rules.json"));
        String changed = rules.replaceFirst("\"start_coins\": *([0-9]+)", "\"start_coins\": 1$1");
        assertNotEquals(rules, changed, "start_coins를 찾았다");
        Files.writeString(dir.resolve("rules.json"), changed);
        return dir;
    }

    @Test
    void bundleRoundTripsBytesAndVersion() throws Exception {
        DataSets.Bundle b = DataSets.fromDir(REAL);
        assertEquals(DataHash.version(REAL), b.version());
        assertTrue(b.z().length() < 40_000, "gzip+base64는 작다: " + b.z().length());
        Map<String, byte[]> files = DataSets.decode(b.z());
        assertEquals(DataHash.FILES, java.util.List.copyOf(files.keySet()), "FILES 순서");
        for (String f : DataHash.FILES) {
            assertArrayEquals(Files.readAllBytes(REAL.resolve(f)), files.get(f), f);
        }
    }

    @Test
    void decodeRejectsBrokenBundles() throws Exception {
        assertThrows(IOException.class, () -> DataSets.decode("!!!"), "base64 아님");
        assertThrows(IOException.class,
                () -> DataSets.decode(Base64.getEncoder().encodeToString("plain".getBytes(StandardCharsets.UTF_8))),
                "gzip 아님");
        assertThrows(IOException.class, () -> DataSets.decode(gz("[1,2]")), "객체 아님");
        assertThrows(IOException.class, () -> DataSets.decode(gz("{\"units.json\":\"[]\"}")), "파일 빠짐");
        assertThrows(IOException.class, () -> DataSets.decode(gz("{not json")), "JSON 아님");
    }

    static String gz(String text) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try (GZIPOutputStream g = new GZIPOutputStream(out)) {
            g.write(text.getBytes(StandardCharsets.UTF_8));
        }
        return Base64.getEncoder().encodeToString(out.toByteArray());
    }

    @Test
    void storeKeepsEveryNodeVersion(@TempDir Path tmp) throws Exception {
        DataSource ds = newDataSource();
        JdbcDataSetStore store = new JdbcDataSetStore(ds);
        new JdbcDataSetStore(ds); // 두 번 만들어도 된다
        DataSets.Bundle a = DataSets.fromDir(REAL);
        DataSets.Bundle b = DataSets.fromDir(tweaked(tmp));
        assertNotEquals(a.version(), b.version());
        DataSets nodeA = new DataSets(store, a, tmp.resolve("a"), () -> clock);
        assertEquals(java.util.Set.of(a.version()), nodeA.versions());
        // 다른 노드가 새 데이터로 켠다
        DataSets nodeB = new DataSets(new JdbcDataSetStore(ds), b, tmp.resolve("b"), () -> clock);
        assertTrue(nodeB.has(a.version()), "B는 켤 때 읽어 A 버전을 안다");
        assertEquals(a.z(), nodeB.bundle(a.version()));
        // A는 메모리 장부: 없는 버전을 물으면 MISS_REFRESH_MS 뒤에 다시 읽는다
        assertFalse(nodeA.has(b.version()), "방금 읽었다");
        clock += DataSets.MISS_REFRESH_MS;
        assertTrue(nodeA.has(b.version()), "없는 버전 → 다시 읽음");
        assertEquals(b.z(), nodeA.bundle(b.version()));
        assertNull(nodeA.bundle("p7-1"));
        assertNull(nodeA.bundle(null));
        // 다시 켜면 seen_at만 (줄 수 그대로), 같은 버전 다른 묶음은 false·그대로
        long created = store.times().get(a.version())[0];
        assertTrue(store.put(a.version(), a.z(), 5000));
        assertFalse(store.put(a.version(), b.z(), 6000), "같은 버전 다른 글");
        assertEquals(a.z(), store.readAll().get(a.version()));
        assertEquals(created, store.times().get(a.version())[0]);
        assertEquals(6000, store.times().get(a.version())[1]);
        assertEquals(2, store.readAll().size());
    }

    @Test
    void dirForUnpacksOnceAndChecksHash(@TempDir Path tmp) throws Exception {
        Path t = tweaked(tmp);
        DataSets.Bundle own = DataSets.fromDir(REAL);
        DataSets.Bundle other = DataSets.fromDir(t);
        Map<String, String> rows = new java.util.HashMap<>(Map.of(other.version(), other.z(), "p7-7", own.z()));
        DataSets ds = new DataSets(new DataSets.Store() {
            @Override
            public boolean put(String version, String bundle, long nowMs) {
                return true;
            }

            @Override
            public Map<String, String> readAll() {
                return rows;
            }
        }, own, tmp.resolve("fd-data"), () -> clock);
        Path dir = ds.dirFor(other.version());
        assertEquals(tmp.resolve("fd-data").resolve(other.version()), dir);
        assertEquals(DataHash.of(t), DataHash.of(dir));
        assertFalse(Files.exists(tmp.resolve("fd-data").resolve(other.version() + ".tmp")));
        assertSame(dir, ds.dirFor(other.version()), "한 번만 푼다");
        assertNull(ds.dirFor("p7-7"), "해시가 버전과 다르다");
        assertFalse(Files.exists(tmp.resolve("fd-data").resolve("p7-7")));
        assertNull(ds.dirFor("p7-8"), "장부에 없음");
        assertNull(ds.dirFor("../etc"), "버전 모양 아님");
        assertNull(ds.dirFor(null));
        DataSets.deleteTree(dir);
        Path again = ds.dirFor(other.version());
        assertEquals(dir, again, "임시 폴더 청소로 사라지면 다시 푼다");
        assertEquals(DataHash.of(t), DataHash.of(again));
    }

    /** 리뷰 고침: 쓰기 실패(임시 폴더를 못 씀)는 이 프로세스 내내 막지 않는다 — 다음에 다시 푼다 */
    @Test
    void dirForRetriesAfterWriteFailure(@TempDir Path tmp) throws Exception {
        Path t = tweaked(tmp);
        DataSets.Bundle own = DataSets.fromDir(REAL);
        DataSets.Bundle other = DataSets.fromDir(t);
        Path base = tmp.resolve("fd-data");
        Files.writeString(base, "not a folder");
        DataSets ds = new DataSets(new DataSets.Store() {
            @Override
            public boolean put(String version, String bundle, long nowMs) {
                return true;
            }

            @Override
            public Map<String, String> readAll() {
                return Map.of(other.version(), other.z());
            }
        }, own, base, () -> clock);
        assertNull(ds.dirFor(other.version()), "쓸 수 없다");
        Files.delete(base);
        assertEquals(base.resolve(other.version()), ds.dirFor(other.version()), "다시 푼다");
    }

    /** 리뷰 고침: 같은 버전 줄의 묶음 글이 달라도(gzip 바이트) 푼 파일이 같으면 같은 묶음 */
    @Test
    void sameFilesComparesUnpackedBytes(@TempDir Path tmp) throws Exception {
        DataSets.Bundle own = DataSets.fromDir(REAL);
        byte[] raw;
        try (GZIPInputStream in = new GZIPInputStream(new ByteArrayInputStream(Base64.getDecoder().decode(own.z())))) {
            raw = in.readAllBytes();
        }
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try (GZIPOutputStream gz = new GZIPOutputStream(out) {
            {
                def.setLevel(Deflater.BEST_SPEED);
            }
        }) {
            gz.write(raw);
        }
        String other = Base64.getEncoder().encodeToString(out.toByteArray());
        assertNotEquals(own.z(), other, "다른 압축 수준 = 다른 글");
        assertTrue(DataSets.sameFiles(own.z(), other));
        assertFalse(DataSets.sameFiles(own.z(), DataSets.fromDir(tweaked(tmp)).z()));
        assertFalse(DataSets.sameFiles(own.z(), null));
    }
}
