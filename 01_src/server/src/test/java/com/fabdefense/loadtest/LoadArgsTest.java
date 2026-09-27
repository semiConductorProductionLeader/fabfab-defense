package com.fabdefense.loadtest;

import static org.junit.jupiter.api.Assertions.*;

import java.util.List;
import org.junit.jupiter.api.Test;

/** 207 §5: 명령과 인자 */
class LoadArgsTest {
    @Test
    void relayDefaults() {
        LoadArgs a = LoadArgs.parse(new String[] {"relay", "--url", "ws://x/ws"});
        assertEquals("relay", a.command());
        assertEquals(List.of(50, 100, 200), a.ints("pairs"));
        assertEquals(600, a.integer("turns"));
        assertEquals(100, a.integer("ramp"));
        assertEquals(5, a.integer("rest-sec"));
        assertEquals("load-test", a.string("version"));
        assertEquals("ws://x/ws", a.string("url"));
        assertNull(a.string("out"));
    }

    @Test
    void listsAndOverrides() {
        LoadArgs a = LoadArgs.parse(new String[] {"relay", "--url", "u", "--pairs", "10,50", "--turns", "200"});
        assertEquals(List.of(10, 50), a.ints("pairs"));
        assertEquals(200, a.integer("turns"));
    }

    @Test
    void verifyDefaults() {
        LoadArgs a = LoadArgs.parse(new String[] {"verify", "--recording", "r.json", "--godot", "g", "--client-dir", "c"});
        assertEquals(List.of(1, 2, 4), a.ints("threads"));
        assertEquals(0, a.integer("count"), "0 = 동시 수 × 3");
        assertEquals(20, a.integer("match-minutes")); // 211 §6: 50웨이브 판 길이
        assertEquals(120000, a.integer("timeout-ms"));
    }

    @Test
    void errors() {
        assertThrows(IllegalArgumentException.class, () -> LoadArgs.parse(new String[] {}));
        assertThrows(IllegalArgumentException.class, () -> LoadArgs.parse(new String[] {"fly"}));
        assertThrows(IllegalArgumentException.class, () -> LoadArgs.parse(new String[] {"relay", "--url", "u", "--nope", "1"}));
        assertThrows(IllegalArgumentException.class, () -> LoadArgs.parse(new String[] {"relay", "--url", "u", "--turns", "x"}).integer("turns"));
        assertThrows(IllegalArgumentException.class, () -> LoadArgs.parse(new String[] {"relay", "--url"}));
        assertThrows(IllegalArgumentException.class, () -> LoadArgs.parse(new String[] {"relay"}), "url 필요");
        assertThrows(IllegalArgumentException.class, () -> LoadArgs.parse(new String[] {"verify"}), "recording 필요");
    }
}
