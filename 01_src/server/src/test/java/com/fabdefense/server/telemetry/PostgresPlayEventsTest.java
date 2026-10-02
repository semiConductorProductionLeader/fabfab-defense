package com.fabdefense.server.telemetry;

import io.zonky.test.db.postgres.embedded.EmbeddedPostgres;
import java.io.IOException;
import java.sql.Connection;
import java.sql.SQLException;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;

/** 운영 DB와 같은 PostgreSQL에서 플레이 기록 테스트 전부 (262) */
class PostgresPlayEventsTest extends PlayEventsTest {
    private static final AtomicInteger DB = new AtomicInteger();
    private static EmbeddedPostgres pg;

    @BeforeAll
    static void startPostgres() throws IOException {
        pg = EmbeddedPostgres.start();
    }

    @AfterAll
    static void stopPostgres() throws IOException {
        pg.close();
    }

    @Override
    DataSource newDataSource() {
        return newDatabase(pg,"events" + DB.incrementAndGet());
    }

    static DataSource newDatabase(EmbeddedPostgres pg, String name) {
        try (Connection c = pg.getPostgresDatabase().getConnection()) {
            c.createStatement().execute("CREATE DATABASE " + name);
        } catch (SQLException e) {
            throw new IllegalStateException(e);
        }
        return pg.getDatabase("postgres", name);
    }
}
