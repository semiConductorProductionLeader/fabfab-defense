package com.fabdefense.server.game;

import static com.fabdefense.server.game.TestMsgs.*;
import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.MetaOp;
import java.util.Map;
import org.junit.jupiter.api.Test;

class MessageValidationTest {
    void bad(String json) {
        assertThrows(BadRequest.class, () -> {
            var m = j(json);
            switch (Messages.type(m)) {
                case "turn" -> Messages.turn(m);
                case "hash" -> Messages.hash(m);
                case "find_random", "create_room" -> Messages.difficulty(m);
                case "join_room" -> Messages.code(m);
                case "meta" -> MetaOp.parse(m);
                case "hello" -> Messages.hello(m);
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
        bad("{'t':'find_random','difficulty':2}");
        bad("{'t':'find_random'}");
        bad("{'t':'join_room'}");
        bad("{'t':'nope'}");
    }

    @Test
    void acceptsValid() throws Exception {
        Map<String, Object> t = Messages.turn(j("{'t':'turn','n':3,'c':[1,0,0,2,0]}"));
        assertEquals(3, t.get("n"));
        assertEquals(1, Messages.difficulty(j("{'difficulty':1}")));
        // 옛 클라이언트가 보낸 meta는 모르는 필드로 둔다 (37 §6)
        assertEquals(0, Messages.difficulty(j("{'t':'find_random','difficulty':0,'meta':{'x':1}}")));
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
    }

    @Test
    void acceptsAccountMessages() throws Exception {
        Messages.Hello h = Messages.hello(j("{'t':'hello','version':'v'}"));
        assertEquals("v", h.version());
        assertNull(h.accountId());
        h = Messages.hello(j("{'t':'hello','version':'v','account_id':'ABC','secret':'s'}"));
        assertEquals("ABC", h.accountId());
        assertEquals("s", h.secret());
    }

    /** 37 §6 meta 검사 */
    @Test
    void rejectsMalformedMeta() {
        bad("{'t':'meta','op':'box_open','box':'normal','n':1}");
        bad("{'t':'meta','id':1.5,'op':'box_open','box':'normal','n':1}");
        bad("{'t':'meta','id':1,'op':'profile_put'}");
        bad("{'t':'meta','id':1,'op':'box_open','box':'normal','n':5}");
        bad("{'t':'meta','id':1,'op':'box_open','box':3,'n':1}");
        bad("{'t':'meta','id':1,'op':'facility_up'}");
        bad("{'t':'meta','id':1,'op':'relic_draw'}");
        bad("{'t':'meta','id':1,'op':'relic_draw','n':2}");
        bad("{'t':'meta','id':1,'op':'relic_draw','n':'1'}");
        bad("{'t':'meta','id':1,'op':'relic_draw','n':1.5}");
        bad("{'t':'meta','id':1,'op':'pass_claim','tier':'1','premium':false}");
        bad("{'t':'meta','id':1,'op':'solo_start','difficulty':-1}");
        bad("{'t':'meta','id':1,'op':'daily_buy'}");
        bad("{'t':'meta','id':1,'op':'daily_buy','slot':'2','day':1}");
        bad("{'t':'meta','id':1,'op':'daily_buy','slot':2}");
        bad("{'t':'meta','id':1,'op':'purchase','product':'p','receipt':'" + "r".repeat(16385) + "'}");
        bad("{'t':'meta','id':1,'op':'ad_reward','kind':'double_reward'}");
        bad("{'t':'meta','id':1,'op':'match_result','match_id':'m','recording':'x','forfeit':false}");
    }

    @Test
    void acceptsMetaAndChecksSender() throws Exception {
        MetaOp op = MetaOp.parse(j("{'t':'meta','id':9,'op':'pass_claim','tier':3,'premium':true}"));
        assertEquals(9, op.id());
        assertEquals(3, op.n());
        assertTrue(op.flag());
        op = MetaOp.parse(j("{'t':'meta','id':2,'op':'ad_reward','kind':'gold'}"));
        assertEquals("gold", op.name());
        op = MetaOp.parse(j("{'t':'meta','id':4,'op':'relic_draw','n':10}"));
        assertEquals("relic_draw", op.op());
        assertEquals(10, op.n());
        assertEquals(1, MetaOp.parse(j("{'t':'meta','id':5,'op':'relic_draw','n':1}")).n());
        op = MetaOp.parse(j("{'t':'meta','id':3,'op':'daily_buy','slot':4,'day':20721}"));
        assertEquals(4, op.n());
        assertEquals(20721, op.day());
        Messages.checkSender(Messages.turn(j("{'t':'turn','n':1,'c':[1,1,0,0,0,2,1,0,0,0]}")), 1);
        assertThrows(BadRequest.class,
                () -> Messages.checkSender(Messages.turn(j("{'t':'turn','n':1,'c':[1,1,0,0,0,2,0,0,0,0]}")), 1));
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

    /** 272 §3-3: 닉네임 바꾸기 — 형태는 MetaOp, 범위는 Economy */
    @Test
    void nicknameOp() throws Exception {
        var op = MetaOp.parse(j("{'t':'meta','id':1,'op':'nickname','adj':5,'noun':12}"));
        assertEquals("nickname", op.op());
        assertEquals(5, op.adj());
        assertEquals(12, op.noun());
        assertEquals(99999, MetaOp.parse(j("{'t':'meta','id':1,'op':'nickname','adj':99999,'noun':0}")).adj());
        bad("{'t':'meta','id':1,'op':'nickname'}");
        bad("{'t':'meta','id':1,'op':'nickname','adj':1}");
        bad("{'t':'meta','id':1,'op':'nickname','noun':1}");
        bad("{'t':'meta','id':1,'op':'nickname','adj':'1','noun':1}");
        bad("{'t':'meta','id':1,'op':'nickname','adj':1,'noun':1.5}");
        bad("{'t':'meta','id':1,'op':'nickname','adj':-1,'noun':1}");
        bad("{'t':'meta','id':1,'op':'nickname','adj':1,'noun':-2}");
        bad("{'t':'meta','id':1,'op':'nickname','adj':1,'noun':4294967296}");
    }

    /** 278 §4: 이름 창을 봤다 — 인자 없음 */
    @Test
    void nickIntroSeenOp() throws Exception {
        assertEquals("nick_intro_seen", MetaOp.parse(j("{'t':'meta','id':1,'op':'nick_intro_seen'}")).op());
        bad("{'t':'meta','op':'nick_intro_seen'}");
    }

    /** 179 §3: 메시지 함 요청 */
    @Test
    void mailOps() throws Exception {
        assertEquals("mail_list", MetaOp.parse(j("{'t':'meta','id':1,'op':'mail_list'}")).op());
        var op = MetaOp.parse(j("{'t':'meta','id':2,'op':'mail_claim','mail':'m12'}"));
        assertEquals("mail_claim", op.op());
        assertEquals("m12", op.name());
        assertEquals("*", MetaOp.parse(j("{'t':'meta','id':3,'op':'mail_claim','mail':'*'}")).name());
        bad("{'t':'meta','id':4,'op':'mail_claim'}");
        bad("{'t':'meta','id':4,'op':'mail_claim','mail':''}");
        bad("{'t':'meta','id':4,'op':'mail_claim','mail':3}");
    }

    /** 280 §3-5: 쿠폰 요청 — code 글자 1~64자 */
    @Test
    void couponOp() throws Exception {
        var op = MetaOp.parse(j("{'t':'meta','id':1,'op':'coupon','code':'fab-fab 2026'}"));
        assertEquals("coupon", op.op());
        assertEquals("fab-fab 2026", op.name());
        MetaOp.parse(j("{'t':'meta','id':2,'op':'coupon','code':'" + "a".repeat(64) + "'}"));
        bad("{'t':'meta','id':3,'op':'coupon'}");
        bad("{'t':'meta','id':3,'op':'coupon','code':''}");
        bad("{'t':'meta','id':3,'op':'coupon','code':7}");
        bad("{'t':'meta','id':3,'op':'coupon','code':'" + "a".repeat(65) + "'}");
    }

    /** 244 §4-1: link의 선택 값 auth_code (애플만, 1024자 이하, 빈 글자 = 없음) */
    @Test
    void authLinkAuthCode() throws BadRequest {
        String base = "{'t':'auth','id':1,'op':'link','id_token':'x','provider':";
        assertEquals("c1", Messages.auth(j(base + "'apple','auth_code':'c1'}")).authCode());
        assertEquals("c".repeat(1024), Messages.auth(j(base + "'apple','auth_code':'" + "c".repeat(1024) + "'}")).authCode());
        assertNull(Messages.auth(j(base + "'apple'}")).authCode());
        assertNull(Messages.auth(j(base + "'apple','auth_code':''}")).authCode());
        assertNull(Messages.auth(j(base + "'apple','auth_code':null}")).authCode());
        assertNull(Messages.auth(j(base + "'google','auth_code':'c1'}")).authCode(), "구글이면 버린다");
        assertThrows(BadRequest.class, () -> Messages.auth(j(base + "'apple','auth_code':'" + "c".repeat(1025) + "'}")));
        assertThrows(BadRequest.class, () -> Messages.auth(j(base + "'apple','auth_code':7}")));
        assertThrows(BadRequest.class, () -> Messages.auth(j(base + "'google','auth_code':['x']}")));
    }
}
