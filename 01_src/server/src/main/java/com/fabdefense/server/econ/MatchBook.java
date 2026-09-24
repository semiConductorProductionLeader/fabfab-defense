package com.fabdefense.server.econ;

import com.fabdefense.server.game.Client;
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
        final Seat[] seats;

        Entry(String id, String version, Map<String, Object> config, boolean solo, int difficulty, long startedMs,
                MatchLog log, List<String> accounts) {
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

    private final Map<String, Entry> entries = new ConcurrentHashMap<>();
    private final LongSupplier nowMs;
    private final long ttlMs;

    public MatchBook(LongSupplier nowMs, long ttlMs) {
        this.nowMs = nowMs;
        this.ttlMs = ttlMs;
    }

    /** accounts = 자리 순서 (계정이 없는 자리는 null — 보상을 받을 수 없다) */
    public Entry add(String id, String version, Map<String, Object> config, boolean solo, int difficulty,
            MatchLog log, List<String> accounts) {
        purge();
        Entry e = new Entry(id, version, config, solo, difficulty, nowMs.getAsLong(), log, accounts);
        entries.put(id, e);
        return e;
    }

    /** 없거나 만료면 null */
    public Entry get(String id) {
        Entry e = entries.get(id);
        if (e == null) {
            return null;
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

    private boolean expired(Entry e) {
        return nowMs.getAsLong() - e.startedMs >= ttlMs;
    }

    private void purge() {
        entries.values().removeIf(this::expired);
    }
}
