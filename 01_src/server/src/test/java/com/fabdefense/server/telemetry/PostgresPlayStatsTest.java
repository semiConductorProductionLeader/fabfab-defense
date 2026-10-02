package com.fabdefense.server.telemetry;

import io.zonky.test.db.postgres.embedded.EmbeddedPostgres;
import java.io.IOException;
import java.util.concurrent.atomic.AtomicInteger;
import javax.sql.DataSource;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;

/** 운영 DB와 같은 PostgreSQL에서 지표 계산 (262 §5) */
class PostgresPlayStatsTest extends PlayStatsTest {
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
        return PostgresPlayEventsTest.newDatabase(pg, "stats" + DB.incrementAndGet());
    }
}
