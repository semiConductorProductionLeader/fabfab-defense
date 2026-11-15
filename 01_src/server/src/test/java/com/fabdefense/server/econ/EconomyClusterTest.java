package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.MemoryAccountStore;
import com.fabdefense.server.game.BadRequest;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/**
 * 구현사항 317: 같은 저장소를 보는 노드 둘(Economy 둘, 메모리 장부 따로) — 판 머리·자리 상태·협동 기록이 DB로 넘어가고,
 * 지급은 한 번
 */
class EconomyClusterTest {
    static final long HASH = 123;
    static final String VERSION = "p6-" + HASH;
    static final long HOUR = 3_600_000L;
    static final String WIN = "{'outcome':1,'wave_reached':50,'fast_boss_kills':0,'units':[[],[]]}";

    MemoryAccountStore store;
    long now = 1_790_000_000_000L;
    FakeReplayVerifier verifier;
    Economy n1;
    Economy n2;
    FakeClient c1 = new FakeClient();
    FakeClient c2 = new FakeClient();

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        verifier = new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 50, 0, HASH));
        n1 = node("n1", 0);
        n2 = node("n2", 0);
    }

    /** 노드 하나: 같은 스레드 실행기(재생은 auditTick으로), 표본 solo */
    Economy node(String name, double soloSample) {
        EconProperties p = TestEcon.props();
        Economy e = new Economy(store, TestEcon.DATA, TestEcon.rng(), () -> now, verifier, new FakeReceiptVerifier(true),
                Runnable::run, p, TestEcon.audit(soloSample, 0));
        e.setNode(name);
        return e;
    }

    static Map<String, Object> send(Economy eco, FakeClient c, String account, String json) {
        try {
            eco.meta(c, account, VERSION, MetaOp.parse(TestJson.tree(json.replace('\'', '"'))));
        } catch (BadRequest e) {
            throw new AssertionError(e);
        }
        return c.last("meta_result");
    }

    static Map<String, Object> claimed(Economy eco, FakeClient c, String account, String id, String claim) {
        return send(eco, c, account, "{'id':9,'op':'match_result','match_id':'" + id + "','recording':"
                + "{'version':1,'config':{'seed_value':5},'final_turn':30000,'final_hash':1,'turns':[]}"
                + ",'forfeit':false,'result':" + claim + "}");
    }

    @SuppressWarnings("unchecked")
    static long gold(Map<String, Object> m) {
        return (Long) ((Map<String, Object>) m.get("data")).get("gold");
    }

    String soloOn(Economy eco, FakeClient c) {
        Map<String, Object> r = send(eco, c, "A", "{'id':1,'op':'solo_start','difficulty':1}");
        assertEquals(true, r.get("ok"));
        now += HOUR;
        return (String) r.get("match_id");
    }

    MatchLog coopOn(Economy eco, String id) {
        MatchLog log = new MatchLog();
        eco.coopStarted(id, VERSION, Map.of("seed_value", 77, "difficulty", 0, "solo", false), 0, log,
                List.of("A", "B"), false);
        eco.coopPersist(id);
        now += HOUR;
        return log;
    }

    /** 317 §2: 계정을 건드리는 메타 요청마다 DB 줄 잠금 한 번 */
    @Test
    void metaTakesProfileLock() {
        send(n1, c1, "A", "{'id':1,'op':'mail_list'}");
        assertEquals(1, store.profileLocks);
        soloOn(n1, c1);
        assertEquals(2, store.profileLocks);
    }

    /** 317 §4-1: 혼자 하기 판을 n1에서 시작, n2(메모리 장부 비어 있음)로 결과 → 판 머리를 DB에서 읽어 ok·지급 */
    @Test
    void soloResultOnOtherNode() {
        long g0 = gold(send(n1, c1, "A", "{'id':1,'op':'mail_list'}"));
        String id = soloOn(n1, c1);
        assertNotNull(store.matches.get(id), "판 머리가 DB에");
        assertEquals("n1", store.matches.get(id).node());
        assertNull(n2.book().get("nope"));
        Map<String, Object> r = claimed(n2, c2, "A", id, WIN);
        assertEquals(true, r.get("ok"), "UNKNOWN_MATCH가 아니다: " + r);
        assertTrue(gold(r) > g0);
        assertEquals("done", store.audit(id, 0).status());
        assertTrue(MatchBook.loaded(n2.book().get(id)), "DB에서 읽어 온 판");
    }

    /** 342 §2-2: 오늘의 도전 판을 n1에서 시작, n2로 결과 → DB 판 머리의 날 번호로 daily (늘 재생 → n2 재생이 순위에) */
    @Test
    void dailyResultOnOtherNode() {
        n1 = node("n1", 0.000001);
        n2 = node("n2", 0.000001);
        assertEquals(true, send(n1, c1, "A", "{'id':1,'op':'tutorial_reward'}").get("ok"));
        Map<String, Object> r = send(n1, c1, "A", "{'id':2,'op':'daily_start'}");
        assertEquals(true, r.get("ok"));
        String id = (String) r.get("match_id");
        long day = ((Number) r.get("day")).longValue();
        assertEquals(day, store.matches.get(id).dailyDay());
        now += HOUR;
        verifier.next = new ReplayVerifier.Result(2, 21, 0, HASH, 0, 0);
        assertEquals(true, claimed(n2, c2, "A", id, "{'outcome':2,'wave_reached':21,'fast_boss_kills':0,'units':[[],[]]}")
                .get("ok"));
        assertEquals(day, n2.book().get(id).dailyDay);
        assertEquals("daily", store.audit(id, 0).reason());
        assertEquals(1, n2.auditTick());
        assertEquals(21, store.dailyScore(day, "A").wave());
    }

    /** 317 §4-1·4-3: 협동 — 기록이 저장된 뒤면 다른 노드로 결과 ok; 기록이 없으면 보류(no_log) → 재생으로 푼다 */
    @Test
    void coopResultOnOtherNodeNeedsLog() {
        coopOn(n1, "M");
        Map<String, Object> r = claimed(n2, c2, "A", "M", WIN);
        assertEquals("HELD", r.get("code"), "판 노드가 기록을 남기기 전 — 보류");
        AccountStore.Audit a = store.audit("M", 0);
        assertEquals("no_log", a.reason());
        assertEquals("held", a.status());
        assertEquals(1, n2.auditTick(), "보류는 재생으로 푼다");
        assertEquals("granted", store.audit("M", 0).status(), "재생이 맞으면 보류를 지급");
        assertEquals(1, verifier.seen.size());

        MatchLog log = coopOn(n1, "M2");
        log.hash(0, 29_999, 1);
        log.hash(1, 29_999, 1);
        n1.book().ended("M2");
        n1.book().flushEnded();
        assertNotNull(store.matches.get("M2").log(), "판 끝에 기록 저장");
        Map<String, Object> r2 = claimed(n2, c2, "A", "M2", WIN);
        assertEquals(true, r2.get("ok"), "기록이 있으면 바로 지급: " + r2);
        assertEquals("pair_wait", store.audit("M2", 0).status());
        assertEquals(true, claimed(n2, c2, "B", "M2", WIN).get("ok"));
        assertEquals("paired", store.audit("M2", 0).status());
    }

    /** 317 §4-1: 같은 자리의 두 번째 결과가 다른 노드(메모리 비움)로 와도 같은 보상, 지급은 한 번 */
    @Test
    void secondResultOnOtherNodeRepeatsReward() {
        String id = soloOn(n1, c1);
        Map<String, Object> r = claimed(n1, c1, "A", id, WIN);
        assertEquals(true, r.get("ok"));
        long g1 = gold(r);
        long rev1 = store.loadProfile("A").rev();
        Map<String, Object> again = claimed(n2, c2, "A", id, WIN);
        assertEquals(true, again.get("ok"));
        assertEquals(r.get("reward"), again.get("reward"), "match_audits 줄에서 되살린 보상");
        assertEquals(g1, gold(again), "또 지급하지 않는다");
        assertEquals(rev1, store.loadProfile("A").rev(), "저장도 없다");
    }

    /** 317 §4-2: 두 노드가 같은 결과를 거의 같이 받는다 — 줄을 못 본 쪽도 줄 INSERT 충돌로 알아채 같은 보상, 지급 없음 */
    @Test
    void simultaneousResultsGrantOnce() {
        int[] blind = {0};
        store = new MemoryAccountStore() {
            @Override
            public synchronized AccountStore.Audit audit(String matchId, int seat) {
                if (blind[0] > 0) {
                    blind[0]--; // 수화가 줄을 못 보는 창 (그 뒤 INSERT 충돌 뒤의 읽기는 본다)
                    return null;
                }
                return super.audit(matchId, seat);
            }
        };
        n1 = node("n1", 0);
        n2 = node("n2", 0);
        String id = soloOn(n1, c1);
        Map<String, Object> r = claimed(n1, c1, "A", id, WIN);
        assertEquals(true, r.get("ok"));
        long g1 = gold(r);
        blind[0] = 1;
        Map<String, Object> race = claimed(n2, c2, "A", id, WIN);
        assertEquals(0, blind[0], "수화 읽기 한 번이 창에 걸렸다");
        assertEquals(true, race.get("ok"), race.toString());
        assertEquals(r.get("reward"), race.get("reward"), "먼저 넣은 줄의 보상");
        assertEquals(g1, gold(race), "지급 없음");
        assertEquals(g1, gold(send(n2, c2, "A", "{'id':3,'op':'mail_list'}")));
        assertEquals("done", store.audit(id, 0).status());
    }

    /** 317 §4-1: 2배 보상도 다른 노드에서 — 자리 보상을 줄에서 되살려 2배 */
    @Test
    void doubleRewardOnOtherNode() {
        String id = soloOn(n1, c1);
        Map<String, Object> r = claimed(n1, c1, "A", id, WIN);
        assertEquals(true, r.get("ok"));
        long g1 = gold(r);
        Map<String, Object> d = send(n2, c2, "A", "{'id':3,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(true, d.get("ok"), d.toString());
        assertTrue(gold(d) > g1);
        assertTrue(TestJson.tree(store.audit(id, 0).reward()).path("doubled").asLong() > 0, "2배를 줄에 적는다");
        Map<String, Object> d2 = send(n1, c1, "A", "{'id':4,'op':'ad_reward','kind':'double_reward','match_id':'" + id + "'}");
        assertEquals(true, d2.get("ok"), "원래 노드에서 다시 보내면 같은 답 (줄의 doubled)");
        assertEquals(d.get("reward"), d2.get("reward"));
        assertEquals(gold(d), gold(d2), "두 번 주지 않는다");
    }

    /** 317 §4-1: 보류·되돌림 자리도 줄에서 되살린다 — 보류 중이면 다른 노드도 HELD, 되돌린 뒤면 DENIED */
    @Test
    void heldAndRevokedSeatsHydrate() {
        Economy sampled = node("n1", 1);
        String id = soloOn(sampled, c1);
        verifier.next = new ReplayVerifier.Result(2, 10, 0, HASH, 0, 0); // 재생은 10웨이브 패배
        Map<String, Object> r = claimed(sampled, c1, "A", id, WIN);
        assertEquals(true, r.get("ok"), "싼 검사로 바로 지급");
        assertEquals("queued", store.audit(id, 0).status());
        Map<String, Object> again = claimed(n2, c2, "A", id, WIN);
        assertEquals(true, again.get("ok"), "재생 전: 같은 보상");
        assertEquals(1, sampled.auditTick());
        assertEquals("revoked", store.audit(id, 0).status());
        Economy n3 = node("n3", 0);
        assertEquals("DENIED", claimed(n3, new FakeClient(), "A", id, WIN).get("code"), "되돌린 자리");
    }

    /** 317 §3: 노드 사이 사건 — 자기 것은 빼고 읽는다, 마지막 id, 치우기 */
    @Test
    void nodeEvents() {
        assertEquals(0, n1.lastNodeEventId());
        n1.nodeEvent("logout", "A");
        n2.nodeEvent("profile", "B");
        assertEquals(List.of("B"), n1.nodeEvents(0, 10).stream().map(AccountStore.NodeEvent::account).toList());
        assertEquals(List.of("A"), n2.nodeEvents(0, 10).stream().map(AccountStore.NodeEvent::account).toList());
        assertEquals(2, n1.lastNodeEventId());
        now += Economy.NODE_EVENT_KEEP_MS + 1;
        n1.purgeShared(now);
        assertTrue(n1.nodeEvents(0, 10).isEmpty(), "오래된 사건은 치운다");
    }

    /** 317 §4-1: 만료된 판 머리는 치운다 (sweep마다, 멱등) */
    @Test
    void purgeSharedDropsExpiredMatches() {
        String id = soloOn(n1, c1);
        n1.purgeShared(now);
        assertNotNull(store.matches.get(id));
        now += TestEcon.props().resultTtlMs() + 1;
        n2.purgeShared(now);
        assertNull(store.matches.get(id), "다른 노드가 치워도 된다");
        assertEquals("UNKNOWN_MATCH", claimed(n2, c2, "A", id, WIN).get("code"));
    }
    /** 최종 리뷰 1: 줄 충돌로 다른 노드의 보상을 답한 뒤 그 자리에 보상이 남는다 — 다음 요청은 DB를 안 보고 같은 답 */
    @Test
    void elsewhereRewardFillsSeat() {
        int[] blind = {0};
        store = new MemoryAccountStore() {
            @Override
            public synchronized AccountStore.Audit audit(String matchId, int seat) {
                if (blind[0] > 0) {
                    blind[0]--;
                    return null;
                }
                return super.audit(matchId, seat);
            }
        };
        n1 = node("n1", 0);
        n2 = node("n2", 0);
        String id = soloOn(n1, c1);
        Map<String, Object> r = claimed(n1, c1, "A", id, WIN);
        blind[0] = 1;
        Map<String, Object> race = claimed(n2, c2, "A", id, WIN);
        assertEquals(r.get("reward"), race.get("reward"));
        blind[0] = 1;
        Map<String, Object> again = claimed(n2, c2, "A", id, WIN);
        assertEquals(1, blind[0], "자리에 보상이 있어 줄을 다시 읽지 않는다");
        assertEquals(r.get("reward"), again.get("reward"));
        assertEquals(gold(race), gold(again));
    }

    /** 최종 리뷰 2: 보류 줄을 넣으려는데 다른 노드가 이미 지급했다 → 그 보상으로 ok; 지급하려는데 보류 줄이 있다 → HELD */
    @Test
    void auditRowConflictAnswersFromRow() {
        int[] blind = {0};
        boolean[] flagged = {false};
        store = new MemoryAccountStore() {
            @Override
            public synchronized AccountStore.Audit audit(String matchId, int seat) {
                if (blind[0] > 0) {
                    blind[0]--;
                    return null;
                }
                return super.audit(matchId, seat);
            }

            @Override
            public synchronized int flagCount(String account) {
                return flagged[0] ? 1 : 0;
            }
        };
        n1 = node("n1", 0);
        n2 = node("n2", 0);
        // 지급 줄이 먼저, 다른 노드는 의심 계정이라 보류하려 한다
        String id = soloOn(n1, c1);
        Map<String, Object> r = claimed(n1, c1, "A", id, WIN);
        assertEquals(true, r.get("ok"));
        flagged[0] = true;
        blind[0] = 1;
        Map<String, Object> held = claimed(n2, c2, "A", id, WIN);
        assertEquals(true, held.get("ok"), "이미 지급한 줄 → 같은 보상: " + held);
        assertEquals(r.get("reward"), held.get("reward"));
        assertEquals(gold(r), gold(held), "지급 없음");
        assertEquals("done", store.audit(id, 0).status());
        // 보류 줄이 먼저, 다른 노드는 지급하려 한다
        String id2 = soloOn(n1, c1);
        assertEquals("HELD", claimed(n1, c1, "A", id2, WIN).get("code"));
        flagged[0] = false;
        blind[0] = 1;
        Map<String, Object> grant = claimed(n2, c2, "A", id2, WIN);
        assertEquals("HELD", grant.get("code"), "보류 줄 → HELD (DENIED 아님): " + grant);
        assertEquals(gold(r), gold(grant), "지급 없음");
        assertEquals("held", store.audit(id2, 0).status());
        assertEquals("HELD", claimed(n2, c2, "A", id2, WIN).get("code"), "자리도 보류");
    }

    /** 최종 리뷰 3: 판 노드가 기록을 쓰기 전에 되살린 협동 판 머리 — 기록이 생기면 다시 읽어 바로 지급 (no_log 보류가 아님) */
    @Test
    void lateCoopLogRefreshesLoadedHeader() {
        MatchLog log = coopOn(n1, "M");
        MatchBook.Entry early = n2.book().get("M");
        assertTrue(MatchBook.loaded(early) && early.log == null, "기록 없이 되살림");
        log.hash(0, 29_999, 1);
        log.hash(1, 29_999, 1);
        n1.book().ended("M");
        n1.book().flushEnded();
        Map<String, Object> r = claimed(n2, c2, "A", "M", WIN);
        assertEquals(true, r.get("ok"), "기록을 다시 읽어 지급: " + r);
        assertEquals("pair_wait", store.audit("M", 0).status());
        assertNotNull(n2.book().get("M").log);
    }

    /** 최종 리뷰 8: 보류를 다른 노드의 재생이 풀어 지급 → 보류를 답한 노드도 줄을 다시 봐 같은 보상, profile 사건 */
    @Test
    void heldGrantedElsewhereRefreshesSeat() {
        store.addFlag("A", "test", now);
        String id = soloOn(n1, c1);
        assertEquals("HELD", claimed(n1, c1, "A", id, WIN).get("code"));
        now += Economy.AUDIT_ORPHAN_MS + 1;
        assertEquals(1, n2.auditTick(), "주인이 오래 안 집은 보류를 n2가 재생");
        assertEquals("granted", store.audit(id, 0).status());
        assertTrue(store.nodeEvents.stream().anyMatch(ev -> ev.kind().equals("profile") && ev.account().equals("A")
                && ev.node().equals("n2")), "n2가 profile 사건을 남긴다: " + store.nodeEvents);
        Map<String, Object> again = claimed(n1, c1, "A", id, WIN);
        assertEquals(true, again.get("ok"), "n1 자리의 보류를 줄로 푼다: " + again);
        assertNotNull(again.get("reward"));
    }
}
