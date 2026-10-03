package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.coupon.CouponStore;
import com.fabdefense.server.store.JdbcAccountStore;
import java.util.List;
import java.util.Map;
import java.util.SplittableRandom;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 280 §3-7: 운영자 쿠폰 — 만들기 검사, 자동 코드, 겹침, 목록, 켜기·끄기, 보호 */
class AdminCouponControllerTest {
    static final String TOKEN = AdminMailControllerTest.TOKEN;
    static final long NOW_MS = AdminMailControllerTest.NOW_MS;
    static final long NOW = NOW_MS / 1000;
    static int db;

    CouponStore store;
    AdminCouponController ctl;

    @BeforeEach
    void setUp() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:admincoupon" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        new JdbcAccountStore(h2);
        store = new CouponStore(h2);
        ctl = new AdminCouponController(store, AdminMailControllerTest.DATA, new AdminProperties(TOKEN), () -> NOW_MS,
                new SplittableRandom(3));
    }

    static String j(String s) {
        return s.replace('\'', '"');
    }

    int create(String body) {
        return ctl.create(AdminMailControllerTest.req("127.0.0.1", TOKEN, j(body))).getStatusCode().value();
    }

    static final String ITEMS = "'items':[{'kind':'diamonds','amount':100},{'kind':'box','id':'rare'}]";

    @Test
    void createsManualAndAutoCodes() {
        var r = ctl.create(AdminMailControllerTest.req("127.0.0.1", TOKEN,
                j("{'code':'fab-fab 2026','memo':'출시 기념'," + ITEMS + ",'starts':0,'ends':0,'max_uses':0}")));
        assertEquals(200, r.getStatusCode().value(), String.valueOf(r.getBody()));
        assertEquals("FABFAB2026", r.getBody().get("code"), "정규화해서 저장");
        var c = store.find("FABFAB2026");
        assertEquals(NOW, c.startsAt(), "시작 0 = 지금");
        assertEquals("출시 기념", c.memo());
        assertTrue(c.items().contains("\"min\":100"), c.items());
        assertEquals(409, create("{'code':'FABFAB2026'," + ITEMS + "}"), "같은 코드");

        var auto = ctl.create(AdminMailControllerTest.req("127.0.0.1", TOKEN,
                j("{'code':''," + ITEMS + ",'starts':" + (NOW + 60) + ",'ends':" + (NOW + 3600) + ",'max_uses':100}")));
        assertEquals(200, auto.getStatusCode().value());
        String code = (String) auto.getBody().get("code");
        assertTrue(code.matches("[A-HJKMNP-Z2-9]{12}"), code);
        assertEquals(100, store.find(code).maxUses());

        var list = ctl.list(AdminMailControllerTest.req("127.0.0.1", TOKEN));
        assertEquals(200, list.getStatusCode().value());
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> rows = (List<Map<String, Object>>) list.getBody().get("coupons");
        assertEquals(2, rows.size());
        assertEquals(code, rows.get(0).get("code"), "새 것 먼저");
        assertEquals(NOW, list.getBody().get("now"));
    }

    @Test
    void validates() {
        assertEquals(400, create("{'code':'abc'," + ITEMS + "}"), "너무 짧은 코드");
        assertEquals(400, create("{'code':'한글코드야'," + ITEMS + "}"));
        assertEquals(400, create("{'code':5," + ITEMS + "}"));
        assertEquals(400, create("{'items':[]}"), "보상이 없다");
        assertEquals(400, create("{'items':[{'kind':'diamonds','amount':0}]}"));
        assertEquals(400, create("{'items':[{'kind':'nope'}]}"));
        assertEquals(400, create("{'memo':'" + "m".repeat(101) + "'," + ITEMS + "}"));
        assertEquals(400, create("{" + ITEMS + ",'starts':" + NOW + ",'ends':" + NOW + "}"), "끝이 시작보다 늦어야");
        assertEquals(400, create("{" + ITEMS + ",'starts':-1}"));
        assertEquals(400, create("{" + ITEMS + ",'max_uses':10000001}"));
        assertEquals(400, create("{" + ITEMS + ",'max_uses':1.5}"));
        assertEquals(400, ctl.create(AdminMailControllerTest.req("127.0.0.1", TOKEN, "nope")).getStatusCode().value());
        assertEquals(0, store.recent(10).size());
    }

    @Test
    void togglesActive() {
        create("{'code':'ONOFF123'," + ITEMS + "}");
        String id = "c" + store.find("ONOFF123").id();
        assertEquals(200, ctl.active(AdminMailControllerTest.req("127.0.0.1", TOKEN, "{\"active\":false}"), id)
                .getStatusCode().value());
        assertEquals(false, store.find("ONOFF123").active());
        assertEquals(200, ctl.active(AdminMailControllerTest.req("127.0.0.1", TOKEN, "{\"active\":true}"), id)
                .getStatusCode().value());
        assertEquals(true, store.find("ONOFF123").active());
        assertEquals(404, ctl.active(AdminMailControllerTest.req("127.0.0.1", TOKEN, "{\"active\":true}"), "c999")
                .getStatusCode().value());
        assertEquals(400, ctl.active(AdminMailControllerTest.req("127.0.0.1", TOKEN, "{\"active\":1}"), id)
                .getStatusCode().value());
        assertEquals(400, ctl.active(AdminMailControllerTest.req("127.0.0.1", TOKEN, "{\"active\":true}"), "cx")
                .getStatusCode().value());
    }

    @Test
    void guarded() {
        assertEquals(403, ctl.create(AdminMailControllerTest.req("127.0.0.1", null, j("{" + ITEMS + "}")))
                .getStatusCode().value());
        assertEquals(403, ctl.list(AdminMailControllerTest.req("127.0.0.1", "wrong")).getStatusCode().value());
        var off = new AdminCouponController(store, AdminMailControllerTest.DATA, new AdminProperties(""));
        assertEquals(404, off.list(AdminMailControllerTest.req("127.0.0.1", "")).getStatusCode().value());
        assertEquals(0, store.recent(10).size());
    }
}
