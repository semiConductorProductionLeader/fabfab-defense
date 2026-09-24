package com.fabdefense.server.game;

import tools.jackson.databind.JsonNode;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.random.RandomGenerator;

/**
 * 연결 상태, 랜덤 대기열, 친구 방, 판 목록 (구현사항 25 §3).
 * 대기·방 변경은 자기 자신으로 잠그고, 판 안 릴레이는 Match가 잠근다.
 */
public class Lobby {
    private static final class State {
        volatile String version;
        volatile Match match;
        volatile int seat;
        String queueKey;
        String roomCode;
    }

    private record Waiting(Client client, int difficulty, Meta meta, String version) {
    }

    private final GameProperties props;
    private final RandomGenerator rng;
    private final Timers timers;
    private final Map<Client, State> clients = new ConcurrentHashMap<>();
    private final Map<String, Deque<Waiting>> queues = new HashMap<>();
    private final Map<String, Waiting> rooms = new HashMap<>();
    private final Map<String, Match> matches = new ConcurrentHashMap<>();

    public Lobby(GameProperties props, RandomGenerator rng, Timers timers) {
        this.props = props;
        this.rng = rng;
        this.timers = timers;
    }

    public void handle(Client c, JsonNode m) {
        State st = clients.computeIfAbsent(c, k -> new State());
        try {
            String t = Messages.type(m);
            switch (t) {
                case "ping" -> c.send(Messages.msg("pong"));
                case "turn" -> relay(c, st, Messages.turn(m));
                case "hash" -> relay(c, st, Messages.hash(m));
                case "hello" -> hello(c, st, Messages.version(m));
                case "find_random" -> findRandom(c, st, Messages.difficulty(m), Messages.meta(m));
                case "create_room" -> createRoom(c, st, Messages.difficulty(m), Messages.meta(m));
                case "join_room" -> joinRoom(c, st, Messages.code(m), Messages.meta(m));
                case "cancel" -> cancel(c, st);
                case "leave" -> leave(c, st);
                case "rejoin" -> rejoin(c, st, Messages.matchId(m), Messages.token(m));
                case "snapshot" -> snapshot(c, st, Messages.snapshot(m));
                default -> throw new BadRequest("t");
            }
        } catch (BadRequest e) {
            c.send(Messages.error("BAD_REQUEST"));
        }
    }

    /** 연결이 닫힘: 대기·방에서 빼고, 판이면 재접속 대기 (27 §3). */
    public void disconnected(Client c) {
        State st;
        // 빼기와 대기 정리를 한 잠금 안에서: 사이에 매칭이 끼면 끊긴 쪽과 peer_left 없는 판이 생긴다 (25 §2)
        synchronized (this) {
            st = clients.remove(c);
            if (st == null) {
                return;
            }
            detachWaiting(c, st);
        }
        Match match = st.match;
        if (match != null) {
            st.match = null;
            match.disconnected(st.seat, c);
            dropIfOver(match);
        }
    }

    public int matchCount() {
        return matches.size();
    }

    private void relay(Client c, State st, Map<String, Object> body) throws BadRequest {
        Match match = st.match;
        if (match == null) {
            throw new BadRequest("no match");
        }
        match.relay(st.seat, c, body);
    }

    private void snapshot(Client c, State st, Messages.Snapshot snap) throws BadRequest {
        Match match = st.match;
        if (match == null) {
            throw new BadRequest("no match");
        }
        match.snapshot(st.seat, c, snap.n(), snap.data());
    }

    /** 끊긴 자리로 돌아가기 (27 §3). 한 연결 = 한 가지: 대기·방·판에서 먼저 뺀다. */
    private synchronized void rejoin(Client c, State st, String matchId, String token) throws BadRequest {
        prepare(c, st);
        Match match = matches.get(matchId);
        int seat = match == null ? -1 : match.rejoin(c, token, st.version);
        if (seat < 0) {
            c.send(Messages.error("REJOIN_FAILED"));
            return;
        }
        st.seat = seat; // seat 먼저 (25 §2)
        st.match = match;
    }

    private void leave(Client c, State st) {
        Match match = st.match;
        if (match == null) {
            return;
        }
        st.match = null;
        match.leave(st.seat, c);
        dropIfOver(match);
    }

    private void dropIfOver(Match match) {
        if (match.over()) {
            matches.remove(match.id());
        }
    }

