package com.fabdefense.server.econ;

import com.fabdefense.server.game.AccountStore;
import java.nio.file.Path;
import java.util.function.LongSupplier;
import java.util.random.RandomGenerator;
import java.util.SplittableRandom;

/** 테스트 도우미: 실제 클라이언트 데이터(../client/data)와 고정 씨앗 난수 */
public final class TestEcon {
    static final MetaData DATA = MetaData.load(Path.of("../client/data"));

    private TestEcon() {
    }

    static RandomGenerator rng() {
        return new SplittableRandom(7);
    }

    /** 로비 테스트용: 같은 스레드 실행기, 늘 이기는 가짜 재생, 걸린 시간 검사 없음 */
    public static Economy economy(AccountStore store, LongSupplier nowMs) {
        EconProperties p = props();
        return new Economy(store, DATA, rng(), nowMs,
                new FakeReplayVerifier(FakeReplayVerifier.result(MetaRules.OUTCOME_WIN, 30, 0, 0)),
                new FakeReceiptVerifier(true), Runnable::run,
                new EconProperties(p.dataDir(), p.godotBin(), p.clientDir(), p.verifyTimeoutMs(), p.verifyThreads(), 0,
                        p.resultTtlMs(), true, p.adDayOffsetMinutes(), p.verifyQueue(), p.maxVerifyPerAccount(),
                        p.maxOpenSolo()), audit(0, 0));
    }

    /** 뒤 재생 설정 (224 §4-4): 표본만 정하고, 일꾼은 끔 (테스트가 auditTick을 부른다) */
    static AuditProperties audit(double solo, double coop) {
        return new AuditProperties(solo, coop, 120000, 40, 0, 3, 500, 30000);
    }

    static EconProperties props() {
        return new EconProperties("../client/data", "godot", "../client", 120000, 2, 45, 10_800_000L, true, 540, 32, 2, 3);
    }
}
