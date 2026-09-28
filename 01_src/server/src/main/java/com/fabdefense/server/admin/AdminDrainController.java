package com.fabdefense.server.admin;

import com.fabdefense.server.game.ClusterProperties;
import com.fabdefense.server.game.Lobby;
import jakarta.servlet.http.HttpServletRequest;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 드레인 (구현사항 248 §4-5): POST 시작, GET 상태, DELETE 끝. 보호는 우편 관리자와 같다 (179 §3: 토큰 + 루프백).
 * 롤링 배포(rollout.sh)가 노드 안에서 부른다.
 */
@RestController
@RequestMapping("/admin/drain")
public class AdminDrainController {
    private final Lobby lobby;
    private final byte[] token;
    private final long resultWindowMs;

    public AdminDrainController(Lobby lobby, AdminProperties props, ClusterProperties cluster) {
        this.lobby = lobby;
        this.token = props.token() == null ? new byte[0] : props.token().getBytes(StandardCharsets.UTF_8);
        this.resultWindowMs = cluster.drainResultWindowMs();
    }

    @PostMapping
    public ResponseEntity<Map<String, Object>> start(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = AdminMailController.guard(token, req);
        return denied != null ? denied : ResponseEntity.ok(body(lobby.startDrain(resultWindowMs)));
    }

    @GetMapping
    public ResponseEntity<Map<String, Object>> status(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = AdminMailController.guard(token, req);
        return denied != null ? denied : ResponseEntity.ok(body(lobby.drainStatus(resultWindowMs)));
    }

    @DeleteMapping
    public ResponseEntity<Map<String, Object>> stop(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = AdminMailController.guard(token, req);
        return denied != null ? denied : ResponseEntity.ok(body(lobby.stopDrain(resultWindowMs)));
    }

    static Map<String, Object> body(Lobby.DrainStatus s) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("node", s.node() == null ? "" : s.node());
        m.put("draining", s.draining());
        m.put("matches", s.matches());
        m.put("open_results", s.openResults());
        m.put("rooms", s.rooms());
        m.put("waiting", s.waiting());
        m.put("clients", s.clients());
        return m;
    }
}
