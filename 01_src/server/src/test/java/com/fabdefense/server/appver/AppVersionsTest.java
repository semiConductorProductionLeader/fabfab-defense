package com.fabdefense.server.appver;

import static org.junit.jupiter.api.Assertions.*;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.atomic.AtomicLong;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

/** 291 §4: 앱 버전 정책 — 검사, 환경 + DB, 캐시·다시 읽기, 읽기 실패 */
class AppVersionsTest {
    static int db;
    DataSource ds;
    AppVersionStore store;
    AtomicLong clock = new AtomicLong(1000);

    @BeforeEach
    void setUp() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:appver" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        ds = h2;
        store = new AppVersionStore(ds);
    }

    static AppVersionProperties props(String minIos, String latestIos, String minAndroid, String latestAndroid) {
        return new AppVersionProperties(minIos, latestIos, minAndroid, latestAndroid, 30000);
    }

    AppVersions versions(AppVersionProperties p) {
        return new AppVersions(p, store, clock::get);
    }

    static Map<String, String> four(String a, String b, String c, String d) {
        Map<String, String> m = new LinkedHashMap<>();
        m.put("ios.min", a);
        m.put("ios.latest", b);
        m.put("android.min", c);
        m.put("android.latest", d);
        return m;
    }

    @Test
    void compareAndValid() {
        assertTrue(AppVersions.compare("1.0.0", "1.0.10") < 0);
        assertTrue(AppVersions.compare("1.0.10", "1.0.9") > 0);
        assertEquals(0, AppVersions.compare("1.0", "1.0.0"));
        assertTrue(AppVersions.compare("2", "1.99.99") > 0);
        assertTrue(AppVersions.valid(""));
        assertTrue(AppVersions.valid("1.0.2"));
        assertTrue(AppVersions.valid("10"));
        assertFalse(AppVersions.valid("1.0.0-beta"), "서버는 엄격하게");
        assertFalse(AppVersions.valid("v1.0"));
        assertFalse(AppVersions.valid("1..0"));
        assertFalse(AppVersions.valid("1.2.3.4.5"));
        assertFalse(AppVersions.valid("1234567.0"));
        assertFalse(AppVersions.valid(null));
    }

    @Test
    void envOnlyAndEmptyFieldsLeftOut() {
        AppVersions v = versions(props("1.0.0", "1.0.2", "", "1.0.2"));
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.2"), "android", Map.of("latest", "1.0.2")),
                v.forClient());
        assertEquals(Map.of(), versions(AppVersionProperties.none()).forClient(), "정책 없음 = 빈 맵");
    }

    @Test
    void badEnvStopsStartup() {
        assertThrows(IllegalStateException.class, () -> versions(props("1.0.x", "", "", "")));
        assertThrows(IllegalStateException.class, () -> versions(props("1.1.0", "1.0.9", "", "")), "min > latest");
        assertThrows(IllegalStateException.class, () -> versions(props("", "", "2.0", "1.0")));
    }

    @Test
    void checkReasons() {
        assertNull(AppVersions.check(four("", "", "", "")));
        assertNull(AppVersions.check(four("1.0", "1.0.0", "", "3")));
        assertNotNull(AppVersions.check(four("1.0.1", "1.0.0", "", "")));
        assertNotNull(AppVersions.check(four("a", "", "", "")));
        Map<String, String> missing = four("", "", "", "");
        missing.remove("android.latest");
        assertEquals("android.latest: missing", AppVersions.check(missing));
    }

    @Test
    void dbBeatsEnvAndEmptyRowTurnsOff() {
        AppVersions v = versions(props("1.0.0", "1.0.2", "", ""));
        v.save(four("", "1.0.5", "1.0.1", "1.0.5"), 1_790_000_000L);
        assertEquals(Map.of("ios", Map.of("latest", "1.0.5"), "android", Map.of("min", "1.0.1", "latest", "1.0.5")),
                v.forClient(), "저장한 노드는 바로");
        AppVersions.View view = v.view();
        assertEquals("", view.effective().get("ios.min"), "빈 줄 = 끔");
        assertEquals("1.0.0", view.env().get("ios.min"));
        assertEquals(4, view.db().size());
        assertEquals(1_790_000_000L, view.updatedAt());
        v.reset();
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.2")), v.forClient(), "지우면 환경 값");
        assertTrue(v.view().db().isEmpty());
        assertThrows(IllegalArgumentException.class, () -> v.save(four("2", "1", "", ""), 1));
    }

    @Test
    void otherNodeSeesChangeAfterRefresh() {
        AppVersions a = versions(props("", "", "", ""));
        AppVersions b = versions(props("", "", "", ""));
        a.save(four("1.0.1", "1.0.1", "", ""), 1);
        assertEquals(Map.of(), b.forClient(), "30초 전에는 캐시");
        clock.addAndGet(29_999);
        assertEquals(Map.of(), b.forClient());
        clock.addAndGet(1);
        assertEquals(Map.of("ios", Map.of("min", "1.0.1", "latest", "1.0.1")), b.forClient(), "30초 뒤 다시 읽음");
        assertEquals("1.0.1", b.view().effective().get("ios.min"), "운영자 보기는 바로 DB");
    }

    @Test
    void invalidDbValueIsIgnored() {
        AppVersions v = versions(props("1.0.0", "", "", ""));
        new JdbcTemplate(ds).update("INSERT INTO app_settings (name, val, updated_at) VALUES ('app.ios.min', 'zz', 1)");
        v.reload();
        assertEquals(Map.of(), v.forClient(), "틀린 줄 = 끔 (모두가 막히지 않게)");
    }

    @Test
    void readFailureKeepsLastValue() {
        AppVersions v = versions(props("1.0.0", "", "", ""));
        assertEquals(Map.of("ios", Map.of("min", "1.0.0")), v.forClient());
        new JdbcTemplate(ds).execute("DROP TABLE app_settings");
        clock.addAndGet(60_000);
        assertEquals(Map.of("ios", Map.of("min", "1.0.0")), v.forClient(), "지난 값 그대로");
    }

    @Test
    void withoutStoreEnvOnly() {
        AppVersions v = new AppVersions(props("", "1.2", "", ""), null, clock::get);
        assertFalse(v.editable());
        assertEquals(Map.of("ios", Map.of("latest", "1.2")), v.forClient());
    }
}
