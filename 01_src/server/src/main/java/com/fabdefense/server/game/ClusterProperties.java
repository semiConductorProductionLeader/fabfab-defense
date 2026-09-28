package com.fabdefense.server.game;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 여러 노드 설정 (구현사항 248 §4-1). node-id가 비면 한 대 모드 (개발·테스트·e2e) — 메시지·매칭이 지금과 같다.
 * 모양이 틀린 노드 이름이면 시작하지 않는다.
 */
@ConfigurationProperties("cluster")
public record ClusterProperties(
        @DefaultValue("") String nodeId,
        @DefaultValue("5000") long sweepMs,
        @DefaultValue("15000") long claimTimeoutMs,
        @DefaultValue("60000") long staleMs,
        @DefaultValue("2") int maxHops,
        @DefaultValue("3600000") long drainResultWindowMs) {

    public ClusterProperties {
        if (nodeId != null && !nodeId.isEmpty() && !Cluster.validNodeId(nodeId)) {
            throw new IllegalArgumentException("cluster.node-id must match " + Cluster.NODE_ID.pattern());
        }
        if (sweepMs <= 0 || staleMs <= Lobby.ORPHAN_MS || sweepMs * 3 > staleMs) {
            throw new IllegalArgumentException("cluster.sweep-ms/stale-ms");
        }
    }

    public boolean enabled() {
        return nodeId != null && !nodeId.isEmpty();
    }
}
