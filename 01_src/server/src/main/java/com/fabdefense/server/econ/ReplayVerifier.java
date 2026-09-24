package com.fabdefense.server.econ;

/** 녹화를 처음부터 다시 돌린 결과 (37 §5). 실제는 GodotReplayVerifier, 테스트는 가짜. */
public interface ReplayVerifier {
    record Result(int outcome, long wave, long fastBossKills, long dataHash, long finalHash, long turns) {
    }

    /** recordingJson = 서버가 만든 녹화 JSON. 실패(프로세스 오류·제한 시간·형식 오류)는 예외 */
    Result verify(String recordingJson) throws Exception;
}
