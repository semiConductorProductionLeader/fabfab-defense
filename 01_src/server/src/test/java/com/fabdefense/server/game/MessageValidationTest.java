package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import java.util.Map;
import org.junit.jupiter.api.Test;

class MessageValidationTest {
    void bad(String json) {
        assertThrows(BadRequest.class, () -> {
            var m = j(json);
            switch (Messages.type(m)) {
                case "turn" -> Messages.turn(m);
                case "hash" -> Messages.hash(m);
                case "find_random", "create_room" -> {
                    Messages.difficulty(m);
                    Messages.meta(m);
                }
                case "join_room" -> {
                    Messages.code(m);
                    Messages.meta(m);
                }
                case "hello" -> Messages.hello(m);
                case "profile_put" -> Messages.profilePut(m);
                case "rejoin" -> {
                    Messages.matchId(m);
                    Messages.token(m);
                }
                case "snapshot" -> Messages.snapshot(m);
                default -> throw new BadRequest("type");
            }
        }, json);
    }

    @Test
    void rejectsMalformed() {
        bad("{}");
        bad("{'t':3}");
        bad("{'t':'hello'}");
        bad("{'t':'hello','version':''}");
        bad("{'t':'turn','c':[]}");
        bad("{'t':'turn','n':-1,'c':[]}");
        bad("{'t':'turn','n':1,'c':[1,2,3]}");
        bad("{'t':'turn','n':1,'c':[1,2,3,4,'x']}");
        bad("{'t':'turn','n':1,'c':[1.5,2,3,4,5]}");
        bad("{'t':'turn','n':1,'c':" + java.util.Collections.nCopies(165, "0") + "}");
        bad("{'t':'turn','n':'1','c':[]}");
        bad("{'t':'hash','n':1}");
        bad("{'t':'hash','n':1,'h':'x'}");
        bad("{'t':'find_random','difficulty':2,'meta':" + meta(0, 2, 1).replace('"', '\'') + "}");
        bad("{'t':'find_random','difficulty':0}");
        bad("{'t':'find_random','difficulty':0,'meta':{'facility_bonus':0,'max_speed':2}}");
        bad("{'t':'find_random','difficulty':0,'meta':{'facility_bonus':0,'max_speed':2,'unit_meta_levels':{'a':'x'}}}");
        bad("{'t':'join_room','meta':" + meta(0, 2, 1).replace('"', '\'') + "}");
        bad("{'t':'nope'}");
    }

    @Test
    void acceptsValid() throws Exception {
        Map<String, Object> t = Messages.turn(j("{'t':'turn','n':3,'c':[1,0,0,2,0]}"));
        assertEquals(3, t.get("n"));
        assertEquals(1, Messages.difficulty(j("{'difficulty':1}")));
        Meta m = Messages.meta(findRandom(0, meta(12, 4, 7)));
        assertEquals(12, m.facilityBonus());
        assertEquals(4, m.maxSpeed());
        assertEquals(Map.of("silicon", 7), m.unitMetaLevels());
    }

    @Test
    void rejectsMalformedRejoinAndSnapshot() {
        bad("{'t':'rejoin'}");
        bad("{'t':'rejoin','match_id':'m'}");
        bad("{'t':'rejoin','match_id':3,'token':'x'}");
        bad("{'t':'rejoin','match_id':'m','token':''}");
        bad("{'t':'snapshot'}");
        bad("{'t':'snapshot','n':1,'data':[1,2]}");
        bad("{'t':'snapshot','n':1,'data':'x'}");
        bad("{'t':'snapshot','data':{}}");
        bad("{'t':'snapshot','n':'1','data':{}}");
    }

    /** 29 §4 */
    @Test
    void rejectsMalformedAccountMessages() {
        bad("{'t':'hello','version':'v','account_id':'ABC'}");
        bad("{'t':'hello','version':'v','secret':'s'}");
        bad("{'t':'hello','version':'v','account_id':3,'secret':'s'}");
        bad("{'t':'hello','version':'v','account_id':'ABC','secret':" + "'" + "x".repeat(65) + "'}");
        bad("{'t':'profile_put','rev':0,'data':{}}");
        bad("{'t':'profile_put','rev':'1','data':{}}");
        bad("{'t':'profile_put','rev':1}");
        bad("{'t':'profile_put','rev':1,'data':[1]}");
        bad("{'t':'profile_put','rev':1,'data':'x'}");
        bad("{'t':'profile_put','rev':1,'data':{'a':'" + "x".repeat(Messages.MAX_PROFILE_BYTES) + "'}}");
    }

    @Test
    void acceptsAccountMessages() throws Exception {
        Messages.Hello h = Messages.hello(j("{'t':'hello','version':'v'}"));
        assertEquals("v", h.version());
        assertNull(h.accountId());
        h = Messages.hello(j("{'t':'hello','version':'v','account_id':'ABC','secret':'s'}"));
        assertEquals("ABC", h.accountId());
        assertEquals("s", h.secret());
        Messages.ProfilePut p = Messages.profilePut(j("{'t':'profile_put','rev':12,'data':{'gold':3}}"));
        assertEquals(12, p.rev());
        assertEquals("{\"gold\":3}", p.data());
    }

    @Test
    void acceptsRejoinAndSnapshot() throws Exception {
        var r = j("{'t':'rejoin','match_id':'m-1','token':'abc'}");
        assertEquals("m-1", Messages.matchId(r));
        assertEquals("abc", Messages.token(r));
        var s = Messages.snapshot(j("{'t':'snapshot','n':2,'data':{'resume_turn':7}}"));
        assertEquals(2, s.n());
        assertEquals(7, s.data().get("resume_turn").asInt());
    }
}
