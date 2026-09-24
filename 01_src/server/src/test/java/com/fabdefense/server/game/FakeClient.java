package com.fabdefense.server.game;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/** 테스트용 연결: 보낸 메시지를 모은다. */
class FakeClient implements Client {
    final List<Map<String, Object>> sent = new ArrayList<>();
    boolean closed;

    @Override
    public void send(Map<String, Object> msg) {
        sent.add(msg);
    }

    @Override
    public void close() {
        closed = true;
    }

    List<Map<String, Object>> of(String type) {
        return sent.stream().filter(m -> type.equals(m.get("t"))).toList();
    }

    Map<String, Object> last(String type) {
        List<Map<String, Object>> l = of(type);
        return l.isEmpty() ? null : l.get(l.size() - 1);
    }
}
