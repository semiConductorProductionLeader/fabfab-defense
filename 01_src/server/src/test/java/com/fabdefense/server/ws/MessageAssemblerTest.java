package com.fabdefense.server.ws;

import static org.junit.jupiter.api.Assertions.*;

import org.junit.jupiter.api.Test;

/** 209 §2·287 §1-1: 받기 버퍼보다 큰 메시지는 조각으로 와서 잇는다. 최대 크기를 넘으면 거절, 노드 몫이 모자라면 Busy */
class MessageAssemblerTest {
    static MessageAssembler assembler() {
        return new MessageAssembler(new MessageAssembler.Budget(1000));
    }

    @Test
    void wholeMessagePassesThrough() throws Exception {
        MessageAssembler a = assembler();
        assertEquals("{\"t\":\"ping\"}", a.add("{\"t\":\"ping\"}", true, 100));
    }

    @Test
    void partsJoinOnLast() throws Exception {
        MessageAssembler a = assembler();
        assertNull(a.add("{\"t\":", false, 100));
        assertNull(a.add("\"동료", false, 100));
        assertEquals("{\"t\":\"동료😀\"}", a.add("😀\"}", true, 100), "한글·이모지가 조각 경계에서 깨지지 않는다");
        assertEquals("{}", a.add("{}", true, 100), "다음 메시지는 새로 시작");
    }

    @Test
    void overLimitIsTooBigAndDropsParts() throws Exception {
        MessageAssembler a = assembler();
        assertNull(a.add("12345", false, 10));
        assertThrows(MessageAssembler.TooBig.class, () -> a.add("678901", false, 10));
        assertEquals(0, a.pending(), "넘으면 모으던 것을 버린다 (메모리가 한도 넘게 늘지 않는다)");
        assertThrows(MessageAssembler.TooBig.class, () -> a.add("1", true, 10), "넘은 메시지의 남은 조각도 받지 않는다");
    }

    @Test
    void exactlyLimitIsAllowed() throws Exception {
        MessageAssembler a = assembler();
        assertNull(a.add("12345", false, 10));
        assertEquals("1234567890", a.add("67890", true, 10));
    }

    /** 287 §1-1: 한도는 부를 때마다 (믿지 않는 연결 16K, 로그인·판 자리 뒤 1M) */
    @Test
    void limitFollowsConnectionState() throws Exception {
        MessageAssembler a = assembler();
        assertNull(a.add("12345", false, 8));
        assertThrows(MessageAssembler.TooBig.class, () -> a.add("6789", true, 8));
        assertNull(a.add("12345", false, 100));
        assertEquals("123456789", a.add("6789", true, 100));
    }

    /** 287 §1-1: 노드 전체 모으기 몫 — 모자라면 Busy, 끝나거나 닫히면 돌려준다 */
    @Test
    void sharedBudgetBusyAndRelease() throws Exception {
        MessageAssembler.Budget budget = new MessageAssembler.Budget(10);
        MessageAssembler a = new MessageAssembler(budget);
        MessageAssembler b = new MessageAssembler(budget);
        assertNull(a.add("123456", false, 100));
        assertEquals(4, budget.left());
        assertThrows(MessageAssembler.Busy.class, () -> b.add("12345", false, 100));
        assertEquals(4, budget.left(), "실패한 쪽은 빌린 것이 없다");
        assertEquals("1234567", a.add("7", true, 100));
        assertEquals(10, budget.left(), "끝나면 돌려준다");
        assertNull(b.add("12345", false, 100));
        b.release();
        assertEquals(10, budget.left(), "닫히면 돌려준다");
        assertEquals("x", b.add("x", true, 100), "한 조각 메시지는 몫을 빌리지 않는다");
    }
}
