package com.fabdefense.server.econ;

/**
 * 광고 보상 지급 문 (구현사항 264 §7-4). Economy가 광고 보상(ad_reward·2배·광고 차례 새로 고침)을 주기 전에 check,
 * 준 뒤 같은 계정 잠금 안에서 claim. 광고 건너뛰기 보유자는 문을 보지 않는다. 구현은 ads.AdViewGate (SSV 기록).
 */
public interface AdGate {
    /** 지급해도 되면 null, 아니면 meta_result 실패 코드 (AD_UNVERIFIED·AD_PENDING·AD_USED). nonce는 없을 수 있다 (옛 앱) */
    String check(String account, String kind, String nonce);

    /** 지급한 뒤 이 nonce를 썼다고 적는다. 그사이 다른 요청이 먼저 썼으면 false (→ AD_USED, 지급 취소) */
    boolean claim(String account, String kind, String nonce);

    /** 문 없음 (서버 설정 전·테스트): 늘 지급 */
    AdGate OPEN = new AdGate() {
        @Override
        public String check(String account, String kind, String nonce) {
            return null;
        }

        @Override
        public boolean claim(String account, String kind, String nonce) {
            return true;
        }
    };
}
