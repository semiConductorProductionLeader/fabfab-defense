package com.fabdefense.server.admin;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.game.MemoryAccountStore;
import java.nio.file.Path;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;

/** 179 §3: 운영자 우편 보내기 — 루프백 + 토큰, 검사, 보내기·지우기·목록 */
class AdminMailControllerTest {
    static final MetaData DATA = MetaData.load(Path.of("../client/data"));
    static final String TOKEN = "test-token-123";
    static final long NOW_MS = 1_790_000_000_000L;

    MemoryAccountStore store;
    AdminMailController ctl;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        store.createAccount("ACC1", "h", 1);
        ctl = new AdminMailController(store, DATA, new AdminProperties(TOKEN), () -> NOW_MS);
    }

    static MockHttpServletRequest req(String addr, String token) {
        MockHttpServletRequest r = new MockHttpServletRequest();
        r.setRemoteAddr(addr);
        if (token != null) {
            r.addHeader(AdminMailController.HEADER, token);
        }
        return r;
    }

    /** 몸을 요청에 싣는다 (컨트롤러가 검사 뒤에 직접 읽는다, 최종 리뷰 I-1) */
    static MockHttpServletRequest req(String addr, String token, String body) {
        MockHttpServletRequest r = req(addr, token);
        r.setContent(body.getBytes(java.nio.charset.StandardCharsets.UTF_8));
        return r;
    }

    static String j(String s) {
        return s.replace('\'', '"');
    }

    static final String OK_BODY = j("{'to':'*','title':{'ko':'점검 보상','en':'Maintenance'},'body':{'ko':'고마워요'},"
            + "'items':[{'kind':'diamonds','amount':100},{'kind':'cards','grade':2,'count':3},"
            + "{'kind':'relic_shards','amount':5},{'kind':'box','id':'rare'}],'days':7}");

    @Test
    void sendsListsAndDeletes() {
        var r = ctl.send(req("127.0.0.1", TOKEN, OK_BODY));
        assertEquals(200, r.getStatusCode().value());
        String id = (String) r.getBody().get("id");
        assertTrue(id.startsWith("m"));
        var rows = store.mailsFor("ACC1", NOW_MS / 1000);
        assertEquals(1, rows.size());
        var m = rows.get(0);
        assertEquals(null, m.target());
        assertEquals(NOW_MS / 1000, m.at());
        assertEquals(NOW_MS / 1000 + 7 * 86400, m.expires());
        assertTrue(m.items().contains("\"min\":100"), "amount → min = max");
        var list = ctl.list(req("::1", TOKEN));
        assertEquals(200, list.getStatusCode().value());
        assertEquals(1, ((List<?>) list.getBody().get("mails")).size());
        assertEquals(200, ctl.delete(req("127.0.0.1", TOKEN), id).getStatusCode().value());
        assertEquals(404, ctl.delete(req("127.0.0.1", TOKEN), id).getStatusCode().value());
        assertEquals(List.of(), store.mailsFor("ACC1", NOW_MS / 1000));
    }

    @Test
    void oneAccountAndNoExpiry() {
        var r = ctl.send(req("127.0.0.1", TOKEN, j("{'to':'ACC1','title':{'ko':'t'},'body':{'ko':'b'},'items':[],'days':0}")));
        assertEquals(200, r.getStatusCode().value());
        var m = store.mailsFor("ACC1", NOW_MS / 1000).get(0);
        assertEquals("ACC1", m.target());
        assertEquals(0, m.expires());
        assertEquals(List.of(), store.mailsFor("ACC2", NOW_MS / 1000));
    }

    @Test
    void refusesWithoutTokenOrFromOutside() {
        var off = new AdminMailController(store, DATA, new AdminProperties(""), () -> NOW_MS);
        assertEquals(404, off.send(req("127.0.0.1", "", OK_BODY)).getStatusCode().value(), "토큰 설정이 없으면 막힘");
        assertEquals(404, off.list(req("127.0.0.1", null)).getStatusCode().value());
        assertEquals(403, ctl.send(req("127.0.0.1", null, OK_BODY)).getStatusCode().value());
        assertEquals(403, ctl.send(req("127.0.0.1", "wrong", OK_BODY)).getStatusCode().value());
        assertEquals(403, ctl.send(req("203.0.113.5", TOKEN, OK_BODY)).getStatusCode().value(), "루프백만");
        assertEquals(403, ctl.delete(req("203.0.113.5", TOKEN), "m1").getStatusCode().value());
        assertEquals(List.of(), store.mailsFor("ACC1", NOW_MS / 1000));
    }

    @Test
    void rejectsBadMail() {
        String base = "'title':{'ko':'t'},'body':{'ko':'b'},'days':0";
        List<String> bad = List.of(
                "not json",
                "{'to':'*','title':{'en':'t'},'body':{'ko':'b'},'items':[],'days':0}",
                "{'to':'*','title':{'ko':'t'},'body':{'en':'b'},'items':[],'days':0}",
                "{'to':'*','title':{'ko':'" + "가".repeat(61) + "'},'body':{'ko':'b'},'items':[],'days':0}",
                "{'to':'*','title':{'ko':'t'},'body':{'ko':'" + "가".repeat(1001) + "'},'items':[],'days':0}",
                "{'to':'NOPE'," + base + ",'items':[]}",
                "{'to':'*'," + base + ",'items':[{'kind':'wafers','amount':1}]}",
                "{'to':'*'," + base + ",'items':[{'kind':'gold','amount':0}]}",
                "{'to':'*'," + base + ",'items':[{'kind':'gold','amount':1000001}]}",
                "{'to':'*'," + base + ",'items':[{'kind':'cards','grade':5,'count':1}]}",
                "{'to':'*'," + base + ",'items':[{'kind':'relic_shards','amount':1,'facility_id':'nope'}]}",
                "{'to':'*'," + base + ",'items':[{'kind':'box','id':'nope'}]}",
                "{'to':'*'," + base + ",'items':" + "[" + "{'kind':'gold','amount':1},".repeat(10) + "{'kind':'gold','amount':1}]}",
                "{'to':'*','title':{'ko':'t'},'body':{'ko':'b'},'items':[],'days':-1}");
        for (String b : bad) {
            var r = ctl.send(req("127.0.0.1", TOKEN, j(b)));
            assertEquals(400, r.getStatusCode().value(), b);
            assertTrue(r.getBody().containsKey("error"), b);
        }
        assertEquals(List.of(), store.mailsFor("ACC1", NOW_MS / 1000));
    }

    /** 179 §3 바뀜 2: 기한 바꾸기 — 지금부터 days일, 0 = 없음, 지난 우편은 살리지 않음 (받기 기록이 지워져 두 번 받음) */
    @Test
    void changesExpiry() {
        String id = (String) ctl.send(req("127.0.0.1", TOKEN, OK_BODY)).getBody().get("id");
        var r = ctl.expires(req("127.0.0.1", TOKEN, "{\"days\":30}"), id);
        assertEquals(200, r.getStatusCode().value());
        assertEquals(NOW_MS / 1000 + 30 * 86400, store.mailsFor("ACC1", NOW_MS / 1000).get(0).expires());
        assertEquals(200, ctl.expires(req("127.0.0.1", TOKEN, "{\"days\":0}"), id).getStatusCode().value());
        assertEquals(0, store.mailsFor("ACC1", NOW_MS / 1000).get(0).expires());
        long later = NOW_MS / 1000 + 400L * 86400;
        assertEquals(1, store.mailsFor("ACC1", later).size(), "기한 없음이면 오래 뒤에도 보임");
        for (String bad : List.of("{\"days\":-1}", "{\"days\":366}", "{\"days\":1.5}", "{}", "nope")) {
            assertEquals(400, ctl.expires(req("127.0.0.1", TOKEN, bad), id).getStatusCode().value(), bad);
        }
        assertEquals(404, ctl.expires(req("127.0.0.1", TOKEN, "{\"days\":1}"), "m999").getStatusCode().value());
        assertEquals(400, ctl.expires(req("127.0.0.1", TOKEN, "{\"days\":1}"), "mx").getStatusCode().value());
        assertEquals(403, ctl.expires(req("203.0.113.5", TOKEN, "{\"days\":1}"), id).getStatusCode().value());
        assertEquals(0, store.mailsFor("ACC1", NOW_MS / 1000).get(0).expires(), "거절된 요청은 바꾸지 않음");
        long old = store.addMail(null, "{}", "{}", "[]", NOW_MS / 1000 - 100, NOW_MS / 1000 - 1);
        assertEquals(404, ctl.expires(req("127.0.0.1", TOKEN, "{\"days\":7}"), "m" + old).getStatusCode().value(), "지난 우편");
        assertEquals(1, store.mailsFor("ACC1", NOW_MS / 1000).size());
    }

    /** 179 §3 바뀜 3: 한 통 보기·고치기 — 제목·본문·아이템만, 받는 사람·기한 그대로, 같은 검사, 지난 우편은 404 */
    @Test
    void showsAndEditsContent() {
        String id = (String) ctl.send(req("127.0.0.1", TOKEN, OK_BODY)).getBody().get("id");
        var one = ctl.one(req("127.0.0.1", TOKEN), id);
        assertEquals(200, one.getStatusCode().value());
        assertTrue(((String) one.getBody().get("body")).contains("고마워요"));
        assertEquals("*", one.getBody().get("to"));
        assertEquals(404, ctl.one(req("127.0.0.1", TOKEN), "m999").getStatusCode().value());
        assertEquals(403, ctl.one(req("203.0.113.5", TOKEN), id).getStatusCode().value());

        String edit = j("{'title':{'ko':'고친 제목','en':'Fixed'},'body':{'ko':'고친 본문'},"
                + "'items':[{'kind':'gold','amount':500}]}");
        assertEquals(200, ctl.edit(req("127.0.0.1", TOKEN, edit), id).getStatusCode().value());
        var m = store.mailsFor("ACC1", NOW_MS / 1000).get(0);
        assertTrue(m.title().contains("고친 제목") && m.body().contains("고친 본문"));
        assertTrue(m.items().contains("\"min\":500") && !m.items().contains("diamonds"), m.items());
        assertEquals(null, m.target(), "받는 사람 그대로");
        assertEquals(NOW_MS / 1000 + 7 * 86400, m.expires(), "기한 그대로");

        for (String bad : List.of("nope", j("{'title':{'en':'t'},'body':{'ko':'b'},'items':[]}"),
                j("{'title':{'ko':'t'},'body':{'ko':'b'},'items':[{'kind':'wafers','amount':1}]}"),
                j("{'title':{'ko':'t'},'body':{'ko':'b'}}"))) {
            assertEquals(400, ctl.edit(req("127.0.0.1", TOKEN, bad), id).getStatusCode().value(), bad);
        }
        assertTrue(store.mailsFor("ACC1", NOW_MS / 1000).get(0).title().contains("고친 제목"), "거절된 고치기는 그대로");
        assertEquals(403, ctl.edit(req("203.0.113.5", TOKEN, edit), id).getStatusCode().value());
        assertEquals(404, ctl.edit(req("127.0.0.1", TOKEN, edit), "m999").getStatusCode().value());
        long old = store.addMail(null, "{}", "{}", "[]", NOW_MS / 1000 - 100, NOW_MS / 1000 - 1);
        assertEquals(404, ctl.edit(req("127.0.0.1", TOKEN, edit), "m" + old).getStatusCode().value(), "지난 우편");
        assertEquals("{}", store.findMail(old).title());
    }

    /** 최종 리뷰 I-1: 큰 몸은 읽지 않고 거절 */
    @Test
    void rejectsOversizedBody() {
        String big = "{\"to\":\"*\",\"pad\":\"" + "x".repeat(AdminMailController.MAX_BODY_BYTES) + "\"}";
        assertEquals(413, ctl.send(req("127.0.0.1", TOKEN, big)).getStatusCode().value());
        assertEquals(List.of(), store.mailsFor("ACC1", NOW_MS / 1000));
    }
}
