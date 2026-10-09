package com.fabdefense.server.admin;

import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.game.AccountStore;
import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.LongSupplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 운영자 우편 (구현사항 179 §3): POST 보내기, DELETE 지우기, PATCH 기한 바꾸기 (바뀜 2), GET {id}·PUT {id} 한 통 보기·고치기
 * (바뀜 3), GET 최근 100통.
 * 보호는 AdminGuard (258 §3-2): 토큰 설정이 비면 404, 루프백 또는 관리 포트 + X-Admin-Token (틀리면 403).
 */
@RestController
@RequestMapping("/admin/mail")
public class AdminMailController {
    public static final String HEADER = AdminGuard.HEADER;
    static final int LIST_LIMIT = 100;
    private static final Logger log = LoggerFactory.getLogger(AdminMailController.class);

    private final AccountStore store;
    private final MetaData data;
    private final AdminGuard guard;
    private final LongSupplier nowMs;

    @Autowired
    public AdminMailController(AccountStore store, MetaData data, AdminProperties props) {
        this(store, data, props, System::currentTimeMillis);
    }

    AdminMailController(AccountStore store, MetaData data, AdminProperties props, LongSupplier nowMs) {
        this.store = store;
        this.data = data;
        this.guard = new AdminGuard(props);
        this.nowMs = nowMs;
    }

    /** 몸은 검사를 통과한 뒤에 이 크기까지만 읽는다 (최종 리뷰 I-1: @RequestBody는 검사 전에 전부 읽는다) */
    public static final int MAX_BODY_BYTES = 64 * 1024;

