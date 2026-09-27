package com.fabdefense.server.econ;

/**
 * 가짜 결제의 영수증 (37 §3): "fake:&lt;product&gt;:&lt;무작위&gt;"이고 상품이 같으면 거래 키 = 영수증 전체.
 * enabled가 거짓이면(출시 서버) 모든 영수증을 거절한다.
 */
public final class FakeReceiptVerifier implements ReceiptVerifier {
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
        if (!receipt.startsWith(prefix) || receipt.length() == prefix.length()) {
            return Verdict.INVALID;
        }
        return Verdict.ok(receipt);
    }
}
