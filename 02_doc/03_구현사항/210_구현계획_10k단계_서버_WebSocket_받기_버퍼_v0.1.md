# 구현 계획 210 — 10k 서버 WebSocket 받기 버퍼 v0.1
> 스펙: `209_서버_WebSocket_받기_버퍼_10k_v0.1.md`
> 브랜치: `feat/ws-buffer`

## 전역 제약
- 테스트 먼저. 서버 `./gradlew test --rerun -q`, 끝에서 끝 `e2e_coop.sh` (재접속 스냅샷 경로).
- 개발자 서버(8080)는 건드리지 않는다. 부하 테스트는 스크립트가 띄운 서버로.

## 과제
### 과제 1 — 조각 잇기 (`GameSocketHandler`)
- 테스트: 가짜 세션에 조각 3개(마지막만 `last`) → 로비가 JSON 하나를 받음. 1MB 넘게 모이면 세션이 1009로 닫히고 로비는 못 받음.
- `supportsPartialMessages()` true, 세션 속성에 `StringBuilder`, 마지막 조각에서 `readTree`.

### 과제 2 — 버퍼 64KB (`WsConfig`)
- 테스트: `ServerContainer.getDefaultMaxTextMessageBufferSize() == 64KB` (SpringBootTest), 1MB 넘는 실제 메시지 → 1009 닫힘. 기존 900KB 스냅샷 테스트가 그대로 통과.
- `RECEIVE_BUFFER_BYTES = 64 * 1024`로 컨테이너 설정.

### 과제 3 — 다시 재기
- `tools/load_test.sh relay --pairs 400,800 --turns 600`, 결과를 이 계획서 끝에 기록.

## 검토 초점
- 조각 사이에 연결이 닫히거나 다른 세션 조각이 섞이지 않는다 (세션별 버퍼).
- 한도 넘은 뒤 남은 조각이 와도 처리하지 않는다.
- 유니코드(한글·이모지) 메시지가 조각 경계에서 깨지지 않는다.
