package com.fabdefense.server.auth;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.EconProperties;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.jdbc.autoconfigure.DataSourceProperties;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

/** 181 §6: 운영 설정은 DB를 환경 변수에서 받고, 가짜 토큰·가짜 결제를 끈다 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT, properties = {
        "DB_URL=jdbc:h2:mem:prod_profile;DB_CLOSE_DELAY=-1", "DB_USER=sa", "DB_PASSWORD=",
        "AUTH_GOOGLE_CLIENT_IDS=web-1.apps.googleusercontent.com, web-2.apps.googleusercontent.com"})
@ActiveProfiles("prod")
class ProdProfileTest {
    @Autowired
    AuthProperties auth;
    @Autowired
    EconProperties econ;
    @Autowired
    DataSourceProperties ds;

    @Test
    void prodTurnsOffFakesAndReadsEnv() {
        assertFalse(auth.fakeTokens());
        assertFalse(econ.fakeReceipts());
        assertEquals("jdbc:h2:mem:prod_profile;DB_CLOSE_DELAY=-1", ds.getUrl());
        assertEquals(List.of("web-1.apps.googleusercontent.com", "web-2.apps.googleusercontent.com"),
                auth.googleClientIds().stream().map(String::trim).toList());
        assertTrue(auth.appleClientIds().stream().allMatch(String::isBlank));
    }
}
