package com.fabdefense.server.ws;

import static org.junit.jupiter.api.Assertions.*;

import org.junit.jupiter.api.Test;

/** 209 §2: 받기 버퍼보다 큰 메시지는 조각으로 와서 잇는다. 최대 크기를 넘으면 거절 */
class MessageAssemblerTest {
    @Test
    void wholeMessagePassesThrough() throws Exception {
        MessageAssembler a = new MessageAssembler(100);
        assertEquals("{\"t\":\"ping\"}", a.add("{\"t\":\"ping\"}", true));
    }

    @Test
    void partsJoinOnLast() throws Exception {
        MessageAssembler a = new MessageAssembler(100);
        assertNull(a.add("{\"t\":", false));
        assertNull(a.add("\"동료", false));
        assertEquals("{\"t\":\"동료😀\"}", a.add("😀\"}", true), "한글·이모지가 조각 경계에서 깨지지 않는다");
        assertEquals("{}", a.add("{}", true), "다음 메시지는 새로 시작");
    }

    @Test
    void overLimitIsTooBigAndDropsParts() throws Exception {
        MessageAssembler a = new MessageAssembler(10);
        assertNull(a.add("12345", false));
        assertThrows(MessageAssembler.TooBig.class, () -> a.add("678901", false));
        assertEquals(0, a.pending(), "넘으면 모으던 것을 버린다 (메모리가 한도 넘게 늘지 않는다)");
        assertThrows(MessageAssembler.TooBig.class, () -> a.add("1", true), "넘은 메시지의 남은 조각도 받지 않는다");
    }

    @Test
    void exactlyLimitIsAllowed() throws Exception {
        MessageAssembler a = new MessageAssembler(10);
        assertNull(a.add("12345", false));
        assertEquals("1234567890", a.add("67890", true));
    }
}
