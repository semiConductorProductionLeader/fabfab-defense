package com.fabdefense.server.admin;

import com.fabdefense.server.game.Accounts;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.game.RoomCodes;
import jakarta.servlet.http.HttpServletRequest;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 운영자 계정 삭제 (구현사항 240 §2-3): 앱 밖(웹·메일) 삭제 요청 처리. 보호는 우편 관리자와 같다 (179 §3).
 * 판 중인 계정도 지운다 (판 보상만 저장되지 않는다).
 */
@RestController
@RequestMapping("/admin/accounts")
public class AdminAccountController {
    private static final Logger log = LoggerFactory.getLogger(AdminAccountController.class);

    private final Lobby lobby;
    private final byte[] token;

    public AdminAccountController(Lobby lobby, AdminProperties props) {
        this.lobby = lobby;
        this.token = props.token() == null ? new byte[0] : props.token().getBytes(StandardCharsets.UTF_8);
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Map<String, Object>> delete(HttpServletRequest req, @PathVariable String id) {
        ResponseEntity<Map<String, Object>> denied = AdminMailController.guard(token, req);
        if (denied != null) {
            return denied;
        }
        if (!validId(id)) {
            return ResponseEntity.badRequest().body(Map.of("error", "id"));
        }
        if (!lobby.deleteAccount(id)) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "no account"));
        }
        log.info("admin deleted account {}", id);
        return ResponseEntity.ok(Map.of("deleted", id));
    }

    /** 계정 id 모양: RoomCodes.CHARS 10자 */
    static boolean validId(String id) {
        if (id == null || id.length() != Accounts.ID_LENGTH) {
            return false;
        }
        for (int i = 0; i < id.length(); i++) {
            if (RoomCodes.CHARS.indexOf(id.charAt(i)) < 0) {
                return false;
            }
        }
        return true;
    }
}
