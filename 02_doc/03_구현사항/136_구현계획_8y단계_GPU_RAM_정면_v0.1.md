# 구현계획 136 — 8y단계: GPU·RAM 정면 v0.1
> 작성일: 2026-09-26
> 스펙: `135_비주얼_8y_GPU_RAM_정면` (전례 81·82) · 브랜치 `feat/gpu-ram-front-8y`

---

## 작업

1. [x] 테스트 먼저: `test_gaming_pc_faces_front` → `test_front_facing_units` (게이밍 PC·GPU·RAM, 기준 0.7). RED: GPU 0.36, RAM 0.62.
2. [x] 후보 GPU 3·RAM 3 생성 → GPU a 고름. RAM은 셋 다 탈락 → 설명을 바꿔 3개 더 → d 고름.
3. [x] `unit_chars.json` 설명 교체 → `gen_units.py gpu=<id>`·`ram=<id>` (공격·시트·기록). GREEN.
4. [x] 판 위 캡처, 전체 테스트.
5. [x] 새 리뷰어 → 고침 → 병합.

## 판단 (확인 없이 정함)

- **대칭 기준 0.5 → 0.7로 올리고 세 장에 같이 적용:** 옛 RAM이 0.62라 0.5로는 RED가 안 된다. 게이밍 PC(0.84)도 통과. 대칭은 정면 일반 지표가 아님은 81과 같다.
- **후보 고르기는 대칭 수치보다 "그 부품으로 읽히는가"가 먼저:** GPU c(0.96)·RAM f(0.89)는 수치가 가장 높았지만 각각 로봇·SD카드처럼 보여 버렸다.
- **RAM 2차 생성:** 1차에서 "RAM"을 숫양으로 읽은 후보가 나와 "not an animal", "tall narrow vertical"을 넣었다.
- 생성 스크립트는 스크래치패드 임시 파일 (저장소에 넣지 않음). 다운로드는 `pack_unit_sheet.py`처럼 curl (urllib는 403).

## 최종 리뷰

- 새 리뷰어(opus): Critical 없음. 둘 다 정면이고 GPU·RAM으로 읽힘, 발밑 1px·외곽선 형제와 같음, 기록 id 일치, 대칭 값 재계산 일치.
- **I1 고침:** GPU 얼굴이 거의 안 보임 → 원인은 눈 반짝임 칸이 투명으로 빠진 것. `test_gpu_has_no_holes` RED(정지 8, 공격 0·4) → 채움 → GREEN.
- **I2 고침:** RAM 공격 4번째 칸 오른쪽 끝에 떨어진 점 → `test_ram_attack_not_clipped_sideways` RED → 지움 → GREEN.
- M4·M5 고침(문서): 스펙 §2 GPU 얼굴 위치, RAM 칩 개수.
- 미룬 Minor: M3 GPU 정지 그림이 형제보다 넓고 무거움 (46px, 불투명 1434칸 — 판에서 조금 커 보이지만 어색하지 않음).
- 전체 1172 통과.
