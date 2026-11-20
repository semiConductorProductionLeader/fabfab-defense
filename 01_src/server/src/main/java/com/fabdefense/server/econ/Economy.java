package com.fabdefense.server.econ;

import com.fabdefense.server.coupon.CouponStore;
import com.fabdefense.server.coupon.Coupons;
import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.Client;
import com.fabdefense.server.game.Meta;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.Executor;
import java.util.concurrent.RejectedExecutionException;
import java.util.function.BiConsumer;
import java.util.function.Consumer;
import java.util.function.Function;
import java.util.function.LongSupplier;
import java.util.random.RandomGenerator;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * 서버가 기준인 프로필과 재화 요청 (37 §3·§4). 계정마다 잠금 하나로 읽기 → 계산 → 저장.
 * Lobby·Match 잠금을 잡은 채 부르지 않는다. 판 결과는 싼 검사 뒤 바로 지급하고 (224), 녹화 재생은 뒤 일꾼(auditTick)이
 * 검증 실행기에서 한다. 잠금 순서: 계정 → 장부 Entry.
 */
public final class Economy {
    private static final Logger log = LoggerFactory.getLogger(Economy.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();
    private static final int LOCKS = 256;
    /** 앱 코드 판 버전 앞머리 숫자 (클라이언트 ServerProtocol.PROTOCOL과 같다 — 345 §6: 7 = 미니카) */
    public static final int PROTOCOL = 7;
    public static final String VERSION_PREFIX = "p" + PROTOCOL + "-";
    private static final java.util.regex.Pattern PREFIX = java.util.regex.Pattern.compile("p([0-9]{1,4})-.*");
    /**
     * 이 코드가 같은 판·같은 해시로 재생하는 판 버전 앞머리 (345 §6 바뀜). 6: CAR(미니카)가 없는 데이터라 7 코드에서도
     * 차가 생기지 않고, 차가 없으면 해시에 차 칸이 없다 (클라이언트 test_old_protocol_replay가 1.0.10 녹화로 확인).
     * 그래서 p6 장부 줄은 "현재" — 재생 확인·오늘의 도전을 그대로 하고 ECON_ACCEPTED_VERSIONS가 필요 없다
     */
    public static final java.util.Set<Integer> REPLAYABLE_PROTOCOLS = java.util.Set.of(6, PROTOCOL);

    private final AccountStore store;
    private final MetaData data;
    private final RandomGenerator rng;
    private final LongSupplier nowMs;
    private final ReplayVerifier verifier;
    private final ReceiptVerifier receipts;
    private final Executor verifyExecutor;
    /** 계정마다 검증 중인 판 결과 수 (0이 되면 지운다 — 321 §2-2) */
    private final Map<String, Integer> verifying = new ConcurrentHashMap<>();
    private final MatchBook book;
    private final EconProperties props;
    private final AuditProperties audit;
    /** 재생 중인 줄 (match_id#자리): 같은 줄을 두 번 돌리지 않는다 */
    private final Set<String> inFlight = ConcurrentHashMap.newKeySet();
    /** 재생을 기다리는 줄의 요청 연결 (보류 지급·되돌림 뒤 profile을 보낸다, 메모리뿐) */
    private final Map<String, Client> auditClients = new ConcurrentHashMap<>();
    private final Object[] locks = new Object[LOCKS];
    /** 닉네임 난수 (272 §3-2): 상자·뽑기 rng(테스트가 씨앗을 넣는다)와 따로 */
    private final RandomGenerator nickRng = new java.security.SecureRandom();

    public Economy(AccountStore store, MetaData data, RandomGenerator rng, LongSupplier nowMs,
            ReplayVerifier verifier, ReceiptVerifier receipts, Executor verifyExecutor, EconProperties props) {
        this(store, data, rng, nowMs, verifier, receipts, verifyExecutor, props, AuditProperties.defaults());
    }

    public Economy(AccountStore store, MetaData data, RandomGenerator rng, LongSupplier nowMs,
            ReplayVerifier verifier, ReceiptVerifier receipts, Executor verifyExecutor, EconProperties props,
            AuditProperties audit) {
        this.audit = audit;
        this.store = store;
        this.data = data;
        this.rng = rng;
        this.nowMs = nowMs;
        this.verifier = verifier;
        this.receipts = receipts;
        this.verifyExecutor = verifyExecutor;
        this.props = props;
        this.book = new MatchBook(nowMs, props.resultTtlMs(), props.maxOpenSolo());
        this.book.attach(store, ""); // 장부는 DB (317 §4-1), 메모리는 캐시
        for (int i = 0; i < LOCKS; i++) {
            locks[i] = new Object();
        }
    }

    public MatchBook book() {
        return book;
    }

    // ---- 보상 무결성 (289) ----

    /** 이 서버의 판 버전 ("p7-" + 데이터 해시, 289 §1). null이면 버전 검사를 하지 않는다 (IntegrityConfig가 건다) */
    private volatile String serverVersion;
    private volatile IntegrityProperties integrity = IntegrityProperties.defaults();
    private final PurchaseLimiter purchaseLimiter = new PurchaseLimiter();
    /** 구글 결제 서버 확인 (storeId, 구매 토큰) — 잠금 밖, 실패는 로그만 (289 §7) */
    private volatile BiConsumer<String, String> googleAck;
    /** 0 = 아직 안 봄 (Long.MIN_VALUE는 now − 값이 넘쳐 음수가 되어 영영 보지 않았다, 289 리뷰) */
    private volatile long lastDepthCheckMs;
    private volatile boolean depthChecked;
    static final long DEPTH_CHECK_MS = 60_000;

    public void setServerVersion(String version) {
        this.serverVersion = version;
    }

    public String serverVersion() {
        return serverVersion;
    }

    /** 판 버전 (289 §1-2): 서버 데이터와 같음 / 받는 이전 버전 (지급만, 재생 안 함) / 모름 (판 시작 거절) */
    enum VersionKind { CURRENT, ACCEPTED, UNKNOWN }

    VersionKind versionKind(String version) {
        String sv = serverVersion;
        if (sv == null || sv.equals(version)) {
            return VersionKind.CURRENT; // 버전 검사를 걸지 않은 서버 (테스트·데이터 없음)는 모두 현재로
        }
        if (replayable(version)) {
            return VersionKind.CURRENT; // 329 §3-2: 장부에 있는 재생할 수 있는 앞머리 버전 — 그 데이터로 재생한다
        }
        return version != null && integrity.acceptedVersions().contains(version) ? VersionKind.ACCEPTED
                : VersionKind.UNKNOWN;
    }

    /** 장부에 있고 이 노드 코드로 재생할 수 있는 앞머리(REPLAYABLE_PROTOCOLS)의 다른 버전 (329 §3-2, 345 §6) */
    private boolean replayable(String version) {
        DataSets ds = dataSets;
        return ds != null && version != null && REPLAYABLE_PROTOCOLS.contains(protocolOf(version)) && ds.has(version);
    }

    // ---- 데이터 핫 업데이트 (329) ----

    /** 데이터 묶음 장부. null이면 알리지도 내려주지도 않는다 (DataSetConfig가 건다) */
    private volatile DataSets dataSets;

    public void setDataSets(DataSets ds) {
        this.dataSets = ds;
    }

    /** 다른 버전 판을 재생할 데이터 폴더 (329 §3-3). 장부에 없거나 풀지 못하면 null */
    private Path replayDir(String version) {
        DataSets ds = dataSets;
        return replayable(version) && ds != null ? ds.dirFor(version) : null;
    }

    /** 판 버전마다 결과 검사용 데이터 (329 §3-3, 장부의 다른 버전만) */
    private final Map<String, MetaData> versionData = new ConcurrentHashMap<>();

    /**
     * 판 결과의 싼 검사(청구 웨이브 한도·Plausibility)에 쓸 데이터: 장부에 있는 다른 버전이면 그 버전 데이터,
     * 아니면(이 노드 버전·받는 이전 버전·풀지 못함) 이 노드 데이터
     */
    MetaData checkData(String version) {
        DataSets ds = dataSets;
        if (ds == null || version == null || version.equals(ds.ownVersion()) || !replayable(version)) {
            return data;
        }
        MetaData d = versionData.get(version);
        if (d != null) {
            return d;
        }
        Path dir = ds.dirFor(version);
        if (dir == null) {
            return data;
        }
        try {
            d = MetaData.forChecks(dir);
        } catch (RuntimeException ex) {
            log.error("data set {}: cannot read rules for result checks, using this node's", version, ex);
            return data;
        }
        versionData.put(version, d);
        return d;
    }

    /** welcome.data (329 §3-4): 이 노드의 판 버전. 장부가 없으면 null */
    public String dataVersion() {
        DataSets ds = dataSets;
        return ds == null ? null : ds.ownVersion();
    }

    /** meta data_get (329 §3-5): 계정 잠금·프로필 없이 장부에서 바로 */
    private Map<String, Object> dataGet(MetaOp op) {
        DataSets ds = dataSets;
        String z = ds == null ? null : ds.bundle(op.name());
        if (z == null) {
            return msg("meta_result", "id", op.id(), "ok", false, "code", "NOT_FOUND");
        }
        return msg("meta_result", "id", op.id(), "ok", true, "bundle", Map.of("v", op.name(), "z", z));
    }

    /** 이 앱 판 버전으로 판을 시작할 수 있나 (289 §1-2). 협동은 Lobby가 매칭 전에 묻는다 */
    public boolean acceptsVersion(String version) {
        return versionKind(version) != VersionKind.UNKNOWN;
    }

    public void setIntegrity(IntegrityProperties p) {
        this.integrity = p == null ? IntegrityProperties.defaults() : p;
    }

    public void setGoogleAck(BiConsumer<String, String> ack) {
        this.googleAck = ack;
    }

    /** 운영자 보기 (289 §13): 기다리는 줄 수 */
    public int pendingAudits() {
        return store.pendingAudits();
    }

    /** 응답 한 가지: code가 null이면 ok. changed면 저장하고 rev +1 */
    /** 저장과 한 트랜잭션으로 넣을 결제 거래 (215 §6-5) */
    private record Purchase(String txKey, String product, List<Map<String, Object>> items, String env) {
    }

    /** 저장과 한 트랜잭션으로 옮길 결제 줄 (323 §2): from = 앞 계정 */
    private record Move(String txKey, String from) {
    }

    private record Outcome(String code, boolean changed, Map<String, Object> extra, Purchase purchase,
            AccountStore.Audit audit, Move move) {
        Outcome(String code, boolean changed, Map<String, Object> extra) {
            this(code, changed, extra, null, null, null);
        }

        Outcome(String code, boolean changed, Map<String, Object> extra, Purchase purchase) {
            this(code, changed, extra, purchase, null, null);
        }

        /** 지급 + 재생 줄 한 트랜잭션 (317 §4-2) */
        static Outcome granted(Map<String, Object> extra, AccountStore.Audit audit) {
            return new Outcome(null, true, extra, null, audit, null);
        }

        /** 권리 켜기 + 결제 줄 옮기기 한 트랜잭션 (323 §2) */
        static Outcome moved(Move move) {
            return new Outcome(null, true, Map.of("items", List.of(), "moved", true), null, null, move);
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
        return withAccount(account, () -> {
            Loaded l = load(account);
            return msg("profile", "rev", l.rev(), "data", l.doc().toMap());
        });
    }

    /** 매칭 요청의 판 값 (37 §4 협동 판 값) */
    public Meta matchMeta(String account) {
        return withAccount(account, () -> {
            ProfileDoc p = load(account).doc();
            MetaRules.SlotMeta s = MetaRules.slotMeta(p, data, nowSec());
            List<Long> nick = p.hasNickname() ? List.of(p.nickA, p.nickN, p.nickNum) : null; // 272 §3-2: names로만 간다
            return new Meta((int) s.facilityBonus(), (int) s.maxSpeed(), ints(s.unitLevels()), ints(s.relicLevels()),
                    nick);
        });
    }

    /** 운영자 페이지 계정 보기 (272 §3-4): ko 글. 프로필이나 닉네임이 없으면 null (프로필을 만들지 않는다) */
    public String nicknameText(String account) {
        AccountStore.StoredProfile sp = store.loadProfile(account);
        if (sp == null) {
            return null;
        }
        ProfileDoc p = ProfileDoc.fromJson(JSON.readTree(sp.data()));
        return p.hasNickname() ? data.nicknames().koText(p.nickA, p.nickN, p.nickNum) : null;
    }

    private static Map<String, Integer> ints(Map<String, Long> m) {
        Map<String, Integer> out = new LinkedHashMap<>();
        m.forEach((k, v) -> out.put(k, (int) Math.min(Integer.MAX_VALUE, v)));
        return out;
    }

    /** 협동 매칭 요청 전 (119 §3): 판 하나를 시작할 웨이퍼가 있나 */
    public boolean canStartCoop(String account) {
        return withAccount(account,
                () -> MetaRules.waferCount(load(account).doc(), data, nowSec()) >= MetaRules.wafer(data, "cost"));
    }

    /** 협동 매칭 성립 (Lobby.start, Lobby 잠금 안): 장부에 넣는다. accounts는 자리 순서 (메모리뿐) */
    public void coopStarted(String id, String version, Map<String, Object> config, int difficulty, MatchLog matchLog,
            List<String> accounts, boolean friend) {
        book.add(id, version, config, false, difficulty, matchLog, accounts, friend, false);
    }

    /** 협동 판 머리를 DB에 (317 §4-1): Lobby 잠금 밖, coopSpend 앞 */
    public void coopPersist(String id) {
        book.persist(id);
    }

    /**
     * 협동 판 웨이퍼 (119 §3): Lobby 잠금이 풀린 뒤 같은 스레드에서 (29 §3) 자리마다 계정 잠금 → 쓰기 → 저장 → 그 자리
     * 연결에 profile. 검증 실행기를 쓰지 않는다 (대기열이 차면 공짜 판이 되므로, 8q 리뷰 I2).
     */
    public void coopSpend(String id, List<String> accounts, List<? extends Client> clients) {
        for (int i = 0; i < accounts.size(); i++) {
            try {
                send(clients.get(i), spendCoop(id, accounts.get(i)));
            } catch (RuntimeException ex) {
                log.warn("coop wafer spend failed, match {} seat {}", id, i, ex);
            }
        }
    }

    /**
     * 289 §10: 매칭 확인(canStartCoop)과 판 시작 사이에 웨이퍼를 다른 데 썼으면 쓰지 않고 그 자리에 noWafer —
     * 판은 그대로, 그 자리의 판 결과·2배는 DENIED (공짜 판이 되지 않게)
     */
    private Map<String, Object> spendCoop(String id, String account) {
        return withAccount(account, () -> {
            Loaded l = load(account);
            if (!MetaRules.waferSpend(l.doc(), data, nowSec())) {
                MatchBook.Entry e = book.get(id);
                int seat = e == null ? -1 : e.seatOf(account);
                if (seat >= 0) {
                    synchronized (e) {
                        e.seats[seat].noWafer = true;
                    }
                }
                log.warn("coop match {} seat {}: account {} has no wafers, no reward", id, seat, account);
                ProfileDoc shown = ProfileDoc.fromJson(JSON.readTree(l.json()));
                return msg("profile", "rev", l.rev(), "data", shown.toMap());
            }
            long rev = l.rev() + 1;
            save(account, rev, l.doc());
            return msg("profile", "rev", rev, "data", l.doc().toMap());
        });
    }

    // ---- 요청 ----

    /** 판 버전의 앞머리 숫자 ("p7-123" → 7). 모양이 틀리거나 없으면 -1 */
    public static int protocolOf(String version) {
        if (version == null) {
            return -1;
        }
        java.util.regex.Matcher m = PREFIX.matcher(version);
        return m.matches() ? Integer.parseInt(m.group(1)) : -1;
    }

    /**
     * meta 요청 하나. match_result는 matchResult가 답한다 (같은 판을 동시에 보낸 요청은 먼저 것이 끝나면 같이).
     * 345 §7-3: 앱 판 버전의 앞머리를 묶어 두어 그 앱이 모르는 새 유닛을 무작위 카드 풀에서 뺀다 (MetaData.unitsOfGrade)
     */
    public void meta(Client c, String account, String version, MetaOp op) {
        Set<String> known = knownUnits(version);
        if (known == null) {
            metaOp(c, account, version, op);
            return;
        }
        ScopedValue.where(MetaData.KNOWN_UNITS, known).run(() -> metaOp(c, account, version, op));
    }

    /**
     * 345 §7-3: 이 앱 판 버전이 아는 유닛 id. 장부에 그 버전 데이터가 있으면 그 데이터의 유닛 (PROTOCOL을 올리지 않은
     * 새 유닛도 옛 데이터 앱에서 빠진다), 아니면 이 노드 데이터에서 since_protocol ≤ 앞머리. 앞머리를 모르면 null (거르지 않음)
     */
    Set<String> knownUnits(String version) {
        int p = protocolOf(version);
        if (p < 0) {
            return null;
        }
        MetaData d = checkData(version);
        return d != data ? d.unitIds() : data.unitIdsUpTo(p);
    }

    /** body를 그 앱이 아는 유닛으로 묶어 부른다 (뒤 재생 지급 — 요청 스레드 밖, 345 §7-3) */
    private <T> T asApp(String version, java.util.function.Supplier<T> body) {
        Set<String> known = knownUnits(version);
        return known == null ? body.get() : ScopedValue.where(MetaData.KNOWN_UNITS, known).call(body::get);
    }

    private void metaOp(Client c, String account, String version, MetaOp op) {
        if (op.op().equals("match_result")) {
            matchResult(c, account, op);
            return;
        }
        if (op.op().equals("data_get")) {
            send(c, dataGet(op));
            return;
        }
        send(c, handle(account, version, op));
    }

    private Map<String, Object> handle(String account, String version, MetaOp op) {
        long now = nowSec();
        return switch (op.op()) {
            case "unit_upgrade" -> locked(account, op.id(), p -> MetaRules.fillPriceChanged(p, data, op.name(), op.flag(), op.n())
                    ? Outcome.fail("PRICE_CHANGED")
                    : MetaRules.upgradeUnit(p, data, op.name(), op.flag()) ? Outcome.ok(Map.of()) : Outcome.fail("DENIED"));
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
                    : locked(account, op.id(), p -> adReward(account, p, op, now));
            case "purchase" -> purchaseOp(account, op, now);
            case "solo_start" -> locked(account, op.id(), p -> soloStart(account, version, p, op.n(), op.flag(), now));
            // 오늘의 도전 (340 §5, 342 §2-2·§2-5)
            case "daily_start" -> locked(account, op.id(), p -> dailyStart(account, version, p, now));
            case "daily_info" -> dailyInfo(account, op, now);
            // 화면이 본 날과 서버의 날이 다르면 (자정 무렵·기기 시계) 다른 품목에 값을 받지 않는다 (리뷰 I-1)
            case "wafer_refill" -> locked(account, op.id(),
                    p -> MetaRules.waferRefill(p, data, now) ? Outcome.ok(Map.of()) : Outcome.fail("DENIED"));
            case "tutorial_reward" -> locked(account, op.id(), p -> items(MetaRules.grantTutorial(p, data, rng)));
            // 221 §3: 본 새로 고침 횟수가 서버와 다르면 (다른 기기에서 새로 고침 등) 다른 품목이라 거절
            case "daily_buy" -> locked(account, op.id(), p -> !dailySeen(p, op, now)
                    ? Outcome.fail("DENIED")
                    : items(MetaRules.dailyBuy(p, data, now, dayOffset(), op.n())));
            case "daily_refresh" -> locked(account, op.id(), p -> dailyRefresh(account, p, op, now));
            case "nickname" -> nicknameOp(account, op, now);
            // 278 §4: 이름 창을 봤다 — 참으로만, 여러 번 와도 같다
            case "nick_intro_seen" -> locked(account, op.id(), p -> {
                if (p.nickIntroSeen) {
                    return Outcome.same(Map.of());
                }
                p.nickIntroSeen = true;
                return Outcome.ok(Map.of());
            });
            case "mail_list" -> locked(account, op.id(),
                    p -> Outcome.same(Map.of("mails", Mailbox.visible(p, mails(account, now), now))));
            case "mail_claim" -> locked(account, op.id(),
                    p -> items(Mailbox.claim(p, data, mails(account, now), op.name(), now, rng)));
            // 280 §3-5: 우편함으로 보낸다 — 프로필은 그대로. 계정 잠금 안이라 같은 계정 요청끼리 차례
            case "coupon" -> locked(account, op.id(), p -> coupon(account, op.name()));
            default -> throw new IllegalArgumentException(op.op());
        };
    }

    /** DB 우편(모두·이 계정 앞, 기한이 남은 것), 179 §1·3 — 게임 안 우편(mail.json)은 2026-10-09에 뺐다, 운영자 우편만 */
    private List<JsonNode> mails(String account, long now) {
        List<JsonNode> out = new ArrayList<>();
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

    // ---- 쿠폰 (280 §3-5) ----

    private volatile Coupons coupons;

    /** 쿠폰 연결 (CouponConfig). 없으면 coupon 요청은 UNAVAILABLE */
    public void setCoupons(Coupons c) {
        this.coupons = c;
    }

    private Outcome coupon(String account, String code) {
        Coupons c = coupons;
        if (c == null) {
            return Outcome.fail("UNAVAILABLE");
        }
        CouponStore.Redeemed r = c.redeem(account, code, "app", null);
        return r.code() == CouponStore.Code.OK ? Outcome.same(Map.of("mail", "m" + r.mailId()))
                : Outcome.fail(r.code().name());
    }

    private static Outcome items(List<Map<String, Object>> got) {
        return got == null ? Outcome.fail("DENIED") : Outcome.ok(Map.of("items", got));
    }

    // ---- 광고 확인 문 (264 §7-4) ----

    private volatile AdGate adGate = AdGate.OPEN;

    /** 광고 지급 문 (WsConfig·AdsConfig가 SSV 기록 문을 건다). 기본은 문 없음 */
    public void setAdGate(AdGate gate) {
        this.adGate = gate == null ? AdGate.OPEN : gate;
    }

    /** 광고 보상 (free_box·gold·wafers): 하루 횟수가 남았으면 문 → 지급 → 썼다고 적음. 광고 건너뛰기는 문 없음 */
    private Outcome adReward(String account, ProfileDoc p, MetaOp op, long now) {
        String kind = op.name();
        String day = day(now);
        boolean gated = !p.adFree && !kind.equals(MetaRules.SHOP_REFRESH_AD) && MetaRules.adAvailable(p, data, kind, day);
        if (gated) {
            String code = adGate.check(account, kind, op.nonce());
            if (code != null) {
                return Outcome.fail(code);
            }
        }
        Outcome o = items(MetaRules.grantAd(p, data, kind, day, rng, now));
        if (gated && o.code() == null && !adGate.claim(account, kind, op.nonce())) {
            return Outcome.fail("AD_USED"); // 실패라 locked가 바뀐 프로필을 버린다
        }
        return o;
    }

    /** 일일 상점 새로 고침 (221 §3): 이번이 광고 차례(무료 다 씀·광고 건너뛰기 아님)일 때만 문 */
    private Outcome dailyRefresh(String account, ProfileDoc p, MetaOp op, long now) {
        if (!dailySeen(p, op, now)) {
            return Outcome.fail("DENIED");
        }
        long count = MetaRules.dailyRefreshCount(p, day(now));
        boolean adTurn = !p.adFree && count >= MetaRules.dailyRefreshFree(data) && count < MetaRules.dailyRefreshMax(data);
        if (adTurn) {
            String code = adGate.check(account, MetaRules.SHOP_REFRESH_AD, op.nonce());
            if (code != null) {
                return Outcome.fail(code);
            }
        }
        if (!MetaRules.dailyRefresh(p, data, now, dayOffset())) {
            return Outcome.fail("DENIED");
        }
        if (adTurn && !adGate.claim(account, MetaRules.SHOP_REFRESH_AD, op.nonce())) {
            return Outcome.fail("AD_USED");
        }
        return Outcome.ok(Map.of());
    }

    /**
     * 결제 요청 (289 §8): 횟수 → 스토어 확인(구글은 네트워크, 계정 잠금 밖 — 215 §6-5) → 지급 → 구글이면 서버 확인(§7)
     */
    private Map<String, Object> purchaseOp(String account, MetaOp op, long now) {
        long ms = nowMs.getAsLong();
        IntegrityProperties ip = integrity;
        // 289 §8 (리뷰 고침): 이미 적힌 거래(앱 시작 때 미처리 결제 다시 보냄·dup·RECEIPT_USED)는 세지 않는다.
        // 영수증만으로 거래 키를 알 수 있으면(구글·가짜) 스토어에 묻지도 않는다 — 지급이 없는 답(dup·RECEIPT_USED)뿐이다.
        // 세는 것: 처음 보는 거래로 스토어 확인을 부른 시도 (분당), 그중 틀린 영수증 (시간당)
        String pre = receipts.knownTxKey(op.receipt());
        String preOwner = pre == null ? null : store.purchaseAccount(pre);
        // 323 §1: 다른 계정 것인 비소모 상품은 지름길을 타지 않는다 — 스토어 확인 뒤 옮길 수 있다 (환불된 토큰을 옮기지 않게)
        boolean mayMove = preOwner != null && !preOwner.equals(account) && MetaRules.MOVABLE_PRODUCTS.contains(op.name());
        if (preOwner != null && !mayMove) {
            return locked(account, op.id(), p -> {
                String owner = store.purchaseAccount(pre);
                if (owner == null) {
                    return Outcome.fail("VERIFY_UNAVAILABLE"); // 그사이 줄이 없어졌다: 확인 없이 지급하지 않는다 (앱이 다시 보낸다)
                }
                return owner.equals(account) ? Outcome.same(Map.of("items", List.of(), "dup", true))
                        : Outcome.fail("RECEIPT_USED");
            });
        }
        if (purchaseLimiter.blocked(account, ms, ip.purchasePerMinute(), ip.invalidPerHour())) {
            log.warn("purchase rate limited: account {}", account);
            return locked(account, op.id(), p -> Outcome.fail("RATE_LIMITED"));
        }
        ReceiptVerifier.Verdict v = receipts.verify(op.name(), op.receipt());
        if (v.status() == ReceiptVerifier.Status.INVALID) {
            purchaseLimiter.invalid(account, ms);
            purchaseLimiter.count(account, ms);
        } else if (v.status() == ReceiptVerifier.Status.OK) {
            String owner = store.purchaseAccount(v.txKey());
            if (owner == null || (!owner.equals(account) && MetaRules.MOVABLE_PRODUCTS.contains(op.name()))) {
                purchaseLimiter.count(account, ms); // 처음 보는 거래, 또는 옮기기 시도 (323 §2)
            }
        }
        String[] movedFrom = {null};
        Map<String, Object> reply = locked(account, op.id(), p -> {
            Outcome o = purchase(account, p, op.name(), v, now);
            movedFrom[0] = o.move() == null ? null : o.move().from();
            return o;
        });
        boolean ok = Boolean.TRUE.equals(reply.get("ok"));
        if (ok && Boolean.TRUE.equals(reply.get("moved"))) {
            log.info("purchase moved {} {} -> {}", op.name(), movedFrom[0], account);
            clearMovedFrom(movedFrom[0], op.name()); // 323 §2: 잠금 밖, 앞 계정 잠금으로. 새 매출이 아니라 슬랙 없음
        } else if (ok && !Boolean.TRUE.equals(reply.get("dup"))) {
            notifyPurchase(new PurchaseEvent(account, op.name(), v.env(), v.txKey())); // 315 §4-1: 지급한 것만, 잠금 밖
        }
        BiConsumer<String, String> ack = googleAck;
        if (ack != null && Boolean.TRUE.equals(reply.get("ok")) && v.storeId() != null && !v.acknowledged()) {
            try {
                ack.accept(v.storeId(), v.token());
            } catch (RuntimeException ex) {
                log.warn("google acknowledge not queued", ex);
            }
        }
        return reply;
    }

    /**
     * 결제 (37 §3, 215 §6-5): 확인 실패 → RECEIPT_INVALID / VERIFY_UNAVAILABLE. 같은 거래: 같은 계정이면 지급 없이 ok·dup,
     * 다른 계정이면 RECEIPT_USED (비소모 상품은 이 계정으로 옮긴다, 323). 살 수 없으면 DENIED(기록 없음). 아니면 지급하고 거래 기록과 프로필 저장을 한 트랜잭션으로 (locked).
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
            if (owner.equals(account)) {
                return Outcome.same(Map.of("items", List.of(), "dup", true));
            }
            return moveOnRestore(account, p, product, tx, now);
        }
        if (!MetaRules.canBuy(p, data, product, now)) {
            return Outcome.fail("DENIED");
        }
        // 289 §5: 샌드박스·구글 테스트 결제는 계정 하루 상한 (허용 계정은 없음)
        IntegrityProperties ip = integrity;
        if (v.sandbox() && !ip.sandboxAccounts().contains(account) && store.purchasesSince(account,
                dayStartMs(nowMs.getAsLong()), ReceiptVerifier.SANDBOX_ENVS) >= ip.sandboxDailyLimit()) {
            log.warn("sandbox purchase limit: account {} product {} env {}", account, product, v.env());
            return Outcome.fail("DENIED");
        }
        List<Map<String, Object>> items = MetaRules.grantProductItems(p, data, product, now, rng);
        log.info("purchase ok {} {} {} {}", account, product, v.env(), tx.length() > 80 ? tx.substring(0, 80) : tx);
        return new Outcome(null, true, Map.of("items", items), new Purchase(tx, product, items, v.env()));
    }

    /**
     * 다른 계정에 적힌 확인된 거래 (323 §1·§2): 비소모 상품이고 회수되지 않았으면 권리를 이 계정으로 옮긴다 (항목은 다시 주지 않는다).
     * 이미 가졌으면 옮기지 않고 dup. 그 밖은 RECEIPT_USED. 앞 계정 끄기는 잠금 밖에서 (clearMovedFrom)
     */
    private Outcome moveOnRestore(String account, ProfileDoc p, String product, String tx, long now) {
        AccountStore.StoredPurchase row = store.purchase(tx);
        if (row == null || !MetaRules.MOVABLE_PRODUCTS.contains(product) || !product.equals(row.product())
                || row.revokedAt() != null || row.account().equals(account)) {
            return Outcome.fail("RECEIPT_USED");
        }
        if (!MetaRules.grantMoved(p, data, product, now)) {
            return Outcome.same(Map.of("items", List.of(), "dup", true)); // 이미 가짐: 앞 계정 것을 빼앗지 않는다
        }
        return Outcome.moved(new Move(tx, row.account()));
    }

    /** 옮겨 간 앞 계정 (323 §2): 살아 있는 같은 상품 줄이 없으면 권리를 끄고 그 노드 연결에 profile. 실패는 로그만 */
    private void clearMovedFrom(String from, String product) {
        if (AccountStore.DELETED_ACCOUNT.equals(from)) {
            return;
        }
        try {
            Map<String, Object> profileMsg = withAccount(from, () -> {
                if (store.loadProfile(from) == null || store.hasActivePurchase(from, product)) {
                    return null;
                }
                Loaded l = load(from);
                ProfileDoc p = l.doc();
                if (!MetaRules.dropMoved(p, data, product, nowSec())) {
                    return null;
                }
                long rev = l.rev() + 1;
                save(from, rev, p);
                return msg("profile", "rev", rev, "data", p.toMap());
            });
            if (profileMsg != null) {
                log.info("purchase moved away: account {} lost {}", from, product);
                pushProfile(from, profileMsg);
            }
        } catch (RuntimeException ex) {
            log.warn("clearing moved {} from {} failed", product, from, ex);
        }
    }

    /** 혼자 하기 (37 §4): 서버 프로필 값·서버 씨앗으로 설정을 만들고 장부에 넣는다 */
    private Outcome soloStart(String account, String version, ProfileDoc p, int difficulty, boolean tutorial, long now) {
        if (!acceptsVersion(version)) {
            // 289 §1-2: 서버가 모르는 데이터 버전 — 판 결과를 확인할 수 없다. 웨이퍼를 쓰기 전에 거절
            log.info("solo_start refused: account {} version {} (server {})", account, version, serverVersion);
            return Outcome.fail("UPDATE_REQUIRED");
        }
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
        // 91 §3: 첫 판 슬롯 (기기 안내 기록을 믿는다). 289 §9: 튜토리얼 보상을 아직 안 받았을 때만
        config.put("tutorial", tutorial && !p.tutorialRewarded);
        String id = UUID.randomUUID().toString();
        book.add(id, version, config, true, difficulty, null, List.of(account));
        Map<String, Object> extra = new LinkedHashMap<>();
        extra.put("match_id", id);
        extra.put("config", config);
        return Outcome.ok(extra); // 웨이퍼를 썼으므로 저장

    }

    // ---- 오늘의 도전 (340, 342 §2) ----

    /** 오늘의 도전을 열 수 있는 계정 (340 §1): 튜토리얼 보상을 받았거나, 튜토리얼을 건너뛰고 보상 판을 한 번이라도 했다 */
    static boolean dailyUnlocked(ProfileDoc p) {
        return p.tutorialRewarded || !p.firstMatchDay.isEmpty();
    }

    /** 오늘 날짜 번호 (KST, 일일 상점과 같다) */
    private long today(long now) {
        return MetaRules.dailyIndex(now, dayOffset());
    }

    /**
     * 오늘의 도전 시작 (340 §5): 판 버전 → 튜토리얼 → 오늘 무료 판 또는 웨이퍼 → 그날 설정으로 장부에 (mode daily, day).
     * 버전은 지금 노드가 재생할 수 있는 것만 (받는 이전 버전은 재생하지 않아 순위에 못 든다 — 시작에서 막는다)
     */
    private Outcome dailyStart(String account, String version, ProfileDoc p, long now) {
        if (versionKind(version) != VersionKind.CURRENT) {
            log.info("daily_start refused: account {} version {} (server {})", account, version, serverVersion);
            return Outcome.fail("UPDATE_REQUIRED");
        }
        if (!dailyUnlocked(p)) {
            return Outcome.fail("DENIED");
        }
        long day = today(now);
        boolean free = p.dailyFreeDay != day;
        if (free) {
            p.dailyFreeDay = day;
        } else if (!MetaRules.waferSpend(p, data, now)) {
            return Outcome.fail("NO_WAFERS");
        }
        Map<String, Object> config = DailyChallenge.config(day, data, MetaRules.slotMeta(p, data, now).maxSpeed());
        String id = UUID.randomUUID().toString();
        book.add(id, version, config, true, 0, null, List.of(account), false, true, day);
        Map<String, Object> extra = new LinkedHashMap<>();
        extra.put("match_id", id);
        extra.put("config", config);
        extra.put("day", day);
        extra.put("modifiers", config.get("modifiers"));
        extra.put("free", free);
        return Outcome.ok(extra);
    }

    /**
     * 오늘의 도전 보기 (340 §5, 342 §2-5). 순위표는 DB에서 계정 잠금 밖에 읽고, 무료 판 남음·열림만 프로필에서 (바꾸지 않는다)
     */
    private Map<String, Object> dailyInfo(String account, MetaOp op, long now) {
        long day = today(now);
        List<Map<String, Object>> top = new ArrayList<>();
        Map<String, Object> me = null;
        int players = 0;
        boolean pending = false;
        try {
            int rank = 0;
            int shown = 0;
            AccountStore.DailyScore prev = null;
            for (AccountStore.DailyScore s : store.dailyTop(day, DailyChallenge.TOP)) {
                shown++;
                // 같은 기록은 같은 순위 (1, 2, 2, 4 …)
                if (prev == null || prev.beats(s)) {
                    rank = shown;
                }
                prev = s;
                Map<String, Object> row = new LinkedHashMap<>();
                row.put("rank", rank);
                // 프로필 닉네임 모양 {a, n, num} (272 §2) — 클라이언트 Nickname.full_text가 글자로
                row.put("nick", s.nickA() >= 0 ? Map.of("a", s.nickA(), "n", s.nickN(), "num", s.nickNum()) : null);
                row.put("won", s.won());
                row.put("wave", s.wave());
                if (s.account().equals(account)) {
                    row.put("me", true);
                }
                top.add(row);
            }
            AccountStore.DailyScore mine = store.dailyScore(day, account);
            if (mine != null) {
                me = new LinkedHashMap<>();
                me.put("won", mine.won());
                me.put("wave", mine.wave());
                me.put("rank", store.dailyAhead(mine) + 1);
            }
            players = store.dailyPlayers(day);
            pending = store.openAuditWith(account, DailyChallenge.endsAtMs(day - 1, dayOffset()), dailyNeedle(day));
        } catch (RuntimeException ex) {
            log.warn("daily_info board read failed", ex);
            return locked(account, op.id(), p -> Outcome.fail("UNAVAILABLE"));
        }
        Map<String, Object> extra = new LinkedHashMap<>();
        extra.put("day", day);
        extra.put("ends_at_ms", DailyChallenge.endsAtMs(day, dayOffset()));
        extra.put("modifiers", DailyChallenge.modifiers(day));
        extra.put("levels_by_grade", DailyChallenge.LEVELS_BY_GRADE);
        extra.put("me", me);
        extra.put("pending", pending);
        extra.put("players", players);
        extra.put("top", top);
        return locked(account, op.id(), p -> {
            Map<String, Object> out = new LinkedHashMap<>(extra);
            out.put("free_left", p.dailyFreeDay == day ? 0 : 1);
            out.put("unlocked", dailyUnlocked(p));
            return Outcome.same(out);
        });
    }

    /** 재생 줄 claim 칸에서 그날 오늘의 도전 판을 찾는 글자 (auditContext의 daily_day) */
    private static String dailyNeedle(long day) {
        return "\"daily_day\":\"" + day + "\"";
    }

    /**
     * 재생으로 확인한 오늘의 도전 판 → 순위 (340 §5, 342 §2-4). 기록 시각 = 결과를 낸 때(재생 줄 created_at). 실패해도 지급은
     * 그대로 — 남기기만 한다
     */
    private void recordDaily(AccountStore.Audit a, JsonNode ctx, ReplayVerifier.Result r) {
        String dd = ctx.path("daily_day").asString("");
        if (!"daily".equals(ctx.path("mode").asString("")) || dd.isEmpty()) {
            return;
        }
        try {
            long day = Long.parseLong(dd);
            long[] nk = {-1, 0, 0};
            AccountStore.StoredProfile sp = store.loadProfile(a.account());
            if (sp == null) {
                return; // 그사이 지운 계정 — 순위에 넣지 않는다
            }
            {
                ProfileDoc p = ProfileDoc.fromJson(JSON.readTree(sp.data()));
                if (p.hasNickname()) {
                    nk = new long[] {p.nickA, p.nickN, p.nickNum};
                }
            }
            boolean better = store.putDailyScore(new AccountStore.DailyScore(day, a.account(),
                    r.outcome() == MetaRules.OUTCOME_WIN, (int) r.wave(), a.createdAt(), a.matchId(), nk[0], nk[1],
                    nk[2]));
            log.info("daily {} account {} wave {} outcome {}: {}", day, a.account(), r.wave(), r.outcome(),
                    better ? "new best" : "not better");
        } catch (RuntimeException ex) {
            log.warn("daily score for {} seat {} failed", a.matchId(), a.seat(), ex);
        }
    }

    /** 닉네임 바꾸기 (272 §3-3). 바꿨으면 오늘의 도전 오늘 기록 이름도 (342 §2-4) */
    private Map<String, Object> nicknameOp(String account, MetaOp op, long now) {
        long[] nk = new long[3];
        Map<String, Object> reply = locked(account, op.id(), p -> {
            Outcome o = setNickname(p, op.adj(), op.noun());
            nk[0] = p.nickA;
            nk[1] = p.nickN;
            nk[2] = p.nickNum;
            return o;
        });
        if (Boolean.TRUE.equals(reply.get("ok"))) {
            try {
                store.renameDailyScore(today(now), account, nk[0], nk[1], nk[2]);
            } catch (RuntimeException ex) {
                log.warn("daily score rename for {} failed", account, ex);
            }
        }
        return reply;
    }

    // ---- 판 결과 (37 §4 → 224 §3: 싼 검사로 바로 지급, 재생은 뒤에서) ----

    private void matchResult(Client c, String account, MetaOp op) {
        MatchBook.Entry e = book.get(op.matchId());
        int seat = e == null ? -1 : e.seatOf(account);
        if (seat < 0) {
            send(c, locked(account, op.id(), p -> Outcome.fail("UNKNOWN_MATCH")));
            return;
        }
        MatchBook.Seat s = e.seats[seat];
        hydrate(e, seat, false);
        MetaRules.Reward done;
        boolean held;
        boolean revoked;
        boolean left = false;
        synchronized (e) {
            done = s.reward;
            held = s.held;
            revoked = s.revoked || s.noWafer; // 289 §10: 웨이퍼 없이 시작한 협동 자리
            if (done == null && !held && !revoked) {
                if (s.verifying) {
                    s.waiters.add(new MatchBook.Waiter(c, op.id()));
                    return;
                }
                left = !e.solo && e.log != null && e.log.isLeft(seat);
                s.verifying = !left;
            }
        }
        if (revoked) {
            send(c, locked(account, op.id(), p -> Outcome.fail("DENIED")));
            return;
        }
        if (done != null) {
            MetaRules.Reward r = done;
            send(c, locked(account, op.id(), p -> Outcome.same(Map.of("reward", r.toMap()))));
            return;
        }
        if (held) {
            send(c, locked(account, op.id(), p -> Outcome.fail("HELD")));
            return;
        }
        if (left) { // 협동 나가기 = 보상 없음 (19 §4)
            send(c, locked(account, op.id(), p -> Outcome.fail("DENIED")));
            return;
        }
        Settled st = null;
        try {
            st = settle(c, account, op, e, seat);
        } catch (RuntimeException ex) {
            log.error("match_result {} failed", e.id, ex);
        } finally {
            finish(c, op, e, s, st == null ? null : st.reply(), st == null ? null : st.granted(),
                    st != null && st.held());
        }
    }

    /** 요청 하나의 답: 지급했으면 granted, 보류면 held */
    private record Settled(Map<String, Object> reply, MetaRules.Reward granted, boolean held) {
    }

    /** 317 §4-2: 줄을 넣으려다 다른 노드의 줄과 부딪혔다 — 그 줄대로 자리를 맞추고 그 상태로 답한다 (지급·보류·되돌림) */
    private Settled settledElsewhere(String account, MetaOp op, MatchBook.Entry e, int seat) {
        hydrate(e, seat, true);
        MetaRules.Reward r;
        boolean held;
        synchronized (e) {
            r = e.seats[seat].reward;
            held = e.seats[seat].held;
        }
        log.info("match {} seat {}: audit row already written elsewhere ({})", e.id, seat,
                r != null ? "granted" : held ? "held" : "revoked");
        if (r != null) {
            return new Settled(locked(account, op.id(), p -> Outcome.same(Map.of("reward", r.toMap()))), r, false);
        }
        if (held) {
            return new Settled(locked(account, op.id(), p -> Outcome.fail("HELD")), null, true);
        }
        return new Settled(locked(account, op.id(), p -> Outcome.fail("DENIED")), null, false);
    }

    /** 224 §3-2의 2.~7.: 녹화 검사 → 청구 → 의심 검사 → 협동 비교 → 지급 또는 보류 → 재생 줄 */
    private Settled settle(Client c, String account, MetaOp op, MatchBook.Entry e, int seat) {
        RecordingCheck.Checked ch = RecordingCheck.check(op.recording(), e, nowMs.getAsLong(), props.minTurnMs());
        if (ch.error() != null) {
            log.warn("match {} recording rejected: {}", e.id, ch.error());
            return new Settled(locked(account, op.id(), p -> Outcome.fail("VERIFY_FAILED")), null, false);
        }
        // 329 §3-3: 웨이브 수·보스·유닛·웨이브 시간은 그 판 버전의 데이터로 본다 (보상 값은 이 노드 데이터, 329 §5)
        MetaData vd = checkData(e.version);
        Claim.Parsed pc = Claim.parse(op.claim(), op.recording(), ch.finalTurn(), vd.waveCount());
        if (pc.error() != null) {
            log.warn("match {} claim rejected: {}", e.id, pc.error());
            return new Settled(locked(account, op.id(), p -> Outcome.fail("VERIFY_FAILED")), null, false);
        }
        Claim cl = pc.claim();
        if (cl == null) {
            // 289 §2: 청구 없는 결과는 보류(재생)하지 않고 거절 — 224 뒤 앱은 늘 청구를 보낸다
            log.warn("match {} seat {} result without claim", e.id, seat);
            return new Settled(locked(account, op.id(), p -> Outcome.fail("VERIFY_FAILED")), null, false);
        }
        boolean forfeit = e.solo && op.flag();
        if (cl.outcome() == MetaRules.OUTCOME_NONE && !forfeit) {
            return new Settled(locked(account, op.id(), p -> Outcome.fail("NOT_FINISHED")), null, false);
        }
        String reason = Plausibility.check(cl, vd, e.config);
        if (reason == null && forfeit && cl.outcome() != MetaRules.OUTCOME_NONE) {
            reason = "forfeit_outcome"; // 포기는 판이 안 끝난 채다 (최종 리뷰 M2)
        }
        Pair pair = Pair.NONE;
        if (!e.solo && e.log == null) {
            // 317 §4-3: 판 노드가 기록을 남기기 전에 사라졌다 — 서버 기록과 비교할 수 없으니 보류 → 재생
            reason = reason == null ? "no_log" : reason;
        } else if (!e.solo) {
            if (reason == null && e.log.hashMismatches() > 0) {
                reason = "desync";
            }
            Long relayed = e.log.hashAt(seat, ch.finalTurn() - 1);
            if (reason == null && relayed != null && !relayed.equals(cl.finalHash())) {
                reason = "final_hash_relay";
            }
            pair = pairWith(e, seat, cl);
            if (pair == Pair.DIFFERENT) {
                reason = reason == null ? "pair_mismatch" : reason;
                requeue(e.id, 1 - seat, "pair_mismatch");
            } else if (pair == Pair.SAME) {
                paired(e.id, 1 - seat);
            }
        }
        // 289 §1-2: 판 버전. 받는 이전 버전은 재생할 수 없다 (서버에 그 데이터가 없다) — 보류 줄은 풀 길이 없으므로 만들지 않는다
        VersionKind vk = versionKind(e.version);
        if (vk == VersionKind.UNKNOWN) {
            // 판 시작에서 거절한다 — 여기 오면 설정이 그 사이 바뀌었다
            log.warn("match {} seat {} result from unknown version {}", e.id, seat, e.version);
            return new Settled(locked(account, op.id(), p -> Outcome.fail("UPDATE_REQUIRED")), null, false);
        }
        boolean oldVersion = vk == VersionKind.ACCEPTED;
        if (reason == null && store.flagCount(account) > 0) {
            reason = "flagged";
        }
        if (oldVersion && reason != null) {
            // 싼 검사·짝 어긋남·의심 계정: 재생으로 풀 수 없으니 줄 없이 거절 (앱을 올리면 다시 받는다)
            log.warn("match {} seat {} denied ({}): version {} cannot be replayed", e.id, seat, reason, e.version);
            return new Settled(locked(account, op.id(), p -> Outcome.fail("DENIED")), null, false);
        }
        if (reason == null && !oldVersion && store.unverified(account) > 0) {
            reason = "unverified"; // 289 §1: 지급했지만 확인하지 못한 줄이 있다
        }
        long now = nowMs.getAsLong();
        if (reason == null && !oldVersion && store.auditsSince(account, dayStartMs(now)) >= audit.dailyLimit()) {
            reason = "daily_limit";
        }
        String claimJson = JSON.writeValueAsString(auditContext(e, cl, forfeit));
        String rec = recordingJson(e, ch.finalTurn(), ch.rows());
        String key = auditKey(e.id, seat);
        if (reason != null && store.heldSince(account, dayStartMs(now)) >= integrity.maxHeldPerDay()) {
            // 289 §2: 하루 보류 줄 상한 — 재생 줄을 채우지 못하게 줄 없이 거절
            log.warn("match {} seat {} not held ({}): account {} held cap reached", e.id, seat, reason, account);
            return new Settled(locked(account, op.id(), p -> Outcome.fail("DENIED")), null, false);
        }
        if (reason != null) {
            if (!store.addAudit(new AccountStore.Audit(e.id, seat, account, "held", reason, claimJson, "{}", rec, 0,
                    now, now), auditNode)) {
                return settledElsewhere(account, op, e, seat); // 다른 노드가 먼저 줄을 넣었다 (최종 리뷰 2)
            }
            auditClients.put(key, c);
            log.info("match {} seat {} reward held: {}", e.id, seat, reason);
            return new Settled(locked(account, op.id(), p -> Outcome.fail("HELD")), null, true);
        }
        Granting g = granting(cl, e, seat, forfeit);
        // 재생할지 (224 §2 표): 친구 방 늘, 짝 없는 협동은 짝 기다림, 그 밖은 표본 — 지급 전에 정한다 (317 §4-2: 줄은 지급과
        // 한 트랜잭션)
        String status;
        String why;
        long notBefore = now;
        if (oldVersion) {
            status = "done"; // 289 §1-2: 이전 버전 — 재생할 수 없다 (기다리는 줄에 넣지 않는다)
            why = "version";
        } else if (e.dailyDay >= 0 && audit.soloSample() > 0) {
            // 340 §5: 오늘의 도전은 늘 재생 — 확인한 판만 순위에 든다 (표본 0 = 재생 끔이면 그대로, 335 돌파 판과 같다)
            status = "queued";
            why = "daily";
        } else if (e.friend) {
            status = "queued";
            why = "friend";
        } else if (!e.solo && pair == Pair.NONE && peek(e, seat) == null) {
            status = "pair_wait";
            why = "unpaired";
            notBefore = now + audit.pairWaitMs();
        } else if (!e.solo && pair == Pair.NONE && !cl.sameMatch(peek(e, seat))) {
            // 지급하는 사이 짝이 다른 청구를 냈다
            status = "queued";
            why = "pair_mismatch";
        } else if (sampled(sampleRate(e, account))) {
            status = "queued";
            why = "sample";
        } else {
            status = "done";
            why = null;
        }
        String[] st = {status};
        String[] wy = {why};
        long nb = notBefore;
        MetaRules.Reward[] boosted = new MetaRules.Reward[1];
        Map<String, Object> reply = locked(account, op.id(), p -> {
            // 335 §2: 돌파 보상이 걸린 혼자 판은 표본에 안 뽑혀도 늘 재생한다 (다이아·코어가 든 한 번 보상 — 계정마다 많아야
            // 열 판). 협동은 짝 청구가 같아야 여기(done)에 온다. 표본 0(재생 끔)이면 그대로
            if (st[0].equals("done") && wy[0] == null && e.solo && audit.soloSample() > 0
                    && MetaRules.milestonePending(p, data, g.cleared())) {
                st[0] = "queued";
                wy[0] = "milestone";
            }
            boosted[0] = applyGranting(p, g);
            return Outcome.granted(Map.of("reward", boosted[0].toMap()), new AccountStore.Audit(e.id, seat, account, st[0],
                    wy[0], claimJson, rewardJson(boosted[0], p.passSeason, 0), st[0].equals("done") ? "" : rec, 0, nb, now));
        });
        status = st[0];
        if (reply.get("code") != null) {
            // 다른 노드가 먼저 처리해 줄이 있었다 (HELD: 보류 줄, DENIED: 되돌림 줄) — 자리도 그 줄대로
            hydrate(e, seat, true);
            return new Settled(reply, null, false);
        }
        if (reply.remove(ELSEWHERE) != null) {
            // 다른 노드의 지급을 같은 보상으로 답했다 — 자리에는 그 보상을 적는다 (처리 중 표시는 무시: 최종 리뷰 1)
            hydrate(e, seat, true);
            MetaRules.Reward r;
            synchronized (e) {
                r = e.seats[seat].reward;
            }
            return new Settled(reply, r, false);
        }
        // 289 §4: 지급·줄은 저장됐다 — 곧바로 자리 보상을 적는다. 아래가 실패해도 다시 보냄이 또 지급하지 않게
        synchronized (e) {
            e.seats[seat].reward = boosted[0];
        }
        try {
            if (!status.equals("done")) {
                auditClients.put(key, c);
            }
            if (status.equals("pair_wait")) {
                // 줄을 쓰기 전에 짝이 청구했으면 짝은 이 줄을 못 봤다 (최종 리뷰 M4): 스스로 맞춘다
                Claim other = peek(e, seat);
                if (other != null) {
                    if (cl.sameMatch(other)) {
                        paired(e.id, seat);
                    } else {
                        requeue(e.id, seat, "pair_mismatch");
                    }
                }
            }
        } catch (RuntimeException ex) {
            log.error("match {} seat {} granted but audit row failed", e.id, seat, ex);
        }
        return new Settled(reply, boosted[0], false);
    }

    private enum Pair { NONE, SAME, DIFFERENT }

    /** 이 자리 청구를 적고 짝 청구와 비교한다 (같은 Entry 잠금 안: 둘이 동시에 와도 한쪽은 다른 쪽을 본다) */
    private static Pair pairWith(MatchBook.Entry e, int seat, Claim cl) {
        Claim other;
        synchronized (e) {
            e.seats[seat].claim = cl;
            other = e.seats[1 - seat].claim;
        }
        if (other == null) {
            return Pair.NONE;
        }
        return cl != null && cl.sameMatch(other) ? Pair.SAME : Pair.DIFFERENT;
    }

    /** 짝 자리의 청구 (없으면 null) */
    private static Claim peek(MatchBook.Entry e, int seat) {
        synchronized (e) {
            return e.seats[1 - seat].claim;
        }
    }

    /** 짝이 다른 청구를 냈다: 짝의 지급을 바로 재생에 (224 §3-4) */
    private void requeue(String matchId, int seat, String why) {
        long now = nowMs.getAsLong();
        AccountStore.Audit a = store.audit(matchId, seat);
        // done 줄은 녹화를 적지 않았다 (재생할 수 없다). done이 되는 것은 짝 청구가 같았을 때뿐이라 여기 오지 않는다
        if (a != null && a.status().equals("pair_wait")) {
            store.updateAudit(matchId, seat, a.status(), "queued", why, null, a.attempts(), now, false, now);
        }
    }

    /** 짝이 같은 청구를 냈다: 짝 기다림 줄은 재생 없이 끝 */
    private void paired(String matchId, int seat) {
        AccountStore.Audit a = store.audit(matchId, seat);
        if (a != null && a.status().equals("pair_wait")
                && store.updateAudit(matchId, seat, "pair_wait", "paired", null, null, a.attempts(), a.notBefore(),
                        true, nowMs.getAsLong())) {
            auditClients.remove(auditKey(matchId, seat));
        }
    }

    /**
     * 표본률 (224 §2): 혼자·협동 설정. 289 §3: 혼자 하기는 재생으로 확인된 줄이 적은 계정이면 untrusted-sample까지 올린다
     * (표본 0 = 끔은 그대로)
     */
    private double sampleRate(MatchBook.Entry e, String account) {
        double rate = e.solo ? audit.soloSample() : audit.coopSample();
        IntegrityProperties ip = integrity;
        if (e.solo && rate > 0 && rate < ip.untrustedSample() && store.verifiedAudits(account) < ip.trustedAfter()) {
            rate = ip.untrustedSample();
        }
        return rate;
    }

    private boolean sampled(double rate) {
        if (rate <= 0) {
            return false;
        }
        if (store.pendingAudits() >= audit.maxPending()) {
            // 몰릴 때 표본을 줄인다 (224 §4-2). 289 §2: 0이 아니라 바닥까지 — 줄을 채워 표본 재생을 끌 수 없게
            rate = Math.min(rate, integrity.minSample());
        }
        return rate >= 1 || rng.nextDouble() < rate;
    }

    /** 오늘(광고 날짜, KST 자정) 시작 밀리초 */
    private long dayStartMs(long nowMs) {
        long off = dayOffset();
        long sec = Math.floorDiv(nowMs, 1000) + off;
        return (Math.floorDiv(sec, 86400) * 86400 - off) * 1000;
    }

    /** 재생 줄 claim 칸: 청구 + 지급에 필요한 판 값 */
    private static Map<String, Object> auditContext(MatchBook.Entry e, Claim cl, boolean forfeit) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("claim", cl == null ? null : cl.toMap());
        m.put("version", e.version);
        m.put("forfeit", forfeit);
        m.put("difficulty", e.difficulty);
        m.put("coop", !e.solo && !Boolean.TRUE.equals(e.config.get("tutorial")));
        m.put("mode", mode(e)); // 운영자 지표·재생 지급(돌파 보상 뺌)이 읽는다 (262 §4-5)
        if (e.dailyDay >= 0) {
            // 342 §2-4: 재생이 맞으면 이 날 순위에 넣는다. 글자로 — pending 찾기(LIKE)가 다른 수의 앞머리와 섞이지 않게
            m.put("daily_day", String.valueOf(e.dailyDay));
        }
        return m;
    }

    /** 판 종류: daily · tutorial · friend · solo · random (262 §4-5, 342 §2-6) */
    static String mode(MatchBook.Entry e) {
        if (e.dailyDay >= 0) {
            return "daily";
        }
        if (Boolean.TRUE.equals(e.config.get("tutorial"))) {
            return "tutorial";
        }
        if (e.friend) {
            return "friend";
        }
        return e.solo ? "solo" : "random";
    }

    /** 재생 줄의 reward JSON → 보상 (317 §4-1 수화). 보류·되돌림 줄(reward 없음)이면 null */
    static MetaRules.Reward rewardOf(AccountStore.Audit row) {
        String st = row.status();
        if (st.equals("held") || st.equals("revoked") || st.equals("rejected") || row.reward() == null
                || row.reward().isBlank()) {
            return null;
        }
        JsonNode rw = JSON.readTree(row.reward());
        if (!rw.has("gold")) {
            return null;
        }
        List<Map<String, Object>> items = new ArrayList<>();
        for (JsonNode it : rw.path("items")) {
            // 정수는 Long으로 (지급 때의 모양과 같게 — 같은 답인지 비교하는 쪽이 있다)
            Map<String, Object> m = new LinkedHashMap<>();
            for (Map.Entry<String, JsonNode> f : it.properties()) {
                JsonNode v = f.getValue();
                m.put(f.getKey(), v.isIntegralNumber() ? (Object) v.asLong() : JSON.convertValue(v, Object.class));
            }
            items.add(m);
        }
        return new MetaRules.Reward(rw.path("gold").asLong(0), rw.path("xp").asLong(0), rw.path("bonus_xp").asLong(0),
                items, rw.path("first_win").asBoolean(false), cardsOf(rw.path("double_cards")));
    }

    /**
     * 317 §4-1: 메모리 자리가 비어 있으면 DB 재생 줄로 맞춘다 — 다른 노드(또는 다시 켜기 전의 이 노드)가 지급·보류·되돌림·2배했을
     * 수 있다. 보류 자리도 다시 본다 (다른 노드의 재생이 풀었을 수 있다 — 최종 리뷰 8). 줄이 없으면 그대로 (처음 결과).
     * 잠금 밖(DB). force = 이 요청이 처리 중(verifying)이어도 맞춘다 (줄 충돌을 안 뒤)
     */
    private void hydrate(MatchBook.Entry e, int seat, boolean force) {
        MatchBook.Seat s = e.seats[seat];
        synchronized (e) {
            if (s.reward != null || s.revoked || (!force && s.verifying)) {
                return;
            }
        }
        AccountStore.Audit row = store.audit(e.id, seat);
        if (row == null) {
            return;
        }
        MetaRules.Reward r = rewardOf(row);
        JsonNode rw = JSON.readTree(row.reward() == null || row.reward().isBlank() ? "{}" : row.reward());
        long doubled = rw.path("doubled").asLong(0);
        synchronized (e) {
            if (s.reward != null || s.revoked || (!force && s.verifying)) {
                return;
            }
            switch (row.status()) {
                case "held" -> s.held = true;
                case "revoked", "rejected" -> {
                    s.revoked = true;
                    s.held = false;
                }
                default -> {
                    if (r == null) {
                        return;
                    }
                    s.reward = r;
                    s.held = false;
                    if (doubled > 0 || rw.has("doubled_items")) {
                        s.doubled = new MetaRules.Reward(doubled, 0, 0, cardsOf(rw.path("doubled_items")), false);
                    }
                }
            }
        }
    }

    private static String rewardJson(MetaRules.Reward r, long season, long doubled) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("gold", r.gold());
        m.put("xp", r.xp());
        m.put("season", season);
        m.put("items", r.items());
        m.put("doubled", doubled);
        m.put("double_cards", r.doubleCards());
        // 317 §4-1: 다른 노드가 줄에서 같은 답을 되살리게 (옛 줄에는 없다 → 0·false)
        m.put("bonus_xp", r.bonusXp());
        m.put("first_win", r.firstWin());
        return JSON.writeValueAsString(m);
    }

    /** 317 §4-2: 다른 노드가 먼저 지급한 결과라는 표시 (답에서 뺀다) */
    private static final String ELSEWHERE = "_elsewhere";

    private static String auditKey(String matchId, int seat) {
        return matchId + "#" + seat;
    }

    /** 서버 녹화 = 장부의 설정 + 검사한 입력 (37 §4의 5.) */
    private static String recordingJson(MatchBook.Entry e, int finalTurn, List<List<Integer>> rows) {
        Map<String, Object> rec = new LinkedHashMap<>();
        rec.put("version", 1);
        rec.put("config", e.config);
        rec.put("final_turn", finalTurn);
        rec.put("turns", rows);
        return JSON.writeValueAsString(rec);
    }

    /** 끝낸다: 보상·보류 기록, 처리 중 풀기 → 요청과 기다리던 요청에 답 (reply가 null이면 VERIFY_UNAVAILABLE) */
    private void finish(Client c, MetaOp op, MatchBook.Entry e, MatchBook.Seat s, Map<String, Object> reply,
            MetaRules.Reward granted, boolean held) {
        List<MatchBook.Waiter> waiters;
        synchronized (e) {
            if (granted != null) {
                s.reward = granted;
            }
            if (held) {
                s.held = true;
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

    /**
     * 지급할 것: 골드·경험치, 판 카드 수·쓴 유닛 (213 §2·§3), 이긴 판인가 (첫 승리 상자), 깬 웨이브 (335 돌파 보상 —
     * 튜토리얼 판·보상 없는 포기는 0)
     */
    record Granting(MetaRules.Reward reward, long cards, List<String> used, boolean win, long cleared) {
    }

    /**
     * 판 결과(청구 또는 재생) → 지급할 것 (13 §9, 19 §4). 포기 = 깬 웨이브 5 이상이면 패배 보상. noMilestone = 돌파 보상(335)을
     * 세지 않는 판 (튜토리얼, 오늘의 도전 — 340 §1)
     */
    private Granting granting(int outcome, long wave, long fastBossKills, List<String> used, int difficulty,
            boolean coop, boolean forfeit, boolean noMilestone) {
        if (outcome == MetaRules.OUTCOME_NONE && forfeit) {
            long cleared = Math.max(0, wave - 1);
            return cleared >= FORFEIT_MIN_CLEARED
                    ? new Granting(MetaRules.computeReward(data, MetaRules.OUTCOME_NONE, cleared, fastBossKills, difficulty),
                            MetaRules.cardCount(data, MetaRules.OUTCOME_NONE, cleared, coop), used, false,
                            noMilestone ? 0 : cleared)
                    : new Granting(new MetaRules.Reward(0, 0), 0, used, false, 0);
        }
        boolean win = outcome == MetaRules.OUTCOME_WIN;
        // 335 §1: 깬 웨이브 = 이긴 판은 끝 웨이브, 진 판은 닿은 웨이브 − 1
        long cleared = noMilestone ? 0 : win ? wave : Math.max(0, wave - 1);
        return new Granting(MetaRules.computeReward(data, outcome, wave, fastBossKills, difficulty),
                MetaRules.cardCount(data, outcome, wave, coop), used, win, cleared);
    }

    private Granting granting(Claim cl, MatchBook.Entry e, int seat, boolean forfeit) {
        boolean tutorial = Boolean.TRUE.equals(e.config.get("tutorial"));
        return granting(cl.outcome(), cl.wave(), cl.fastBossKills(), cl.unitsOf(seat), e.difficulty, !e.solo && !tutorial,
                forfeit, tutorial || e.dailyDay >= 0);
    }

    /**
     * 계정 잠금 안에서 지급 (프로필을 바꾼다): 유물 보너스 → 오늘 첫 판 보너스 → 골드·경험치 → 판 카드 + 하루 첫 승리 상자
     * + 웨이브 돌파 보상 (149 §3, 189 §2-1, 213, 335). 돌려준 값을 답·2배 기준(seat.reward)으로 쓴다
     */
    private MetaRules.Reward applyGranting(ProfileDoc p, Granting g) {
        MetaRules.Reward b = MetaRules.boostReward(p, data, g.reward());
        long t = nowSec();
        b = MetaRules.firstMatchBonus(p, data, day(t), b);
        MetaRules.applyReward(p, data, t, b, false);
        List<Map<String, Object>> items = new ArrayList<>(MetaRules.pickCards(data, g.cards(), g.used(), rng));
        MetaRules.grantCards(p, items);
        // 266 §4: 광고 보상 2배의 보너스 카드는 상자 아이템을 붙이기 전에 판 카드로 정한다
        List<Map<String, Object>> doubleCards = MetaRules.doubleCards(data, items);
        List<Map<String, Object>> box = MetaRules.firstWinItems(p, data, g.win(), day(t), rng);
        items.addAll(box);
        // 335 §2: 돌파 보상은 2배 카드를 정한 뒤에 붙인다 (2배에 들지 않는다)
        items.addAll(MetaRules.milestoneItems(p, data, g.cleared(), rng));
        return b.withItems(items, !box.isEmpty()).withDoubleCards(doubleCards);
    }

    /** 포기 보상의 최소 깬 웨이브 (클라이언트 MatchScreen.FORFEIT_MIN_CLEARED) */
    public static final long FORFEIT_MIN_CLEARED = 5;

    // ---- 뒤 재생 (224 §4, ReplayAuditor가 주기로 부른다) ----

    private void releaseVerify(String account) {
        verifying.computeIfPresent(account, (k, v) -> v <= 1 ? null : v - 1);
    }

    /**
     * 321 §2-2: 주기 메모리 치우기 (DB를 읽지 않는다) — 만료 판·빈 혼자 하기 큐, 메모리 장부에 없는 판의 재생 결과 받을 연결
     */
    void sweepMemory() {
        book.sweepMemory();
        auditClients.keySet().removeIf(k -> !book.inMemory(k.substring(0, k.lastIndexOf('#'))));
    }

    /** 시험: 메모리 목록 크기 [verifying, auditClients, 혼자 하기 큐 계정] */
    int[] memorySizes() {
        return new int[] {verifying.size(), auditClients.size(), book.soloAccounts()};
    }

    /** 기다리는 줄을 읽어 검증 실행기에 넣는다. 넣은 수 */
    public int auditTick() {
        long now = nowMs.getAsLong();
        int started = 0;
        if (!depthChecked || now - lastDepthCheckMs >= DEPTH_CHECK_MS) {
            depthChecked = true;
            lastDepthCheckMs = now;
            sweepMemory();
            int depth = store.pendingAudits();
            if (depth >= audit.maxPending()) {
                // 289 §2: 줄이 넘친다 (표본은 바닥까지 줄었다)
                log.warn("audit queue depth {} (max-pending {})", depth, audit.maxPending());
            }
        }
        // 여러 노드: 판을 연 노드가 먼저 (그 노드 장부에 자리 보상·2배·받을 연결이 있다). 주인이 오래 안 집으면 아무 노드나
        for (AccountStore.Audit a : store.dueAudits(now, AUDIT_BATCH, auditNode, now - AUDIT_ORPHAN_MS)) {
            String key = auditKey(a.matchId(), a.seat());
            if (!inFlight.add(key)) {
                continue;
            }
            String account = a.account();
            if (verifying.merge(account, 1, Integer::sum) > props.maxVerifyPerAccount()) {
                releaseVerify(account);
                inFlight.remove(key);
                continue;
            }
            // 여러 노드: DB에서 이 줄을 선점한 노드만 재생한다 (248 §11-1). 재생 중에 노드가 죽으면 lease 뒤 다른 노드가 잡는다
            long lease = now + props.verifyTimeoutMs() + AUDIT_LEASE_SLACK_MS;
            if (!store.claimAudit(a.matchId(), a.seat(), a.status(), a.notBefore(), lease)) {
                releaseVerify(account);
                inFlight.remove(key);
                continue;
            }
            AccountStore.Audit claimed = new AccountStore.Audit(a.matchId(), a.seat(), a.account(), a.status(),
                    a.reason(), a.claim(), a.reward(), a.recording(), a.attempts(), lease, a.createdAt());
            try {
                verifyExecutor.execute(() -> {
                    try {
                        runAudit(claimed);
                    } catch (RuntimeException ex) {
                        log.error("audit {} failed", key, ex);
                    } finally {
                        releaseVerify(account);
                        inFlight.remove(key);
                    }
                });
                started++;
            } catch (RejectedExecutionException ex) {
                releaseVerify(account);
                inFlight.remove(key);
                store.claimAudit(a.matchId(), a.seat(), a.status(), lease, a.notBefore()); // 선점을 되돌린다
                break; // 대기열이 찼다: 다음 번에 (줄은 DB에 그대로)
            }
        }
        return started;
    }

    static final int AUDIT_BATCH = 64;
    /** 주인 노드가 이만큼 넘게 안 집은 줄은 다른 노드도 집는다 (248 §11-1) */
    static final long AUDIT_ORPHAN_MS = 10 * 60_000;
    /** 이 노드 이름 (재생 줄 주인). 한 대 모드면 "" */
    private volatile String auditNode = "";

    /** 여러 노드 (248 §11-1): 재생 줄에 적을 이 노드 이름 */
    public void setNode(String node) {
        this.auditNode = node == null ? "" : node;
        book.attach(store, this.auditNode);
    }
    // ---- 노드 사이 사건 (317 §3) ----

    /** 사건 하나 (kind = logout·profile). 이 노드 이름으로 */
    public void nodeEvent(String kind, String account) {
        store.addNodeEvent(kind, account, auditNode, nowMs.getAsLong());
    }

    /** 다른 노드가 쓴 사건 (id > afterId) */
    public List<AccountStore.NodeEvent> nodeEvents(long afterId, int limit) {
        return store.nodeEvents(afterId, auditNode, limit);
    }

    public long lastNodeEventId() {
        return store.lastNodeEventId();
    }

    /** sweep마다: 오래된 사건·만료 판 머리 치우기 (멱등) */
    public void purgeShared(long now) {
        store.purgeNodeEvents(now - NODE_EVENT_KEEP_MS);
        book.purgeDb();
    }

    /** 노드 사이 사건을 두는 시간 (sweep-ms보다 훨씬 길다) */
    static final long NODE_EVENT_KEEP_MS = 10 * 60_000;

    /** 재생 선점 시간 = 재생 제한 시간 + 이만큼 (248 §11-1) */
    static final long AUDIT_LEASE_SLACK_MS = 60_000;

    /** 줄 하나 재생 → 비교 → ok·되돌림·보류 지급·거절 (224 §4-3) */
    private void runAudit(AccountStore.Audit a) {
        JsonNode ctx = JSON.readTree(a.claim());
        String sv = serverVersion;
        String rowVersion = ctx.path("version").asString("");
        // 329 §3-3: 장부에 있는 다른 버전은 그 데이터를 풀어 재생한다 (풀지 못하면 아래처럼 미룬다).
        // 버전 검사를 끈 서버(개발)도 장부 버전은 그 데이터로 — 개발 DB 장부에는 지난 데이터가 쌓인다
        String own = sv != null ? sv : dataVersion();
        Path dataDir = own != null && !own.equals(rowVersion) ? replayDir(rowVersion) : null;
        if (sv != null && !sv.equals(rowVersion) && dataDir == null) {
            // 289 §1-2: 이 노드 버전으로는 재생할 수 없다 (배포 전에 만든 줄, 여러 노드를 차례로 올리는 사이).
            // 시도 수를 쓰지 않고 미룬다 (그 버전 노드가 집게). 까닭을 "version"으로 — 기다리는 줄 수·하루 보류 수에서 빠진다.
            // 너무 오래면: 지급한 줄은 done (정직한 이전 앱 판 — unverified 표시 없음), 보류 줄은 error + 우편
            long now = nowMs.getAsLong();
            if (now - a.createdAt() >= integrity.versionHoldMs()) {
                if (a.status().equals("held")) {
                    markError(a, "version", a.attempts());
                } else if (store.updateAudit(a.matchId(), a.seat(), a.status(), "done", "version", null, a.attempts(),
                        a.notBefore(), true, now)) {
                    log.info("audit {} seat {} skipped: version {} not replayable", a.matchId(), a.seat(),
                            ctx.path("version").asString(""));
                    auditClients.remove(auditKey(a.matchId(), a.seat()));
                }
            } else {
                store.updateAudit(a.matchId(), a.seat(), a.status(), a.status(), "version", null, a.attempts(),
                        now + integrity.versionRetryMs(), false, now);
            }
            return;
        }
        JsonNode cn = ctx.get("claim");
        Claim cl = cn == null || cn.isNull() ? null : Claim.fromJson(cn);
        ReplayVerifier.Result r;
        try {
            r = verifier.verify(a.recording(), dataDir);
        } catch (Exception ex) {
            log.warn("audit {} seat {} replay failed", a.matchId(), a.seat(), ex);
            retry(a, "replay_error");
            return;
        }
        // 345 §6: 그 줄의 앞머리로 비교 (p6 장부 판은 p6-<해시>). 재생할 수 있는 앞머리만
        int rowProto = protocolOf(rowVersion);
        if (!REPLAYABLE_PROTOCOLS.contains(rowProto) || !rowVersion.equals("p" + rowProto + "-" + r.dataHash())) {
            log.error("audit {} data_hash {} does not match version {} (server client copy differs)", a.matchId(),
                    r.dataHash(), ctx.path("version").asString(""));
            retry(a, "data_hash");
            return;
        }
        boolean forfeit = ctx.path("forfeit").asBoolean(false);
        boolean same = cl == null || (r.outcome() == cl.outcome() && r.wave() == cl.wave()
                && r.fastBossKills() == cl.fastBossKills()
                && new HashSet<>(r.unitsOf(a.seat())).equals(new HashSet<>(cl.unitsOf(a.seat()))));
        String diff = same ? null : "replay " + r.outcome() + "/" + r.wave() + "/" + r.fastBossKills() + " " + r.unitsOf(a.seat())
                + " claim " + cl.outcome() + "/" + cl.wave() + "/" + cl.fastBossKills() + " " + cl.unitsOf(a.seat());
        long now = nowMs.getAsLong();
        String key = auditKey(a.matchId(), a.seat());
        if (!a.status().equals("held")) {
            if (same) {
                if (store.updateAudit(a.matchId(), a.seat(), a.status(), "ok", a.reason(), null, a.attempts(),
                        a.notBefore(), true, now)) {
                    recordDaily(a, ctx, r);
                }
                log.info("audit {} seat {} replay ok ({})", a.matchId(), a.seat(), a.reason());
            } else {
                revoke(a, diff);
            }
            auditClients.remove(key);
            return;
        }
        if (!same) {
            if (store.updateAudit(a.matchId(), a.seat(), "held", "rejected", "mismatch", null, a.attempts(),
                    a.notBefore(), true, now)) {
                store.addFlag(a.account(), "mismatch", now);
                log.warn("audit {} seat {} held reward rejected, account {} flagged: {}", a.matchId(), a.seat(),
                        a.account(), diff);
                mail(a.account(), "rejected", null);
            }
            auditClients.remove(key);
            return;
        }
        if (r.outcome() == MetaRules.OUTCOME_NONE && !forfeit) { // 청구 없던 보류 판이 안 끝남
            if (store.updateAudit(a.matchId(), a.seat(), "held", "rejected", "not_finished", null, a.attempts(),
                    a.notBefore(), true, now)) {
                mail(a.account(), "rejected", null);
            }
            auditClients.remove(key);
            return;
        }
        String mode = ctx.path("mode").asString("");
        // 345 §7-3: 보류 판 지급(첫 승 상자·돌파 카드·판 카드)은 재생 스레드에서 — 그 판 앱 버전이 아는 유닛으로 묶는다
        Granting g = granting(r.outcome(), r.wave(), r.fastBossKills(), r.unitsOf(a.seat()),
                ctx.path("difficulty").asInt(0), ctx.path("coop").asBoolean(false), forfeit,
                "tutorial".equals(mode) || "daily".equals(mode));
        if (asApp(rowVersion, () -> grantHeld(a, g))) {
            recordDaily(a, ctx, r);
        }
    }

    /** 재생 오류: 다시 하기, max-attempts면 error */
    private void retry(AccountStore.Audit a, String why) {
        long now = nowMs.getAsLong();
        int n = a.attempts() + 1;
        if (n >= audit.maxAttempts()) {
            markError(a, why, n);
            return;
        }
        store.updateAudit(a.matchId(), a.seat(), a.status(), a.status(), a.reason(), null, n, now + audit.retryMs(),
                false, now);
    }

    /**
     * 확인 포기 (error): 보류 줄이면 "확인 못 함" 우편. 289 §1: 이미 지급한 줄이면 계정에 unverified 표시 (다음 판 보상은
     * 재생 뒤) — 운영자는 /admin/audits에서 본다
     */
    private void markError(AccountStore.Audit a, String why, int attempts) {
        long now = nowMs.getAsLong();
        if (store.updateAudit(a.matchId(), a.seat(), a.status(), "error", why, null, attempts, a.notBefore(), true,
                now)) {
            if (a.status().equals("held")) {
                log.error("audit {} seat {} gave up after {} attempts: {}", a.matchId(), a.seat(), attempts, why);
                mail(a.account(), "error", null);
            } else {
                log.error("audit {} seat {} gave up after {} attempts: {} — paid reward unverified, account {} flagged",
                        a.matchId(), a.seat(), attempts, why, a.account());
                try {
                    store.addUnverified(a.account(), now);
                } catch (RuntimeException ex) {
                    log.error("unverified flag for {} failed", a.account(), ex);
                }
            }
        }
        auditClients.remove(auditKey(a.matchId(), a.seat()));
    }

    /** 보류 판이 재생에서 맞음: 지금 지급 (프로필 저장 + 줄 granted 한 트랜잭션), 우편, 연결이 있으면 profile */
    private record Pushed(MetaRules.Reward reward, Map<String, Object> profileMsg) {
    }

    /** 이 노드가 지급했으면 true (다른 곳이 먼저 처리했으면 false) */
    private boolean grantHeld(AccountStore.Audit a, Granting g) {
        String account = a.account();
        Pushed done = withAccount(account, () -> {
            Loaded l = load(account);
            MetaRules.Reward r = applyGranting(l.doc(), g);
            long rev = l.rev() + 1;
            String json = JSON.writeValueAsString(l.doc().toMap());
            if (!store.putProfileWithAudit(account, rev, json, nowMs.getAsLong(), a.matchId(), a.seat(), "held",
                    "granted", a.reason(), rewardJson(r, l.doc().passSeason, 0))) {
                return null; // 다른 곳이 먼저 처리했다
            }
            return new Pushed(r, msg("profile", "rev", rev, "data", l.doc().toMap()));
        });
        if (done == null) {
            return false;
        }
        MetaRules.Reward b = done.reward();
        Map<String, Object> profileMsg = done.profileMsg();
        MatchBook.Entry e = book.get(a.matchId());
        if (e != null && a.seat() < e.seats.length) {
            synchronized (e) {
                e.seats[a.seat()].reward = b;
                e.seats[a.seat()].held = false;
            }
        }
        log.info("audit {} seat {} held reward granted: gold {} xp {}", a.matchId(), a.seat(), b.gold(), b.xp());
        try {
            if (store.unverified(account) > 0) {
                // 289 §1: 재생으로 맞았다 — 확인 못 한 표시를 푼다 (재생 서버가 잠깐 멈춘 일로 영원히 보류되지 않게)
                store.clearUnverified(account, nowMs.getAsLong());
                log.info("account {} unverified flag cleared by matching replay", account);
            }
        } catch (RuntimeException ex) {
            log.warn("unverified clear for {} failed", account, ex);
        }
        mail(account, "granted", b);
        Client c = auditClients.remove(auditKey(a.matchId(), a.seat()));
        if (c != null) {
            send(c, profileMsg);
        }
        profileChangedElsewhere(account);
        return true;
    }

    /** 317 §3: 재생이 프로필을 바꿨다 — 다른 노드에 붙은 연결도 profile을 받게 사건을 남긴다 (최종 리뷰 8) */
    private void profileChangedElsewhere(String account) {
        if (auditNode.isEmpty()) {
            return;
        }
        try {
            nodeEvent("profile", account);
        } catch (RuntimeException ex) {
            log.warn("profile node event for {} failed", account, ex);
        }
    }

    /** 지급한 판이 재생과 다름: 준 것을 빼고(289 §3: 0 아래로도 — 환불 회수와 같게), 계정 표시, 우편 (224 §4-3) */
    private void revoke(AccountStore.Audit snap, String diff) {
        String account = snap.account();
        long now = nowMs.getAsLong();
        Pushed done = withAccount(account, () -> {
            // 줄을 다시 읽는다: 대기열에 있는 사이 광고 2배가 doubled를 더했을 수 있다 (최종 리뷰 C1).
            // 2배도 같은 계정 잠금 안에서 하므로 여기서 본 값 뒤로 더 줄 길이 없다
            AccountStore.Audit a = store.audit(snap.matchId(), snap.seat());
            if (a == null || !a.status().equals(snap.status())) {
                return null;
            }
            JsonNode rw = JSON.readTree(a.reward());
            Loaded l = load(account);
            ProfileDoc p = l.doc();
            long gold = rw.path("gold").asLong(0) + rw.path("doubled").asLong(0);
            // 266 §4: 광고 보상 2배로 더 준 카드(doubled_items)도 뺀다
            List<JsonNode> given = new ArrayList<>();
            rw.path("items").forEach(given::add);
            rw.path("doubled_items").forEach(given::add);
            for (JsonNode it : given) {
                long n = it.path("amount").asLong(0);
                switch (it.path("kind").asString("")) {
                    case "gold" -> gold += n;
                    case "diamonds" -> p.diamonds -= n;
                    case "cores" -> p.cores -= n;
                    case "cards" -> {
                        String id = it.path("unit_id").asString("");
                        p.cards.put(id, p.cardCount(id) - n);
                    }
                    default -> log.warn("audit {} revoke skips item {}", a.matchId(), it);
                }
            }
            p.gold -= gold;
            // 335 §2: 이 판이 올린 돌파 단계를 되돌린다 — 그 뒤 다른 판이 더 올렸으면 그대로 (이중 지급을 막는 쪽)
            List<Long> steps = new ArrayList<>();
            for (JsonNode it : rw.path("items")) {
                if (it.has(MetaRules.MILESTONE)) {
                    steps.add(it.path(MetaRules.MILESTONE).asLong(0));
                }
            }
            if (!steps.isEmpty() && p.milestoneWave == java.util.Collections.max(steps)) {
                p.milestoneWave = MetaRules.milestoneBefore(data, java.util.Collections.min(steps));
            }
            MetaRules.refreshPass(p, data, Math.floorDiv(now, 1000));
            if (p.passSeason == rw.path("season").asLong(-2)) {
                p.passXp = Math.max(0, p.passXp - rw.path("xp").asLong(0));
            }
            long rev = l.rev() + 1;
            String json = JSON.writeValueAsString(p.toMap());
            if (!store.putProfileWithAudit(account, rev, json, now, a.matchId(), a.seat(), a.status(), "revoked",
                    "mismatch", null)) {
                return null;
            }
            MatchBook.Entry e = book.get(a.matchId());
            if (e != null) {
                synchronized (e) {
                    e.seats[a.seat()].revoked = true;
                }
            }
            return new Pushed(null, msg("profile", "rev", rev, "data", p.toMap()));
        });
        if (done == null) {
            return;
        }
        AccountStore.Audit a = snap;
        Map<String, Object> profileMsg = done.profileMsg();
        store.addFlag(account, "mismatch", now);
        log.warn("audit {} seat {} reward revoked, account {} flagged: {}", a.matchId(), a.seat(), account, diff);
        mail(account, "revoked", null);
        Client c = auditClients.remove(auditKey(a.matchId(), a.seat()));
        if (c != null) {
            send(c, profileMsg);
        }
        profileChangedElsewhere(account);
    }

    /** 글만 있는 우편 (179, 224 §4-3), 30일 */
    private void mail(String account, String kind, MetaRules.Reward r) {
        Map<String, String> title = new LinkedHashMap<>();
        Map<String, String> body = new LinkedHashMap<>();
        switch (kind) {
            case "granted" -> {
                title.put("ko", "보류된 보상 지급");
                title.put("en", "Held reward granted");
                title.put("ja", "保留中の報酬を付与");
                body.put("ko", "확인이 끝나 보류됐던 판 보상을 지급했어요. 골드 " + r.gold() + " · 경험치 " + r.xp());
                body.put("en", "Your held match reward was confirmed and granted. Gold " + r.gold() + " · XP " + r.xp());
                body.put("ja", "保留していた報酬の確認が終わり、付与しました。ゴールド " + r.gold() + " · 経験値 " + r.xp());
            }
            case "revoked" -> {
                title.put("ko", "판 보상 회수");
                title.put("en", "Match reward revoked");
                title.put("ja", "報酬の回収");
                body.put("ko", "판 기록을 다시 확인한 결과가 받은 보상과 달라 그 판의 보상을 되돌렸어요.");
                body.put("en", "A match replay did not match the reward you received, so that reward was revoked.");
                body.put("ja", "対戦記録を再確認した結果が受け取った報酬と異なったため、その報酬を回収しました。");
            }
            case "refund_revoked" -> {
                title.put("ko", "환불된 구매 회수");
                title.put("en", "Refunded purchase revoked");
                title.put("ja", "返金された購入の回収");
                body.put("ko", "스토어에서 환불된 구매의 상품을 회수했어요. 이미 쓴 만큼은 잔액에서 빠져 음수가 될 수 있고, "
                        + "그동안은 그 재화를 쓸 수 없어요.");
                body.put("en", "A purchase was refunded by the store, so its items were revoked. Anything already spent "
                        + "was deducted from your balance, which may be negative; you can't spend that currency until it "
                        + "is positive again.");
                body.put("ja", "ストアで返金された購入のアイテムを回収しました。すでに使った分は残高から差し引かれ、"
                        + "マイナスになることがあります。その間はその通貨を使えません。");
            }
            case "refund_restored" -> {
                title.put("ko", "환불 취소 — 상품 복구");
                title.put("en", "Refund reversed — items restored");
                title.put("ja", "返金取消 — アイテム復元");
                body.put("ko", "스토어가 환불을 취소해 회수했던 상품을 다시 드렸어요.");
                body.put("en", "The store reversed the refund, so the revoked items were given back.");
                body.put("ja", "ストアが返金を取り消したため、回収したアイテムを戻しました。");
            }
            case "rejected" -> {
                title.put("ko", "보류된 보상 안내");
                title.put("en", "About your held reward");
                title.put("ja", "保留中の報酬について");
                body.put("ko", "판 기록을 확인했지만 보상을 드릴 수 없었어요.");
                body.put("en", "We checked the match record but could not grant the reward.");
                body.put("ja", "対戦記録を確認しましたが、報酬を付与できませんでした。");
            }
            default -> {
                title.put("ko", "보류된 보상 안내");
                title.put("en", "About your held reward");
                title.put("ja", "保留中の報酬について");
                body.put("ko", "판 기록을 확인하지 못해 보상을 드리지 못했어요. 문의해 주세요.");
                body.put("en", "We could not check the match record, so the reward was not granted. Please contact us.");
                body.put("ja", "対戦記録を確認できず、報酬を付与できませんでした。お問い合わせください。");
            }
        }
        long at = nowSec();
        try {
            store.addMail(account, JSON.writeValueAsString(title), JSON.writeValueAsString(body), "[]", at,
                    at + MAIL_DAYS * 86400L);
        } catch (RuntimeException ex) {
            log.warn("{} mail to {} failed", kind, account, ex);
        }
    }

    static final long MAIL_DAYS = 30;

    /**
     * 광고 보상 2배 (37 §4, 266 §4): 보상이 있고 골드 > 0, 한 번만 (두 번째는 같은 값으로 ok, 지급 없음), 하루 횟수 안.
     * 골드 한 번 더 + 판 카드 전부 한 번 더 (지급 때 정해 둔 doubleCards)
     */
    private Map<String, Object> doubleReward(String account, MetaOp op) {
        MatchBook.Entry e = book.get(op.matchId());
        int seat = e == null ? -1 : e.seatOf(account);
        if (seat < 0) {
            return locked(account, op.id(), p -> Outcome.fail("UNKNOWN_MATCH"));
        }
        MatchBook.Seat s = e.seats[seat];
        hydrate(e, seat, false);
        String day = day(nowSec());
        long[] extraGold = {0};
        List<List<Map<String, Object>>> extraCards = new ArrayList<>(List.of(List.of()));
        // 321 §2-1: 준 2배는 저장이 확정된 뒤에만 메모리 자리에 적는다 (되돌려진 시도·rev 충돌 다시 하기가 "준 것"으로 남지 않게)
        MetaRules.Reward[] granted = {null};
        Map<String, Object> reply = locked(account, op.id(), p -> {
            granted[0] = null;
            // 재생 줄이 DB의 진실 (248 §11-1): 다른 노드가 되돌리거나 보류를 지급했을 수 있다 — 메모리 자리만 믿지 않는다
            AccountStore.Audit row = store.audit(e.id, seat);
            String st = row == null ? "" : row.status();
            JsonNode rowReward = JSON.readTree(row == null || row.reward() == null || row.reward().isBlank() ? "{}"
                    : row.reward());
            synchronized (e) {
                if (s.doubled == null && (rowReward.path("doubled").asLong(0) > 0 || rowReward.has("doubled_items"))) {
                    // 317 §4-1: 다른 노드가 이미 2배를 줬다 — 줄이 진실
                    s.doubled = new MetaRules.Reward(rowReward.path("doubled").asLong(0), 0, 0,
                            cardsOf(rowReward.path("doubled_items")), false);
                }
                if (s.doubled != null) {
                    return Outcome.same(Map.of("reward", s.doubled.toMap(), "items", s.doubled.items()));
                }
                long base = s.reward == null ? 0 : s.reward.gold();
                List<Map<String, Object>> cards = s.reward == null ? List.of() : s.reward.doubleCards();
                if (s.reward == null && st.equals("granted")) {
                    JsonNode rw = JSON.readTree(row.reward());
                    base = rw.path("gold").asLong(0);
                    cards = cardsOf(rw.path("double_cards"));  // 옛 줄은 없음 = 골드만
                }
                if (base <= 0 || s.revoked || st.equals("revoked") || st.equals("rejected") || st.equals("held")
                        || (st.equals("error") && s.reward == null)) {
                    return Outcome.fail("DENIED");
                }
                // 264 §7-4: 판·보상 검사를 지난 뒤, 지급 전에 광고 확인 문
                String gate = p.adFree ? null : adGate.check(account, "double_reward", op.nonce());
                if (gate != null) {
                    return Outcome.fail(gate);
                }
                if (MetaRules.grantAd(p, data, "double_reward", day, rng) == null) {
                    return Outcome.fail("DENIED");
                }
                if (!p.adFree && !adGate.claim(account, "double_reward", op.nonce())) {
                    return Outcome.fail("AD_USED");
                }
                MetaRules.Reward extra = new MetaRules.Reward(base, 0, 0, cards, false);
                MetaRules.applyReward(p, data, nowSec(), extra, false);
                MetaRules.grantCards(p, cards);
                granted[0] = extra;
                extraGold[0] = extra.gold();
                extraCards.set(0, extra.items());
            }
            // 계정 잠금 안에서 적는다: 되돌리기(같은 잠금)가 이 골드·카드를 놓치지 않게 (최종 리뷰 C1)
            if (!noteDoubled(e.id, seat, extraGold[0], extraCards.get(0))) {
                // 321 리뷰: 줄에 못 적었으면 다음 요청이 줄로 막지 못한다 — 이때만 잠금 안에서 메모리 자리를 먼저 적는다
                synchronized (e) {
                    s.doubled = granted[0];
                }
            }
            return Outcome.ok(Map.of("reward", new MetaRules.Reward(extraGold[0], 0, 0, extraCards.get(0), false).toMap(),
                    "items", extraCards.get(0)));
        });
        if (granted[0] != null && Boolean.TRUE.equals(reply.get("ok"))) {
            synchronized (e) {
                if (s.doubled == null) {
                    s.doubled = granted[0];
                }
            }
        }
        return reply;
    }

    /**
     * 2배로 더 준 골드·카드를 재생 줄에 적는다 (224 §5, 266 §4: 되돌리기 대상). 그사이 재생이 줄 상태를 바꿨으면 새로 읽어 한 번 더
     * (321 리뷰). 적었으면 true
     */
    private boolean noteDoubled(String matchId, int seat, long gold, List<Map<String, Object>> cards) {
        for (int attempt = 0; attempt < 2; attempt++) {
            AccountStore.Audit a = store.audit(matchId, seat);
            if (a == null) {
                return false;
            }
            if (noteDoubled(a, gold, cards)) {
                return true;
            }
        }
        log.warn("audit {} seat {} doubled gold not noted (status changed)", matchId, seat);
        return false;
    }

    private boolean noteDoubled(AccountStore.Audit a, long gold, List<Map<String, Object>> cards) {
        String matchId = a.matchId();
        int seat = a.seat();
        ObjectNode rw = (ObjectNode) JSON.readTree(a.reward());
        rw.put("doubled", rw.path("doubled").asLong(0) + gold);
        if (!cards.isEmpty()) {
            ArrayNode di = rw.has("doubled_items") && rw.get("doubled_items").isArray()
                    ? (ArrayNode) rw.get("doubled_items") : rw.putArray("doubled_items");
            for (Map<String, Object> it : cards) {
                di.add(JSON.valueToTree(it));
            }
        }
        return store.updateAudit(matchId, seat, a.status(), a.status(), a.reason(), JSON.writeValueAsString(rw),
                a.attempts(), a.notBefore(), false, nowMs.getAsLong());
    }

    /** 재생 줄의 카드 목록(JSON) → 지급 모양 {kind: cards, amount(Long), unit_id}. 배열이 아니면 빈 목록 */
    static List<Map<String, Object>> cardsOf(JsonNode arr) {
        List<Map<String, Object>> out = new ArrayList<>();
        if (arr == null || !arr.isArray()) {
            return out;
        }
        for (JsonNode it : arr) {
            String id = it.path("unit_id").asString("");
            long n = it.path("amount").asLong(0);
            if (it.path("kind").asString("").equals("cards") && !id.isEmpty() && n > 0) {
                Map<String, Object> m = new LinkedHashMap<>();
                m.put("kind", "cards");
                m.put("amount", n);
                m.put("unit_id", id);
                out.add(m);
            }
        }
        return out;
    }

    // ---- 계정 삭제 (240 §2-1) ----

    /** 계정 잠금 안에서 지운다: 같은 계정의 meta 요청이 읽고 쓰는 사이에 끼지 않게. 애플 토큰도 돌려준다 (244 §4-5) */
    // ---- 운영 알림 갈고리 (315 §4) ----

    /** 지급이 끝난 결제 (복원·다시 보낸 영수증은 없음). env = 영수증 환경 (289 §5) */
    public record PurchaseEvent(String account, String product, String env, String txKey) {
    }

    /** 환불 회수(REVOKED) 또는 되돌림(restored). deleted = 지운 계정의 줄만 표시한 경우 */
    public record RefundEvent(String account, String product, String reason, String txKey, boolean deleted,
            boolean restored) {
    }

    private volatile Consumer<PurchaseEvent> purchaseListener;
    private volatile Consumer<RefundEvent> refundListener;

    /** 결제 알림 (OpsConfig가 건다). 계정 잠금 밖에서 부르고 예외는 삼킨다 */
    public void onPurchase(Consumer<PurchaseEvent> listener) {
        this.purchaseListener = listener;
    }

    public void onRefund(Consumer<RefundEvent> listener) {
        this.refundListener = listener;
    }

    private void notifyPurchase(PurchaseEvent e) {
        Consumer<PurchaseEvent> l = purchaseListener;
        if (l != null) {
            try {
                l.accept(e);
            } catch (RuntimeException ex) {
                log.warn("purchase listener failed", ex);
            }
        }
    }

    private void notifyRefund(RefundEvent e) {
        Consumer<RefundEvent> l = refundListener;
        if (l != null) {
            try {
                l.accept(e);
            } catch (RuntimeException ex) {
                log.warn("refund listener failed", ex);
            }
        }
    }

    // ---- 환불 회수 (246 §3~§7) ----

    public enum RefundResult { REVOKED, ALREADY, UNKNOWN, RESTORED, NOT_REVOKED }

    private volatile BiConsumer<String, Map<String, Object>> profilePush;
    private volatile int refundReviewThreshold = 3;

    /** 계정의 연결 모두에 profile을 보내는 곳 (Lobby가 등록, 246 §7) */
    public void onProfilePush(BiConsumer<String, Map<String, Object>> push) {
        this.profilePush = push;
    }

    public void setRefundReviewThreshold(int n) {
        this.refundReviewThreshold = n;
    }

    /**
     * 스토어가 환불·취소한 거래를 회수한다 (246 §3). 같은 거래 두 번 → ALREADY. 저장 오류는 예외로 올린다
     * (애플 끝점이 500으로 답해 다시 받는다).
     */
    public RefundResult revokePurchase(String txKey, String reason) {
        AccountStore.StoredPurchase row = store.purchase(txKey);
        if (row == null) {
            log.info("refund: unknown purchase {} ({})", abbrev(txKey), reason);
            return RefundResult.UNKNOWN;
        }
        if (row.revokedAt() != null) {
            return RefundResult.ALREADY;
        }
        String account = row.account();
        long now = nowMs.getAsLong();
        if (AccountStore.DELETED_ACCOUNT.equals(account)) {
            boolean marked = store.markPurchaseRevoked(txKey, now, reason);
            log.warn("refund: purchase {} {} of a deleted account marked revoked ({})", row.product(), abbrev(txKey),
                    reason);
            if (marked) {
                notifyRefund(new RefundEvent(account, row.product(), reason, txKey, true, false));
            }
            return marked ? RefundResult.REVOKED : RefundResult.ALREADY;
        }
        RefundOut out = withAccount(account, () -> {
            AccountStore.StoredPurchase row2 = store.purchase(txKey); // 잠금 안에서 다시 (다른 쪽이 먼저 회수했거나 계정이 지워졌을 수 있다)
            if (row2 == null || row2.revokedAt() != null) {
                return RefundOut.early(RefundResult.ALREADY);
            }
            if (!account.equals(row2.account())) {
                // 그 사이 계정 삭제(같은 잠금): 줄만 회수 표시
                return RefundOut.early(store.markPurchaseRevoked(txKey, now, reason) ? RefundResult.REVOKED
                        : RefundResult.ALREADY);
            }
            Loaded l = load(account);
            ProfileDoc p = l.doc();
            JsonNode items = row2.items() == null ? null : JSON.readTree(row2.items());
            Map<String, Object> detail = RefundRules.revoke(p, data, row2.product(), items,
                    Math.floorDiv(row2.at(), 1000), Math.floorDiv(now, 1000));
            if (items == null) {
                detail.put("from_definition", true); // 옛 줄: 정의의 고정 값만 (246 §2-1)
            }
            String detailJson = JSON.writeValueAsString(detail);
            long rev = l.rev() + 1;
            String json = JSON.writeValueAsString(p.toMap());
            if (!store.putProfileWithRevoke(account, rev, json, now, txKey, true, reason, detailJson)) {
                return RefundOut.early(RefundResult.ALREADY);
            }
            return new RefundOut(null, row2, msg("profile", "rev", rev, "data", p.toMap()), detailJson);
        });
        if (out.early() != null) {
            return out.early();
        }
        row = out.row();
        Map<String, Object> profileMsg = out.profileMsg();
        String detailJson = out.detail();
        log.warn("purchase revoked: account {} product {} tx {} reason {} detail {}", account, row.product(),
                abbrev(txKey), reason, detailJson);
        afterRefund(account, 1, "refund_revoked", profileMsg);
        notifyRefund(new RefundEvent(account, row.product(), reason, txKey, false, false));
        return RefundResult.REVOKED;
    }

    /** 스토어가 환불을 취소했다 (애플 REFUND_REVERSED·운영자): 회수 때 뺀 것을 다시 더한다 (246 §5) */
    public RefundResult restorePurchase(String txKey) {
        AccountStore.StoredPurchase row = store.purchase(txKey);
        if (row == null || AccountStore.DELETED_ACCOUNT.equals(row.account())) {
            log.info("refund restore: unknown purchase {}", abbrev(txKey));
            return RefundResult.UNKNOWN;
        }
        if (row.revokedAt() == null) {
            return RefundResult.NOT_REVOKED;
        }
        String account = row.account();
        long now = nowMs.getAsLong();
        RefundOut out = withAccount(account, () -> {
            AccountStore.StoredPurchase row2 = store.purchase(txKey);
            if (row2 == null || row2.revokedAt() == null || !account.equals(row2.account())) {
                return RefundOut.early(RefundResult.NOT_REVOKED);
            }
            Loaded l = load(account);
            ProfileDoc p = l.doc();
            RefundRules.restore(p, data, row2.revokeDetail() == null ? null : JSON.readTree(row2.revokeDetail()),
                    Math.floorDiv(now, 1000));
            long rev = l.rev() + 1;
            String json = JSON.writeValueAsString(p.toMap());
            if (!store.putProfileWithRevoke(account, rev, json, now, txKey, false, null, null)) {
                return RefundOut.early(RefundResult.NOT_REVOKED);
            }
            return new RefundOut(null, row2, msg("profile", "rev", rev, "data", p.toMap()), null);
        });
        if (out.early() != null) {
            return out.early();
        }
        row = out.row();
        Map<String, Object> profileMsg = out.profileMsg();
        log.warn("purchase restored: account {} product {} tx {}", account, row.product(), abbrev(txKey));
        afterRefund(account, -1, "refund_restored", profileMsg);
        notifyRefund(new RefundEvent(account, row.product(), null, txKey, false, true));
        return RefundResult.RESTORED;
    }

    /** 회수·되돌림의 잠금 안 결과: early가 있으면 그것으로 끝 */
    private record RefundOut(RefundResult early, AccountStore.StoredPurchase row, Map<String, Object> profileMsg,
            String detail) {
        static RefundOut early(RefundResult r) {
            return new RefundOut(r, null, null, null);
        }
    }

    /** 잠금 밖: 환불 횟수·검토 로그·우편·밀어 주기. 회수는 이미 저장됐으므로 여기 실패는 로그만 */
    private void afterRefund(String account, int delta, String mailKind, Map<String, Object> profileMsg) {
        try {
            int n = store.addRefund(account, delta, nowMs.getAsLong());
            if (delta > 0 && n >= refundReviewThreshold) {
                // 289 §6: 결제는 막지 않고 계정 표시 — 판 보상은 재생 확인 뒤, 운영자 계정 표시에 보인다
                store.addFlag(account, "refunds", nowMs.getAsLong());
                log.warn("refund review: account {} refunds {} — flagged", account, n);
            }
        } catch (RuntimeException ex) {
            log.warn("refund count for {} failed", account, ex);
        }
        mail(account, mailKind, null);
        pushProfile(account, profileMsg);
    }

    /** 이 노드에 있는 그 계정 연결 모두에 profile (Lobby가 등록, 246 §7). 실패는 로그만 */
    private void pushProfile(String account, Map<String, Object> profileMsg) {
        BiConsumer<String, Map<String, Object>> push = profilePush;
        if (push != null) {
            try {
                push.accept(account, profileMsg);
            } catch (RuntimeException ex) {
                log.debug("profile push failed", ex);
            }
        }
    }

    private static String abbrev(String s) {
        return s.length() > 80 ? s.substring(0, 80) : s;
    }

    public AccountStore.Deletion deleteAccount(String account) {
        return withAccount(account, () -> store.deleteAccount(account, nowMs.getAsLong()));
    }

    // ---- 운영자 진행 초기화·프리셋 (295 §3-3) ----

    /** 새로 쓴 프로필 */
    public record Rewritten(long rev, ProfileDoc doc) {
    }

    /** 진행 초기화 (295 §3-1) */
    public Rewritten adminReset(String account) {
        return adminRewrite(account, (p, now) -> ProgressAdmin.reset(p, data, now));
    }

    /** 프리셋 적용 (295 §3-2) */
    public Rewritten adminApplyPreset(String account, ProgressPresets.Preset preset) {
        return adminRewrite(account, (p, now) -> ProgressAdmin.applyPreset(p, preset, data, now));
    }

    /**
     * 게임 요청과 같은 길 (295 §3-3): 계정 잠금 안에서 읽기 → fn → rev + 1 조건부 저장, 잠금 밖에서 이 노드의 그 계정 연결에
     * profile을 밀어 준다 (앱이 받아 그대로 쓴다). 다른 노드가 먼저 저장했으면(rev 충돌)·지운 계정이면 IllegalStateException —
     * 아무것도 바뀌지 않는다
     */
    Rewritten adminRewrite(String account, java.util.function.BiFunction<ProfileDoc, Long, ProfileDoc> fn) {
        Rewritten out = withAccount(account, () -> {
            Loaded l = load(account);
            ProfileDoc p = fn.apply(l.doc(), nowSec());
            long rev = l.rev() + 1;
            save(account, rev, p);
            return new Rewritten(rev, p);
        });
        pushProfile(account, msg("profile", "rev", out.rev(), "data", out.doc().toMap()));
        return out;
    }

    /** 운영자 계정 보기 (295 §2): 저장된 프로필 요약 + rev·닉네임. 프로필이 없으면 null (만들지 않는다) */
    public Map<String, Object> adminSummary(String account) {
        AccountStore.StoredProfile sp = store.loadProfile(account);
        if (sp == null) {
            return null;
        }
        ProfileDoc p = ProfileDoc.fromJson(JSON.readTree(sp.data()));
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("rev", sp.rev());
        m.put("nickname", p.hasNickname() ? data.nicknames().koText(p.nickA, p.nickN, p.nickNum) : null);
        m.putAll(ProgressAdmin.summary(p, data, nowSec()));
        return m;
    }

    // ---- 잠금·저장 ----

    private Object lock(String account) {
        return locks[Math.floorMod(account.hashCode(), LOCKS)];
    }

    /** 계정 잠금 안에서 읽기 → fn → (바뀌었으면) 저장 → meta_result */
    private Map<String, Object> locked(String account, long id, Function<ProfileDoc, Outcome> fn) {
        return withAccount(account, () -> {
            Loaded l = load(account);
            Outcome o = fn.apply(l.doc());
            long rev = l.rev();
            ProfileDoc shown = l.doc();
            if (o.code() == null && o.changed() && o.audit() != null) {
                // 지급 + 재생 줄 한 트랜잭션 (317 §4-2). 줄이 이미 있으면 다른 노드가 먼저 지급했다 → 그 줄의 보상으로 같은 답
                String json = JSON.writeValueAsString(shown.toMap());
                if (store.putProfileAddAudit(account, rev + 1, json, nowMs.getAsLong(), o.audit(), auditNode)) {
                    rev++;
                } else {
                    AccountStore.Audit row = store.audit(o.audit().matchId(), o.audit().seat());
                    MetaRules.Reward r = row == null ? null : rewardOf(row);
                    log.info("match {} seat {}: already settled elsewhere ({})", o.audit().matchId(),
                            o.audit().seat(), row == null ? "no row" : row.status());
                    o = row != null && row.status().equals("held") ? Outcome.fail("HELD")
                            : r == null ? Outcome.fail("DENIED")
                            : Outcome.same(Map.of("reward", r.toMap(), ELSEWHERE, true));
                    shown = ProfileDoc.fromJson(JSON.readTree(l.json()));
                }
            } else if (o.code() == null && o.changed() && o.purchase() != null) {
                // 거래 기록 + 프로필 저장 한 트랜잭션 (215 §6-5). 거래가 겹치면 둘 다 안 됨 → RECEIPT_USED
                String json = JSON.writeValueAsString(shown.toMap());
                if (store.putProfileWithPurchase(account, rev + 1, json, nowMs.getAsLong(), o.purchase().txKey(),
                        o.purchase().product(), JSON.writeValueAsString(o.purchase().items()), o.purchase().env())) {
                    rev++;
                } else {
                    o = Outcome.fail("RECEIPT_USED");
                    shown = ProfileDoc.fromJson(JSON.readTree(l.json()));
                }
            } else if (o.code() == null && o.changed() && o.move() != null) {
                // 결제 줄 옮기기 + 프로필 저장 한 트랜잭션 (323 §2). 그사이 줄이 회수·다른 복원이면 둘 다 안 됨 → RECEIPT_USED
                String json = JSON.writeValueAsString(shown.toMap());
                if (store.putProfileWithMove(account, rev + 1, json, nowMs.getAsLong(), o.move().txKey(),
                        o.move().from())) {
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
        });
    }

    /**
     * 계정 잠금 (37 §3 → 317 §2): 이 노드 JVM 잠금 안에서 DB profiles 줄 잠금 트랜잭션 — 다른 노드의 같은 계정 쓰기와도 차례가
     * 된다. 처음 프로필(줄 없음)은 잠글 것이 없어 두 노드가 같이 rev 1을 넣을 수 있다 → 진 쪽의 "profile rev conflict"를 한 번
     * 잡아 다시 한다 (두 번째는 줄이 있어 잠긴다)
     */
    private <T> T withAccount(String account, java.util.function.Supplier<T> body) {
        synchronized (lock(account)) {
            try {
                return store.withProfileLock(account, body);
            } catch (IllegalStateException first) {
                if (first.getMessage() == null || !first.getMessage().startsWith("profile rev conflict")) {
                    throw first;
                }
                log.info("account {}: profile rev conflict, retrying once", account);
                return store.withProfileLock(account, body);
            }
        }
    }

    /** 잠금 안. 없으면 시작 프로필로 만들어 rev 1로 저장한다 */
    private Loaded load(String account) {
        AccountStore.StoredProfile sp = store.loadProfile(account);
        if (sp != null) {
            ProfileDoc p = ProfileDoc.fromJson(JSON.readTree(sp.data()));
            if (p.hasNickname()) {
                return new Loaded(sp.rev(), sp.data(), p);
            }
            // 272 §3-2: 닉네임이 없는 옛 프로필은 읽을 때 채워 rev + 1로 저장
            fillNickname(p);
            long rev = sp.rev() + 1;
            return new Loaded(rev, save(account, rev, p), p);
        }
        ProfileDoc p = ProfileDoc.start(data);
        fillNickname(p);
        String json = save(account, 1, p);
        return new Loaded(1, json, p);
    }

    private void fillNickname(ProfileDoc p) {
        int[] nk = data.nicknames().random(nickRng);
        p.nickA = nk[0];
        p.nickN = nk[1];
        p.nickNum = nk[2];
    }

    /** 닉네임 바꾸기 (272 §3-3·§4-3): 무료·횟수 제한 없음, 번호는 그대로. 지금 목록 범위 밖이면 DENIED */
    private Outcome setNickname(ProfileDoc p, int adj, int noun) {
        if (!data.nicknames().valid(adj, noun)) {
            return Outcome.fail("DENIED");
        }
        if (p.nickA == adj && p.nickN == noun) {
            return Outcome.same(Map.of());
        }
        p.nickA = adj;
        p.nickN = noun;
        return Outcome.ok(Map.of());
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
