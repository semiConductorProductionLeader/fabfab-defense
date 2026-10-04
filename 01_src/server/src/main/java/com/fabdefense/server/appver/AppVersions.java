package com.fabdefense.server.appver;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.LongSupplier;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * 앱 버전 정책 (구현사항 291 §4): 플랫폼(ios·android)마다 강제 기준 min·권장 기준 latest (마케팅 버전, §2).
 * 환경 변수가 처음 값이고 DB 줄(app_settings)이 이긴다. 노드마다 refreshMs마다 DB를 다시 읽는다 (welcome마다 읽지 않는다).
 * 키는 "&lt;플랫폼&gt;.&lt;칸&gt;" (예 "ios.min"), DB 이름은 앞에 "app.".
 */
public final class AppVersions {
    private static final Logger log = LoggerFactory.getLogger(AppVersions.class);

    public static final List<String> PLATFORMS = List.of("ios", "android");
    public static final List<String> FIELDS = List.of("min", "latest");
    /** 숫자 마디 1~4개, 마디마다 6자리까지 (서버는 엄격하게 — 넣는 쪽에서 틀린 값을 막는다) */
    private static final Pattern VERSION = Pattern.compile("[0-9]{1,6}(\\.[0-9]{1,6}){0,3}");
    public static final int MAX_LEN = 27;

    /** 운영자 보기 (§4-4): effective = 환경 + DB, db = 줄이 있는 칸만, updatedAt = 마지막 쓴 때 (초, 없으면 0) */
    public record View(Map<String, String> effective, Map<String, String> env, Map<String, String> db,
            long updatedAt) {
    }

    private final Map<String, String> env;
    private final AppVersionStore store;
    private final long refreshMs;
    /** 다시 읽기 간격 재기용 ms 시계 (지난 시간만 본다) */
    private final LongSupplier clock;
    private final AtomicBoolean refreshing = new AtomicBoolean();
    private volatile Map<String, Object> client = Map.of();
    private volatile long loadedAt;
    private volatile boolean loaded;

    /** store null이면 환경 값만 (운영자 바꾸기 없음) */
    public AppVersions(AppVersionProperties p, AppVersionStore store, LongSupplier clock) {
        Map<String, String> e = new LinkedHashMap<>();
        e.put("ios.min", p.minIos());
        e.put("ios.latest", p.latestIos());
        e.put("android.min", p.minAndroid());
        e.put("android.latest", p.latestAndroid());
        String err = check(e);
        if (err != null) {
            // 틀린 값으로 조용히 끄지 않는다 (291 §4-1)
            throw new IllegalStateException("app-version (APP_MIN/LATEST_VERSION_*): " + err);
        }
        this.env = Collections.unmodifiableMap(e);
        this.store = store;
        this.refreshMs = p.refreshMs();
        this.clock = clock;
        reload();
    }

    public static List<String> keys() {
        return List.of("ios.min", "ios.latest", "android.min", "android.latest");
    }

    /** 빈 값(정책 없음) 또는 올바른 버전 */
    public static boolean valid(String v) {
        return v != null && (v.isEmpty() || (v.length() <= MAX_LEN && VERSION.matcher(v).matches()));
    }

    /** 마디마다 숫자로 (없는 마디는 0). 올바른 값만 넣는다 */
    public static int compare(String a, String b) {
        String[] x = a.split("\\.");
        String[] y = b.split("\\.");
        for (int i = 0; i < Math.max(x.length, y.length); i++) {
            long p = i < x.length ? Long.parseLong(x[i]) : 0;
            long q = i < y.length ? Long.parseLong(y[i]) : 0;
            if (p != q) {
                return p < q ? -1 : 1;
            }
        }
        return 0;
    }

    /** 네 칸 검사. 틀리면 까닭, 맞으면 null */
    public static String check(Map<String, String> v) {
        for (String k : keys()) {
            String s = v.get(k);
            if (s == null) {
                return k + ": missing";
            }
            if (!valid(s)) {
                return k + ": version like 1.2.3";
            }
        }
        for (String pf : PLATFORMS) {
            String min = v.get(pf + ".min");
            String latest = v.get(pf + ".latest");
            if (!min.isEmpty() && !latest.isEmpty() && compare(min, latest) > 0) {
                return pf + ": min > latest";
            }
        }
        return null;
    }

    /**
     * welcome·AUTH_FAILED에 싣는 값 (§3): {ios: {min, latest}, android: {…}} 값이 있는 칸만. 없으면 빈 맵.
     * refreshMs가 지났으면 이 스레드 하나만 DB를 다시 읽고, 다른 스레드는 지난 값을 쓴다. 로비 잠금 밖에서 부른다
     */
    public Map<String, Object> forClient() {
        if (store != null && clock.getAsLong() - loadedAt >= refreshMs && refreshing.compareAndSet(false, true)) {
            try {
                reload();
            } finally {
                refreshing.set(false);
            }
        }
        return client;
    }

