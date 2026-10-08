package com.fabdefense.server.ops;

import javax.sql.DataSource;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 아침 요약을 여러 노드 중 하나만 보내게 하는 DB 선점 줄 (구현사항 315 §5, 250 §3-1의 방식).
 * app_settings(291 §4-2)의 줄 ops.digest_sent = 보낸 날(yyyy-MM-dd). 조건부 UPDATE 1줄 → 없으면 INSERT(키 충돌이면 짐).
 * 트랜잭션·잠금 없이 H2·PostgreSQL 모두 원자적이다.
 */
public final class OpsDigestGuard {
    public static final String NAME = "ops.digest_sent";

    private final JdbcTemplate jdbc;

    public OpsDigestGuard(DataSource ds) {
        this.jdbc = new JdbcTemplate(ds);
        jdbc.execute("CREATE TABLE IF NOT EXISTS app_settings (name VARCHAR(64) PRIMARY KEY, val VARCHAR(64) NOT NULL, "
                + "updated_at BIGINT NOT NULL)");
    }

    /** 그 날의 요약을 이 노드가 보내도 되나. 같은 날에는 모든 노드를 통틀어 딱 한 번 true */
    public boolean claim(String date, long nowSec) {
        int n = jdbc.update("UPDATE app_settings SET val = ?, updated_at = ? WHERE name = ? AND val <> ?", date, nowSec,
                NAME, date);
        if (n == 1) {
            return true;
        }
        Integer exists = jdbc.queryForObject("SELECT COUNT(*) FROM app_settings WHERE name = ?", Integer.class, NAME);
        if (exists != null && exists > 0) {
            return false; // 이미 오늘 보냈다 (val = date)
        }
        try {
            return jdbc.update("INSERT INTO app_settings (name, val, updated_at) VALUES (?, ?, ?)", NAME, date,
                    nowSec) == 1;
        } catch (DuplicateKeyException e) {
            return false; // 다른 노드가 먼저 넣었다
        }
    }

    /** 마지막으로 보낸 날 (없으면 null) — 운영 확인용 */
    public String lastSent() {
        return jdbc.query("SELECT val FROM app_settings WHERE name = ?", rs -> rs.next() ? rs.getString(1) : null, NAME);
    }
}
