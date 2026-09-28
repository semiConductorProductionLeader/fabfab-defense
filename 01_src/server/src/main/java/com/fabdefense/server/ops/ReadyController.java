package com.fabdefense.server.ops;

import com.fabdefense.server.game.Lobby;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 새 연결을 받을 수 있나 (구현사항 248 §4-4): 게이트웨이 /ws 묶음의 헬스 체크. 드레인 중이면 503.
 * /healthz(살아 있음)는 드레인과 무관하게 200 — 도커 헬스체크가 드레인으로 컨테이너를 나쁨으로 보지 않게.
 */
@RestController
public class ReadyController {
    private final Lobby lobby;

    public ReadyController(Lobby lobby) {
        this.lobby = lobby;
    }

    @GetMapping("/readyz")
    public ResponseEntity<String> ready() {
        if (lobby.draining()) {
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE).body("draining");
        }
        return ResponseEntity.ok("ready");
    }
}
