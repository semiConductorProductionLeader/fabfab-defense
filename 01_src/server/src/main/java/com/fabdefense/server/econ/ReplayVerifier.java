package com.fabdefense.server.econ;

import java.nio.file.Path;
import java.util.List;

/** 녹화를 처음부터 다시 돌린 결과 (37 §5). 실제는 GodotReplayVerifier, 테스트는 가짜. */
public interface ReplayVerifier {
    /** units = 자리별 쓴 유닛 id (213 §3). 옛 검증기 결과면 빈 목록 */
    record Result(int outcome, long wave, long fastBossKills, long dataHash, long finalHash, long turns,
            List<List<String>> units) {
        public Result(int outcome, long wave, long fastBossKills, long dataHash, long finalHash, long turns) {
            this(outcome, wave, fastBossKills, dataHash, finalHash, turns, List.of());
        }

        /** 자리의 쓴 유닛 (없으면 빈 목록) */
        public List<String> unitsOf(int seat) {
            return seat >= 0 && seat < units.size() ? units.get(seat) : List.of();
        }
    }

    /** recordingJson = 서버가 만든 녹화 JSON. 실패(프로세스 오류·제한 시간·형식 오류)는 예외 */
    Result verify(String recordingJson) throws Exception;

    /**
     * 다른 데이터 버전으로 재생 (329 §3-3): dataDir = 그 버전 9파일 폴더, null이면 클라이언트 사본 데이터.
     * 폴더를 받지 못하는 검증기는 예외 (엉뚱한 데이터로 재생하지 않게)
     */
    default Result verify(String recordingJson, Path dataDir) throws Exception {
        if (dataDir != null) {
            throw new UnsupportedOperationException("data dir replay not supported");
        }
        return verify(recordingJson);
    }
}
