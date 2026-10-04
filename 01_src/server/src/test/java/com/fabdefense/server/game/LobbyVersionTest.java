package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.IntegrityProperties;
import com.fabdefense.server.econ.TestEcon;
import java.util.List;
import java.util.Random;
import org.junit.jupiter.api.Test;

/** 289 §1-2: 서버가 모르는 앱 데이터 버전은 협동 매칭·친구 방을 시작하지 않는다 (UPDATE_REQUIRED) */
class LobbyVersionTest {
    @Test
    void unknownVersionCannotStartCoop() throws Exception {
        MemoryAccountStore store = new MemoryAccountStore();
        Accounts accounts = new Accounts(store, new Random(3), () -> 1000L, TestProps.props());
        Economy eco = TestEcon.economy(store, () -> 1000L);
        eco.setServerVersion("p6-new");
        eco.setIntegrity(IntegrityProperties.defaults().withAcceptedVersions(List.of("p6-old")));
        Lobby lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts, eco);

        FakeClient c = new FakeClient();
        lobby.handle(c, hello("p6-gone"));
        lobby.handle(c, register());
        for (var m : List.of(findRandom(1), createRoom(1), joinRoom("ABCD"))) {
            int before = c.of("error").size();
            lobby.handle(c, m);
            assertEquals(before + 1, c.of("error").size());
            assertEquals("UPDATE_REQUIRED", c.last("error").get("code"));
        }

        for (String v : List.of("p6-new", "p6-old")) {
            FakeClient ok = new FakeClient();
            lobby.handle(ok, hello(v));
            lobby.handle(ok, register());
            lobby.handle(ok, createRoom(1));
            assertNotNull(ok.last("room_created"), v);
        }
    }
}
