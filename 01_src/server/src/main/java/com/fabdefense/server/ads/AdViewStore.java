package com.fabdefense.server.ads;

import java.util.List;
import javax.sql.DataSource;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 광고 확인 표 `ad_views` (구현사항 264 §7-3). 한 줄 = 광고 한 번(nonce). 구글 콜백(ssv_at)과 지급(claimed_at)을 짝 맞춘다.
 * SQL은 H2·PostgreSQL 공통 문법만. 계정 삭제(JdbcAccountStore)가 이 표도 지운다.
 */
public final class AdViewStore {
    public record Row(String nonce, String account, String kind, long createdAt, long ssvAt, long claimedAt, String tx) {
    }

    public enum Ssv {
        /** 처음 적음 (또는 지급만 있던 줄에 콜백을 짝 맞춤) */
        RECORDED,
        /** 같은 콜백이 다시 옴 (구글 재시도) */
        AGAIN,
        /** 같은 nonce가 다른 계정·자리로 있음 → 적지 않음 */
        MISMATCH,
        /** 지운 계정 → 적지 않음 */
        DELETED
    }

    static final int MAX_TX = 80;
    private static final String NOT_DELETED = " WHERE NOT EXISTS (SELECT 1 FROM deleted_accounts WHERE id = ?)";

    private final JdbcTemplate jdbc;

    /** 317 §2: 계정 잠금 트랜잭션 안에서 불린다 — INSERT 키 충돌을 저장점 안에 가둔다 (PostgreSQL은 실패한 문장이 트랜잭션을 버린다) */
    private final TransactionTemplate savepoint;

    public AdViewStore(DataSource ds) {
        this.jdbc = new JdbcTemplate(ds);
        this.savepoint = new TransactionTemplate(new DataSourceTransactionManager(ds));
        this.savepoint.setPropagationBehavior(TransactionDefinition.PROPAGATION_NESTED);
        createSchema(jdbc);
    }

    /** 표 (두 번 불러도 된다). JdbcAccountStore도 부른다 (계정 삭제가 지운다). deleted_accounts가 있어야 한다 */
    public static void createSchema(JdbcTemplate jdbc) {
        jdbc.execute("CREATE TABLE IF NOT EXISTS deleted_accounts (id VARCHAR(16) PRIMARY KEY, at BIGINT NOT NULL)");
        jdbc.execute("CREATE TABLE IF NOT EXISTS ad_views (nonce VARCHAR(40) PRIMARY KEY, account_id VARCHAR(16) NOT NULL, "
                + "kind VARCHAR(32) NOT NULL, created_at BIGINT NOT NULL, ssv_at BIGINT DEFAULT 0 NOT NULL, "
                + "claimed_at BIGINT DEFAULT 0 NOT NULL, tx VARCHAR(80) DEFAULT '' NOT NULL)");
        jdbc.execute("CREATE INDEX IF NOT EXISTS ad_views_created ON ad_views (created_at)");
        jdbc.execute("CREATE INDEX IF NOT EXISTS ad_views_account ON ad_views (account_id)");
    }

    public Row find(String nonce) {
        List<Row> r = jdbc.query("SELECT nonce, account_id, kind, created_at, ssv_at, claimed_at, tx FROM ad_views WHERE nonce = ?",
                (rs, i) -> new Row(rs.getString(1), rs.getString(2), rs.getString(3), rs.getLong(4), rs.getLong(5),
                        rs.getLong(6), rs.getString(7)), nonce);
        return r.isEmpty() ? null : r.get(0);
    }

    /** 구글 콜백을 적는다 */
    public Ssv recordSsv(String nonce, String account, String kind, String tx, long now) {
        String t = tx == null ? "" : tx.length() > MAX_TX ? tx.substring(0, MAX_TX) : tx;
        for (int attempt = 0; attempt < 2; attempt++) {
            if (jdbc.update("UPDATE ad_views SET ssv_at = ?, tx = ? WHERE nonce = ? AND account_id = ? AND kind = ? AND ssv_at = 0",
                    now, t, nonce, account, kind) > 0) {
                return Ssv.RECORDED;
            }
            Row r = find(nonce);
            if (r != null) {
                return r.account().equals(account) && r.kind().equals(kind) ? Ssv.AGAIN : Ssv.MISMATCH;
            }
            try {
                Integer n = savepoint.execute(st -> jdbc.update("INSERT INTO ad_views (nonce, account_id, kind, created_at, "
                        + "ssv_at, claimed_at, tx) SELECT ?, ?, ?, ?, ?, 0, ?" + NOT_DELETED, nonce, account, kind, now, now, t,
                        account));
                return n != null && n > 0 ? Ssv.RECORDED : Ssv.DELETED;
            } catch (DuplicateKeyException e) {
                // 그사이 지급이 줄을 만들었다: 한 번 더 (UPDATE로 짝 맞춤)
            }
        }
        return Ssv.MISMATCH;
    }

    /** 지급했다고 적는다. 이미 썼거나 다른 계정·자리 줄이면 false */
    public boolean claim(String nonce, String account, String kind, long now) {
        for (int attempt = 0; attempt < 2; attempt++) {
            if (jdbc.update("UPDATE ad_views SET claimed_at = ? WHERE nonce = ? AND account_id = ? AND kind = ? AND claimed_at = 0",
                    now, nonce, account, kind) > 0) {
                return true;
            }
            if (find(nonce) != null) {
                return false;
            }
            try {
                Integer n = savepoint.execute(st -> jdbc.update("INSERT INTO ad_views (nonce, account_id, kind, created_at, "
                        + "ssv_at, claimed_at, tx) VALUES (?, ?, ?, ?, 0, ?, '')", nonce, account, kind, now, now));
                return n != null && n > 0;
            } catch (DuplicateKeyException e) {
                // 그사이 콜백이 줄을 만들었다: 한 번 더
            }
        }
        return false;
    }

    /** 이 시각(ms)보다 오래된 줄을 지운다. 지운 줄 수 */
    public int purgeBefore(long at) {
        return jdbc.update("DELETE FROM ad_views WHERE created_at < ?", at);
    }
}
