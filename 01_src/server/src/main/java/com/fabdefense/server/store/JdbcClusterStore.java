package com.fabdefense.server.store;

import com.fabdefense.server.game.ClusterStore;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import javax.sql.DataSource;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * ClusterStore의 DB 구현 (구현사항 248 §5-3). SQL은 H2·PostgreSQL 공통 문법만.
 * 대기열 키마다 match_queue_locks 줄을 FOR UPDATE로 잡아 꺼내기·넣기를 차례로 한다 (기다리는 표가 둘 생겨 서로 못 만나지 않게).
 */
public final class JdbcClusterStore implements ClusterStore {
    private final JdbcTemplate jdbc;
    private final TransactionTemplate tx;
    private final long staleMs;
    /** 잠금 줄을 이미 넣은 키 (줄은 지우지 않는다: 버전 × 난이도만큼) */
    private final Set<String> lockRows = ConcurrentHashMap.newKeySet();

    public JdbcClusterStore(DataSource ds, long staleMs) {
        this.jdbc = new JdbcTemplate(ds);
        this.tx = new TransactionTemplate(new DataSourceTransactionManager(ds));
        this.staleMs = staleMs;
        jdbc.execute("CREATE TABLE IF NOT EXISTS match_queue ("
                + "ticket VARCHAR(32) PRIMARY KEY, queue_key VARCHAR(80) NOT NULL, node_id VARCHAR(32) NOT NULL, "
                + "created_at BIGINT NOT NULL, seen_at BIGINT NOT NULL, claimed_at BIGINT)");
        jdbc.execute("CREATE INDEX IF NOT EXISTS match_queue_key ON match_queue (queue_key, created_at)");
        jdbc.execute("CREATE INDEX IF NOT EXISTS match_queue_node ON match_queue (node_id)");
        jdbc.execute("CREATE TABLE IF NOT EXISTS match_queue_locks (queue_key VARCHAR(80) PRIMARY KEY)");
        jdbc.execute("CREATE TABLE IF NOT EXISTS room_codes ("
                + "code VARCHAR(16) PRIMARY KEY, node_id VARCHAR(32) NOT NULL, created_at BIGINT NOT NULL, "
                + "seen_at BIGINT NOT NULL)");
        jdbc.execute("CREATE INDEX IF NOT EXISTS room_codes_node ON room_codes (node_id)");
        jdbc.execute("CREATE TABLE IF NOT EXISTS cluster_nodes (node_id VARCHAR(32) PRIMARY KEY, "
                + "ready BOOLEAN NOT NULL, seen_at BIGINT NOT NULL)");
    }

    /** 잠금 줄은 트랜잭션 밖에서 넣는다 (PostgreSQL은 트랜잭션 안의 키 겹침 오류가 트랜잭션을 깨뜨린다) */
    private void ensureLockRow(String key) {
        if (lockRows.contains(key)) {
            return;
        }
        try {
            jdbc.update("INSERT INTO match_queue_locks (queue_key) VALUES (?)", key);
        } catch (DuplicateKeyException e) {
            // 다른 노드가 먼저 넣었다
        }
        lockRows.add(key);
    }

    private void lockKey(String key) {
        jdbc.queryForList("SELECT queue_key FROM match_queue_locks WHERE queue_key = ? FOR UPDATE", String.class,
                key);
    }

    @Override
    public Ticket takeOrPut(String queueKey, String mine, String node, boolean put, Scope scope, long now) {
        ensureLockRow(queueKey);
        return tx.execute(st -> {
            lockKey(queueKey);
            String where = switch (scope) {
                case ANY -> "";
                case SELF -> " AND node_id = ?";
                case OTHERS -> " AND node_id <> ?";
            };
            List<Object> args = new ArrayList<>(List.of(queueKey, now - staleMs));
            if (scope != Scope.ANY) {
                args.add(node);
            }
            List<Ticket> open = jdbc.query("SELECT ticket, node_id FROM match_queue WHERE queue_key = ? "
                    + "AND claimed_at IS NULL AND seen_at >= ?" + where + " ORDER BY created_at, ticket LIMIT 1",
                    (rs, n) -> new Ticket(rs.getString(1), rs.getString(2)), args.toArray());
            if (!open.isEmpty()) {
                Ticket t = open.get(0);
                jdbc.update("UPDATE match_queue SET claimed_at = ? WHERE ticket = ?", now, t.ticket());
                return t;
            }
            if (put) {
                jdbc.update("INSERT INTO match_queue (ticket, queue_key, node_id, created_at, seen_at, claimed_at) "
                        + "VALUES (?, ?, ?, ?, ?, NULL)", mine, queueKey, node, now, now);
            }
            return null;
        });
    }

