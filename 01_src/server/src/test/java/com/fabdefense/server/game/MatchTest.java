package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.j;
import static org.junit.jupiter.api.Assertions.*;

import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class MatchTest {
    FakeClient a;
    FakeClient b;
    Match m;

    @BeforeEach
    void setUp() throws Exception {
        a = new FakeClient();
        b = new FakeClient();
        m = new Match("m1", new Client[] {a, b});
    }

    @Test
    void turnGoesToBothWithServerSeat() throws Exception {
        m.relay(0, Messages.turn(j("{'t':'turn','n':7,'c':[2,0,0,1,0]}")));
        assertEquals(1, a.of("turn").size());
        assertEquals(a.last("turn"), b.last("turn"));
        assertEquals(0, b.last("turn").get("p"));
        assertEquals(List.of(2, 0, 0, 1, 0), b.last("turn").get("c"));
    }

    @Test
    void hashGoesToBoth() throws Exception {
        m.relay(1, Messages.hash(j("{'t':'hash','n':19,'h':4294967295}")));
        assertEquals(1, a.last("hash").get("p"));
        assertEquals(19, a.last("hash").get("n"));
        assertEquals(4294967295L, a.last("hash").get("h"));
        assertEquals(a.last("hash"), b.last("hash"));
    }

    @Test
    void leaveTellsPartnerOnceAndStopsRelay() throws Exception {
        m.relay(0, Messages.turn(j("{'t':'turn','n':1,'c':[]}")));
        m.leave(0);
        m.leave(0);
        assertEquals(1, b.of("peer_left").size());
        assertEquals(0, b.last("peer_left").get("player"));
        assertTrue(a.of("peer_left").isEmpty());
        int before = b.of("turn").size();
        m.relay(0, Messages.turn(j("{'t':'turn','n':2,'c':[]}")));
        assertEquals(before, b.of("turn").size(), "떠난 자리 입력은 버린다");
        m.relay(1, Messages.turn(j("{'t':'turn','n':2,'c':[]}")));
        assertEquals(before, a.of("turn").size(), "떠난 쪽에는 보내지 않는다");
        assertEquals(before + 1, b.of("turn").size());
        assertIterableEquals(List.of("turn", "peer_left", "turn"),
                b.sent.stream().map(x -> x.get("t")).toList(), "떠나기 전 입력이 peer_left보다 먼저");
    }

    @Test
    void overWhenBothLeft() throws Exception {
        m.leave(1);
        assertFalse(m.over());
        m.leave(0);
        assertTrue(m.over());
        assertTrue(a.of("peer_left").size() == 1 && b.of("peer_left").isEmpty());
    }

    /** 6a 최종 리뷰 중요 3: 한 자리 보내기가 실패해도 다른 자리는 받고, 실패한 자리는 닫힌다. */
    @Test
    void sendFailureOnOneSeatStillReachesOther() throws Exception {
        FakeClient broken = new FakeClient() {
            @Override
            public void send(java.util.Map<String, Object> msg) {
                throw new IllegalStateException("buffer full");
            }
        };
        Match m2 = new Match("m2", new Client[] {broken, b});
        assertDoesNotThrow(() -> m2.relay(1, Messages.turn(j("{'t':'turn','n':3,'c':[]}"))));
        assertEquals(1, b.of("turn").size());
        assertTrue(broken.closed, "실패한 자리는 닫는다");
        assertFalse(b.closed);
    }
}
