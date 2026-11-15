package com.fabdefense.server.econ;

import com.fabdefense.server.game.Client;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;

/**
 * 보상을 받을 수 있는 판 목록 (37 §4). 메모리이고, 시작 뒤 ttl이 지나면 없는 판이 된다.
 * 자리 상태(보상·2배·검증 중)는 Entry로 잠근다. 잠금 순서: 계정 잠금 → Entry (반대로 잡지 않는다).
 */
public final class MatchBook {
    /** 검증 중에 같은 판 결과를 다시 보낸 요청 (연결, 요청 id) */
    public record Waiter(Client client, long id) {
    }

    public static final class Seat {
        public final String account;
        /** 준 판 보상 (없으면 null) */
        MetaRules.Reward reward;
        /** 광고 2배로 더 준 보상 (없으면 null) */
        MetaRules.Reward doubled;
        boolean verifying;
        /** 보류됨 (224 §3-2): 다시 물으면 HELD */
        boolean held;
        /** 뒤 재생이 어긋나 되돌렸다 (224 §4-3, 최종 리뷰 C1): 다시 물으면·2배는 DENIED */
        boolean revoked;
        /** 협동 판 시작 때 웨이퍼가 모자랐다 (289 §10): 판 결과·2배는 DENIED */
        boolean noWafer;
        /** 이 자리의 청구 (짝 비교, 224 §3-4). 없으면 null */
        Claim claim;
        /** 검증 중에 같은 결과를 다시 보낸 요청들 */
        final List<Waiter> waiters = new ArrayList<>();

        Seat(String account) {
            this.account = account;
        }
    }

    public static final class Entry {
        public final String id;
        public final String version;
        public final Map<String, Object> config;
        public final boolean solo;
        public final int difficulty;
        public final long startedMs;
        /** 협동만. 혼자 하기는 null */
        public final MatchLog log;
        /** 친구 방(방 코드)으로 만난 협동 판 (224 §2: 늘 재생) */
        public final boolean friend;
        /** 오늘의 도전 판이면 그날 번호 (340 §5, MetaRules.dailyIndex), 아니면 −1 */
        public final long dailyDay;
        final Seat[] seats;
        /** 협동 판이 끝난(판 목록에서 빠진) 때, 아직이면 0 (248 §4-5 드레인) */
        volatile long endedMs;
        /** DB에서 되살린 판 (다른 노드가 열었다, 317 §4-1) */
        boolean loaded;
        /** 자리 상태를 DB 재생 줄로 맞췄다 (317 §4-1 수화) */

        Entry(String id, String version, Map<String, Object> config, boolean solo, int difficulty, long startedMs,
                MatchLog log, List<String> accounts, boolean friend) {
            this(id, version, config, solo, difficulty, startedMs, log, accounts, friend, -1);
        }

        Entry(String id, String version, Map<String, Object> config, boolean solo, int difficulty, long startedMs,
                MatchLog log, List<String> accounts, boolean friend, long dailyDay) {
            this.friend = friend;
            this.dailyDay = dailyDay;
            this.id = id;
            this.version = version;
            this.config = config;
            this.solo = solo;
            this.difficulty = difficulty;
            this.startedMs = startedMs;
            this.log = log;
            this.seats = accounts.stream().map(Seat::new).toArray(Seat[]::new);
        }

        /** 계정의 자리 번호, 없으면 −1 */
        public int seatOf(String account) {
            for (int s = 0; s < seats.length; s++) {
                if (account.equals(seats[s].account)) {
                    return s;
                }
            }
            return -1;
        }
    }

    /** 만료 판 지우기 간격: 판을 넣을 때마다 전부 훑지 않는다 (협동은 Lobby 잠금 안에서 넣는다) */
    static final long PURGE_INTERVAL_MS = 1000;

