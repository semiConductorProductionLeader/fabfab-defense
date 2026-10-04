package com.fabdefense.server.econ;

/**
 * 결제 영수증 확인 (37 §3, 215 §6-2). 영수증 앞머리: fake: / apple: / google:
 */
public interface ReceiptVerifier {
    enum Status {
        /** 맞는 결제. txKey가 중복 막기의 기준 */
        OK,
        /** 틀린 영수증 (기기는 거래를 끝내지 않는다) */
        INVALID,
        /** 스토어 확인 서버에 닿지 않음 → VERIFY_UNAVAILABLE (다음에 다시) */
        UNAVAILABLE
    }

    /**
     * 확인 결과. env = 결제 환경 (289 §5: production·sandbox·google·google_test·google_promo·fake, 모르면 null).
     * 구글만: storeId·token(구매 토큰 원문)·acknowledged — 서버 확인(acknowledge, 289 §7)에 쓴다. 메모리뿐 (저장하지 않는다)
     */
    record Verdict(Status status, String txKey, String env, String storeId, String token, boolean acknowledged) {
        public Verdict(Status status, String txKey) {
            this(status, txKey, null, null, null, false);
        }

        public static Verdict ok(String txKey) {
            return new Verdict(Status.OK, txKey);
        }

        public static Verdict ok(String txKey, String env) {
            return new Verdict(Status.OK, txKey, env, null, null, false);
        }

        /** 샌드박스·구글 테스트 결제 (289 §5 하루 상한) */
        public boolean sandbox() {
            return env != null && SANDBOX_ENVS.contains(env);
        }

        public static final Verdict INVALID = new Verdict(Status.INVALID, null);
        public static final Verdict UNAVAILABLE = new Verdict(Status.UNAVAILABLE, null);
    }

    Verdict verify(String product, String receipt);

    /**
     * 289 §8: 스토어에 묻지 않고 영수증 글만으로 아는 거래 키 (구글: "google:"+sha256(토큰), 가짜: 영수증 전체). 모르면 null.
     * 이미 적힌 거래면 확인 없이 dup·RECEIPT_USED로 답한다 (지급 없음) — 다시 보냄을 결제 횟수에 세지 않는다
     */
    default String knownTxKey(String receipt) {
        return null;
    }

    /** 하루 상한을 세는 결제 환경 (289 §5) */
    java.util.List<String> SANDBOX_ENVS = java.util.List.of("sandbox", "google_test");
}
