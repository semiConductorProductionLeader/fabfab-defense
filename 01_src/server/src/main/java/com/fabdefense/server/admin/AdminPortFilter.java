package com.fabdefense.server.admin;

import jakarta.servlet.DispatcherType;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * 관리 포트는 /admin/**만 (구현사항 258 §3-3): 관리 포트로 온 요청 중 경로가 /admin·/admin/…가 아니면 404 (몸 없음).
 * 경로는 서블릿이 정리한 경로로 본다 (원문 URI의 .. 등에 걸리지 않게). 기본 포트(8080)는 건드리지 않는다.
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE)
public class AdminPortFilter extends OncePerRequestFilter {
    private final AdminGuard guard;

    public AdminPortFilter(AdminProperties props) {
        this.guard = new AdminGuard(props);
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        if (guard.onAdminPort(req) && !adminPath(req)) {
            // 오류 디스패치(/error)는 원래 상태(405·400·500 등)를 두고 몸만 비운다 — 관리 요청의 답을 404로 덮지 않게 (최종 리뷰)
            if (req.getDispatcherType() != DispatcherType.ERROR) {
                res.setStatus(HttpServletResponse.SC_NOT_FOUND);
            }
            return;
        }
        chain.doFilter(req, res);
    }

    /** 오류 디스패치(/error)도 거친다 — 관리 포트에서 /error 몸을 보이지 않게 (상태는 그대로) */
    @Override
    protected boolean shouldNotFilterErrorDispatch() {
        return false;
    }

    static boolean adminPath(HttpServletRequest req) {
        String p = req.getServletPath() + (req.getPathInfo() == null ? "" : req.getPathInfo());
        return p.equals("/admin") || p.startsWith("/admin/");
    }
}
