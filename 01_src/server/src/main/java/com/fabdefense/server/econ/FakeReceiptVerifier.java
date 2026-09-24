package com.fabdefense.server.econ;

/**
 * 가짜 결제의 영수증 (37 §3): "fake:&lt;product&gt;:&lt;무작위&gt;"이고 상품이 같으면 거래 id = 영수증 전체.
 * enabled가 거짓이면(출시 서버) 모든 영수증을 거절한다.
 */
public final class FakeReceiptVerifier implements ReceiptVerifier {
    private final boolean enabled;

    public FakeReceiptVerifier(boolean enabled) {
        this.enabled = enabled;
    }

    @Override
    public String verify(String product, String receipt) {
        if (!enabled) {
            return null;
        }
        String prefix = "fake:" + product + ":";
        if (!receipt.startsWith(prefix) || receipt.length() == prefix.length()) {
            return null;
        }
        return receipt;
    }
}
