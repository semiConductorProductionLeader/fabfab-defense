package com.fabdefense.server.ads;

import com.fabdefense.server.econ.AdGate;
import java.util.function.LongSupplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * SSV 기록을 보는 광고 지급 문 (구현사항 264 §7-4·§7-5).
 * <pre>
 *            nonce 없음      콜백 아직               콜백 있음   이미 씀
 * off        지급            지급 (적지 않음)         지급        지급
 * log        지급            지급 + 줄 적음           지급        AD_USED
 * enforce    AD_UNVERIFIED   AD_PENDING              지급        AD_USED
 * </pre>
 * 같은 nonce가 다른 계정·다른 자리 줄이면 (off 말고) AD_UNVERIFIED.
 */
public final class AdViewGate implements AdGate {
    private static final Logger log = LoggerFactory.getLogger(AdViewGate.class);

    private final AdsProperties.Mode mode;
    private final AdViewStore store;
    private final LongSupplier clock;

    public AdViewGate(AdsProperties.Mode mode, AdViewStore store, LongSupplier clock) {
        this.mode = mode;
        this.store = store;
        this.clock = clock;
    }

    public AdsProperties.Mode mode() {
        return mode;
    }

    @Override
    public String check(String account, String kind, String nonce) {
        if (mode == AdsProperties.Mode.OFF) {
            return null;
        }
        if (nonce == null) {
            return mode == AdsProperties.Mode.ENFORCE ? "AD_UNVERIFIED" : null;
        }
        AdViewStore.Row r = store.find(nonce);
        if (r == null) {
            return mode == AdsProperties.Mode.ENFORCE ? "AD_PENDING" : null;
        }
        if (!r.account().equals(account) || !r.kind().equals(kind)) {
            return "AD_UNVERIFIED";
        }
        if (r.claimedAt() > 0) {
            return "AD_USED";
        }
        if (r.ssvAt() == 0 && mode == AdsProperties.Mode.ENFORCE) {
            return "AD_PENDING";
        }
        return null;
    }

    @Override
    public boolean claim(String account, String kind, String nonce) {
        if (mode == AdsProperties.Mode.OFF || nonce == null) {
            return true;
        }
        AdViewStore.Row before = store.find(nonce);
        boolean ok = store.claim(nonce, account, kind, clock.getAsLong());
        if (ok && (before == null || before.ssvAt() == 0)) {
            // log 방식: 콜백 없이(또는 콜백보다 먼저) 지급한 수 — enforce로 바꿀지 볼 때 (264 §7-5)
            log.info("ad granted before SSV callback: kind={} account={}", kind, account);
        }
        return ok;
    }
}
