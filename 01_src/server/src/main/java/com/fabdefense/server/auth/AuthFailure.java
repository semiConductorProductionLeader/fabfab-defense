package com.fabdefense.server.auth;

/** 로그인 연결 실패 (181 §4). code는 auth_result의 code */
public final class AuthFailure extends Exception {
    private final String code;
    /** LINKED_ELSEWHERE의 계정 바꾸기 표, 아니면 null */
    private final String ticket;

    public AuthFailure(String code) {
        this(code, null);
    }

    public AuthFailure(String code, String ticket) {
        super(code, null, false, false);
        this.code = code;
        this.ticket = ticket;
    }

    public String ticket() {
        return ticket;
    }

    public String code() {
        return code;
    }
}