    @Override
    public Ticket moveTo(String queueKey, String mine, String node, boolean anyAge, long now) {
        ensureLockRow(queueKey);
        return tx.execute(st -> {
            lockKey(queueKey);
            List<Long> created = jdbc.queryForList("SELECT created_at FROM match_queue WHERE ticket = ? "
                    + "AND node_id = ? AND claimed_at IS NULL", Long.class, mine, node);
            if (created.isEmpty()) {
                return null; // 이미 잡혔거나 없다
            }
            long at = created.get(0);
            List<Object> args = new ArrayList<>(List.of(queueKey, now - staleMs, node));
            String older = "";
            if (!anyAge) {
                older = " AND (created_at < ? OR (created_at = ? AND ticket < ?))";
                args.add(at);
                args.add(at);
                args.add(mine);
            }
            List<Ticket> open = jdbc.query("SELECT ticket, node_id FROM match_queue WHERE queue_key = ? "
                    + "AND claimed_at IS NULL AND seen_at >= ? AND node_id <> ?" + older
                    + " ORDER BY created_at, ticket LIMIT 1",
                    (rs, n) -> new Ticket(rs.getString(1), rs.getString(2)), args.toArray());
            if (open.isEmpty()) {
                return null;
            }
            Ticket t = open.get(0);
            jdbc.update("UPDATE match_queue SET claimed_at = ? WHERE ticket = ?", now, t.ticket());
            jdbc.update("DELETE FROM match_queue WHERE ticket = ?", mine);
            return t;
        });
    }

    @Override
    public void removeTicket(String ticket) {
        jdbc.update("DELETE FROM match_queue WHERE ticket = ?", ticket);
    }

    @Override
    public boolean reserveRoom(String code, String node, long now) {
        for (int i = 0; i < 2; i++) {
            try {
                jdbc.update("INSERT INTO room_codes (code, node_id, created_at, seen_at) VALUES (?, ?, ?, ?)", code,
                        node, now, now);
                return true;
            } catch (DuplicateKeyException e) {
                // 꺼진 노드가 남긴 줄이면 지우고 한 번 더
                if (jdbc.update("DELETE FROM room_codes WHERE code = ? AND seen_at < ?", code, now - staleMs) == 0) {
                    return false;
                }
            }
        }
        return false;
    }

    @Override
    public void releaseRoom(String code, String node) {
        jdbc.update("DELETE FROM room_codes WHERE code = ? AND node_id = ?", code, node);
    }

    @Override
    public String roomNode(String code, long now) {
        List<String> rows = jdbc.queryForList("SELECT node_id FROM room_codes WHERE code = ? AND seen_at >= ?",
                String.class, code, now - staleMs);
        return rows.isEmpty() ? null : rows.get(0);
    }

    @Override
    public void heartbeat(String node, Collection<String> tickets, Collection<String> codes, long now,
            long claimTimeoutMs, long orphanMs) {
        if (!tickets.isEmpty()) {
            jdbc.batchUpdate("UPDATE match_queue SET seen_at = ? WHERE ticket = ? AND node_id = ?",
                    tickets.stream().map(t -> new Object[] {now, t, node}).toList());
        }
        if (!codes.isEmpty()) {
            jdbc.batchUpdate("UPDATE room_codes SET seen_at = ? WHERE code = ? AND node_id = ?",
                    codes.stream().map(c -> new Object[] {now, c, node}).toList());
        }
        // 잡아 간 쪽이 오지 않은 표는 다시 연다
        jdbc.update("UPDATE match_queue SET claimed_at = NULL WHERE node_id = ? AND claimed_at IS NOT NULL "
                + "AND claimed_at < ?", node, now - claimTimeoutMs);
        // 이 노드가 더는 모르는 줄 (지우기 실패 등)
        jdbc.update("DELETE FROM match_queue WHERE node_id = ? AND seen_at < ?", node, now - orphanMs);
        jdbc.update("DELETE FROM room_codes WHERE node_id = ? AND seen_at < ?", node, now - orphanMs);
        // 꺼진 노드의 줄
        jdbc.update("DELETE FROM match_queue WHERE seen_at < ?", now - staleMs);
        jdbc.update("DELETE FROM room_codes WHERE seen_at < ?", now - staleMs);
        // 오래 꺼진 노드의 줄은 표에서도 뺀다 (317 §6: ×10 — 잠깐 늦은 노드는 남긴다, otherReady는 어차피 staleMs만 본다)
        jdbc.update("DELETE FROM cluster_nodes WHERE node_id <> ? AND seen_at < ?", node, now - staleMs * NODE_PURGE_MULT);
    }

    /** 꺼진 노드 줄을 지우는 기준 = staleMs의 몇 배 (317 §6) */
    public static final int NODE_PURGE_MULT = 10;

    @Override
    public void nodeSeen(String node, boolean ready, long now) {
        if (jdbc.update("UPDATE cluster_nodes SET ready = ?, seen_at = ? WHERE node_id = ?", ready, now, node) == 0) {
            try {
                jdbc.update("INSERT INTO cluster_nodes (node_id, ready, seen_at) VALUES (?, ?, ?)", node, ready, now);
            } catch (DuplicateKeyException e) {
                jdbc.update("UPDATE cluster_nodes SET ready = ?, seen_at = ? WHERE node_id = ?", ready, now, node);
            }
        }
    }

    @Override
    public boolean otherReady(String node, long now) {
        Integer n = jdbc.queryForObject("SELECT COUNT(*) FROM cluster_nodes WHERE node_id <> ? AND ready "
                + "AND seen_at >= ?", Integer.class, node, now - staleMs);
        return n != null && n > 0;
    }

    @Override
    public void clearNode(String node) {
        jdbc.update("DELETE FROM match_queue WHERE node_id = ?", node);
        jdbc.update("DELETE FROM room_codes WHERE node_id = ?", node);
    }
}
