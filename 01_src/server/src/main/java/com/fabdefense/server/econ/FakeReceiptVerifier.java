package com.fabdefense.server.econ;

/**
 * 가짜 결제의 영수증 (37 §3): "fake:&lt;product&gt;:&lt;무작위&gt;"이고 상품이 같으면 거래 키 = 영수증 전체.
 * enabled가 거짓이면(출시 서버) 모든 영수증을 거절한다.
 */
public final class FakeReceiptVerifier implements ReceiptVerifier {
    static final int MAX_LENGTH = 200;
    private final boolean enabled;

    public FakeReceiptVerifier(boolean enabled) {
        this.enabled = enabled;
    }

    public boolean enabled() {
        return enabled;
    }

    @Override
    public Verdict verify(String product, String receipt) {
        if (!enabled) {
            return Verdict.INVALID;
        }
        String prefix = "fake:" + product + ":";
        // 거래 키 = 영수증 전체라 purchases.receipt 열(200자)에 들어가야 한다 (최종 리뷰 M4)
        if (!receipt.startsWith(prefix) || receipt.length() == prefix.length() || receipt.length() > MAX_LENGTH) {
            return Verdict.INVALID;
        }
        return Verdict.ok(receipt, "fake");
    }

    @Override
    public String knownTxKey(String receipt) {
        return enabled && receipt.startsWith("fake:") && receipt.length() <= MAX_LENGTH ? receipt : null;
    }
}
