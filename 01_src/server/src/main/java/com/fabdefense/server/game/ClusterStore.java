package com.fabdefense.server.game;

import java.util.Collection;

/**
 * 여러 노드가 나눠 쓰는 매칭 자리 (구현사항 248 §5-3): 랜덤 대기표와 방 코드가 어느 노드에 있는지.
 * 실제는 store/JdbcClusterStore (DB), 테스트는 메모리. 모든 메서드는 Lobby 잠금 밖에서 부른다.
 * "살아 있음" = seen_at이 staleMs 안 (꺼진 노드의 줄은 없는 것으로 본다).
 */
public interface ClusterStore {
    /** 대기표를 찾는 범위 */
    enum Scope {
        /** 아무 노드 */
        ANY,
        /** 이 노드만 (redirect를 모르는 연결) */
        SELF,
        /** 다른 노드만 (드레인 중·다른 노드로 옮기기) */
        OTHERS
    }

    /** 잡은 대기표 */
    record Ticket(String ticket, String node) {
    }

    /**
     * 대기열 키마다 차례로: 범위 안에서 열린(잡히지 않은·살아 있는) 가장 오래된 표를 잡아(claimed_at = now) 돌려준다.
     * 없으면 put일 때 mine을 이 노드 표로 넣고 null.
     */
    Ticket takeOrPut(String queueKey, String mine, String node, boolean put, Scope scope, long now);

    /**
     * 기다리는 표 mine을 다른 노드의 더 오래된 열린 표와 바꾼다 (248 §5-4, 늦게 온 쪽이 옮겨 간다):
     * mine이 열려 있고 anyAge가 아니면 mine보다 오래된, anyAge면 아무 다른 노드 표를 잡고 mine을 지운다. 없으면 null.
     */
    Ticket moveTo(String queueKey, String mine, String node, boolean anyAge, long now);

    /** 표 지우기 (짝이 됨·떠남). 없으면 아무것도 안 한다 */
    void removeTicket(String ticket);

    /** 방 코드 잡기. 살아 있는 같은 코드가 있으면 false */
    boolean reserveRoom(String code, String node, long now);

    /** 이 노드의 방 코드 풀기 */
    void releaseRoom(String code, String node);

    /** 방 코드가 있는 노드, 없으면 null */
    String roomNode(String code, long now);

    /**
     * 살려 두기 (248 §5-3): 이 노드의 tickets·codes는 seen_at = now, 잡힌 지 claimTimeoutMs가 지난 이 노드 표는 다시 열고,
     * 목록에 없는 이 노드 줄 중 orphanMs보다 오래된 것과 어느 노드든 오래된(stale) 줄은 지운다.
     */
    void heartbeat(String node, Collection<String> tickets, Collection<String> codes, long now, long claimTimeoutMs,
            long orphanMs);

    /** 노드 살아 있음 (248 §8-1): ready = 드레인 중이 아님. sweep마다·드레인 시작/끝에 */
    void nodeSeen(String node, boolean ready, long now);

    /** node 말고 새 대기·방을 받을 노드(ready, seen_at이 staleMs 안)가 있다 — 없으면 드레인 중 redirect는 헛걸음 */
    boolean otherReady(String node, long now);

    /** 노드가 켜질 때: 이 노드 이름의 옛 줄을 모두 지운다 */
    void clearNode(String node);
}