    private final Map<String, Entry> entries = new ConcurrentHashMap<>();
    /** DB 장부 (317 §4): 메모리는 캐시. null이면 메모리뿐 (시험) */
    private volatile com.fabdefense.server.game.AccountStore store;
    private volatile String node = "";
    /** 끝났지만 아직 DB에 적지 않은 협동 판 (Lobby 잠금 안에서 쌓고 잠금 밖 flushEnded가 적는다) */
    private final java.util.concurrent.ConcurrentLinkedQueue<String> endedPending =
            new java.util.concurrent.ConcurrentLinkedQueue<>();
    private volatile long lastDbPurge = Long.MIN_VALUE / 2;
    private static final tools.jackson.databind.ObjectMapper JSON = tools.jackson.databind.json.JsonMapper.builder()
            .build();
    /** 계정별 혼자 하기 판 id (넣은 순서) */
    private final Map<String, ArrayDeque<String>> soloOf = new ConcurrentHashMap<>();
    private final LongSupplier nowMs;
    private final long ttlMs;
    private final int maxOpenSolo;
    private long lastPurge = Long.MIN_VALUE;

    public MatchBook(LongSupplier nowMs, long ttlMs, int maxOpenSolo) {
        this.nowMs = nowMs;
        this.ttlMs = ttlMs;
        this.maxOpenSolo = maxOpenSolo;
    }

    /** accounts = 자리 순서 (계정이 없는 자리는 null — 보상을 받을 수 없다) */
    public Entry add(String id, String version, Map<String, Object> config, boolean solo, int difficulty,
            MatchLog log, List<String> accounts) {
        return add(id, version, config, solo, difficulty, log, accounts, false);
    }

    public Entry add(String id, String version, Map<String, Object> config, boolean solo, int difficulty,
            MatchLog log, List<String> accounts, boolean friend) {
        Entry e = add(id, version, config, solo, difficulty, log, accounts, friend, true);
        return e;
    }

    /**
     * persist = false면 메모리에만 (Lobby 잠금 안에서 부를 때 — 29 §3: DB는 잠금 밖) → 잠금 밖에서 persist(id)
     */
    public Entry add(String id, String version, Map<String, Object> config, boolean solo, int difficulty,
            MatchLog log, List<String> accounts, boolean friend, boolean persist) {
        return add(id, version, config, solo, difficulty, log, accounts, friend, persist, -1);
    }

    /** 오늘의 도전 판 (342 §2-2): dailyDay = 그날 번호 (−1 = 보통 판) */
    public Entry add(String id, String version, Map<String, Object> config, boolean solo, int difficulty,
            MatchLog log, List<String> accounts, boolean friend, boolean persist, long dailyDay) {
        long now = nowMs.getAsLong();
        synchronized (this) {
            if (now - lastPurge >= PURGE_INTERVAL_MS) {
                lastPurge = now;
                purge();
            }
        }
        Entry e = new Entry(id, version, config, solo, difficulty, now, log, accounts, friend, dailyDay);
        entries.put(id, e);
        if (solo) {
            capSolo(accounts.get(0), id);
        }
        if (persist) {
            persist(id);
        }
        return e;
    }

    /** DB 장부를 쓴다 (317 §4-1). 잠금 밖 */
    public void attach(com.fabdefense.server.game.AccountStore store, String node) {
        this.store = store;
        this.node = node == null ? "" : node;
    }

    /** 판 머리를 DB에 (잠금 밖). 메모리에 없으면(그사이 만료·capSolo) 아무것도 안 한다 */
    public void persist(String id) {
        com.fabdefense.server.game.AccountStore st = store;
        Entry e = st == null ? null : entries.get(id);
        if (e == null) {
            return;
        }
        List<String> accs = new ArrayList<>();
        for (Seat s : e.seats) {
            accs.add(s.account == null ? "" : s.account);
        }
        st.addMatch(new com.fabdefense.server.game.AccountStore.StoredMatch(e.id, node, e.version, e.solo, e.friend,
                e.difficulty, JSON.writeValueAsString(e.config), accs, e.startedMs, null, null,
                e.dailyDay >= 0 ? e.dailyDay : null));
    }

