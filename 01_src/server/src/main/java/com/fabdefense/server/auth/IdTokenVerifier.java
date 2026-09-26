package com.fabdefense.server.auth;

/** 구글·애플 ID 토큰 검사 (181 §2). 네트워크(공개 키)를 쓸 수 있어 잠금 밖에서 부른다 */
public interface IdTokenVerifier {
    /** 검사를 통과한 토큰. nonce는 토큰에 없으면 null */
    record Verified(String provider, String subject, String nonce) {
    }

    /** 실패: PROVIDER_OFF (그 제공자 설정 없음), BAD_TOKEN */
    Verified verify(String provider, String idToken) throws AuthFailure;
}
