package com.fabdefense.server.auth;

import static org.junit.jupiter.api.Assertions.*;

import com.fabdefense.server.econ.EconProperties;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.jdbc.autoconfigure.DataSourceProperties;
import org.springframework.boot.builder.SpringApplicationBuilder;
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
    @Autowired
    com.fabdefense.server.econ.IntegrityProperties integrity;

    @Test
    void prodTurnsOffFakesAndReadsEnv() {
        assertFalse(auth.fakeTokens());
        assertFalse(econ.fakeReceipts());
        assertEquals("jdbc:h2:mem:prod_profile;DB_CLOSE_DELAY=-1", ds.getUrl());
        assertEquals(List.of("web-1.apps.googleusercontent.com", "web-2.apps.googleusercontent.com"),
                auth.googleClientIds().stream().map(String::trim).toList());
        assertTrue(auth.appleClientIds().stream().allMatch(String::isBlank));
        // 244 §4-6: 애플 토큰 폐기 설정 (키 파일이 없어 꺼진 채로 뜬다)
        assertEquals("DSA4DYT4R4", auth.apple().teamId());
        assertEquals("H63J7UCGSY", auth.apple().keyId(), "Key ID는 비밀이 아니라 기본값");
        assertEquals("", auth.apple().keyFile(), "키 파일 경로는 기본값 없음 (환경 변수로만)");
        assertEquals(AppleTokens.APPLE_ORIGIN, auth.apple().baseUrl());
    }

    /** 215 §6-6: 운영 설정에서 가짜 영수증을 켜면 서버가 뜨지 않는다 */
    @Test
    void prodRefusesFakeReceipts() {
        Exception e = assertThrows(Exception.class, () -> new SpringApplicationBuilder(com.fabdefense.server.ServerApplication.class)
                .profiles("prod")
                .run("--DB_URL=jdbc:h2:mem:prod_fake;DB_CLOSE_DELAY=-1", "--DB_USER=sa", "--DB_PASSWORD=", "--server.port=0",
                        "--econ.fake-receipts=true")
                .close());
        Throwable t = e;
        while (t.getCause() != null && !(t instanceof IllegalStateException && t.getMessage().contains("fake-receipts"))) {
            t = t.getCause();
        }
        assertTrue(t.getMessage().contains("fake-receipts"), e.toString());
    }

    /** 289 §12: 운영 설정에서 가짜 로그인 토큰을 켜면 서버가 뜨지 않는다 */
    @Test
    void prodRefusesFakeTokens() {
        Exception e = assertThrows(Exception.class, () -> new SpringApplicationBuilder(com.fabdefense.server.ServerApplication.class)
                .profiles("prod")
                .run("--DB_URL=jdbc:h2:mem:prod_fake_tokens;DB_CLOSE_DELAY=-1", "--DB_USER=sa", "--DB_PASSWORD=",
                        "--server.port=0", "--auth.fake-tokens=true")
                .close());
        Throwable t = e;
        while (t.getCause() != null && !(t instanceof IllegalStateException && t.getMessage().contains("fake-tokens"))) {
            t = t.getCause();
        }
        assertTrue(t.getMessage().contains("fake-tokens"), e.toString());
        assertThrows(IllegalStateException.class, () -> com.fabdefense.server.econ.IntegrityConfig.checkFakeTokens(true, true));
        com.fabdefense.server.econ.IntegrityConfig.checkFakeTokens(false, true);
        com.fabdefense.server.econ.IntegrityConfig.checkFakeTokens(true, false);
        // 289 §1: prod에서 판 버전 검사를 끌 수 없다 (테스트 config/application.yml이 꺼도 application-prod.yml이 켠다)
        assertTrue(integrity.checkVersions());
        assertThrows(IllegalStateException.class, () -> com.fabdefense.server.econ.IntegrityConfig.checkVersions(true, false));
        com.fabdefense.server.econ.IntegrityConfig.checkVersions(false, false);
    }
}