    /** 메모리에 없는 판을 DB에서 (317 §4-1). 없으면 null. 협동 기록은 저장된 것(아직이면 null — §4-3) */
    private Entry load(String id) {
        com.fabdefense.server.game.AccountStore st = store;
        if (st == null) {
            return null;
        }
        com.fabdefense.server.game.AccountStore.StoredMatch m = st.loadMatch(id);
        if (m == null) {
            return null;
        }
        Entry e = entryOf(m);
        Entry prev = entries.putIfAbsent(id, e);
        return prev != null ? prev : e;
    }

    private static Entry entryOf(com.fabdefense.server.game.AccountStore.StoredMatch m) {
        @SuppressWarnings("unchecked")
        Map<String, Object> config = JSON.readValue(m.config(), java.util.LinkedHashMap.class);
        MatchLog log = m.solo() ? null : m.log() == null ? null : MatchLog.fromJson(m.log());
        List<String> accs = new ArrayList<>();
        for (String a : m.accounts()) {
            accs.add(a.isEmpty() ? null : a);
        }
        Entry e = new Entry(m.id(), m.version(), config, m.solo(), m.difficulty(), m.startedAt(), log, accs,
                m.friend(), m.dailyDay() == null ? -1 : m.dailyDay());
        e.loaded = true;
        if (m.endedAt() != null) {
            e.endedMs = m.endedAt();
        }
        return e;
    }

    /**
     * 317 §4-3: DB에서 되살린 협동 판이 판 노드가 끝내기 전(기록 없음·ended_at 없음)에 캐시됐으면 다시 본다 — 기록이 생겼으면 새
     * 머리로 바꾼다 (자리 상태는 줄에서 다시 되살린다). 아니면 이 노드로 오는 그 판의 결과가 TTL 내내 no_log 보류가 된다 (최종
     * 리뷰 3)
     */
    private Entry refresh(Entry e) {
        com.fabdefense.server.game.AccountStore st = store;
        if (st == null || !e.loaded || e.solo || e.log != null || e.endedMs != 0) {
            return e;
        }
        com.fabdefense.server.game.AccountStore.StoredMatch m = st.loadMatch(e.id);
        if (m == null || (m.log() == null && m.endedAt() == null)) {
            return e;
        }
        Entry fresh = entryOf(m);
        if (entries.replace(e.id, e, fresh)) {
            return fresh;
        }
        Entry cur = entries.get(e.id);
        return cur != null ? cur : fresh;
    }

    /** 끝난 협동 판의 기록을 DB에 (잠금 밖, Lobby.flushDb·sweep). 혼자 하기는 ended_at만 */
    public void flushEnded() {
        com.fabdefense.server.game.AccountStore st = store;
        String id;
        while ((id = endedPending.poll()) != null) {
            Entry e = entries.get(id);
            if (st == null || e == null) {
                continue;
            }
            st.endMatch(id, e.endedMs, e.log == null ? null : e.log.toJson());
        }
    }

    /** 만료 줄 DB 치우기 (sweep마다, 멱등). 지운 수 */
    public int purgeDb() {
        com.fabdefense.server.game.AccountStore st = store;
        if (st == null) {
            return 0;
        }
        long now = nowMs.getAsLong();
        if (now - lastDbPurge < PURGE_INTERVAL_MS) {
            return 0;
        }
        lastDbPurge = now;
        return st.purgeMatches(now - ttlMs);
    }

    /** 계정의 혼자 하기 판이 maxOpenSolo를 넘으면 검증 중이 아닌 오래된 판부터 뺀다 (최종 리뷰 I3) */
    private void capSolo(String account, String id) {
        ArrayDeque<String> q = soloOf.computeIfAbsent(account, k -> new ArrayDeque<>());
        synchronized (q) {
            if (soloOf.get(account) != q) {
                // 321 §2-2: 그사이 sweepMemory가 빈 큐를 지웠다 — 새 큐로 다시
                capSolo(account, id);
                return;
            }
            q.addLast(id);
            q.removeIf(x -> !entries.containsKey(x));
            var it = q.iterator();
            while (q.size() > maxOpenSolo && it.hasNext()) {
                String old = it.next();
                Entry e = entries.get(old);
                if (e == null) {
                    it.remove();
                    continue;
                }
                boolean busy;
                synchronized (e) {
                    busy = e.seats[0].verifying;
                }
                if (!old.equals(id) && !busy) {
                    entries.remove(old);
                    it.remove();
                    com.fabdefense.server.game.AccountStore st = store;
                    if (st != null) {
                        st.deleteMatch(old); // DB 줄도 — 되살아나 상한을 넘지 않게 (317 §4-1)
                    }
                }
            }
        }
    }

