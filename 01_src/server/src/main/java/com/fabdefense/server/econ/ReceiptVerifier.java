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

    record Verdict(Status status, String txKey) {
        public static Verdict ok(String txKey) {
            return new Verdict(Status.OK, txKey);
        }

        public static final Verdict INVALID = new Verdict(Status.INVALID, null);
        public static final Verdict UNAVAILABLE = new Verdict(Status.UNAVAILABLE, null);
    }

    Verdict verify(String product, String receipt);
}
