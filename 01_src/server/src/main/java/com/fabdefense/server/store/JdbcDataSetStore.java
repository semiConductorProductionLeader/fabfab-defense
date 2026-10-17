package com.fabdefense.server.store;

import com.fabdefense.server.econ.DataSets;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 데이터 묶음 장부 표 (구현사항 329 §3-1): data_sets (version, bundle, created_at, seen_at). SQL은 H2·PostgreSQL 공통 문법만.
 * 넣기는 트랜잭션 밖 한 문장 (PostgreSQL은 트랜잭션 안의 키 겹침 오류가 트랜잭션을 깨뜨린다). 줄은 지우지 않는다
 */
public final class JdbcDataSetStore implements DataSets.Store {
    private final JdbcTemplate jdbc;

    public JdbcDataSetStore(DataSource ds) {
        this.jdbc = new JdbcTemplate(ds);
        jdbc.execute("CREATE TABLE IF NOT EXISTS data_sets (version VARCHAR(32) PRIMARY KEY, "
                + "bundle VARCHAR(1000000) NOT NULL, created_at BIGINT NOT NULL, seen_at BIGINT NOT NULL)");
    }

    @Override
    public boolean put(String version, String bundle, long nowMs) {
        String have = bundleOf(version);
        if (have == null) {
            try {
                jdbc.update("INSERT INTO data_sets (version, bundle, created_at, seen_at) VALUES (?, ?, ?, ?)", version,
                        bundle, nowMs, nowMs);
                return true;
            } catch (DuplicateKeyException e) {
                have = bundleOf(version); // 다른 노드가 같은 버전을 먼저 넣었다
            }
        }
        jdbc.update("UPDATE data_sets SET seen_at = ? WHERE version = ?", nowMs, version);
        return bundle.equals(have);
    }

    @Override
    public Map<String, String> readAll() {
        Map<String, String> out = new LinkedHashMap<>();
        jdbc.query("SELECT version, bundle FROM data_sets ORDER BY created_at", rs -> {
            out.put(rs.getString(1), rs.getString(2));
        });
        return out;
    }

    /** 운영 보기·시험: 버전 → [created_at, seen_at] */
    public Map<String, long[]> times() {
        Map<String, long[]> out = new LinkedHashMap<>();
        jdbc.query("SELECT version, created_at, seen_at FROM data_sets ORDER BY created_at", rs -> {
            out.put(rs.getString(1), new long[] {rs.getLong(2), rs.getLong(3)});
        });
        return out;
    }

    private String bundleOf(String version) {
        List<String> l = jdbc.queryForList("SELECT bundle FROM data_sets WHERE version = ?", String.class, version);
        return l.isEmpty() ? null : l.get(0);
    }
}
