package com.fabdefense.server.game;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 한 판의 두 자리. 입력·해시를 두 자리 모두에게 릴레이하고 나가기·끊김·재접속을 처리한다 (구현사항 25 §3, 27 §3).
 * 자기 자신으로 잠근다: 떠난·끊긴 쪽의 마지막 릴레이가 끝난 뒤에 알림이 나간다 (순서 약속, 11 §3).
 */
public class Match {
    public static final int SEATS = 2;
    /** 돌아오는 중인 자리에 모아 둘 릴레이 최대 수 (60초 × 20턴 × 2명 ≈ 2400) */
    public static final int MAX_BUFFERED = 5000;

    public enum SeatState { CONNECTED, DISCONNECTED, REJOINING, GONE }

    private final String id;
    private final String version;
    private final String[] tokens;
    private final int delay;
    private final Timers timers;
    private final long reconnectWaitMs;
    private final Client[] clients;
    private final SeatState[] state = {SeatState.CONNECTED, SeatState.CONNECTED};
    private final Timers.Handle[] deadline = new Timers.Handle[SEATS];
    @SuppressWarnings("unchecked")
    private final List<Map<String, Object>>[] buffer = new List[] {new ArrayList<>(), new ArrayList<>()};
    private boolean over;

    public Match(String id, Client[] seats, String version, String[] tokens, int delay, Timers timers,
            long reconnectWaitMs) {
        this.id = id;
        this.clients = seats.clone();
        this.version = version;
        this.tokens = tokens.clone();
        this.delay = delay;
        this.timers = timers;
        this.reconnectWaitMs = reconnectWaitMs;
    }

    public String id() {
        return id;
    }

    public synchronized SeatState state(int seat) {
        return state[seat];
    }