    /** 이 노드 값을 DB에서 다시 만든다. 읽기가 실패하면 지난 값 그대로 (처음이면 환경 값) */
    public synchronized void reload() {
        Map<String, String> eff = new LinkedHashMap<>(env);
        try {
            if (store != null) {
                for (Map.Entry<String, AppVersionStore.Row> r : store.readAll().entrySet()) {
                    String k = r.getKey().substring(AppVersionStore.PREFIX.length());
                    String val = r.getValue().val();
                    if (eff.containsKey(k)) {
                        eff.put(k, valid(val) ? val : "");
                    }
                }
            }
        } catch (RuntimeException e) {
            log.warn("앱 버전 정책 DB 읽기 실패 (지난 값 그대로): {}", e.toString());
            loadedAt = clock.getAsLong();
            if (loaded) {
                return;
            }
            eff = new LinkedHashMap<>(env);
        }
        client = toClient(eff);
        loaded = true;
        loadedAt = clock.getAsLong();
    }

    static Map<String, Object> toClient(Map<String, String> eff) {
        Map<String, Object> out = new LinkedHashMap<>();
        for (String pf : PLATFORMS) {
            Map<String, String> m = new LinkedHashMap<>();
            for (String f : FIELDS) {
                String v = eff.getOrDefault(pf + "." + f, "");
                if (!v.isEmpty()) {
                    m.put(f, v);
                }
            }
            if (!m.isEmpty()) {
                out.put(pf, Collections.unmodifiableMap(m));
            }
        }
        return Collections.unmodifiableMap(out);
    }

    /** 운영자 보기: DB를 바로 읽는다 (다른 노드가 바꾼 것도) */
    public View view() {
        Map<String, String> eff = new LinkedHashMap<>(env);
        Map<String, String> db = new LinkedHashMap<>();
        long at = 0;
        if (store != null) {
            for (Map.Entry<String, AppVersionStore.Row> r : store.readAll().entrySet()) {
                String k = r.getKey().substring(AppVersionStore.PREFIX.length());
                if (eff.containsKey(k)) {
                    db.put(k, r.getValue().val());
                    eff.put(k, valid(r.getValue().val()) ? r.getValue().val() : "");
                    at = Math.max(at, r.getValue().updatedAt());
                }
            }
        }
        return new View(eff, env, db, at);
    }

    public boolean editable() {
        return store != null;
    }

    /**
     * 바꾼 칸만 DB에 쓴다 (291 §4-4): 값이 문자열이면 그 칸을 DB 값으로, null이면 DB 줄을 지워 환경 값을 따른다,
     * 없는 칸은 그대로 (환경 값을 따르던 칸은 계속 따른다). 합친 결과가 check를 통과해야 쓴다. 이 노드 값을 바로 바꾼다.
     * reload와 같은 잠금 — 저장 중 다시 읽기가 옛 값을 덮지 않는다
     */
    public synchronized void save(Map<String, String> changes, long nowSec) {
        if (changes.isEmpty()) {
            throw new IllegalArgumentException("no changes");
        }
        Map<String, String> db = new LinkedHashMap<>();
        store.readAll().forEach((name, row) -> db.put(name.substring(AppVersionStore.PREFIX.length()), row.val()));
        Map<String, String> merged = new LinkedHashMap<>(env);
        db.forEach((k, v) -> {
            if (merged.containsKey(k)) {
                merged.put(k, valid(v) ? v : "");
            }
        });
        Map<String, String> set = new LinkedHashMap<>();
        List<String> remove = new ArrayList<>();
        for (Map.Entry<String, String> c : changes.entrySet()) {
            if (!env.containsKey(c.getKey())) {
                throw new IllegalArgumentException(c.getKey() + ": unknown");
            }
            if (c.getValue() == null) {
                merged.put(c.getKey(), env.get(c.getKey()));
                remove.add(AppVersionStore.PREFIX + c.getKey());
            } else {
                merged.put(c.getKey(), c.getValue());
                set.put(AppVersionStore.PREFIX + c.getKey(), c.getValue());
            }
        }
        String err = check(merged);
        if (err != null) {
            throw new IllegalArgumentException(err);
        }
        store.write(set, remove, nowSec);
        reload();
        log.info("앱 버전 정책 바꿈: {} → {}", changes, merged);
    }

    /** DB 줄을 지운다 (환경 변수로) */
    public synchronized void reset() {
        store.clear();
        reload();
        log.info("앱 버전 정책: 환경 변수 값으로 되돌림 {}", env);
    }
}
