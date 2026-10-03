package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.SplittableRandom;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/** 272 §7: 실제 단어 파일 (../client/data/nickname_words.json) */
class NicknamesTest {
    final Nicknames words = TestEcon.DATA.nicknames();

    @Test
    void listsAreLongEnoughAndFilledInThreeLanguages() throws Exception {
        assertTrue(words.adjCount() >= 60, "형용사 " + words.adjCount());
        assertTrue(words.nounCount() >= 60, "명사 " + words.nounCount());
        JsonNode f = TestJson.tree(Files.readString(Path.of("../client/data/nickname_words.json")));
        for (String list : new String[] {"adjectives", "nouns"}) {
            for (JsonNode w : f.get(list)) {
                for (String lang : new String[] {"ko", "en", "ja"}) {
                    assertTrue(w.get(lang).isString() && !w.get(lang).asString().isBlank(), list + " " + w);
                }
            }
        }
        for (String lang : new String[] {"ko", "en", "ja"}) {
            assertTrue(f.get("format").get(lang).asString().contains("{a}"), lang);
        }
    }

    @Test
    void randomInRange() {
        SplittableRandom rng = new SplittableRandom(3);
        for (int i = 0; i < 2000; i++) {
            int[] nk = words.random(rng);
            assertTrue(words.valid(nk[0], nk[1]));
            assertTrue(nk[2] >= 0 && nk[2] <= Nicknames.NUM_MAX);
        }
    }

    @Test
    void validBounds() {
        assertTrue(words.valid(0, 0));
        assertTrue(words.valid(words.adjCount() - 1, words.nounCount() - 1));
        assertFalse(words.valid(-1, 0));
        assertFalse(words.valid(0, -1));
        assertFalse(words.valid(words.adjCount(), 0));
        assertFalse(words.valid(0, words.nounCount()));
    }

    @Test
    void koText() {
        assertEquals("반짝이는 구리 #0482", words.koText(0, 0, 482));
        assertEquals("용감한 실리콘 #9999", words.koText(1, 1, 9999));
        assertEquals("? 구리 #0001", words.koText(99999, 0, 1));
    }
}