    @PostMapping
    public ResponseEntity<Map<String, Object>> send(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        AdminActions.note(req, "mail.send", "", "");
        String body;
        try {
            body = readCapped(req);
        } catch (IOException e) {
            return ResponseEntity.badRequest().body(Map.of("error", "body"));
        }
        if (body == null) {
            return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE).body(Map.of("error", "body too large"));
        }
        MailAdmin.Mail m;
        try {
            m = MailAdmin.parse(body, data, id -> store.secretHash(id) != null);
        } catch (MailAdmin.Invalid e) {
            return ResponseEntity.badRequest().body(Map.of("error", e.getMessage()));
        }
        AdminActions.note(req, "mail.send", m.target() == null ? "all" : m.target(),
                "title=" + AdminActions.ko(m.title()) + ", items=" + AdminActions.items(m.items()) + ", days=" + m.days());
        long at = nowMs.getAsLong() / 1000;
        long expires = m.days() == 0 ? 0 : at + m.days() * 86400;
        long id = store.addMail(m.target(), m.title(), m.body(), m.items(), at, expires);
        log.info("admin mail m{} sent to {}", id, m.target() == null ? "*" : m.target());
        return ResponseEntity.ok(Map.of("id", "m" + id));
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Map<String, Object>> delete(HttpServletRequest req, @PathVariable String id) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        AdminActions.note(req, "mail.delete", id, "");
        Long n = mailId(id);
        if (n == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "id"));
        }
        if (!store.deleteMail(n)) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "no such mail"));
        }
        log.info("admin mail m{} deleted", n);
        return ResponseEntity.ok(Map.of("deleted", "m" + n));
    }

    /** 한 통 전체 (고치기 칸을 채운다, 179 §3 바뀜 3) */
    @GetMapping("/{id}")
    public ResponseEntity<Map<String, Object>> one(HttpServletRequest req, @PathVariable String id) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        Long n = mailId(id);
        if (n == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "id"));
        }
        AccountStore.StoredMail sm = store.findMail(n);
        if (sm == null) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "no such mail"));
        }
        Map<String, Object> m = row(sm);
        m.put("body", sm.body());
        return ResponseEntity.ok(m);
    }

    /**
     * 고치기 {title, body, items} (179 §3 바뀜 3): 보내기와 같은 검사. 받는 사람·보낸 때·기한은 그대로 (기한은 PATCH).
     * 이미 받은 사람은 고친 것을 다시 받지 않는다 (받기 기록은 우편 id). 이미 지난 우편은 404 (PATCH와 같은 까닭).
     */
    @PutMapping("/{id}")
    public ResponseEntity<Map<String, Object>> edit(HttpServletRequest req, @PathVariable String id) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        AdminActions.note(req, "mail.edit", id, "");
        Long n = mailId(id);
        if (n == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "id"));
        }
        MailAdmin.Content c;
        try {
            String body = readCapped(req);
            if (body == null) {
                return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE).body(Map.of("error", "body too large"));
            }
            c = MailAdmin.parseContent(body, data);
        } catch (IOException e) {
            return ResponseEntity.badRequest().body(Map.of("error", "body"));
        } catch (MailAdmin.Invalid e) {
            return ResponseEntity.badRequest().body(Map.of("error", e.getMessage()));
        }
        AdminActions.note(req, "mail.edit", "m" + n,
                "title=" + AdminActions.ko(c.title()) + ", items=" + AdminActions.items(c.items()));
        if (!store.updateMailContent(n, c.title(), c.body(), c.items(), nowMs.getAsLong() / 1000)) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "no such mail or already expired"));
        }
        log.info("admin mail m{} edited", n);
        return ResponseEntity.ok(Map.of("id", "m" + n));
    }

    /** "m12" 또는 "12" → 12, 틀리면 null */
    private static Long mailId(String id) {
        try {
            return Long.parseLong(id.startsWith("m") ? id.substring(1) : id);
        } catch (NumberFormatException e) {
            return null;
        }
    }

    private static Map<String, Object> row(AccountStore.StoredMail sm) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", "m" + sm.id());
        m.put("to", sm.target() == null ? "*" : sm.target());
        m.put("title", sm.title());
        m.put("items", sm.items());
        m.put("at", sm.at());
        m.put("expires", sm.expires());
        return m;
    }

    /**
     * 기한 바꾸기 {days}: 지금부터 days일 뒤 (0 = 기한 없음). 이미 지난 우편은 404 — 지난 우편의 받기 기록은
     * 지워지므로 다시 살리면 두 번 받을 수 있다 (179 §3 바뀜 2). 그때는 새로 보낸다.
     */
    @PatchMapping("/{id}")
    public ResponseEntity<Map<String, Object>> expires(HttpServletRequest req, @PathVariable String id) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        AdminActions.note(req, "mail.expires", id, "");
        Long n = mailId(id);
        if (n == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "id"));
        }
        long days;
        try {
            String body = readCapped(req);
            if (body == null) {
                return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE).body(Map.of("error", "body too large"));
            }
            days = MailAdmin.parseDays(body);
        } catch (IOException e) {
            return ResponseEntity.badRequest().body(Map.of("error", "body"));
        } catch (MailAdmin.Invalid e) {
            return ResponseEntity.badRequest().body(Map.of("error", e.getMessage()));
        }
        AdminActions.note(req, "mail.expires", "m" + n, "days=" + days);
        long now = nowMs.getAsLong() / 1000;
        long expires = days == 0 ? 0 : now + days * 86400;
        if (!store.updateMailExpires(n, expires, now)) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "no such mail or already expired"));
        }
        log.info("admin mail m{} expires → {}", n, expires);
        return ResponseEntity.ok(Map.of("id", "m" + n, "expires", expires));
    }

    @GetMapping
    public ResponseEntity<Map<String, Object>> list(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        List<Map<String, Object>> out = store.recentMails(LIST_LIMIT).stream().map(AdminMailController::row).toList();
        return ResponseEntity.ok(Map.of("mails", out));
    }

    /** 너무 크면 null */
    private static String readCapped(HttpServletRequest req) throws IOException {
        if (req.getContentLengthLong() > MAX_BODY_BYTES) {
            return null;
        }
        try (InputStream in = req.getInputStream()) {
            byte[] b = in.readNBytes(MAX_BODY_BYTES + 1);
            return b.length > MAX_BODY_BYTES ? null : new String(b, StandardCharsets.UTF_8);
        }
    }
}