    /** body = Messages.turn / Messages.hash 결과. p는 자리로 채운다 (클라이언트 값을 믿지 않는다). */
    public synchronized void relay(int seat, Client from, Map<String, Object> body) {
        if (clients[seat] != from || state[seat] != SeatState.CONNECTED) {
            return;
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("t", body.get("t"));
        out.put("p", seat);
        body.forEach((k, v) -> {
            if (!k.equals("t")) {
                out.put(k, v);
            }
        });
        for (int s = 0; s < SEATS; s++) {
            if (state[s] == SeatState.CONNECTED) {
                send(s, out);
            } else if (state[s] == SeatState.REJOINING) {
                buffer[s].add(out);
                if (buffer[s].size() > MAX_BUFFERED) {
                    failRejoin(s);
                }
            }
        }
        settle();
    }

    /**
     * 끊긴 자리로 돌아오기 (27 §3). 성공하면 자리 번호, 아니면 −1.
     * 자리가 아직 연결돼 있으면(서버가 옛 연결의 끊김을 모름) 옛 연결을 떼고 닫는다.
     */
    public synchronized int rejoin(Client c, String token, String clientVersion) {
        int seat = seatOf(token);
        if (seat < 0 || over || state[seat] == SeatState.GONE || !version.equals(clientVersion)) {
            return -1;
        }
        int other = 1 - seat;
        if (state[other] != SeatState.CONNECTED) {
            return -1;
        }
        Client old = clients[seat];
        clients[seat] = c;
        switch (state[seat]) {
            case CONNECTED -> {
                markDisconnected(seat);
                toRejoining(seat);
            }
            case DISCONNECTED -> toRejoining(seat);
            case REJOINING -> buffer[seat].clear();
            case GONE -> throw new IllegalStateException();
        }
        if (old != c) {
            old.close();
        }
        return seat;
    }

    /** 동료가 만든 스냅샷을 돌아오는 쪽에 전달하고 모아 둔 릴레이를 이어 보낸다 (27 §3). */
    public synchronized void snapshot(int seat, Client from, Object data) {
        int other = 1 - seat;
        if (clients[seat] != from || state[seat] != SeatState.CONNECTED || state[other] != SeatState.REJOINING) {
            return;
        }
        cancelDeadline(other);
        state[other] = SeatState.CONNECTED;
        send(other, Messages.msg("rejoined", "player", other, "delay", delay, "snapshot", data));
        for (Map<String, Object> m : buffer[other]) {
            send(other, m);
        }
        buffer[other].clear();
    }

    /** 판 나가기: 재접속 대기 없이 동료에게 peer_left (19 §4). */
    public synchronized void leave(int seat, Client from) {
        if (clients[seat] != from || state[seat] == SeatState.GONE) {
            return;
        }
        gone(seat);
        settle();
    }

    /** 연결이 닫힘: 재접속 대기 (27 §3). 자리의 지금 연결이 아니면(재접속으로 바뀐 옛 연결) 무시. */
    public synchronized void disconnected(int seat, Client from) {
        if (clients[seat] != from) {
            return;
        }
        if (state[seat] == SeatState.CONNECTED) {
            markDisconnected(seat);
        } else if (state[seat] == SeatState.REJOINING) {
            // 돌아오던 연결이 또 끊김: 마감은 그대로, 동료에게 다시 알리지 않는다
            state[seat] = SeatState.DISCONNECTED;
            buffer[seat].clear();
        }
        settle();
    }

    private void markDisconnected(int seat) {
        state[seat] = SeatState.DISCONNECTED;
        deadline[seat] = timers.schedule(() -> expire(seat), reconnectWaitMs);
        int other = 1 - seat;
        if (state[other] == SeatState.CONNECTED) {
            send(other, Messages.msg("peer_disconnected", "player", seat));
        }
    }

    private void toRejoining(int seat) {
        state[seat] = SeatState.REJOINING;
        buffer[seat].clear();
        send(1 - seat, Messages.msg("peer_reconnected", "player", seat));
    }

    private void failRejoin(int seat) {
        send(seat, Messages.error("REJOIN_FAILED"));
        gone(seat);
    }

    private int seatOf(String token) {
        byte[] t = token.getBytes(StandardCharsets.UTF_8);
        int found = -1;
        for (int s = 0; s < SEATS; s++) {
            if (MessageDigest.isEqual(tokens[s].getBytes(StandardCharsets.UTF_8), t)) {
                found = s;
            }
        }
        return found;
    }

    public synchronized boolean over() {
        return over;
    }

    private synchronized void expire(int seat) {
        if (state[seat] == SeatState.REJOINING) {
            failRejoin(seat);
        } else if (state[seat] == SeatState.DISCONNECTED) {
            gone(seat);
        }
        settle();
    }

    /** 자리를 떠남으로. 동료가 연결돼 있으면 peer_left. */
    private void gone(int seat) {
        cancelDeadline(seat);
        state[seat] = SeatState.GONE;
        buffer[seat].clear();
        int other = 1 - seat;
        if (state[other] == SeatState.CONNECTED) {
            send(other, Messages.msg("peer_left", "player", seat));
        }
    }

    /** 연결된 자리가 하나도 없으면 판 끝: 스냅샷을 만들 쪽이 없다 (27 §3). */
    private void settle() {
        if (over) {
            return;
        }
        for (SeatState s : state) {
            if (s == SeatState.CONNECTED) {
                return;
            }
        }
        over = true;
        for (int s = 0; s < SEATS; s++) {
            if (state[s] == SeatState.REJOINING) {
                send(s, Messages.error("REJOIN_FAILED"));
            }
            cancelDeadline(s);
            state[s] = SeatState.GONE;
            buffer[s].clear();
        }
    }

    private void cancelDeadline(int seat) {
        if (deadline[seat] != null) {
            deadline[seat].cancel();
            deadline[seat] = null;
        }
    }

    /** 한 자리 실패가 다른 자리 보내기를 막지 않게. 실패한 자리는 닫는다 → 끊김 처리 (25 §2). */
    private void send(int seat, Map<String, Object> msg) {
        try {
            clients[seat].send(msg);
        } catch (RuntimeException e) {
            clients[seat].close();
        }
    }
}
