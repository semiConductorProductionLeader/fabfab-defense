package com.fabdefense.server.store;

import com.fabdefense.server.game.AccountStore;
import java.util.List;
import javax.sql.DataSource;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;

/** AccountStore의 DB 구현 (구현사항 29 §3). SQL은 H2·PostgreSQL 공통 문법만. */
public final class JdbcAccountStore implements AccountStore {
    private final JdbcTemplate jdbc;

    public JdbcAccountStore(DataSource ds) {
        this.jdbc = new JdbcTemplate(ds);
        jdbc.execute("CREATE TABLE IF NOT EXISTS accounts ("
                + "id VARCHAR(16) PRIMARY KEY, secret_hash VARCHAR(64) NOT NULL, created_at BIGINT NOT NULL)");
        jdbc.execute("CREATE TABLE IF NOT EXISTS profiles ("
                + "account_id VARCHAR(16) PRIMARY KEY, rev BIGINT NOT NULL, data VARCHAR(100000) NOT NULL, "
                + "updated_at BIGINT NOT NULL)");
        jdbc.execute("CREATE TABLE IF NOT EXISTS match_leaves ("
                + "account_id VARCHAR(16) NOT NULL, left_at BIGINT NOT NULL)");
        jdbc.execute("CREATE INDEX IF NOT EXISTS match_leaves_account ON match_leaves (account_id, left_at)");
        jdbc.execute("CREATE TABLE IF NOT EXISTS purchases ("
                + "receipt VARCHAR(200) PRIMARY KEY, account_id VARCHAR(16) NOT NULL, product VARCHAR(64) NOT NULL, "
                + "at BIGINT NOT NULL)");
    }

    @Override
    public boolean createAccount(String id, String secretHash, long now) {
        try {
            jdbc.update("INSERT INTO accounts (id, secret_hash, created_at) VALUES (?, ?, ?)", id, secretHash, now);
            return true;
        } catch (DuplicateKeyException e) {
            return false;
        }
    }

    @Override
    public String secretHash(String id) {
        List<String> rows = jdbc.queryForList("SELECT secret_hash FROM accounts WHERE id = ?", String.class, id);
        return rows.isEmpty() ? null : rows.get(0);
    }

    @Override
    public StoredProfile loadProfile(String id) {
        List<StoredProfile> rows = jdbc.query("SELECT rev, data FROM profiles WHERE account_id = ?",
                (rs, n) -> new StoredProfile(rs.getLong(1), rs.getString(2)), id);
        return rows.isEmpty() ? null : rows.get(0);
    }

    @Override
    public boolean putProfile(String id, long rev, String data, long now) {
        if (update(id, rev, data, now)) {
            return true;
        }
        try {
            jdbc.update("INSERT INTO profiles (account_id, rev, data, updated_at) VALUES (?, ?, ?, ?)",
                    id, rev, data, now);
            return true;
        } catch (DuplicateKeyException e) {
            // 줄이 이미 있다(동시에 처음 저장했거나 원래 있었다) → 조건부 UPDATE로 다시 판정
            return update(id, rev, data, now);
        }
    }

    private boolean update(String id, long rev, String data, long now) {
        return jdbc.update("UPDATE profiles SET rev = ?, data = ?, updated_at = ? WHERE account_id = ? AND rev < ?",
                rev, data, now, id, rev) > 0;
    }

    @Override
    public void addLeave(String id, long at) {
        jdbc.update("INSERT INTO match_leaves (account_id, left_at) VALUES (?, ?)", id, at);
    }

    @Override
    public List<Long> leavesSince(String id, long since) {
        return jdbc.queryForList("SELECT left_at FROM match_leaves WHERE account_id = ? AND left_at >= ? ORDER BY left_at",
                Long.class, id, since);
    }

    @Override
    public void deleteLeavesBefore(String id, long before) {
        jdbc.update("DELETE FROM match_leaves WHERE account_id = ? AND left_at < ?", id, before);
    }

    @Override
    public boolean addPurchase(String receipt, String accountId, String product, long at) {
        try {
            jdbc.update("INSERT INTO purchases (receipt, account_id, product, at) VALUES (?, ?, ?, ?)",
                    receipt, accountId, product, at);
            return true;
        } catch (DuplicateKeyException e) {
            return false;
        }
    }

    @Override
    public String purchaseAccount(String receipt) {
        List<String> rows = jdbc.queryForList("SELECT account_id FROM purchases WHERE receipt = ?", String.class,
                receipt);
        return rows.isEmpty() ? null : rows.get(0);
    }
}
