package com.fabdefense.server.game;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;

/** 테스트용 연결: 보낸 메시지를 모은다. */
class FakeClient implements Client {
    /** 동시성 테스트에서 여러 스레드가 보낸다 */
    final List<Map<String, Object>> sent = Collections.synchronizedList(new ArrayList<>());
    volatile boolean closed;
    /** 서버가 잰 핑 (모르면 −1, 29 §3) */
    volatile int rtt = -1;

    @Override
    public int rttMs() {
        return rtt;
    }

    @Override
    public void send(Map<String, Object> msg) {
        sent.add(msg);
    }

    @Override
    public void close() {
        closed = true;
    }

    List<Map<String, Object>> of(String type) {
        return List.copyOf(sent).stream().filter(m -> type.equals(m.get("t"))).toList();
    }

    Map<String, Object> last(String type) {
        List<Map<String, Object>> l = of(type);
        return l.isEmpty() ? null : l.get(l.size() - 1);
    }
}
