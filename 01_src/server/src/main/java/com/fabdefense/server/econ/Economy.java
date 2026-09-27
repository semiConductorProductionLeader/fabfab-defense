package com.fabdefense.server.econ;

import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.Client;
import com.fabdefense.server.game.Meta;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Executor;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.Function;
import java.util.function.LongSupplier;
import java.util.random.RandomGenerator;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ObjectNode;

/**
 * 서버가 기준인 프로필과 재화 요청 (37 §3·§4). 계정마다 잠금 하나로 읽기 → 계산 → 저장.
 * Lobby·Match 잠금을 잡은 채 부르지 않는다. 판 결과는 녹화 검사·재생을 검증 실행기에서 하고 (잠금 없이),
 * 지급만 계정 잠금 안에서 한다. 잠금 순서: 계정 → 장부 Entry.
 */
public final class Economy {
    private static final Logger log = LoggerFactory.getLogger(Economy.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();
    private static final int LOCKS = 256;
    public static final String VERSION_PREFIX = "p5-";

    private final AccountStore store;
    private final MetaData data;
    private final RandomGenerator rng;
    private final LongSupplier nowMs;
    private final ReplayVerifier verifier;
    private final ReceiptVerifier receipts;
    private final Executor verifyExecutor;
    /** 계정마다 검증 중인 판 결과 수 */
    private final Map<String, AtomicInteger> verifying = new ConcurrentHashMap<>();
    private final MatchBook book;
    private final EconProperties props;
    private final Object[] locks = new Object[LOCKS];

    public Economy(AccountStore store, MetaData data, RandomGenerator rng, LongSupplier nowMs,
            ReplayVerifier verifier, ReceiptVerifier receipts, Executor verifyExecutor, EconProperties props) {
        this.store = store;
        this.data = data;
        this.rng = rng;
        this.nowMs = nowMs;
        this.verifier = verifier;
        this.receipts = receipts;
        this.verifyExecutor = verifyExecutor;
        this.props = props;
        this.book = new MatchBook(nowMs, props.resultTtlMs(), props.maxOpenSolo());
        for (int i = 0; i < LOCKS; i++) {
            locks[i] = new Object();
        }
    }

    public MatchBook book() {
        return book;
    }

    /** 응답 한 가지: code가 null이면 ok. changed면 저장하고 rev +1 */
    /** 저장과 한 트랜잭션으로 넣을 결제 거래 (215 §6-5) */
    private record Purchase(String txKey, String product) {
    }

    private record Outcome(String code, boolean changed, Map<String, Object> extra, Purchase purchase) {
        Outcome(String code, boolean changed, Map<String, Object> extra) {
            this(code, changed, extra, null);
        }

        static Outcome ok(Map<String, Object> extra) {
            return new Outcome(null, true, extra);
        }

        static Outcome same(Map<String, Object> extra) {
            return new Outcome(null, false, extra);
        }

        static Outcome fail(String code) {
            return new Outcome(code, false, Map.of());
        }
    }

    private record Loaded(long rev, String json, ProfileDoc doc) {
    }

    // ---- 프로필 ----

    /** profile 메시지 (없으면 시작 프로필을 만들어 저장) */
    public Map<String, Object> profile(String account) {
        synchronized (lock(account)) {
            Loaded l = load(account);
            return msg("profile", "rev", l.rev(), "data", l.doc().toMap());
        }
    }

    /** 매칭 요청의 판 값 (37 §4 협동 판 값) */
    public Meta matchMeta(String account) {
        MetaRules.SlotMeta s;
        synchronized (lock(account)) {
            s = MetaRules.slotMeta(load(account).doc(), data, nowSec());
        }
        return new Meta((int) s.facilityBonus(), (int) s.maxSpeed(), ints(s.unitLevels()), ints(s.relicLevels()));
    }

    private static Map<String, Integer> ints(Map<String, Long> m) {
        Map<String, Integer> out = new LinkedHashMap<>();
        m.forEach((k, v) -> out.put(k, (int) Math.min(Integer.MAX_VALUE, v)));
        return out;
    }

    /** 협동 매칭 요청 전 (119 §3): 판 하나를 시작할 웨이퍼가 있나 */
    public boolean canStartCoop(String account) {
        synchronized (lock(account)) {
            return MetaRules.waferCount(load(account).doc(), data, nowSec()) >= MetaRules.wafer(data, "cost");
        }
    }

    /** 협동 매칭 성립 (Lobby.start, Lobby 잠금 안): 장부에 넣는다. accounts는 자리 순서 (메모리뿐) */
    public void coopStarted(String id, String version, Map<String, Object> config, int difficulty, MatchLog matchLog,
            List<String> accounts) {
        book.add(id, version, config, false, difficulty, matchLog, accounts);
    }

    /**
     * 협동 판 웨이퍼 (119 §3): Lobby 잠금이 풀린 뒤 같은 스레드에서 (29 §3) 자리마다 계정 잠금 → 쓰기 → 저장 → 그 자리
     * 연결에 profile. 검증 실행기를 쓰지 않는다 (대기열이 차면 공짜 판이 되므로, 8q 리뷰 I2).
     */
    public void coopSpend(String id, List<String> accounts, List<? extends Client> clients) {
        for (int i = 0; i < accounts.size(); i++) {
            try {
                send(clients.get(i), spendCoop(accounts.get(i)));
            } catch (RuntimeException ex) {
                log.warn("coop wafer spend failed, match {} seat {}", id, i, ex);
            }
        }
    }

    private Map<String, Object> spendCoop(String account) {
        synchronized (lock(account)) {
            Loaded l = load(account);
            MetaRules.waferSpendClamped(l.doc(), data, nowSec());
            long rev = l.rev() + 1;
            save(account, rev, l.doc());
            return msg("profile", "rev", rev, "data", l.doc().toMap());
        }
    }

    // ---- 요청 ----

    /** meta 요청 하나. match_result만 나중에(검증 뒤) 답한다 */
    public void meta(Client c, String account, String version, MetaOp op) {
        if (op.op().equals("match_result")) {
            matchResult(c, account, op);
            return;
        }
        send(c, handle(account, version, op));
    }

    private Map<String, Object> handle(String account, String version, MetaOp op) {
        long now = nowSec();
        return switch (op.op()) {
            case "unit_upgrade" -> locked(account, op.id(),
                    p -> MetaRules.upgradeUnit(p, data, op.name()) ? Outcome.ok(Map.of()) : Outcome.fail("DENIED"));
            case "facility_up" -> locked(account, op.id(), p -> MetaRules.levelUpFacility(p, data, op.name())
                    ? Outcome.ok(Map.of()) : Outcome.fail("DENIED"));
            case "box_open" -> locked(account, op.id(), p -> items(op.n() == 1
                    ? MetaRules.openBox(p, data, op.name(), rng, true)
                    : MetaRules.openMany(p, data, op.name(), rng, op.n())));
            case "relic_draw" -> locked(account, op.id(), p -> items(MetaRules.relicDraw(p, data, rng, op.n())));
            case "pass_claim" -> locked(account, op.id(),
                    p -> items(MetaRules.claimPass(p, data, now, op.n(), op.flag(), rng)));
            case "pass_claim_all" -> locked(account, op.id(), p -> items(MetaRules.claimPassAll(p, data, now, rng)));
            case "attendance_claim" -> locked(account, op.id(), p -> items(MetaRules.claimAttendance(p, data, day(now), rng)));
            case "ad_reward" -> op.name().equals("double_reward") ? doubleReward(account, op)
                    : locked(account, op.id(), p -> items(MetaRules.grantAd(p, data, op.name(), day(now), rng, now)));
            case "purchase" -> {
                // 스토어 확인(구글은 네트워크)은 계정 잠금 밖에서 (215 §6-5)
                ReceiptVerifier.Verdict v = receipts.verify(op.name(), op.receipt());
                yield locked(account, op.id(), p -> purchase(account, p, op.name(), v, now));
            }
            case "solo_start" -> locked(account, op.id(), p -> soloStart(account, version, p, op.n(), op.flag(), now));
            // 화면이 본 날과 서버의 날이 다르면 (자정 무렵·기기 시계) 다른 품목에 값을 받지 않는다 (리뷰 I-1)
            case "wafer_refill" -> locked(account, op.id(),
                    p -> MetaRules.waferRefill(p, data, now) ? Outcome.ok(Map.of()) : Outcome.fail("DENIED"));
            case "tutorial_reward" -> locked(account, op.id(), p -> items(MetaRules.grantTutorial(p, data, rng)));
            // 221 §3: 본 새로 고침 횟수가 서버와 다르면 (다른 기기에서 새로 고침 등) 다른 품목이라 거절
            case "daily_buy" -> locked(account, op.id(), p -> !dailySeen(p, op, now)
                    ? Outcome.fail("DENIED")
                    : items(MetaRules.dailyBuy(p, data, now, dayOffset(), op.n())));
            case "daily_refresh" -> locked(account, op.id(), p -> dailySeen(p, op, now)
                    && MetaRules.dailyRefresh(p, data, now, dayOffset()) ? Outcome.ok(Map.of()) : Outcome.fail("DENIED"));
            case "mail_list" -> locked(account, op.id(),
                    p -> Outcome.same(Map.of("mails", Mailbox.visible(p, mails(account, now), now))));
            case "mail_claim" -> locked(account, op.id(),
                    p -> items(Mailbox.claim(p, data, mails(account, now), op.name(), now, rng)));
            default -> throw new IllegalArgumentException(op.op());
        };
    }

    /** 게임 안 우편 + DB 우편(모두·이 계정 앞, 기한이 남은 것), 179 §1·3 */
    private List<JsonNode> mails(String account, long now) {
        List<JsonNode> out = new ArrayList<>(data.gameMails());
        for (AccountStore.StoredMail sm : store.mailsFor(account, now)) {
            ObjectNode m = JSON.createObjectNode();
            m.put("id", "m" + sm.id());
            m.set("title", JSON.readTree(sm.title()));
            m.set("body", JSON.readTree(sm.body()));
            m.set("items", JSON.readTree(sm.items()));
            m.put("at", sm.at());
            m.put("expires", sm.expires());
            out.add(m);
        }
        return out;
    }

    private static Outcome items(List<Map<String, Object>> got) {
        return got == null ? Outcome.fail("DENIED") : Outcome.ok(Map.of("items", got));
    }

    /**
     * 결제 (37 §3, 215 §6-5): 확인 실패 → RECEIPT_INVALID / VERIFY_UNAVAILABLE. 같은 거래: 같은 계정이면 지급 없이 ok·dup,
     * 다른 계정이면 RECEIPT_USED. 살 수 없으면 DENIED(기록 없음). 아니면 지급하고 거래 기록과 프로필 저장을 한 트랜잭션으로 (locked).
     */
    private Outcome purchase(String account, ProfileDoc p, String product, ReceiptVerifier.Verdict v, long now) {
        if (v.status() == ReceiptVerifier.Status.UNAVAILABLE) {
            return Outcome.fail("VERIFY_UNAVAILABLE");
        }
        if (v.status() != ReceiptVerifier.Status.OK) {
            return Outcome.fail("RECEIPT_INVALID");
        }
        String tx = v.txKey();
        String owner = store.purchaseAccount(tx);
        if (owner != null) {
            return owner.equals(account) ? Outcome.same(Map.of("items", List.of(), "dup", true))
                    : Outcome.fail("RECEIPT_USED");
        }
        if (!MetaRules.canBuy(p, data, product, now)) {
            return Outcome.fail("DENIED");
        }
        List<Map<String, Object>> items = MetaRules.grantProductItems(p, data, product, now, rng);
        log.info("purchase ok {} {} {}", account, product, tx.length() > 80 ? tx.substring(0, 80) : tx);
        return new Outcome(null, true, Map.of("items", items), new Purchase(tx, product));
    }

    /** 혼자 하기 (37 §4): 서버 프로필 값·서버 씨앗으로 설정을 만들고 장부에 넣는다 */
    private Outcome soloStart(String account, String version, ProfileDoc p, int difficulty, boolean tutorial, long now) {
        if (!MetaRules.waferSpend(p, data, now)) {
            return Outcome.fail("NO_WAFERS"); // 119 §3: 장부에 넣지 않는다
        }
        MetaRules.SlotMeta s = MetaRules.slotMeta(p, data, now);
        Map<String, Object> config = new LinkedHashMap<>();
        config.put("seed_value", 1 + rng.nextInt(2147483646));
        config.put("difficulty", difficulty);
        config.put("solo", true);
        config.put("facility_bonus", List.of(s.facilityBonus(), 0L));
        config.put("max_speed", List.of(s.maxSpeed(), (long) data.freeMaxSpeed()));
        config.put("unit_meta_levels", List.of(s.unitLevels(), Map.of()));
        config.put("relic_levels", List.of(s.relicLevels(), Map.of())); // 151 §3
        config.put("tutorial", tutorial); // 91 §3: 첫 판 슬롯 (기기 안내 기록을 믿는다)
        String id = UUID.randomUUID().toString();
        book.add(id, version, config, true, difficulty, null, List.of(account));
        Map<String, Object> extra = new LinkedHashMap<>();
        extra.put("match_id", id);
        extra.put("config", config);
        return Outcome.ok(extra); // 웨이퍼를 썼으므로 저장

    }

    // ---- 판 결과 (37 §4) ----

    private void matchResult(Client c, String account, MetaOp op) {
        MatchBook.Entry e = book.get(op.matchId());
        int seat = e == null ? -1 : e.seatOf(account);
        if (seat < 0) {
            send(c, locked(account, op.id(), p -> Outcome.fail("UNKNOWN_MATCH")));
            return;
        }
        MatchBook.Seat s = e.seats[seat];
        MetaRules.Reward done;
        boolean left = false;
        synchronized (e) {
            done = s.reward;
            if (done == null) {
                if (s.verifying) {
                    s.waiters.add(new MatchBook.Waiter(c, op.id()));
                    return;
                }
                left = !e.solo && e.log.isLeft(seat);
                s.verifying = !left;
            }
        }
        if (done != null) {
            MetaRules.Reward r = done;
            send(c, locked(account, op.id(), p -> Outcome.same(Map.of("reward", r.toMap()))));
            return;
        }
        if (left) { // 협동 나가기 = 보상 없음 (19 §4)
            send(c, locked(account, op.id(), p -> Outcome.fail("DENIED")));
            return;
        }
        // 한 계정이 검증 대기열을 채워 다른 사람의 보상을 막지 못하게 (최종 리뷰 I3)
        AtomicInteger n = verifying.computeIfAbsent(account, k -> new AtomicInteger());
        if (n.incrementAndGet() > props.maxVerifyPerAccount()) {
            n.decrementAndGet();
            finish(c, op, e, s, null, null);
            return;
        }
        try {
            verifyExecutor.execute(() -> {
                try {
                    verifyAndGrant(c, account, op, e, s);
                } finally {
                    n.decrementAndGet();
                }
            });
        } catch (RejectedExecutionException ex) {
            n.decrementAndGet();
            log.warn("verify queue full, match {}", e.id);
            finish(c, op, e, s, null, null);
        }
    }

    /** 검증 실행기에서: 검사 → 재생 (잠금 없이) → 계정 잠금 안에서 지급 → 기다리던 요청에도 답 */
    private void verifyAndGrant(Client c, String account, MetaOp op, MatchBook.Entry e, MatchBook.Seat s) {
        Map<String, Object> reply = null;
        MetaRules.Reward granted = null;
        try {
            Object result = verdict(op, e, e.seatOf(account));
            if (result instanceof Granting g) {
                MetaRules.Reward reward = g.reward();
                // 유물 보너스는 계정 잠금 안에서 지급 전에 붙이고, 그 값을 답·2배 기준(seat.reward)으로 쓴다 (149 §3)
                MetaRules.Reward[] boosted = new MetaRules.Reward[1];
                reply = locked(account, op.id(), p -> {
                    boosted[0] = MetaRules.boostReward(p, data, reward);
                    long t = nowSec();
                    boosted[0] = MetaRules.firstMatchBonus(p, data, day(t), boosted[0]); // 189 §2-1
                    MetaRules.applyReward(p, data, t, boosted[0], false);
                    // 213: 판 카드 + 하루 첫 승리 상자. 같은 잠금 안에서 지급하고 seat.reward에 남겨 다시 물으면 같은 답
                    List<Map<String, Object>> items = new ArrayList<>(MetaRules.pickCards(data, g.cards(), g.used(), rng));
                    MetaRules.grantCards(p, items);
                    List<Map<String, Object>> box = MetaRules.firstWinItems(p, data, g.win(), day(t), rng);
                    items.addAll(box);
                    boosted[0] = boosted[0].withItems(items, !box.isEmpty());
                    return Outcome.ok(Map.of("reward", boosted[0].toMap()));
                });
                granted = boosted[0];
            } else {
                String code = (String) result;
                reply = locked(account, op.id(), p -> Outcome.fail(code));
            }
        } catch (RuntimeException ex) {
            log.error("match_result {} failed", e.id, ex);
        } finally {
            finish(c, op, e, s, reply, granted);
        }
    }

    /** 검증을 끝낸다: 보상 기록·검증 중 풀기 → 요청과 기다리던 요청에 답 (reply가 null이면 VERIFY_UNAVAILABLE) */
    private void finish(Client c, MetaOp op, MatchBook.Entry e, MatchBook.Seat s, Map<String, Object> reply,
            MetaRules.Reward granted) {
        List<MatchBook.Waiter> waiters;
        synchronized (e) {
            if (granted != null) {
                s.reward = granted;
            }
            s.verifying = false;
            waiters = new ArrayList<>(s.waiters);
            s.waiters.clear();
        }
        if (reply == null) {
            reply = msg("meta_result", "id", op.id(), "ok", false, "code", "VERIFY_UNAVAILABLE");
        }
        send(c, reply);
        for (MatchBook.Waiter w : waiters) {
            Map<String, Object> copy = new LinkedHashMap<>(reply);
            copy.put("id", w.id());
            send(w.client(), copy);
        }
    }

    /** 지급할 것: 골드·경험치, 판 카드 수·쓴 유닛 (213 §2·§3), 이긴 판인가 (첫 승리 상자) */
    record Granting(MetaRules.Reward reward, long cards, List<String> used, boolean win) {
    }

    /** 지급할 것(Granting) 또는 거절 code(String). seat = 요청한 계정의 자리 (쓴 유닛) */
    private Object verdict(MetaOp op, MatchBook.Entry e, int seat) {
        RecordingCheck.Checked ch = RecordingCheck.check(op.recording(), e, nowMs.getAsLong(), props.minTurnMs());
        if (ch.error() != null) {
            log.warn("match {} recording rejected: {}", e.id, ch.error());
            return "VERIFY_FAILED";
        }
        Map<String, Object> rec = new LinkedHashMap<>();
        rec.put("version", 1);
        rec.put("config", e.config);
        rec.put("final_turn", ch.finalTurn());
        rec.put("turns", ch.rows());
        ReplayVerifier.Result r;
        try {
            r = verifier.verify(JSON.writeValueAsString(rec));
        } catch (Exception ex) {
            log.error("match {} replay failed", e.id, ex);
            return "VERIFY_UNAVAILABLE";
        }
        if (!e.version.equals(VERSION_PREFIX + r.dataHash())) {
            log.error("match {} data_hash {} does not match version {} (server client copy differs)", e.id,
                    r.dataHash(), e.version);
            return "VERIFY_UNAVAILABLE";
        }
        JsonNode deviceHash = op.recording().get("final_hash");
        if (deviceHash != null && deviceHash.isIntegralNumber() && deviceHash.longValue() != r.finalHash()
                && r.turns() == ch.finalTurn()) {
            log.warn("match {} final_hash differs: device {}, replay {}", e.id, deviceHash.longValue(), r.finalHash());
        }
        boolean coop = !e.solo && !Boolean.TRUE.equals(e.config.get("tutorial")); // 213 §2: 협동 보너스
        List<String> used = r.unitsOf(seat);
        if (r.outcome() != MetaRules.OUTCOME_NONE) {
            return new Granting(MetaRules.computeReward(data, r.outcome(), r.wave(), r.fastBossKills(), e.difficulty),
                    MetaRules.cardCount(data, r.outcome(), r.wave(), coop), used, r.outcome() == MetaRules.OUTCOME_WIN);
        }
        if (e.solo && op.flag()) { // 혼자 하기 포기 (19 §4)
            long cleared = Math.max(0, r.wave() - 1);
            return cleared >= FORFEIT_MIN_CLEARED
                    ? new Granting(MetaRules.computeReward(data, MetaRules.OUTCOME_NONE, cleared, r.fastBossKills(), e.difficulty),
                            MetaRules.cardCount(data, MetaRules.OUTCOME_NONE, cleared, coop), used, false)
                    : new Granting(new MetaRules.Reward(0, 0), 0, used, false);
        }
        return "NOT_FINISHED";
    }

    /** 포기 보상의 최소 깬 웨이브 (클라이언트 MatchScreen.FORFEIT_MIN_CLEARED) */
    public static final long FORFEIT_MIN_CLEARED = 5;

    /** 광고 2배 (37 §4): 보상이 있고 골드 > 0, 한 번만 (두 번째는 같은 값으로 ok, 지급 없음) */
    private Map<String, Object> doubleReward(String account, MetaOp op) {
        MatchBook.Entry e = book.get(op.matchId());
        int seat = e == null ? -1 : e.seatOf(account);
        if (seat < 0) {
            return locked(account, op.id(), p -> Outcome.fail("UNKNOWN_MATCH"));
        }
        MatchBook.Seat s = e.seats[seat];
        String day = day(nowSec());
        return locked(account, op.id(), p -> {
            synchronized (e) {
                if (s.reward == null || s.reward.gold() <= 0) {
                    return Outcome.fail("DENIED");
                }
                if (s.doubled != null) {
                    return Outcome.same(Map.of("reward", s.doubled.toMap(), "items", List.of()));
                }
                if (MetaRules.grantAd(p, data, "double_reward", day, rng) == null) {
                    return Outcome.fail("DENIED");
                }
                MetaRules.Reward extra = new MetaRules.Reward(s.reward.gold(), 0);
                MetaRules.applyReward(p, data, nowSec(), extra, false);
                s.doubled = extra;
                return Outcome.ok(Map.of("reward", extra.toMap(), "items", List.of()));
            }
        });
    }

    // ---- 잠금·저장 ----

    private Object lock(String account) {
        return locks[Math.floorMod(account.hashCode(), LOCKS)];
    }

    /** 계정 잠금 안에서 읽기 → fn → (바뀌었으면) 저장 → meta_result */
    private Map<String, Object> locked(String account, long id, Function<ProfileDoc, Outcome> fn) {
        synchronized (lock(account)) {
            Loaded l = load(account);
            Outcome o = fn.apply(l.doc());
            long rev = l.rev();
            ProfileDoc shown = l.doc();
            if (o.code() == null && o.changed() && o.purchase() != null) {
                // 거래 기록 + 프로필 저장 한 트랜잭션 (215 §6-5). 거래가 겹치면 둘 다 안 됨 → RECEIPT_USED
                String json = JSON.writeValueAsString(shown.toMap());
                if (store.putProfileWithPurchase(account, rev + 1, json, nowMs.getAsLong(), o.purchase().txKey(),
                        o.purchase().product())) {
                    rev++;
                } else {
                    o = Outcome.fail("RECEIPT_USED");
                    shown = ProfileDoc.fromJson(JSON.readTree(l.json()));
                }
            } else if (o.code() == null && o.changed()) {
                rev++;
                save(account, rev, shown);
            } else {
                shown = ProfileDoc.fromJson(JSON.readTree(l.json())); // 검사 중 바뀐 것(시즌·날짜)은 버린다
            }
            Map<String, Object> m = msg("meta_result", "id", id, "ok", o.code() == null);
            if (o.code() != null) {
                m.put("code", o.code());
            }
            m.put("rev", rev);
            m.put("data", shown.toMap());
            m.putAll(o.extra());
            return m;
        }
    }

    /** 잠금 안. 없으면 시작 프로필로 만들어 rev 1로 저장한다 */
    private Loaded load(String account) {
        AccountStore.StoredProfile sp = store.loadProfile(account);
        if (sp != null) {
            return new Loaded(sp.rev(), sp.data(), ProfileDoc.fromJson(JSON.readTree(sp.data())));
        }
        ProfileDoc p = ProfileDoc.start(data);
        String json = save(account, 1, p);
        return new Loaded(1, json, p);
    }

    private String save(String account, long rev, ProfileDoc p) {
        String json = JSON.writeValueAsString(p.toMap());
        if (!store.putProfile(account, rev, json, nowMs.getAsLong())) {
            throw new IllegalStateException("profile rev conflict: " + account + " " + rev);
        }
        return json;
    }

    private long nowSec() {
        return Math.floorDiv(nowMs.getAsLong(), 1000);
    }

    private String day(long now) {
        return MetaRules.dayKey(now, dayOffset());
    }

    /** 화면이 본 날짜 번호·새로 고침 횟수가 서버의 지금과 같은가 (85 리뷰 I-1, 221 §3) */
    private boolean dailySeen(ProfileDoc p, MetaOp op, long now) {
        return op.day() == MetaRules.dailyIndex(now, dayOffset())
                && op.refresh() == MetaRules.dailyRefreshCount(p, day(now));
    }

    private long dayOffset() {
        return props.adDayOffsetMinutes() * 60L;
    }

    private static Map<String, Object> msg(String type, Object... kv) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("t", type);
        for (int i = 0; i + 1 < kv.length; i += 2) {
            m.put((String) kv[i], kv[i + 1]);
        }
        return m;
    }

    private static void send(Client c, Map<String, Object> m) {
        try {
            c.send(m);
        } catch (RuntimeException ex) {
            log.debug("send failed", ex);
        }
    }
}
