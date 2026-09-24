package com.fabdefense.server.game;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 한 판의 두 자리. 입력·해시를 두 자리 모두에게 릴레이하고 나가기를 알린다 (구현사항 25 §3).
 * 자기 자신으로 잠근다: 떠난 쪽의 마지막 릴레이가 끝난 뒤에 peer_left가 나간다 (순서 약속, 11 §3).
 */
public class Match {
    public static final int SEATS = 2;

    private final String id;
    private final Client[] seats;
    private final boolean[] gone = new boolean[SEATS];

    public Match(String id, Client[] seats) {
        this.id = id;
        this.seats = seats.clone();
    }

    public String id() {
        return id;
    }

    /** body = Messages.turn / Messages.hash 결과. p는 자리로 채운다 (클라이언트 값을 믿지 않는다). */
    public synchronized void relay(int seat, Map<String, Object> body) {
        if (gone[seat]) {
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
            if (!gone[s]) {
                send(s, out);
            }
        }
    }

    public synchronized void leave(int seat) {
        if (gone[seat]) {
            return;
        }
        gone[seat] = true;
        int other = 1 - seat;
        if (!gone[other]) {
            send(other, Messages.msg("peer_left", "player", seat));
        }
    }

    /** 한 자리 실패가 다른 자리 보내기를 막지 않게. 실패한 자리는 닫는다 → 끊김 처리로 peer_left (25 §2). */
    private void send(int seat, Map<String, Object> msg) {
        try {
            seats[seat].send(msg);
        } catch (RuntimeException e) {
            seats[seat].close();
        }
    }

    public synchronized boolean over() {
        return gone[0] && gone[1];
    }
}