    /** 없거나 만료면 null */
    public Entry get(String id) {
        Entry e = entries.get(id);
        if (e == null) {
            e = load(id);
            if (e == null) {
                return null;
            }
        } else {
            e = refresh(e);
        }
        if (expired(e)) {
            entries.remove(id, e);
            return null;
        }
        return e;
    }

    public int size() {
        purge();
        return entries.size();
    }

    public long now() {
        return nowMs.getAsLong();
    }

    /** 협동 판이 끝났다 (Lobby가 판 목록에서 뺄 때). 드레인은 이때부터 graceMs만 결과를 기다린다 */
    public void ended(String id) {
        Entry e = entries.get(id);
        if (e != null && e.endedMs == 0) {
            e.endedMs = nowMs.getAsLong();
            endedPending.add(id);
        }
    }

    /** DB에 적어 둔 기록이 있는지·끝났는지 모르는 채 DB에서 되살린 판 (317 §4-3: 협동인데 log가 없으면 보류 → 재생) */
    public static boolean loaded(Entry e) {
        return e.loaded;
    }

    public int openCount(long windowMs) {
        return openCount(windowMs, windowMs, Long.MAX_VALUE);
    }

    /**
     * 끝나지 않은 판 보상 (248 §4-5 드레인): 계정이 있는 자리 중 보상을 아직 안 받은 (보류·되돌림·판 나가기가 아닌) 자리가
     * 있는 판 수 — 이 노드를 다시 켜면 이 판들의 결과를 받을 수 없다. 버려진 판이 드레인을 오래 막지 않게 세는 판을 줄인다:
     * 협동은 끝난 지 graceMs 안(아직 안 끝났으면 시작한 지 windowMs 안 — 이런 판은 matches에도 있다),
     * 혼자 하기는 before(드레인 시작) 전에 시작했고 시작한 지 windowMs 안.
     */
    public int openCount(long windowMs, long graceMs, long before) {
        long now = nowMs.getAsLong();
        int n = 0;
        for (Entry e : entries.values()) {
            if (expired(e)) {
                continue;
            }
            if (e.solo ? now - e.startedMs >= windowMs || e.startedMs >= before
                    : e.endedMs > 0 ? now - e.endedMs >= graceMs : now - e.startedMs >= windowMs) {
                continue;
            }
            boolean open = false;
            synchronized (e) {
                for (int s = 0; s < e.seats.length && !open; s++) {
                    Seat seat = e.seats[s];
                    boolean left = e.log != null && e.log.isLeft(s);
                    open = seat.account != null && seat.reward == null && !seat.held && !seat.revoked && !seat.noWafer && !left;
                }
            }
            if (open) {
                n++;
            }
        }
        return n;
    }

    private boolean expired(Entry e) {
        return nowMs.getAsLong() - e.startedMs >= ttlMs;
    }

    private void purge() {
        entries.values().removeIf(this::expired);
    }

    /** 321 §2-2: 메모리 장부에 있고 만료 전 (DB를 읽지 않는다) */
    public boolean inMemory(String id) {
        Entry e = entries.get(id);
        return e != null && !expired(e);
    }

    /** 321 §2-2: 만료 판을 빼고, 혼자 하기 큐에서 없는 판·빈 큐를 지운다 (메모리뿐, 주기로) */
    public void sweepMemory() {
        purge();
        soloOf.forEach((account, q) -> {
            synchronized (q) {
                q.removeIf(x -> !entries.containsKey(x));
                if (q.isEmpty()) {
                    soloOf.remove(account, q);
                }
            }
        });
    }

    /** 시험: 혼자 하기 큐가 남은 계정 수 */
    int soloAccounts() {
        return soloOf.size();
    }
}
