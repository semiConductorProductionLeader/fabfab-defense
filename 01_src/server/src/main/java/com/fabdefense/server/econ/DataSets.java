package com.fabdefense.server.econ;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.Arrays;
import java.util.Base64;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.LongSupplier;
import java.util.regex.Pattern;
import java.util.stream.Stream;
import java.util.zip.GZIPInputStream;
import java.util.zip.GZIPOutputStream;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 데이터 묶음 장부 (구현사항 329 §3-1): 판 버전 → 데이터 9파일 묶음 (base64(gzip(JSON {파일 이름: 글}))).
 * 노드가 켤 때 자기 묶음을 넣는다. 표 전체를 메모리에 두고 REFRESH_MS마다 다시 읽는다 (없는 버전을 물으면 MISS_REFRESH_MS마다).
 * 다른 버전 판 재생 (§3-3): 묶음을 baseDir/&lt;버전&gt;/에 한 번 풀어 그 폴더를 준다.
 */
public final class DataSets {
    private static final Logger log = LoggerFactory.getLogger(DataSets.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    /** 장부 표 (329 §3-1) */
    public interface Store {
        /** 없으면 넣고, 있으면 seen_at만 고친다. 있는 줄의 묶음이 다르면 false (그 줄은 그대로) */
        boolean put(String version, String bundle, long nowMs);

        /** 버전 → 묶음 */
        Map<String, String> readAll();
    }

    /** 묶음 하나: 판 버전과 base64(gzip(JSON)) */
    public record Bundle(String version, String z) {
    }

    static final long REFRESH_MS = 60_000;
    /** 장부에 없는 버전을 물었을 때 다시 읽는 간격 (다른 노드가 방금 넣은 버전, 롤링 배포) */
    static final long MISS_REFRESH_MS = 5_000;
    /** 판 버전 모양 p&lt;PROTOCOL&gt;-&lt;해시&gt; */
    public static final Pattern VERSION = Pattern.compile("p[0-9]{1,4}-[0-9]{1,10}");
    /** 풀었을 때 최대 크기 (지금 약 112KB) */
    static final int MAX_INFLATED = 4 * 1024 * 1024;

    private final Store store;
    private final LongSupplier clockMs;
    private final Path baseDir;
    private final Bundle own;
    private volatile Map<String, String> bundles = Map.of();
    private volatile long loadedAt;
    private final AtomicBoolean refreshing = new AtomicBoolean();
    /** 이 프로세스에서 푼 버전 폴더 */
    private final Map<String, Path> dirs = new ConcurrentHashMap<>();
    /** 풀다가 해시가 틀린 버전 (다시 풀지 않는다) */
    private final Set<String> badDirs = ConcurrentHashMap.newKeySet();

    /** store가 null이면 자기 묶음만 (DB 없는 시험) */
    public DataSets(Store store, Bundle own, Path baseDir, LongSupplier clockMs) {
        this.store = store;
        this.own = own;
        this.baseDir = baseDir;
        this.clockMs = clockMs;
        if (store != null && !store.put(own.version(), own.z(), System.currentTimeMillis())
                && !sameFiles(store.readAll().get(own.version()), own.z())) {
            // 같은 파일이라도 gzip 바이트는 JDK·zlib에 따라 다를 수 있다 — 푼 파일이 다를 때만 알린다
            log.warn("데이터 장부: {} 줄의 묶음이 이 노드 파일과 다르다 (같은 해시, 다른 파일) — 장부 줄 그대로", own.version());
        }
        reload();
    }

    /** 데이터 폴더의 9파일 → 묶음 (버전은 DataHash와 같은 값 — 묶음에 넣은 그 바이트로 셈) */
    public static Bundle fromDir(Path dataDir) {
        Map<String, byte[]> bytes = new LinkedHashMap<>();
        Map<String, String> files = new LinkedHashMap<>();
        for (String f : DataHash.FILES) {
            try {
                byte[] b = Files.readAllBytes(dataDir.resolve(f));
                bytes.put(f, b);
                // 바른 UTF-8이어야 글로 묶었다 다시 바이트로 풀 때 같은 바이트다 (틀리면 예외)
                files.put(f, StandardCharsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(b)).toString());
            } catch (IOException e) {
                throw new UncheckedIOException("data file " + f, e);
            }
        }
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try (GZIPOutputStream gz = new GZIPOutputStream(out)) {
            gz.write(JSON.writeValueAsBytes(files));
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
        return new Bundle(Economy.VERSION_PREFIX + DataHash.of(bytes), Base64.getEncoder().encodeToString(out.toByteArray()));
    }

    /** 두 묶음을 풀면 같은 파일인가 (깨졌으면 false) */
    static boolean sameFiles(String a, String b) {
        if (a == null || b == null) {
            return false;
        }
        try {
            Map<String, byte[]> x = decode(a);
            Map<String, byte[]> y = decode(b);
            for (String f : DataHash.FILES) {
                if (!Arrays.equals(x.get(f), y.get(f))) {
                    return false;
                }
            }
            return true;
        } catch (IOException e) {
            return false;
        }
    }

    /** 묶음 → 파일 이름 → 바이트 (9파일 모두). 모양이 틀리면 IOException */
    public static Map<String, byte[]> decode(String z) throws IOException {
        byte[] gz;
        try {
            gz = Base64.getDecoder().decode(z);
        } catch (IllegalArgumentException e) {
            throw new IOException("bundle base64", e);
        }
        byte[] raw;
        try (InputStream in = new GZIPInputStream(new ByteArrayInputStream(gz))) {
            raw = in.readNBytes(MAX_INFLATED + 1);
        }
        if (raw.length > MAX_INFLATED) {
            throw new IOException("bundle too large");
        }
        JsonNode root;
        try {
            root = JSON.readTree(raw);
        } catch (RuntimeException e) {
            throw new IOException("bundle json", e);
        }
        if (root == null || !root.isObject()) {
            throw new IOException("bundle is not an object");
        }
        Map<String, byte[]> out = new LinkedHashMap<>();
        for (String f : DataHash.FILES) {
            JsonNode v = root.get(f);
            if (v == null || !v.isString()) {
                throw new IOException("bundle misses " + f);
            }
            out.put(f, v.asString().getBytes(StandardCharsets.UTF_8));
        }
        return out;
    }

    public String ownVersion() {
        return own.version();
    }

    /** 그 버전 묶음 (없으면 null) */
    public String bundle(String version) {
        if (version == null) {
            return null;
        }
        if (version.equals(own.version())) {
            return own.z();
        }
        return lookup(version);
    }

    /** 장부에 있나 (자기 버전 포함) */
    public boolean has(String version) {
        return bundle(version) != null;
    }

    /** 장부 버전 목록 (운영 로그·시험) */
    public Set<String> versions() {
        refreshIfStale(REFRESH_MS);
        return bundles.keySet();
    }

    /**
     * 그 버전 데이터를 푼 폴더 (329 §3-3). 장부에 없으면 null. 풀어 보니 묶음이 깨졌거나 해시가 버전과 다르면 null
     * (ERROR 로그, 이 프로세스에서 다시 풀지 않음). 쓰기 실패(임시 폴더 가득 참 등)는 다음에 다시 푼다.
     * 프로세스마다 한 번 푼다 — 폴더가 사라졌으면 다시 푼다
     */
    public Path dirFor(String version) {
        if (version == null || !VERSION.matcher(version).matches() || badDirs.contains(version)) {
            return null;
        }
        Path have = unpacked(version);
        if (have != null) {
            return have;
        }
        String z = bundle(version);
        if (z == null) {
            return null;
        }
        synchronized (this) {
            have = unpacked(version);
            if (have != null || badDirs.contains(version)) {
                return have;
            }
            Map<String, byte[]> files;
            try {
                files = decode(z);
            } catch (IOException e) {
                log.error("데이터 장부: {} 묶음이 깨졌다 — 그 버전은 재생하지 않는다", version, e);
                badDirs.add(version);
                return null;
            }
            Path dir = baseDir.resolve(version);
            Path tmp = baseDir.resolve(version + ".tmp");
            try {
                deleteTree(tmp);
                Files.createDirectories(tmp);
                for (Map.Entry<String, byte[]> f : files.entrySet()) {
                    Files.write(tmp.resolve(f.getKey()), f.getValue());
                }
                String prefix = version.substring(0, version.indexOf('-') + 1);
                String got = prefix + DataHash.of(tmp);
                if (!got.equals(version)) {
                    log.error("데이터 장부: {} 묶음을 풀어 보니 해시가 {} — 그 버전은 재생하지 않는다", version, got);
                    badDirs.add(version);
                    deleteTree(tmp);
                    return null;
                }
                deleteTree(dir);
                Files.move(tmp, dir, StandardCopyOption.ATOMIC_MOVE);
                dirs.put(version, dir);
                log.info("데이터 장부: {} 를 {} 에 풀었다 (다른 버전 판 재생)", version, dir);
                return dir;
            } catch (IOException | RuntimeException e) {
                log.warn("데이터 장부: {} 를 {} 에 쓰지 못했다 — 다음에 다시", version, baseDir, e);
                return null;
            }
        }
    }

    /** 풀어 둔 폴더가 아직 있으면 그 폴더 (임시 폴더 청소로 사라졌으면 잊는다) */
    private Path unpacked(String version) {
        Path have = dirs.get(version);
        if (have != null && !Files.isRegularFile(have.resolve(DataHash.FILES.get(DataHash.FILES.size() - 1)))) {
            dirs.remove(version, have);
            return null;
        }
        return have;
    }

    private String lookup(String version) {
        refreshIfStale(REFRESH_MS);
        String z = bundles.get(version);
        if (z == null && VERSION.matcher(version).matches() && refreshIfStale(MISS_REFRESH_MS)) {
            z = bundles.get(version);
        }
        return z;
    }

    /** 마지막 읽기에서 gap이 지났으면 이 스레드 하나만 다시 읽는다. 다시 읽었으면 true */
    private boolean refreshIfStale(long gap) {
        if (store == null || clockMs.getAsLong() - loadedAt < gap || !refreshing.compareAndSet(false, true)) {
            return false;
        }
        try {
            reload();
            return true;
        } finally {
            refreshing.set(false);
        }
    }

    /** 장부를 다시 읽는다. 실패하면 지난 값 그대로 */
    public void reload() {
        Map<String, String> m = new LinkedHashMap<>();
        m.put(own.version(), own.z());
        try {
            if (store != null) {
                store.readAll().forEach(m::putIfAbsent);
            }
        } catch (RuntimeException e) {
            log.warn("데이터 장부 읽기 실패 (지난 값 그대로): {}", e.toString());
            loadedAt = clockMs.getAsLong();
            if (!bundles.isEmpty()) {
                return;
            }
        }
        bundles = Map.copyOf(m);
        loadedAt = clockMs.getAsLong();
    }

    static void deleteTree(Path p) throws IOException {
        if (!Files.exists(p)) {
            return;
        }
        try (Stream<Path> s = Files.walk(p)) {
            for (Path q : s.sorted(Comparator.reverseOrder()).toList()) {
                Files.delete(q);
            }
        }
    }
}
