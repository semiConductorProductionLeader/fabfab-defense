package com.fabdefense.server.econ;

/**
 * 영수증 앞머리로 검증기를 고른다 (구현사항 215 §6-1): fake: → 가짜(개발만), apple: → 애플 JWS, google: → 구글 Publisher API.
 * 모르는 앞머리·표에 없는 상품은 INVALID.
 */
public final class StoreReceiptVerifier implements ReceiptVerifier {
    private final ReceiptVerifier fake;
    private final ReceiptVerifier apple;
    private final ReceiptVerifier google;
    private final StoreCatalog catalog;

    public StoreReceiptVerifier(ReceiptVerifier fake, ReceiptVerifier apple, ReceiptVerifier google,
            StoreCatalog catalog) {
        this.fake = fake;
        this.apple = apple;
        this.google = google;
        this.catalog = catalog;
    }

    @Override
    public Verdict verify(String product, String receipt) {
        if (catalog.entry(product) == null) {
            return Verdict.INVALID;
        }
        if (receipt.startsWith("fake:")) {
            return fake.verify(product, receipt);
        }
        if (receipt.startsWith(AppleReceiptVerifier.PREFIX)) {
            return apple.verify(product, receipt);
        }
        if (receipt.startsWith(GoogleReceiptVerifier.PREFIX)) {
            return google.verify(product, receipt);
        }
        return Verdict.INVALID;
    }

    @Override
    public String knownTxKey(String receipt) {
        if (receipt.startsWith("fake:")) {
            return fake.knownTxKey(receipt);
        }
        if (receipt.startsWith(GoogleReceiptVerifier.PREFIX)) {
            return google.knownTxKey(receipt);
        }
        return null; // 애플: 거래 id는 서명을 확인한 JWS 안에 있다
    }
}
