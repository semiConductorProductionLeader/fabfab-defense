package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.j;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.MatchLog;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class MatchTest {
    static final long WAIT_MS = 60000;
    FakeClient a;
    FakeClient b;
    FakeTimers timers;
    Match m;
    MatchLog log;

    @BeforeEach
    void setUp() throws Exception {
        a = new FakeClient();
        b = new FakeClient();
        timers = new FakeTimers();
        m = match(a, b);
    }

    Match match(Client x, Client y) {
        log = new MatchLog();
        return new Match("m1", new Client[] {x, y}, "v", new String[] {"t0", "t1"}, 3, timers, WAIT_MS, log);
    }

    @Test
    void turnGoesToBothWithServerSeat() throws Exception {
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':7,'c':[2,0,0,1,0]}")));
        assertEquals(1, a.of("turn").size());
        assertEquals(a.last("turn"), b.last("turn"));
        assertEquals(0, b.last("turn").get("p"));
        assertEquals(List.of(2, 0, 0, 1, 0), b.last("turn").get("c"));
    }

    /** 37 §4·287 §3-2: 릴레이한 turn은 기록에 (빈 입력 없음), 같은 턴 두 번째는 나르지도 적지도 않는다 */
    @Test
    void relayedTurnsAreLogged() throws Exception {
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':7,'c':[2,0,0,1,0]}")));
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':7,'c':[3,0,0,1,0]}")));
        m.relay(1, b, Messages.turn(j("{'t':'turn','n':8,'c':[]}")));
        m.relay(1, new FakeClient(), Messages.turn(j("{'t':'turn','n':9,'c':[2,1,0,1,0]}")));
        MatchLog.View v = log.view();
        assertArrayEquals(new int[] {2, 0, 0, 1, 0}, v.at(0, 7));
        assertNull(v.at(1, 8), "빈 입력은 적지 않는다");
        assertNull(v.at(1, 9), "남의 연결은 기록하지 않는다");
        assertEquals(1, b.of("turn").stream().filter(t -> t.get("n").equals(7)).count(), "두 번째는 나르지 않는다");
        assertFalse(v.dropped()[0] || v.dropped()[1]);
    }

    /** 287 §3-1: 판 시간보다 앞선 턴은 나르지도 적지도 않는다 */
    @Test
    void turnsAheadOfMatchTimeAreDropped() throws Exception {
        long[] now = {1_000_000};
        m.boundTurns(now[0], 45, () -> now[0]);
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':" + Match.TURN_SLACK + ",'c':[2,0,0,1,0]}")));
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':" + (Match.TURN_SLACK + 1) + ",'c':[2,0,0,1,0]}")));
        m.relay(0, a, Messages.hash(j("{'t':'hash','n':" + (Match.TURN_SLACK + 1) + ",'h':1}")));
        assertEquals(1, b.of("turn").size());
        assertEquals(0, b.of("hash").size());
        assertNull(log.view().at(0, Match.TURN_SLACK + 1));
        now[0] += 45;
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':" + (Match.TURN_SLACK + 1) + ",'c':[2,0,0,1,0]}")));
        assertEquals(2, b.of("turn").size(), "시간이 지나면 받는다 (버린 턴은 받은 턴이 아니다)");
    }

    /** 287 §3-3: 자리 정수 한도를 넘는 턴은 빈 입력으로 나른다 (두 기기도 빈 것을 실행 → 기록과 같다) */
    @Test
    void overBudgetTurnIsRelayedEmpty() throws Exception {
        StringBuilder c = new StringBuilder();
        for (int i = 0; i < 32; i++) {
            c.append(i == 0 ? "" : ",").append("1,0,0,1,0");
        }
        int n = 0;
        while (log.add(0, n, List.of(1, 0, 0, 1, 0)) == MatchLog.Add.KEEP) {
            n++;
        }
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':" + (n + 1) + ",'c':[" + c + "]}")));
        assertEquals(List.of(), b.last("turn").get("c"));
        assertNull(log.view().at(0, n + 1));
    }

    @Test
    void disconnectAndLeaveMarkLog() {
        m.disconnected(1, b);
        assertTrue(log.view().dropped()[1]);
        assertFalse(log.view().left()[1]);
        m.leave(0, a);
        assertTrue(log.view().left()[0]);
        assertTrue(log.view().dropped()[0]);
    }

    @Test
    void hashGoesToBoth() throws Exception {
        m.relay(1, b, Messages.hash(j("{'t':'hash','n':19,'h':4294967295}")));
        assertEquals(1, a.last("hash").get("p"));
        assertEquals(19, a.last("hash").get("n"));
        assertEquals(4294967295L, a.last("hash").get("h"));
        assertEquals(a.last("hash"), b.last("hash"));
    }

    /** 29 §3 이탈 제재: 동료를 두고 떠난 경우만 센다 */
    @Test
    void leaveCountsOnlyAfterTurnWithPartnerPresent() throws Exception {
        assertFalse(m.leave(0, a), "turn을 안 보냈다 (늦게 잡힌 판)");
        Match m2 = match(a, b);
        m2.relay(0, a, Messages.turn(j("{'t':'turn','n':1,'c':[]}")));
        m2.relay(1, b, Messages.hash(j("{'t':'hash','n':1,'h':1}")));
        assertFalse(m2.leave(1, b), "hash만 보낸 자리는 안 센다");
        assertFalse(m2.leave(0, a), "동료가 이미 떠났다");
        Match m3 = match(a, b);
        m3.relay(0, a, Messages.turn(j("{'t':'turn','n':1,'c':[]}")));
        assertTrue(m3.leave(0, a));
        assertFalse(m3.leave(0, a), "두 번째는 없음");
        Match m4 = match(a, b);
        m4.relay(0, a, Messages.turn(j("{'t':'turn','n':1,'c':[]}")));
        m4.disconnected(1, b);
        assertTrue(m4.leave(0, a), "동료가 끊겨 돌아올 수 있으면 센다 (GONE 아님)");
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

    // ── 6b-1 재접속 (구현사항 27 §3) ──

    static final tools.jackson.databind.JsonNode SNAP = j("{'resume_turn':40}");

    List<Object> types(FakeClient c) {
        return c.sent.stream().map(x -> x.get("t")).toList();
    }

    @Test
    void rejoinAfterDisconnectAsksPartnerForSnapshot() {
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        assertEquals(1, m.rejoin(b2, "t1", "v"));
        assertEquals(Match.SeatState.REJOINING, m.state(1));
        assertEquals(1, a.last("peer_reconnected").get("player"));
        assertTrue(b2.sent.isEmpty(), "스냅샷 전에는 아무것도 안 보낸다");
        assertEquals(1, timers.live(), "마감은 스냅샷 전달까지 그대로");
    }

    @Test
    void relayWhileRejoiningIsBufferedThenSentAfterSnapshot() throws Exception {
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        m.rejoin(b2, "t1", "v");
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':41,'c':[]}")));
        m.relay(0, a, Messages.hash(j("{'t':'hash','n':39,'h':5}")));
        assertTrue(b2.sent.isEmpty());
        m.snapshot(0, a, 1, SNAP);
        assertIterableEquals(List.of("rejoined", "turn", "hash"), types(b2));
        Map<String, Object> r = b2.sent.get(0);
        assertEquals(1, r.get("player"));
        assertEquals(3, r.get("delay"));
        assertEquals(SNAP, r.get("snapshot"));
        assertEquals(41, b2.sent.get(1).get("n"));
        assertEquals(Match.SeatState.CONNECTED, m.state(1));
        assertEquals(0, timers.live(), "마감 취소");
        m.relay(1, b2, Messages.turn(j("{'t':'turn','n':43,'c':[]}")));
        assertEquals(1, a.last("turn").get("p"), "돌아온 쪽 입력이 릴레이된다");
        m.relay(1, b, Messages.turn(j("{'t':'turn','n':44,'c':[]}")));
        assertEquals(43, a.last("turn").get("n"), "옛 연결 입력은 버린다");
    }

    @Test
    void rejoinRejectsBadTokenVersionGoneOrLonePartner() {
        m.disconnected(1, b);
        assertEquals(-1, m.rejoin(new FakeClient(), "nope", "v"));
        assertEquals(-1, m.rejoin(new FakeClient(), "t1", "other"));
        assertEquals(-1, m.rejoin(new FakeClient(), "t0", "v"), "동료(연결됨) 자리의 token → 연결된 자리는 교체되지만 상대가 끊겨 있으면 실패");
        timers.fireAll();
        assertEquals(-1, m.rejoin(new FakeClient(), "t1", "v"), "떠난 자리");
    }

    @Test
    void rejoinOnConnectedSeatReplacesHalfOpenConnection() {
        FakeClient b2 = new FakeClient();
        assertEquals(1, m.rejoin(b2, "t1", "v"));
        assertTrue(b.closed, "옛 연결을 닫는다");
        assertIterableEquals(List.of("peer_disconnected", "peer_reconnected"), types(a));
        assertEquals(Match.SeatState.REJOINING, m.state(1));
        m.disconnected(1, b);
        assertEquals(Match.SeatState.REJOINING, m.state(1), "옛 연결의 늦은 닫힘은 무시");
        assertEquals(1, timers.live());
    }

    @Test
    void disconnectWhileRejoiningKeepsDeadline() {
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        m.rejoin(b2, "t1", "v");
        m.disconnected(1, b2);
        assertEquals(Match.SeatState.DISCONNECTED, m.state(1));
        assertEquals(1, timers.live(), "마감은 원래 것 하나");
        assertEquals(2, a.of("peer_disconnected").size(), "동료에게 다시 알린다: 동료가 다시 혼자 진행하고 다음 재접속에 새 스냅샷을 만든다");
        timers.fireAll();
        assertEquals(1, a.of("peer_left").size());
    }

    @Test
    void deadlineWhileRejoiningFailsRejoiner() {
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        m.rejoin(b2, "t1", "v");
        timers.fireAll();
        assertEquals("REJOIN_FAILED", b2.last("error").get("code"));
        assertEquals(1, a.of("peer_left").size());
        m.snapshot(0, a, 1, SNAP);
        assertNull(b2.last("rejoined"), "마감 뒤 스냅샷은 버린다");
    }

    @Test
    void snapshotIgnoredUnlessPartnerRejoining() {
        m.snapshot(0, a, 1, SNAP);
        assertNull(b.last("rejoined"));
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        m.rejoin(b2, "t1", "v");
        m.snapshot(1, b, 1, SNAP);
        assertNull(b2.last("rejoined"), "돌아오는 쪽(옛 연결)이 보낸 스냅샷은 버린다");
        m.snapshot(0, new FakeClient(), 1, SNAP);
        assertNull(b2.last("rejoined"), "자리의 연결이 아니면 버린다");
    }

    @Test
    void partnerDropWhileRejoiningEndsMatch() {
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        m.rejoin(b2, "t1", "v");
        m.disconnected(0, a);
        assertTrue(m.over());
        assertEquals("REJOIN_FAILED", b2.last("error").get("code"));
        assertEquals(0, timers.live());
    }

    @Test
    void bufferOverflowGivesUpRejoin() throws Exception {
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        m.rejoin(b2, "t1", "v");
        for (int i = 0; i <= Match.MAX_BUFFERED; i++) {
            m.relay(0, a, Messages.turn(j("{'t':'turn','n':" + i + ",'c':[]}")));
        }
        assertEquals("REJOIN_FAILED", b2.last("error").get("code"));
        assertEquals(Match.SeatState.GONE, m.state(1));
        assertEquals(1, a.of("peer_left").size());
        assertEquals(0, timers.live());
    }

    @Test
    void secondRejoinWhileRejoiningReplacesConnection() throws Exception {
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        FakeClient b3 = new FakeClient();
        m.rejoin(b2, "t1", "v");
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':30,'c':[]}")));
        assertEquals(1, m.rejoin(b3, "t1", "v"));
        assertTrue(b2.closed);
        assertEquals(1, a.of("peer_reconnected").size(), "스냅샷은 이미 요청했다");
        m.snapshot(0, a, 1, SNAP);
        assertIterableEquals(List.of("rejoined", "turn"), types(b3), "모아 둔 릴레이를 새 연결에 이어 보낸다 (최종 리뷰 I2)");
        assertNull(b2.last("rejoined"));
    }

    // ── 6b-1 최종 리뷰 반영 ──

    @Test
    void peerReconnectedCarriesRejoinNumber() {
        m.disconnected(1, b);
        m.rejoin(new FakeClient(), "t1", "v");
        assertEquals(1, a.last("peer_reconnected").get("n"));
    }

    /** 최종 리뷰 I1: 돌아오던 연결이 끊긴 뒤 다시 돌아오면 새 번호로 스냅샷을 다시 받고, 옛 번호 스냅샷은 버린다. */
    @Test
    void staleSnapshotAfterSecondRejoinIsIgnored() throws Exception {
        m.disconnected(1, b);
        FakeClient b2 = new FakeClient();
        m.rejoin(b2, "t1", "v");
        m.disconnected(1, b2);
        FakeClient b3 = new FakeClient();
        assertEquals(1, m.rejoin(b3, "t1", "v"));
        assertEquals(2, a.of("peer_reconnected").size());
        assertEquals(2, a.last("peer_reconnected").get("n"));
        m.relay(0, a, Messages.turn(j("{'t':'turn','n':50,'c':[]}")));
        m.snapshot(0, a, 1, SNAP);
        assertNull(b3.last("rejoined"), "옛 번호 스냅샷은 버린다");
        assertEquals(Match.SeatState.REJOINING, m.state(1));
        m.snapshot(0, a, 2, SNAP);
        assertIterableEquals(List.of("rejoined", "turn"), types(b3));
    }

    /** 최종 리뷰 I3: Match 잠금을 쥔 채 연결을 닫지 않는다 (닫기 콜백이 Lobby 잠금을 잡는다 → 잠금 순서 뒤집힘). */
    @Test
    void neverClosesWhileHoldingMatchLock() throws Exception {
        Match[] holder = new Match[1];
        boolean[] closedUnderLock = {false};
        class LockCheck extends FakeClient {
            final boolean failSend;

            LockCheck(boolean failSend) {
                this.failSend = failSend;
            }

            @Override
            public void send(Map<String, Object> msg) {
                if (failSend) {
                    throw new IllegalStateException("gone");
                }
                super.send(msg);
            }

            @Override
            public void close() {
                closedUnderLock[0] |= Thread.holdsLock(holder[0]);
                super.close();
            }
        }
        LockCheck broken = new LockCheck(true);
        LockCheck ok = new LockCheck(false);
        holder[0] = match(broken, ok);
        holder[0].relay(1, ok, Messages.turn(j("{'t':'turn','n':1,'c':[]}")));
        assertTrue(broken.closed, "보내기에 실패한 자리는 닫는다");
        LockCheck ok2 = new LockCheck(false);
        holder[0].rejoin(ok2, "t1", "v");
        assertTrue(ok.closed, "교체된 옛 연결은 닫는다");
        assertFalse(closedUnderLock[0], "잠금 밖에서 닫는다");
    }
}
