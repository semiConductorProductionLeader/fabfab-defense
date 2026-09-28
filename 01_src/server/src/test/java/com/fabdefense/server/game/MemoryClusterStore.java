package com.fabdefense.server.game;

import java.util.Collection;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.Map;

/** 테스트용 ClusterStore: 여러 Lobby(노드)가 하나를 나눠 쓴다. JdbcClusterStore와 같은 규칙 (248 §5-3) */
public final class MemoryClusterStore implements ClusterStore {
    static final class Row {
        final String ticket;
        final String key;
        final String node;
        final long created;
        long seen;
        Long claimed;

        Row(String ticket, String key, String node, long created) {
            this.ticket = ticket;
            this.key = key;
            this.node = node;
            this.created = created;
            this.seen = created;
        }
    }

    record Room(String node, long seen) {
    }

    final Map<String, Row> queue = new LinkedHashMap<>();
    final Map<String, Room> roomCodes = new LinkedHashMap<>();
    /** 노드 → {ready 1/0, seen} */
    final Map<String, long[]> nodes = new LinkedHashMap<>();
    final long staleMs;

    public MemoryClusterStore(long staleMs) {
        this.staleMs = staleMs;
    }

    private static final Comparator<Row> ORDER = Comparator.<Row>comparingLong(r -> r.created)
            .thenComparing(r -> r.ticket);

    @Override
    public synchronized Ticket takeOrPut(String queueKey, String mine, String node, boolean put, Scope scope,
            long now) {
        Row best = queue.values().stream()
                .filter(r -> r.key.equals(queueKey) && r.claimed == null && r.seen >= now - staleMs)
                .filter(r -> switch (scope) {
                    case ANY -> true;
                    case SELF -> r.node.equals(node);
                    case OTHERS -> !r.node.equals(node);
                })
                .min(ORDER).orElse(null);
        if (best != null) {
            best.claimed = now;
            return new Ticket(best.ticket, best.node);
        }
        if (put) {
            queue.put(mine, new Row(mine, queueKey, node, now));
        }
        return null;
    }

    @Override
    public synchronized Ticket moveTo(String queueKey, String mine, String node, boolean anyAge, long now) {
        Row me = queue.get(mine);
        if (me == null || me.claimed != null || !me.node.equals(node)) {
            return null;
        }
        Row best = queue.values().stream()
                .filter(r -> r.key.equals(queueKey) && r.claimed == null && r.seen >= now - staleMs
                        && !r.node.equals(node))
                .filter(r -> anyAge || ORDER.compare(r, me) < 0)
                .min(ORDER).orElse(null);
        if (best == null) {
            return null;
        }
        best.claimed = now;
        queue.remove(mine);
        return new Ticket(best.ticket, best.node);
    }

    @Override
    public synchronized void removeTicket(String ticket) {
        queue.remove(ticket);
    }

    @Override
    public synchronized boolean reserveRoom(String code, String node, long now) {
        Room r = roomCodes.get(code);
        if (r != null && r.seen() >= now - staleMs) {
            return false;
        }
        roomCodes.put(code, new Room(node, now));
        return true;
    }

    @Override
    public synchronized void releaseRoom(String code, String node) {
        Room r = roomCodes.get(code);
        if (r != null && r.node().equals(node)) {
            roomCodes.remove(code);
        }
    }

    @Override
    public synchronized String roomNode(String code, long now) {
        Room r = roomCodes.get(code);
        return r == null || r.seen() < now - staleMs ? null : r.node();
    }

    @Override
    public synchronized void heartbeat(String node, Collection<String> tickets, Collection<String> codes, long now,
            long claimTimeoutMs, long orphanMs) {
        for (String t : tickets) {
            Row r = queue.get(t);
            if (r != null && r.node.equals(node)) {
                r.seen = now;
            }
        }
        for (String c : codes) {
            Room r = roomCodes.get(c);
            if (r != null && r.node().equals(node)) {
                roomCodes.put(c, new Room(node, now));
            }
        }
        for (Row r : queue.values()) {
            if (r.node.equals(node) && r.claimed != null && r.claimed < now - claimTimeoutMs) {
                r.claimed = null;
            }
        }
        queue.values().removeIf(r -> (r.node.equals(node) && r.seen < now - orphanMs) || r.seen < now - staleMs);
        roomCodes.values().removeIf(r -> (r.node().equals(node) && r.seen() < now - orphanMs)
                || r.seen() < now - staleMs);
    }

    @Override
    public synchronized void nodeSeen(String node, boolean ready, long now) {
        nodes.put(node, new long[] {ready ? 1 : 0, now});
    }

    @Override
    public synchronized boolean otherReady(String node, long now) {
        return nodes.entrySet().stream()
                .anyMatch(e -> !e.getKey().equals(node) && e.getValue()[0] == 1 && e.getValue()[1] >= now - staleMs);
    }

    @Override
    public synchronized void clearNode(String node) {
        queue.values().removeIf(r -> r.node.equals(node));
        roomCodes.values().removeIf(r -> r.node().equals(node));
    }

    public synchronized int tickets() {
        return queue.size();
    }

    public synchronized boolean isClaimed(String ticket) {
        Row r = queue.get(ticket);
        return r != null && r.claimed != null;
    }
}
