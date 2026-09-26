# 구현사항 135 — 비주얼 8y: GPU·RAM 정면 v0.1
> 작성일: 2026-09-26
> 상위 문서: `73_비주얼_7t_의인화_유닛` §1·§2·§3 (유닛 생성·시트), `81_비주얼_7x_게이밍PC_정면` (같은 방법의 전례)
> 위치: `01_src/client/assets/sprites/units/unique/unit_gpu_sheet*.png`·`unit_ram_sheet*.png`, `tools/art/unit_chars.json`, `tools/art/unit_characters.json`, `tools/art/pixellab_assets.md`, `tests/view/test_art_assets.gd`
> 범위: 클라이언트 **8y단계**. 개발자: "GPU랑 램이 정면을 안바라보는데, 정면을 바라보게 하자"

---

## 1. 목표

- 유니크 유닛 **GPU**와 **RAM**을 정면에서 본 모습으로 다시 만든다.
  - 지금 GPU는 둥근 팬이 비스듬히 놓인 몸이라 얼굴이 옆을 향한다 (좌우 색 대칭 0.36).
  - 지금 RAM은 윗면(검은 머리)이 보이는 3/4 각도다 (0.62).
- 81과 같은 방법: 생성 `view`는 모든 유닛과 같은 `low top-down`, 설명에 정면을 뜻하는 말을 넣은 **후보 3개씩**을 만들어 확대해서 고른다. 고른 것만 공격 애니메이션 → `pack_unit_sheet.py` → 기록.
- 파일 이름·시트 형식(정지 48×48, 공격 144×96 5프레임)·코드 그대로. Sim 그대로.

## 2. 설명

- GPU: 카드 **앞면(팬 두 개가 나란히)이 몸 전체**, 두 팬 사이 가운데 얼굴이 정면을 본다, 좌우 대칭. 검정·빨강 색은 유지.
- RAM: 초록 기판 **앞면이 몸 전체**, 검은 칩이 앞면에 줄지어 있고 얼굴이 가운데, 위·옆면이 보이지 않게. 금색 접점(아래 끝)을 발 위에.
- 채택 문구를 `unit_chars.json`에 넣고, 옛 문구·버린 후보 id는 §3에 적는다.

## 3. 다시 만든 것

- **GPU 고름:** 후보 a `b143f388-d23d-4e78-9c1c-0c36688ea4a6` — 카드 앞면이 몸, 팬 두 개가 나란히 위, 그 아래 얼굴. 대칭 0.77. 공격 7프레임 → 5프레임, 정면 유지.
  - 버림: b `876833bd-41a4-4f1c-8252-3a1949186345` (0.79, 팬이 얼굴 위 이마처럼 작음), c `fdec74e6-e673-4168-ae4b-d06290e375ea` (0.96, 대칭은 가장 높지만 팬이 귀처럼 붙은 둥근 로봇 — GPU로 안 읽힘).
  - 옛 그림: `264d411a-aab1-46a8-97b0-50302d1f0a16` (0.36). 옛 설명 "graphics card buddy, a long black and red card body with two round fans, cute face, tiny arms and legs".
- **RAM 고름:** 2차 후보 d `6b27caee-c580-4ada-aa79-7276bcc9ac44` — 세로로 긴 초록 기판, 위 칩·가운데 얼굴·아래 금색 접점. 대칭 0.83. 메인보드(네모 초록 기판 + 안전모)와 헷갈리지 않는다.
  - 1차 버림: a `8b9763b3-45db-4dce-a6d4-4c6bc4f15f53` (RAM을 숫양으로 읽어 양 얼굴이 나옴), b `a39c6ccd-7839-414c-bf0d-6bf24fc4fab8` (0.81, 칩이 얼굴을 가림), c `5edad4d0-c827-4847-8051-6b4c567c3135` (0.62, 귀엽지만 네모 기판이라 메인보드와 비슷).
  - 2차 버림 (설명에 "tall narrow vertical", "not an animal"을 넣음): e `7ed1d21b-d7b5-4c9a-8063-665826d18609` (0.74, 오이 같은 둥근 막대), f `45751dc3-5ccf-437b-b0ef-d39bceeb5b42` (0.89, 라벨 + 접점이 SD카드처럼 보임).
  - 옛 그림: `9742821b-c463-46fd-b439-ee47b614adf5` (0.62). 옛 설명 "RAM stick buddy, a tall green memory stick body with black chips, cute face, tiny arms and legs".
- 판 위 캡처(`capture_match.gd --units=gpu,ram,cpu,ssd`)에서 둘 다 정면, 다른 유니크와 크기·결이 맞는다.

## 4. 테스트

- `test_art_assets.test_front_facing_units`: 게이밍 PC(81)·GPU·RAM 정지 그림 좌우 색 대칭 ≥ 0.7 (옛 GPU 0.36, RAM 0.62 → RED). 대칭은 정면을 일반적으로 재는 지표가 아니므로 (81 §4) 이 세 장에만 쓴다. 게이밍 PC 기준은 0.5 → 0.7로 같이 올린다 (지금 0.84).
- 기존 시트 검사(크기·발밑 여백·공격 프레임 잘림)는 그대로 통과해야 한다.
