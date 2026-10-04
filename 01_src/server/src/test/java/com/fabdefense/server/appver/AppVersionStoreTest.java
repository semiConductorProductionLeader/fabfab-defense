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
        s.write(Map.of("app.ios.latest", "1.0.2"), java.util.List.of("app.ios.min"), 30);
        assertEquals(new AppVersionStore.Row("1.0.2", 30), s.readAll().get("app.ios.latest"));
        assertNull(s.readAll().get("app.ios.min"), "지움");
        s.write(Map.of("app.ios.min", "1.0.0", "app.ios.latest", "1.0.3"), 40);
        assertEquals(new AppVersionStore.Row("1.0.0", 40), s.readAll().get("app.ios.min"), "같은 트랜잭션에 넣기·바꾸기");
        assertEquals(new AppVersionStore.Row("1.0.3", 40), s.readAll().get("app.ios.latest"));
        s.clear();
        assertTrue(s.readAll().isEmpty());
    }
}
