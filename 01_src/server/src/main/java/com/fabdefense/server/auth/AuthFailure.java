package com.fabdefense.server.auth;

/** 로그인 연결 실패 (181 §4). code는 auth_result의 code */
public final class AuthFailure extends Exception {
    private final String code;

    public AuthFailure(String code) {
        super(code, null, false, false);
        this.code = code;
    }

    public String code() {
        return code;
    }
}
