package com.fabdefense.server.econ;

import static com.fabdefense.server.game.TestMsgs.j;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

import com.fabdefense.server.game.Client;
import com.fabdefense.server.game.FakeClient;
import com.fabdefense.server.game.FakeTimers;
import com.fabdefense.server.game.Match;
import com.fabdefense.server.game.Messages;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

/**
 * 287 §3-2 그리프 재현: 동료가 같은 턴에 빈 입력 → 진짜 명령을 보낸다. 두 기기는 처음 것(빈 것)을 실행하므로
 * 서버도 처음 것만 릴레이·기록해야 정직한 쪽 녹화가 판 결과 검사를 지난다.
 */
class CoopGriefTest {
    @Test
    void secondMessageForSameTurnIsNeitherRelayedNorLogged() throws Exception {
        FakeClient honest = new FakeClient();
        FakeClient griefer = new FakeClient();
        MatchLog log = new MatchLog();
        Match m = new Match("g1", new Client[] {honest, griefer}, "v", new String[] {"t0", "t1"}, 3, new FakeTimers(),
                60_000, log);
        m.relay(0, honest, Messages.turn(j("{'t':'turn','n':3,'c':[1,0,2,3,4]}")));
        m.relay(1, griefer, Messages.turn(j("{'t':'turn','n':5,'c':[]}")));
        m.relay(1, griefer, Messages.turn(j("{'t':'turn','n':5,'c':[1,1,2,3,4]}")));
        m.relay(1, griefer, Messages.hash(j("{'t':'hash','n':19,'h':1}")));
        m.relay(1, griefer, Messages.hash(j("{'t':'hash','n':19,'h':2}")));

        List<Map<String, Object>> fromGriefer = honest.of("turn").stream().filter(t -> t.get("p").equals(1)).toList();
        assertEquals(1, fromGriefer.size(), "같은 턴 두 번째는 나르지 않는다");
        assertEquals(List.of(), fromGriefer.get(0).get("c"), "처음 것(빈 입력)이 그 턴의 입력");
        assertEquals(1, honest.of("hash").size(), "해시도 처음 것만");
        assertEquals(1L, log.hashAt(1, 19));

        // 정직한 쪽 기기가 실행한 그대로의 녹화: 자기 명령만, 동료 턴 5는 빈 것
        MatchBook.Entry e = new MatchBook.Entry("g1", "v", Map.of(), false, 0, 0, log, List.of("A", "B"), false);
        RecordingCheck.Checked c = RecordingCheck.check(j("{'final_turn':100,'turns':[[3,0,1,0,2,3,4]]}"), e, 0, 0);
        assertNull(c.error(), "그리퍼가 동료 보상을 없애지 못한다");
    }
}
