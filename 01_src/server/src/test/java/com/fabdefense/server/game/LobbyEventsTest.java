package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.TestEcon;
import com.fabdefense.server.telemetry.PlayEventStore;
import com.fabdefense.server.telemetry.PlayEvents;
import com.fabdefense.server.telemetry.TelemetryProperties;
import java.util.Map;
import java.util.Random;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** 262 §3-2·§4-2: 로비의 events — 늘 events_result, welcome의 events 깃발 */
class LobbyEventsTest {
    Lobby lobby;
    MemoryAccountStore store;
    PlayEvents events;
    FakeClient c;

    @BeforeEach
    void setUp() {
        store = new MemoryAccountStore();
        Accounts accounts = new Accounts(store, new Random(3), () -> 1000L, TestProps.props());
        lobby = new Lobby(TestProps.props(), new Random(7), new FakeTimers(), accounts,
                TestEcon.economy(store, () -> 1000L));
        org.h2.jdbcx.JdbcDataSource h2 = new org.h2.jdbcx.JdbcDataSource();
        h2.setURL("jdbc:h2:mem:lobbyevents" + System.nanoTime() + ";DB_CLOSE_DELAY=-1");
        events = new PlayEvents(TelemetryProperties.defaults(), new PlayEventStore(h2), () -> 1000L);
        c = new FakeClient();
    }

    static String batch() {
        return "{'t':'events','id':3,'app':'1.0','os':'iOS','ev':[{'n':'app_open','k':'ko','k2':'','v':0,'ts':1000,"
                + "'s':'ab'}]}";
    }

    @Test
    void withoutTelemetryWelcomeHasNoFlagAndEventsAreOff() {
        lobby.handle(c, hello("p1-1"));
        assertFalse(c.last("welcome").containsKey("events"));
        lobby.handle(c, j(batch()));
        Map<String, Object> r = c.last("events_result");
        assertEquals(false, r.get("ok"));
        assertEquals("OFF", r.get("code"));
        assertEquals(3L, r.get("id"));
        assertTrue(c.of("error").isEmpty(), "error로 답하지 않는다");
    }

    @Test
    void withTelemetryWelcomeFlagsAndLoggedInEventsAreStored() {
        lobby.setTelemetry(events);
        lobby.handle(c, j(batch()));
        assertEquals("AUTH", c.last("events_result").get("code"), "hello 전");
        lobby.handle(c, hello("p1-1"));
        assertEquals(true, c.last("welcome").get("events"));
        lobby.handle(c, j(batch()));
        assertEquals("AUTH", c.last("events_result").get("code"), "로그인 전");
        lobby.handle(c, register());
        lobby.handle(c, j(batch()));
        Map<String, Object> r = c.last("events_result");
        assertEquals(true, r.get("ok"));
        assertEquals(1, r.get("stored"));
        lobby.handle(c, j("{'t':'events','id':4,'ev':'x'}"));
        assertEquals("BAD", c.last("events_result").get("code"));
        assertTrue(c.of("error").isEmpty(), "error로 답하지 않는다");
        assertEquals(1, events.drain());
    }

    @Test
    void disabledTelemetryHasNoFlag() {
        lobby.setTelemetry(new PlayEvents(new TelemetryProperties(false, 180, 50, 600, 10), null, () -> 0L));
        lobby.handle(c, hello("p1-1"));
        assertFalse(c.last("welcome").containsKey("events"));
    }
}
