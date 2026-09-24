package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.List;

/** 테스트용 재생: 정한 결과를 돌려주고 받은 녹화를 모은다 */
final class FakeReplayVerifier implements ReplayVerifier {
    final List<String> seen = new ArrayList<>();
    Result next;
    Exception fail;

    FakeReplayVerifier(Result next) {
        this.next = next;
    }

    static Result result(int outcome, long wave, long fastKills, long dataHash) {
        return new Result(outcome, wave, fastKills, dataHash, 0, 0);
    }

    @Override
    public Result verify(String recordingJson) throws Exception {
        seen.add(recordingJson);
        if (fail != null) {
            throw fail;
        }
        return next;
    }
}
