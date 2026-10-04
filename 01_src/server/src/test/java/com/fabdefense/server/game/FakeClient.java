package com.fabdefense.server.game;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;

/** 테스트용 연결: 보낸 메시지를 모은다. */
public class FakeClient implements Client {
    /** 동시성 테스트에서 여러 스레드가 보낸다 */
    public final List<Map<String, Object>> sent = Collections.synchronizedList(new ArrayList<>());
    public volatile boolean closed;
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

    /** 제한 열쇠 IP (287), 없으면 null */
    public volatile String ip;
    /** 닫기 코드 (close(code, reason)로 닫았을 때) */
    public volatile int closeCode;

    @Override
    public String ip() {
        return ip;
    }

    @Override
    public void close() {
        closed = true;
    }

    @Override
    public void close(int code, String reason) {
        closeCode = code;
        closed = true;
    }

    public List<Map<String, Object>> of(String type) {
        return List.copyOf(sent).stream().filter(m -> type.equals(m.get("t"))).toList();
    }

    public Map<String, Object> last(String type) {
        List<Map<String, Object>> l = of(type);
        return l.isEmpty() ? null : l.get(l.size() - 1);
    }
}
