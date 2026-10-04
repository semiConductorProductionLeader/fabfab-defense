package com.fabdefense.server.appver;

import static org.junit.jupiter.api.Assertions.*;

import java.util.Map;
import javax.sql.DataSource;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;

/** 291 §4-2: app_settings 쓰기·덮어쓰기·지우기 (H2, PostgreSQL은 하위 클래스) */
class AppVersionStoreTest {
    static int db;

    DataSource newDataSource() {
        JdbcDataSource h2 = new JdbcDataSource();
        h2.setURL("jdbc:h2:mem:appverstore" + (++db) + ";DB_CLOSE_DELAY=-1");
        h2.setUser("sa");
        return h2;
    }

    @Test
    void writeOverwriteClear() {
        DataSource ds = newDataSource();
        AppVersionStore s = new AppVersionStore(ds);
        new AppVersionStore(ds); // 두 번 만들어도 된다
        assertTrue(s.readAll().isEmpty());
        s.write(Map.of("app.ios.min", "1.0.0", "app.ios.latest", ""), 10);
        assertEquals(new AppVersionStore.Row("1.0.0", 10), s.readAll().get("app.ios.min"));
        assertEquals("", s.readAll().get("app.ios.latest").val());
        s.write(Map.of("app.ios.min", "1.0.1"), 20);
        assertEquals(new AppVersionStore.Row("1.0.1", 20), s.readAll().get("app.ios.min"));
        assertEquals(2, s.readAll().size());
        s.clear();
        assertTrue(s.readAll().isEmpty());
    }
}
