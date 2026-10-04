package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.appver.AppVersionProperties;
import com.fabdefense.server.appver.AppVersionStore;
import com.fabdefense.server.appver.AppVersions;
import java.util.Map;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 291 §4-4: 운영자 앱 버전 정책 — 보호, 보기, 저장·바로 반영, 검사, 되돌리기 */
class AdminAppVersionControllerTest {
    static final String TOKEN = AdminMailControllerTest.TOKEN;
    static final long NOW_MS = AdminMailControllerTest.NOW_MS;
    static int db;

    AppVersions versions;
    AdminAppVersionController ctl;

    @BeforeEach
    void setUp() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:adminappver" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        versions = new AppVersions(new AppVersionProperties("1.0.0", "1.0.1", "", "", 30000),
                new AppVersionStore(h2), () -> 0L);
        ctl = new AdminAppVersionController(versions, new AdminProperties(TOKEN), () -> NOW_MS, 30000);
    }

    static String j(String s) {
        return s.replace('\'', '"');
    }

    int post(String body) {
        return ctl.save(AdminMailControllerTest.req("127.0.0.1", TOKEN, j(body))).getStatusCode().value();
    }

    @Test
    void guarded() {
        var off = new AdminAppVersionController(versions, new AdminProperties(""), () -> NOW_MS, 30000);
        assertEquals(404, off.get(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getStatusCode().value());
        assertEquals(403, ctl.get(AdminMailControllerTest.req("127.0.0.1", "wrong")).getStatusCode().value());
        assertEquals(403, ctl.get(AdminMailControllerTest.req("10.0.0.5", TOKEN)).getStatusCode().value(), "루프백 아님");
        assertEquals(403, ctl.save(AdminMailControllerTest.req("127.0.0.1", null, "{}")).getStatusCode().value());
        assertEquals(403, ctl.reset(AdminMailControllerTest.req("127.0.0.1", "x")).getStatusCode().value());
    }

    @Test
    @SuppressWarnings("unchecked")
    void viewSaveReset() {
        var r = ctl.get(AdminMailControllerTest.req("127.0.0.1", TOKEN));
        assertEquals(200, r.getStatusCode().value());
        Map<String, Object> b = r.getBody();
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.1"), "android", Map.of("min", "", "latest", "")),
                b.get("effective"));
        assertEquals(b.get("effective"), b.get("env"));
        assertEquals(Map.of("ios", Map.of(), "android", Map.of()), b.get("db"));
        assertEquals(0L, b.get("updated_at"));
        assertEquals(30000L, b.get("refresh_ms"));

        var s = ctl.save(AdminMailControllerTest.req("127.0.0.1", TOKEN,
                j("{'ios':{'min':'1.0.1','latest':' 1.0.2 '},'android':{'min':'','latest':'1.0.2'}}")));
        assertEquals(200, s.getStatusCode().value(), String.valueOf(s.getBody()));
        assertEquals(Map.of("ios", Map.of("min", "1.0.1", "latest", "1.0.2"), "android", Map.of("min", "", "latest", "1.0.2")),
                s.getBody().get("effective"), "앞뒤 빈칸은 지운다");
        assertEquals(NOW_MS / 1000, s.getBody().get("updated_at"));
        assertEquals(Map.of("ios", Map.of("min", "1.0.1", "latest", "1.0.2"), "android", Map.of("latest", "1.0.2")),
                versions.forClient(), "이 노드는 바로");

        var d = ctl.reset(AdminMailControllerTest.req("127.0.0.1", TOKEN));
        assertEquals(200, d.getStatusCode().value());
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.1")), versions.forClient(), "환경 값으로");
        assertEquals(Map.of("ios", Map.of(), "android", Map.of()), d.getBody().get("db"));
    }

    @Test
    void validates() {
        assertEquals(400, post("{'ios':{'min':'1.0.2','latest':'1.0.1'},'android':{'min':'','latest':''}}"), "min > latest");
        assertEquals(400, post("{'ios':{'min':'1.0','latest':'x'},'android':{'min':'','latest':''}}"), "모양");
        assertEquals(400, post("{'ios':{'min':'1.0.2'}}"), "합치면 min > latest (환경 latest 1.0.1)");
        assertEquals(400, post("{}"), "바꾼 칸 없음");
        assertEquals(400, post("{'web':{'min':'1.0'}}"), "모르는 플랫폼");
        assertEquals(400, post("{'ios':{'max':'1.0'}}"), "모르는 칸");
        assertEquals(400, post("{'ios':'1.0'}"), "플랫폼은 객체");
        assertEquals(400, post("{'ios':{'min':1,'latest':''},'android':{'min':'','latest':''}}"), "숫자 값");
        assertEquals(400, post("[1]"));
        assertEquals(400, post("not json"));
        assertEquals(400, post("{'ios':{'min':'" + "1".repeat(3000) + "','latest':''},'android':{'min':'','latest':''}}"),
                "몸 2KB");
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.1")), versions.forClient(), "그대로");
    }

    /** 바꾼 칸만 (리뷰 2): 손대지 않은 칸은 계속 환경 값을 따른다, null = 그 칸을 환경 값으로 */
    @Test
    @SuppressWarnings("unchecked")
    void savesOnlyChangedFields() {
        assertEquals(200, post("{'android':{'latest':'1.0.3'}}"));
        var b = ctl.get(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getBody();
        assertEquals(Map.of("ios", Map.of(), "android", Map.of("latest", "1.0.3")), b.get("db"), "한 칸만 DB");
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.1"), "android", Map.of("latest", "1.0.3")),
                versions.forClient());
        assertEquals(200, post("{'ios':{'latest':'1.0.4'},'android':{'latest':null}}"));
        b = ctl.get(AdminMailControllerTest.req("127.0.0.1", TOKEN)).getBody();
        assertEquals(Map.of("ios", Map.of("latest", "1.0.4"), "android", Map.of()), b.get("db"), "null = 줄 지움");
        assertEquals(Map.of("ios", Map.of("min", "1.0.0", "latest", "1.0.4")), versions.forClient());
        assertEquals(200, post("{'ios':{'min':''}}"), "빈 값 = 끔 (DB 줄)");
        assertEquals(Map.of("ios", Map.of("latest", "1.0.4")), versions.forClient());
    }
}
