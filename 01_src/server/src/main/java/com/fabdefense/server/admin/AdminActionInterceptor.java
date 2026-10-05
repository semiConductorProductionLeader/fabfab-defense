package com.fabdefense.server.admin;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.util.Set;
import java.util.function.LongSupplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.HandlerMapping;

/**
 * 운영자 동작 기록 (구현사항 305 §3-2): /admin/**로 온 POST·PUT·PATCH·DELETE 중 토큰이 맞은 것을 처리한 뒤 한 줄 쓴다.
 * 이름·대상·요약은 컨트롤러가 AdminActions.note로 적은 것, 없으면 'METHOD 경로틀'. GET은 적지 않는다.
 * 토큰이 틀리거나 꺼진 요청은 표에 넣지 않고 WARN 한 줄. 표 쓰기가 실패해도 답은 그대로 (ERROR 로그만).
 */
public class AdminActionInterceptor implements HandlerInterceptor {
    private static final Logger log = LoggerFactory.getLogger(AdminActionInterceptor.class);
    static final Set<String> WRITES = Set.of("POST", "PUT", "PATCH", "DELETE");

    private final AdminActionLog store;
    private final AdminGuard guard;
    private final String node;
    private final String actor;
    private final LongSupplier nowMs;

    public AdminActionInterceptor(AdminActionLog store, AdminGuard guard, String node, LongSupplier nowMs) {
        this.store = store;
        this.guard = guard;
        this.node = node == null ? "" : node;
        this.actor = guard.fingerprint();
        this.nowMs = nowMs;
    }

    @Override
    public void afterCompletion(HttpServletRequest req, HttpServletResponse res, Object handler, Exception ex) {
        String method = req.getMethod();
        if (method == null || !WRITES.contains(method)) {
            return;
        }
        String path = req.getServletPath() + (req.getPathInfo() == null ? "" : req.getPathInfo());
        String via = guard.onAdminPort(req) ? "port" : "local";
        String ip = req.getRemoteAddr() == null ? "" : req.getRemoteAddr();
        if (!guard.authorized(req)) {
            log.warn("admin denied {} {} via {} ip {}", method, AdminActionLog.cut(path, 200), via, ip);
            return;
        }
        try {
            int status = res.getStatus();
            if (ex != null && status < 400) {
                status = 500; // 처리 중 예외 — 오류 디스패치가 500을 준다
            }
            String action = AdminActions.attr(req, AdminActions.ACTION);
            if (action == null) {
                Object pattern = req.getAttribute(HandlerMapping.BEST_MATCHING_PATTERN_ATTRIBUTE);
                action = method + " " + (pattern instanceof String p && p.startsWith("/admin") ? p : path);
            }
            String target = AdminActions.attr(req, AdminActions.TARGET);
            String detail = AdminActions.attr(req, AdminActions.DETAIL);
            store.write(new AdminActionLog.Row(0, nowMs.getAsLong(), node, actor, via, ip, method, path, action,
                    target, detail, status));
        } catch (RuntimeException e) {
            log.error("admin audit write failed: {} {} ({})", method, AdminActionLog.cut(path, 200), e.toString());
        }
    }
}
