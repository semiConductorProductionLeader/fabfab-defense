package com.fabdefense.server.game;

import java.util.function.LongSupplier;
import java.util.regex.Pattern;

/**
 * 여러 노드 모드 설정 (구현사항 248 §4-1). Lobby에 없으면(null) 한 대 모드 — 메시지·매칭이 지금과 같다.
 * maxHops: 요청 하나가 redirect로 옮겨 갈 수 있는 수, claimTimeoutMs: 잡혀 간 표를 다시 여는 시간.
 */
public record Cluster(String nodeId, ClusterStore store, int maxHops, long claimTimeoutMs, LongSupplier clock) {
    /** 노드 이름: 경로(/ws/n/<노드>)에 그대로 들어간다 */
    public static final Pattern NODE_ID = Pattern.compile("[a-z0-9][a-z0-9-]{0,31}");

    public Cluster {
        if (!validNodeId(nodeId)) {
            throw new IllegalArgumentException("bad node id: " + nodeId);
        }
    }

    public static boolean validNodeId(String id) {
        return id != null && NODE_ID.matcher(id).matches();
    }

    long now() {
        return clock.getAsLong();
    }
}
