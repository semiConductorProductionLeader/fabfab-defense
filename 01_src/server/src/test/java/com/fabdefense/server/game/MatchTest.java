package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.j;
import static org.junit.jupiter.api.Assertions.*;

import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class MatchTest {
    static final long WAIT_MS = 60000;
    FakeClient a;
    FakeClient b;
    FakeTimers timers;
    Match m;

    @BeforeEach
    void setUp() throws Exception {
        a = new FakeClient();
        b = new FakeClient();
        timers = new FakeTimers();
        m = match(a, b);
    }

    Match match(Client x, Client y) {
        return new Match("m1", new Client[] {x, y}, "v", new String[] {"t0", "t1"}, 3, timers, WAIT_MS);
    }

    @Test
    void turnGoesToBothWithServerSeat() throws Exception {
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':7,'c':[2,0,0,1,0]}")));
        assertEquals(1, a.of("turn").size());
        assertEquals(a.last("turn"), b.last("turn"));
        assertEquals(0, b.last("turn").get("p"));
        assertEquals(List.of(2, 0, 0, 1, 0), b.last("turn").get("c"));
    }

    @Test
    void hashGoesToBoth() throws Exception {
        m.relay(1, b, Messages.hash(j("{'t':'hash','n':19,'h':4294967295}")));
        assertEquals(1, a.last("hash").get("p"));
        assertEquals(19, a.last("hash").get("n"));
        assertEquals(4294967295L, a.last("hash").get("h"));
        assertEquals(a.last("hash"), b.last("hash"));
    }

    @Test
    void leaveTellsPartnerOnceAndStopsRelay() throws Exception {
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':1,'c':[]}")));
        m.leave(0, a);
        m.leave(0, a);
        assertEquals(1, b.of("peer_left").size());
        assertEquals(0, b.last("peer_left").get("player"));
        assertTrue(a.of("peer_left").isEmpty());
        int before = b.of("turn").size();
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':2,'c':[]}")));
        assertEquals(before, b.of("turn").size(), "떠난 자리 입력은 버린다");
        m.relay(1, b, Messages.turn(j("{'t':'turn','n':2,'c':[]}")));
        assertEquals(before, a.of("turn").size(), "떠난 쪽에는 보내지 않는다");
        assertEquals(before + 1, b.of("turn").size());
        assertIterableEquals(List.of("turn", "peer_left", "turn"),
                b.sent.stream().map(x -> x.get("t")).toList(), "떠나기 전 입력이 peer_left보다 먼저");
    }

    @Test
    void overWhenBothLeft() throws Exception {
        m.leave(1, b);
        assertFalse(m.over());
        m.leave(0, a);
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
        Match m2 = match(broken, b);
        assertDoesNotThrow(() -> m2.relay(1, b, Messages.turn(j("{'t':'turn','n':3,'c':[]}"))));
        assertEquals(1, b.of("turn").size());
        assertTrue(broken.closed, "실패한 자리는 닫는다");
        assertFalse(b.closed);
    }

    // ── 6b-1 끊김 대기 (구현사항 27 §3) ──

    @Test
    void disconnectTellsPartnerToWaitNotLeft() throws Exception {
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':1,'c':[]}")));
        m.disconnected(0, a);
        assertIterableEquals(List.of("turn", "peer_disconnected"),
                b.sent.stream().map(x -> x.get("t")).toList(), "끊기기 전 입력이 peer_disconnected보다 먼저");
        assertEquals(0, b.last("peer_disconnected").get("player"));
        assertEquals(Match.SeatState.DISCONNECTED, m.state(0));
        assertEquals(1, timers.live());
        assertEquals(WAIT_MS, timers.lastDelay());
        assertFalse(m.over());
    }

    @Test
    void relayToDisconnectedSeatIsDropped() throws Exception {
        m.disconnected(1, b);
        int before = b.sent.size();
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':5,'c':[]}")));
        assertEquals(before, b.sent.size());
        assertEquals(1, a.of("turn").size(), "보낸 쪽에는 되돌아온다");
        m.relay(1, b, Messages.turn(j("{'t':'turn','n':5,'c':[]}")));
        assertEquals(1, a.of("turn").size(), "끊긴 자리의 옛 연결 입력은 버린다");
    }

    @Test
    void deadlineSendsPeerLeftOnce() {
        m.disconnected(0, a);
        timers.fireAll();
        timers.fireAll();
        assertEquals(1, b.of("peer_left").size());
        assertEquals(0, b.last("peer_left").get("player"));
        assertEquals(Match.SeatState.GONE, m.state(0));
        assertFalse(m.over(), "남은 쪽은 계속한다");
    }

    @Test
    void bothDisconnectedEndsMatchWithoutPeerLeft() {
        m.disconnected(0, a);
        m.disconnected(1, b);
        assertTrue(m.over());
        assertEquals(0, timers.live(), "판이 끝나면 마감을 모두 취소");
        timers.fireAll();
        assertTrue(a.of("peer_left").isEmpty() && b.of("peer_left").isEmpty());
    }

    @Test
    void disconnectOfOtherClientIsIgnored() {
        m.disconnected(0, new FakeClient());
        assertEquals(Match.SeatState.CONNECTED, m.state(0));
        assertTrue(b.of("peer_disconnected").isEmpty());
    }

    @Test
    void leaveWhilePartnerDisconnectedEndsMatch() {
        m.disconnected(1, b);
        m.leave(0, a);
        assertTrue(m.over());
        assertEquals(0, timers.live());
    }
}