    private synchronized void hello(Client c, State st, String version) {
        detachWaiting(c, st);
        st.version = version;
        c.send(Messages.msg("welcome"));
    }

    private synchronized void findRandom(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        prepare(c, st);
        String key = st.version + "|" + difficulty;
        Deque<Waiting> q = queues.computeIfAbsent(key, k -> new ArrayDeque<>());
        Waiting me = new Waiting(c, difficulty, meta, st.version);
        Waiting other = q.pollFirst();
        if (other == null) {
            q.addLast(me);
            st.queueKey = key;
            return;
        }
        if (q.isEmpty()) {
            queues.remove(key);
        }
        State os = clients.get(other.client());
        if (os != null) {
            os.queueKey = null;
        }
        start(List.of(other, me), difficulty);
    }

    private synchronized void createRoom(Client c, State st, int difficulty, Meta meta) throws BadRequest {
        prepare(c, st);
        String code = RoomCodes.next(rooms.keySet(), rng);
        rooms.put(code, new Waiting(c, difficulty, meta, st.version));
        st.roomCode = code;
        c.send(Messages.msg("room_created", "code", code));
    }

    private synchronized void joinRoom(Client c, State st, String code, Meta meta) throws BadRequest {
        prepare(c, st);
        Waiting host = rooms.get(code);
        if (host == null || host.client() == c) {
            c.send(Messages.error("ROOM_NOT_FOUND"));
            return;
        }
        if (!host.version().equals(st.version)) {
            c.send(Messages.error("VERSION_MISMATCH"));
            return;
        }
        rooms.remove(code);
        State hs = clients.get(host.client());
        if (hs != null) {
            hs.roomCode = null;
        }
        start(List.of(host, new Waiting(c, host.difficulty(), meta, st.version)), host.difficulty());
    }

    private synchronized void cancel(Client c, State st) {
        detachWaiting(c, st);
    }

    /** 요청 전: hello 확인, 한 연결 = 한 가지 (대기·방·판에서 먼저 뺀다). */
    private void prepare(Client c, State st) throws BadRequest {
        if (st.version == null) {
            throw new BadRequest("hello first");
        }
        detachWaiting(c, st);
        leave(c, st);
    }

    private void detachWaiting(Client c, State st) {
        if (st.queueKey != null) {
            Deque<Waiting> q = queues.get(st.queueKey);
            if (q != null) {
                q.removeIf(w -> w.client() == c);
                if (q.isEmpty()) {
                    queues.remove(st.queueKey);
                }
            }
            st.queueKey = null;
        }
        if (st.roomCode != null) {
            rooms.remove(st.roomCode);
            st.roomCode = null;
        }
    }

    private void start(List<Waiting> seats, int difficulty) {
        String id = UUID.randomUUID().toString();
        Client[] cs = {seats.get(0).client(), seats.get(1).client()};
        String[] tokens = {token(), token()};
        Match match = new Match(id, cs, seats.get(0).version(), tokens, props.inputDelayTurns(), timers,
                props.reconnectWaitMs());
        matches.put(id, match);
        Map<String, Object> config = config(seats, difficulty);
        for (int s = 0; s < Match.SEATS; s++) {
            State st = clients.get(cs[s]);
            if (st != null) {
                st.seat = s; // seat 먼저: 잠금 없이 읽는 relay가 새 판 + 옛 자리를 보지 않게 (25 §2)
                st.match = match;
            }
            cs[s].send(Messages.msg("matched", "match_id", id, "token", tokens[s], "player", s,
                    "config", config, "delay", props.inputDelayTurns()));
        }
    }

    private Map<String, Object> config(List<Waiting> seats, int difficulty) {
        List<Integer> bonus = new ArrayList<>();
        List<Integer> speed = new ArrayList<>();
        List<Map<String, Integer>> levels = new ArrayList<>();
        for (Waiting w : seats) {
            bonus.add(w.meta().facilityBonus());
            speed.add(w.meta().maxSpeed());
            levels.add(w.meta().unitMetaLevels());
        }
        return Messages.msg("config", "seed_value", 1 + rng.nextInt(2147483646), "difficulty", difficulty,
                "solo", false, "facility_bonus", bonus, "max_speed", speed, "unit_meta_levels", levels);
    }

    private String token() {
        byte[] b = new byte[16];
        rng.nextBytes(b);
        return HexFormat.of().formatHex(b);
    }
}
