package com.fabdefense.server.appver;

import java.util.LinkedHashMap;
import java.util.Map;
import javax.sql.DataSource;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 운영자가 바꾼 설정 줄 (구현사항 291 §4-2): app_settings (name, val, updated_at). H2·PostgreSQL 공통 문법.
 * 앱 버전 정책은 이름 app.&lt;플랫폼&gt;.&lt;칸&gt; (예 app.ios.min). 줄이 있으면 환경 변수를 이긴다 (빈 문자열 = 끈 것).
 */
public final class AppVersionStore {
    public static final String PREFIX = "app.";

    /** 줄 하나. updatedAt은 유닉스 초 */
    public record Row(String val, long updatedAt) {
    }

    private final JdbcTemplate jdbc;
    private final TransactionTemplate tx;

    public AppVersionStore(DataSource ds) {
        this.jdbc = new JdbcTemplate(ds);
        this.tx = new TransactionTemplate(new DataSourceTransactionManager(ds));
        jdbc.execute("CREATE TABLE IF NOT EXISTS app_settings (name VARCHAR(64) PRIMARY KEY, val VARCHAR(64) NOT NULL, "
                + "updated_at BIGINT NOT NULL)");
    }

    /** 앱 버전 줄 모두 (이름 → 줄) */
    public Map<String, Row> readAll() {
        Map<String, Row> out = new LinkedHashMap<>();
        jdbc.query("SELECT name, val, updated_at FROM app_settings WHERE name LIKE ? ORDER BY name",
                rs -> {
                    out.put(rs.getString(1), new Row(rs.getString(2), rs.getLong(3)));
                }, PREFIX + "%");
        return out;
    }

    /** 여러 줄을 한 트랜잭션으로 쓴다 (없으면 넣고 있으면 바꾼다) */
    public void write(Map<String, String> values, long nowSec) {
        tx.executeWithoutResult(s -> values.forEach((name, val) -> put(name, val, nowSec)));
    }

    private void put(String name, String val, long nowSec) {
        if (jdbc.update("UPDATE app_settings SET val = ?, updated_at = ? WHERE name = ?", val, nowSec, name) > 0) {
            return;
        }
        try {
            jdbc.update("INSERT INTO app_settings (name, val, updated_at) VALUES (?, ?, ?)", name, val, nowSec);
        } catch (DuplicateKeyException e) {
            jdbc.update("UPDATE app_settings SET val = ?, updated_at = ? WHERE name = ?", val, nowSec, name);
        }
    }

    /** 앱 버전 줄을 모두 지운다 (환경 변수로 돌아감) */
    public void clear() {
        jdbc.update("DELETE FROM app_settings WHERE name LIKE ?", PREFIX + "%");
    }
}
