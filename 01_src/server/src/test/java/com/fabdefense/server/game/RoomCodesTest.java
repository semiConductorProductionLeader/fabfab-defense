package com.fabdefense.server.game;

import static org.junit.jupiter.api.Assertions.*;

import java.util.HashSet;
import java.util.Random;
import java.util.Set;
import org.junit.jupiter.api.Test;

class RoomCodesTest {
    @Test
    void charsetExcludesConfusingLetters() {
        assertEquals(32, RoomCodes.CHARS.length());
        for (char c : "0O1I".toCharArray()) {
            assertEquals(-1, RoomCodes.CHARS.indexOf(c));
        }
    }

    @Test
    void avoidsTakenCodes() {
        Random r1 = new Random(1);
        String first = RoomCodes.next(Set.of(), r1);
        Set<String> taken = new HashSet<>(Set.of(first));
        String second = RoomCodes.next(taken, new Random(1));
        assertNotEquals(first, second, "같은 난수로 시작해도 겹치면 다시 뽑는다");
        assertEquals(6, second.length());
    }
}
