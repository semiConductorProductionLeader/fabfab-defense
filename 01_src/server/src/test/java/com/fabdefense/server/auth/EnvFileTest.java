package com.fabdefense.server.auth;

import static org.junit.jupiter.api.Assertions.*;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

/** 187 §4: 서버 폴더의 .env(KEY=VALUE)를 환경 변수처럼 읽는다. 파일 자리는 ENV_FILE로 바꾼다 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT, properties = {
        "ENV_FILE=build/env-file-test/.env", "spring.datasource.url=jdbc:h2:mem:env_file;DB_CLOSE_DELAY=-1"})
class EnvFileTest {
    static {
        try {
            Path p = Path.of("build/env-file-test/.env");
            Files.createDirectories(p.getParent());
            Files.writeString(p, "# 주석\nAUTH_GOOGLE_CLIENT_IDS=from-env-file.apps.googleusercontent.com\n");
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    @Autowired
    AuthProperties auth;

    @Test
    void readsKeysFromEnvFile() {
        assertEquals(List.of("from-env-file.apps.googleusercontent.com"), auth.googleClientIds());
    }
}
