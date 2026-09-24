package com.fabdefense.server.econ;

/** 결제 영수증 확인 (37 §3). 실제 스토어 검증기는 결제 SDK 단계에서 붙인다. */
public interface ReceiptVerifier {
    /** 맞는 영수증이면 거래 id, 아니면 null */
    String verify(String product, String receipt);
}
