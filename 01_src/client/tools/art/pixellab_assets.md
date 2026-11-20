# PixelLab 에셋 기록 (구현사항 31 §7)

다시 만들거나 고칠 때 PixelLab에서 찾는 id. 토큰은 `~/.claude.json`의 pixellab MCP 설정에서 `pixellab.py`가 읽는다 (저장소에 넣지 않는다).

## 도구

| 파일 | 하는 일 |
|------|---------|
| `pixellab.py` | PixelLab MCP(HTTP) 호출. `pixellab.py <tool> '<json>'`, `pixellab.py --schema <tool>` |
| `gen_enemies.py <id>[=<character_id>] ...` | `enemy_chars.json` 설명으로 적 캐릭터 생성 → 걷기 → 시트 → `characters.json` (35 §2) |
| `pack_enemy_sheet.py <id> <character_id>` | 캐릭터 걷기 4방향 → `assets/sprites/enemies/enemy_<id>_walk.png` |
| `gen_images.py [이름 일부...]` | `images.json`의 타일·아이콘·연출 첫 프레임 생성 (결과 id → `generated.json`) |
| `pack_ui_skin.py <원본> <결과> [축소]` | `create_ui_asset` 패널 → 9분할 UI 스킨 (배경 지움·여백 측정·가운데 평탄화, 39 §2-2). 생성 인자는 `ui_skin.json` |
| `pack_fx_sheet.py <name> <job_id> <n>` | `animate_image` 결과 n장 → `assets/sprites/fx/<name>.png` |

## 10u 최종 보스 오버로드 (2026-09-28, 230 §5, 캔버스 80)

| 적 | character_id |
|----|--------------|
| boss_overlord | `ed8c0987-84a4-4d1b-829c-246b860b66b1` (첫 걷기의 남쪽 줄이 다른 로봇처럼 나와 걷기만 지우고 다시 만듦) |

## 10t 앞모습 바로잡기 (2026-09-28, 228 §2-1, 설명 끝에 "standing and facing straight toward the viewer, symmetrical front view")

남쪽 줄이 비스듬하던 4종을 다시 만듦. 지금 쓰는 시트.

| 적 | character_id | 옛 id |
|----|--------------|-------|
| boss_splitter | `cac61037-9f4b-4563-9a59-2d5354cec5ba` | `22cb536c-…` (7c) |
| carrier | `799d7d97-6e28-46ee-afd7-07e0f9d36595` | `fb1aeea5-…` (7c) |
| boss_hacker | `c75c95c1-1439-4336-8680-41b242cc10bd` | `6edf3b68-…` (10t) |
| elite | `171f7d00-371c-4f2e-ab9b-cfc8130ff92b` | `5bd9d7c1-…` (10t) |

## 10t 적 4종 다시 만듦 (2026-09-28, 228 §2, 사람 얼굴 없는 로봇 사물, 같은 생성 방식)

basic·boss_commander는 지금 쓰는 시트, elite·boss_hacker는 위 앞모습으로 다시 바뀜 (나머지는 아래 7c 그대로). `characters.json`과 같다.

| 적 | character_id |
|----|--------------|
| basic | `df470ac9-fe61-48de-b15a-b4718b61eb72` |
| elite | `5bd9d7c1-ba96-4e0a-a1f6-5c68f0f04f98` |
| boss_commander | `376ddf21-7ce8-482b-82dd-2bc1789e2477` (앞 화면 얼굴은 `commander_face.py`로 찍음. 첫 생성 `d4566367-9e7f-4150-8ffa-aed20b7144ff`은 표정 없어 버림) |
| boss_hacker | `6edf3b68-fe26-432a-b5de-4358dd3b1337` |

## 7c 귀여운 적 (2026-09-25, v3 치비, 설명 = `enemy_chars.json`, 걷기 = 템플릿 walk 6프레임)

basic·elite·boss_commander·boss_hacker는 10t에서 바뀜 (위). 나머지 7종은 지금도 쓰는 시트.

| 적 | character_id |
|----|--------------|
| basic | `fe7126e9-9e98-4c66-b485-a1ddf2426237` |
| fast | `b649e5ee-9058-4aa4-bd6d-6588223cdb53` |
| tank | `f2439561-16fa-4097-aa64-e1477fce6bf7` |
| elite | `4a82a9de-13ca-49dd-aeca-e801413c55be` |
| overheat | `664083f6-fec5-4a05-9710-0a180583141d` |
| carrier | `fb1aeea5-73c8-4b6d-85e0-1c262501c19b` |
| boss_scout | `a3275f60-32f2-4365-84e9-0cfc1e68bb2f` |
| boss_splitter | `22cb536c-53ff-4e7c-94b6-093b9b207caf` |
| boss_mini | `f60b4e23-eff5-4395-995c-dab7b4fbc274` |
| boss_commander | `82472b98-e36b-4975-95ad-044a44609b9d` |
| boss_hacker | `3d70cffa-665b-4a43-af5d-74582d9f61fc` |

## 적 캐릭터 — 7a 옛 기록 (2026-09-24, v3 48/64px, 걷기 = 템플릿 walk 6프레임)

| 적 | character_id |
|----|--------------|
| basic | `7c5c0e04-bc9f-4bae-abf1-f7a9df6ea4de` |
| fast | `6cb4aa52-498e-40e0-8869-943bf899ffab` |
| tank | `36cf43e5-3b7a-429c-b86a-d7707ce88a1f` |
| elite | `23c5cbe1-7f2a-4b6f-9025-b8fa5dd121c0` |
| overheat | `68d19992-11fe-4e66-bc04-9fd74f79ff65` |
| carrier | `85fa2fcf-9151-48ab-a8b5-862ab7b20c26` |
| boss_scout | `c94ab18e-0973-478d-92f8-56b301918575` |
| boss_splitter | `f792be27-5787-412a-97eb-8dc5fc5e77c2` |
| boss_mini | `83a416b7-9239-4d96-b851-f828fbf154f8` |
| boss_commander | `4b84556b-bb43-4b3c-9db0-04b127e2de14` |
| boss_hacker | `e538f4f4-0bd6-4234-9ed0-f9d1700a702f` |

## 이미지 (2026-09-24)

| 파일 | 도구 | job_id |
|------|------|--------|
| `assets/sprites/map/spawn_gate.png` | create_image_pixen | `9a5cee1f-87bf-4ac1-8c0f-9f74ca15161b` |
| `assets/sprites/ui/cur_cores.png` | create_image_pixen | `583d7b72-cd2f-4e8e-9bfa-cd96b7bad36c` |
| `assets/sprites/ui/cur_diamonds.png` | create_image_pro 32×32 후보 3 (191 §1, 스타일·참고 `shop/dia_s.png`; 처음 그림 pixen `369dc7fe-a4e7-4d9a-9989-4737ecd04f3d`) | `7638f80b-256a-4c14-827c-0206be4ac500` |
| `assets/sprites/ui/cur_gold.png` | create_image_pixen | `c65fc073-4d26-4cd3-a4e6-631d975f18b3` |
| `build/art/explode_0.png` | create_image_pixen | `3f4e9ced-ee6d-447d-8d7f-96da3a7f3b14` |
| `build/art/hit_spark_0.png` | create_image_pixen | `0b369447-3278-4b6f-90b0-272b7fccd7e1` |
| `assets/sprites/fx/hit_spark.png` | animate_image (4 → 5장) | `8c4e7c5b-3875-46ee-82b9-9973592fa5ca` |
| `assets/sprites/fx/explode.png` | animate_image (6 → 7장) | `266090b3-0e1c-4de5-83a0-c2ebddc3eb7f` |
| `assets/sprites/fx/skill_burst.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `0bcaede8-43b9-4d12-9698-74cfdfc271a0` → `022f1123-4647-4825-909b-b466077140f7` |
| `assets/sprites/fx/skill_crit.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `5060a726-5250-48df-a831-2365e8e9fb4e` → `cb755cc4-9da3-4033-9ad8-fb92d6876a2b` |
| `assets/sprites/fx/skill_aoe.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `9b3741a1-4df9-42a0-a779-16b31dcf78f6` → `0d2d9f30-1e1b-4fc3-8949-5718f0c57780` |
| `assets/sprites/fx/skill_buff.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `21e17f81-09d6-41c6-afba-a7371248e837` → `14675dc4-c5a7-4963-b540-4e13fc91d087` |
| `assets/sprites/fx/skill_slow.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `ba17066c-3149-4510-b546-85d3b958efac` → `7a1630ce-5594-4052-a557-d07c1fe93344` |
| `assets/sprites/fx/skill_stun.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `dfd4227f-d024-47bc-8c14-1bcd41b04908` → `48d75f02-91b9-4595-a990-c42b137ba0f3` |
| `assets/sprites/fx/skill_haste.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `4aa7e572-7afb-473a-98a2-3e684121b26a` → `cc7247f9-a067-42ef-8cfd-d5af954b1a89` |
| `assets/sprites/fx/skill_zap.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `54e582fd-2784-4f6a-a05a-75ad50fbbc82` → `6e6a233e-f025-44b1-bd9f-55a405bd3ef2` |
| `assets/sprites/fx/skill_execute.png` (8r, 121 §3) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `bf78fcf0-f13c-4d30-bfca-2e6cddea4f13` → `fec5cce2-34db-44bf-8474-ffcf30d6641d` |

| `assets/sprites/fx/skill_vuln.png` (9b, 141 §5) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `2c2710ef-7954-40e9-8211-be63e92d31f0` → `9456788f-8bac-41bc-936c-d5137b769420` |
| `assets/sprites/fx/skill_burn.png` (9b, 141 §5) | create_image_pixen → animate_image (6 → 7장, `pack_fx_sheet.py`) | `acf0dd07-dcae-4964-b131-2594d05c64c9` → `d2431e57-3490-48b6-a8a8-c658b20598de` |
| `assets/sprites/ui/skill/vuln.png` (9b, 141 §5) | create_image_pixen | `ca91c61f-3a3c-4d55-811c-b01ba6168def` |
| `assets/sprites/ui/skill/burn.png` (9b, 141 §5) | create_image_pixen | `23b2b5e4-aa58-467c-973a-e22d6ad16acc` |

스킬 시트 메모: crit·haste 첫 설명은 불투명 바탕, stun은 고리로 나와 설명을 바꿔 다시 만들었다 (crit은 X자 칼 두 자루로 나옴 — 치명타로 읽혀 채택).

## 7b 쿼터뷰 이미지 (2026-09-25)

옛 평면 타일 `tile_floor`·`tile_path`·`tile_shared`는 쿼터뷰 타일로 바뀌어 지웠다.
아래 `q_*`·`bg_floor` 타일도 밝은 맵 개정(33 §4, 코드로 그린 면)으로 지웠다 — 기록만 남긴다.
`create_map_object`의 값은 object_id다.

| 파일 | 도구 | job_id / object_id |
|------|------|--------|
| `assets/sprites/map/bg_floor.png` | create_image_pixflux | `3b75837c-3324-428a-a745-580891422cd8` |
| `assets/sprites/map/q_path.png` | create_image_pixflux | `a79d1efd-6172-4ef0-b7a5-d8740bf64712` |
| `assets/sprites/map/q_shared.png` | create_image_pixflux | `a259a25f-d4a4-4ac4-9c3d-c927375f6ec5` |
| `assets/sprites/map/q_slab_side.png` | create_image_pixflux (32×32 → 0~7행 잘라 32×8) | `6ec430da-fd71-49e7-a05e-133dc3fd620f` |
| `assets/sprites/map/q_zone_mine.png` | create_image_pixflux | `507fa414-31d0-488d-86f7-0031698a7d06` |
| `assets/sprites/map/q_zone_partner.png` | create_image_pixflux | `03f81682-2012-4ee0-9daf-09670369a9fc` |
| `assets/sprites/props/prop_arm.png` | create_map_object | `cce15d78-7d78-44e2-80e7-457ae6fa8b56` |
| `assets/sprites/props/prop_crates.png` | create_map_object | `2d8f8dd2-6c12-47f9-8d48-8e21e096dbe3` |
| `assets/sprites/props/prop_machine.png` | create_map_object | `772411fc-392d-4970-92a9-d113543bb68d` |
| `assets/sprites/props/prop_pipes.png` | create_map_object | `91f4a91d-2493-4701-904c-e898b2a020d0` |
| `assets/sprites/props/prop_rack.png` | create_map_object | `a4ed4ffe-7398-47f6-ab46-f751878505a2` |
| `assets/sprites/props/prop_tanks.png` | create_map_object | `c0fc6d65-4077-44c1-86db-8449372097b1` |
| `assets/sprites/ui/title_art.png` | create_map_object | `1330924c-0ee0-4a02-b3ea-6cdeb1222a47` |

## 7d 픽셀 UI 스킨 (2026-09-25)

| 파일 | 도구 | ui_asset_id |
|------|------|-------------|
| `assets/sprites/ui/skin/panel.png` | create_ui_asset (`ui_skin.json`) → `pack_ui_skin.py` | `c556ebba-5d94-451b-ab44-6476f7dc1eab` |

## 7e 공장 배경 (2026-09-25)

7b 소품 6개(`props/`)와 `ui/title_art.png`는 공장 배경으로 바뀌어 지웠다 (43 §1·§4) — 위 7b 표에 기록만 남는다.

| 파일 | 도구 | job_id |
|------|------|--------|
| `assets/sprites/bg/title_bg.png` | create_image_pixen 360×640 | `9ec377f3-3b21-4035-8f43-71cfc5edd50d` |
| `assets/sprites/bg/lobby_bg.png` | create_image_pixen 360×640 → 위 360×160 inpaint_image → 왼쪽 위 256×256 inpaint_image (파이프·노란 기계 지움, 71 §2-3) | `2833ebd9-b08b-40aa-8e97-c5bd9e818da3` → `af64d5ac-6c3c-429c-8d15-895891e2687b` → `68b520f8-922f-4e7a-a1de-3e2be2ee5bb8` |
| `assets/sprites/bg/match_wall.png` | create_image_pixen 360×40 | 기록 누락 (시범 출력이 잘림, 설명은 `images.json`) |
| `assets/sprites/bg/match_belt.png` | create_image_pixen 360×36 → `crop_box.py` 95 1 38 34 | `8729bba1-4706-48de-bf09-b3fa3be98949` |
| `assets/sprites/bg/battle_hero.png` | create_image_pixen 192×160 no_background | `3c7ed33f-14a1-4758-942e-44eca4a9beb1` |

- 시범에서 쓰지 않은 것: 로비 다른 안 3장(`427932e6…`, `53a301c7…`, `b170bcff…`), 한 장짜리 판 바닥 2장(`faf20004…`, `ad78b5a5…` — 컨베이어가 보드 밑에 가려짐), 바닥 타일 2장(`c61675d0…`, `0f5e08bf…` — 사선 무늬), 벽 다른 안(wall_b, 회색 벽돌), 검정·노랑 벨트(belt_a, 처음 쓴 것 — 너무 무거움), 청록 벨트(`f5b7d95c…`).

## 7f 배경 움직임·조작판 (2026-09-25)

| 파일 | 도구 | job_id |
|------|------|--------|
| `assets/sprites/fx_bg/cloud_a.png` | create_image_pixen 64×32 no_background | `3317ac1c-a234-4601-bc63-c726af789d64` |
| `assets/sprites/fx_bg/cloud_b.png` | create_image_pixen 48×32 no_background | `b3f9ac57-6a68-46ce-b550-f1de291afcad` |
| `assets/sprites/fx_bg/drone.png` | create_image_pixen 48×48 no_background → animate_image 4칸 (1~4번 칸 이어 붙임) | `4ab22119-a252-4a34-ab36-32c473595000` → `9ee156ea-3191-4cd4-8bee-79d581d879dd` |
| `assets/sprites/fx_bg/puff.png`·`sparkle.png`·`lamp.png`·`hazard.png` | 손으로 찍음: `tools/art/make_fx_bits.py` | — |

- 시범에서 쓰지 않은 것: HUD 띠 `e7442b4f…`(유리창 두 칸이 글자 자리와 안 맞음), 받침 판 `c16a68ff…`(두꺼운 틀·어두운 가운데), 김 `50040af1…`·`07ef58e3…`(얼굴이 들어감), 반짝이 `4b018590…`(작고 뭉개짐), 램프 `e7a8f8a8…`(전구 모양).

## 7g 타이틀 층 분리 (2026-09-25)

새 PixelLab 생성 없음. `bg/title/`의 하늘·마을·그림 구름 7조각은 `title_bg.png`를 `tools/art/split_title_layers.py`로 나눈 것(겹치면 원본과 같음을 도구가 확인), 눈 감은 조각 3개는 `tools/art/make_title_blinks.py`로 손으로 그린 것 (47 §2).

## 7l 인게임 HUD 아이콘 (2026-09-25)

| 파일 | 도구 | job_id |
|------|------|--------|
| `assets/sprites/ui/wave.png` | create_image_pixen 32×32 no_background | `24d5d4ae-0a3b-4177-b2d6-38bb66419729` |
| `assets/sprites/ui/clock.png` | create_image_pixen 32×32 no_background | `a498e726-7b58-474a-9990-e3041f265ebf` |
| `assets/sprites/ui/fast.png` | create_image_pixen 32×32 no_background | `ed9ba56b-29a6-454c-82a2-5b0ec11cce53` |
| `assets/sprites/ui/menu.png` | create_image_pixen 32×32 no_background | `3c11de97-4a87-4011-8fd8-da161b96d2f8` |

- 시범에서 쓰지 않은 것: 깃발 첫 시도 (풀밭 받침이 붙어 나옴 — 설명에 `isolated object, no ground, no grass` 추가).

## 7m 인게임 아래 아이콘 (2026-09-25)

| 파일 | 도구 | job_id |
|------|------|--------|
| `assets/sprites/ui/emote.png` | create_image_pixen 32×32 no_background | `36998d72-f149-49f6-82bd-9984c1871cc5` |
| `assets/sprites/ui/zone.png` | create_image_pixen 32×32 no_background | `207492cf-e2c9-4f9f-a58d-1a5a9664a284` |

- 시범에서 쓰지 않은 것: 이모트 첫 시도 (말풍선 옆 작은 얼굴 — 칸의 반).


## 7n 로비 아이콘 (2026-09-25)

| 파일 | 도구 | job_id |
|------|------|--------|
| `assets/sprites/ui/gear.png` | create_image_pixen 32×32 no_background | `2708e161-7e16-4490-bbb1-270e5ee79252` |
| `assets/sprites/ui/tab_shop.png` | create_image_pixen 32×32 no_background | `7ea6aaa2-73c7-42ea-9861-09e6582e9a53` |
| `assets/sprites/ui/tab_units.png` | create_image_pixen 32×32 no_background | `92c1c551-04cf-4b55-bcc1-def3e4de9e74` |
| `assets/sprites/ui/tab_battle.png` | create_image_pixen 32×32 no_background | `ed33e0f2-a987-4405-a7a1-9759a0894911` |
| `assets/sprites/ui/tab_pass.png` | create_image_pixen 32×32 no_background | `bc6a3421-b789-405e-ac99-594b75065b5f` |
| `assets/sprites/ui/mode_solo.png` | create_image_pixen 40×40 no_background → 내용(23×18)만 잘라 32×32 가운데 (105 §4) | `d2dd3a65-79d8-4ae9-8783-9be0095d6727` |
| `assets/sprites/ui/mode_random.png` | create_image_pixen 32×32 no_background | `8cfddc52-d1f1-4dc0-9522-a13eaa0b018b` |
| `assets/sprites/ui/mode_friend.png` | create_image_pixen 32×32 no_background | `a7f06a4c-1935-41cb-a26d-86129e714bf3` |

- 시범에서 쓰지 않은 것: 친구 모드 첫 시도 (머리 둘이 칸 가운데 작게).


## 7o UI 부품 한 벌·화면 시안 (2026-09-25)

| 파일 | 도구 | job_id |
|------|------|--------|
| `assets/sprites/ui/skin/btn_green.png` | create_ui_asset 384×384 | `ee707974-9afa-4d74-bb42-a8f3c24b5cee` |
| `assets/sprites/ui/skin/btn_blue.png` | create_ui_asset 384×384 | `91772144-cf0d-4fd2-b40c-afc5ebcdb28a` |
| `assets/sprites/ui/skin/btn_orange.png` | create_ui_asset 384×384 | `f69ecfa9-c9d1-4cc1-b23d-2cb59ff37251` |
| `assets/sprites/ui/skin/btn_red.png` | create_ui_asset 384×384 | `3f3dcf54-ff0c-4326-81d1-c731450d0f6e` |
| `assets/sprites/ui/skin/btn_teal.png` | create_ui_asset 384×384 | `647570e8-5d23-406e-a6c2-4868f7338401` |
| `assets/sprites/ui/skin/btn_purple.png` | create_ui_asset 384×384 | `c6158e5c-d459-4ee6-9118-9ed61db7c28e` |
| `assets/sprites/ui/skin/btn_yellow.png` | create_ui_asset 384×384 | `7da03cda-996a-4447-b3af-d9576b3f59ca` |
| `assets/sprites/ui/skin/btn_grey.png` | create_ui_asset 384×384 | `ecd25867-03fe-4d3d-af2d-7fe31e85a7a0` |
| `assets/sprites/ui/skin/panel_cream.png` | create_ui_asset 384×384 | `3a4954c6-256a-4c5d-8da6-ca3884da3b7d` |
| `assets/sprites/ui/skin/panel_mint.png` | create_ui_asset 384×384 | `b588686c-f095-4aec-bf4f-fccb81a25eae` |
| `02_doc/03_구현사항/img/63_mock_lobby.png` | create_image_pro 384×688 | `1f91eb29-ef86-440d-b0f0-e66c0978023a` |
| `02_doc/03_구현사항/img/63_mock_game.png` | create_image_pro 384×688 | `16e1d23f-3e15-48fa-a589-5166c5760cbf` |
| `02_doc/03_구현사항/img/63_mock_popup.png` | create_image_pro 384×688 | `87735330-47a6-488c-b7d3-b43b8dc55c89` |
| `02_doc/03_구현사항/img/63_mock_lobby_coop.png` | create_image_pro 384×688 | `7a7f552d-dc8c-4dfd-a6b3-114f4d103d34` |
| `02_doc/03_구현사항/img/63_mock_game_coop.png` | create_image_pro 384×688 | `f64786cf-0d49-4d87-a984-156ffe71bb44` |

- 쓰지 않은 것: seed 고정 시도 9장(키트), 주황 키트 셋·노랑 키트 둘·초록 키트 둘·보라 키트 하나, 황갈 칸 둘 (스펙 63 §2).

## 유닛 30종 — 의인화 치비 (구현사항 73, 2026-09-25)

`create_character` v3 48px + 남쪽 공격 `animate_character` v3 (`animation_name "attack"`, 구리만 원형 때 `custom-quick attack: leans back then`). 설명 `unit_chars.json`, 묶기 `pack_unit_sheet.py`. 옛 유닛 그림은 전작 자산이라 id가 없다 (git 기록에 남음).

| 유닛 | character_id |
|------|--------------|
| alloy | `40dc974c-6218-4082-8ab5-8a7b1c2e3d51` |
| capacitor | `a6174465-f7c6-4f29-b071-0e2604a7fab6` |
| conductor | `aaa25d5e-92a0-42dd-9020-e56a0a1901d5` |
| cooling_sys | `16846ce0-4607-4216-beb8-acf60fd8e2ce` |
| copper | `29729258-75d1-4f81-86c9-69b544318c5d` |
| cpu | `837fffcd-4d68-4b24-ab67-d8b5586afc2c` |
| diode | `f64874b4-2181-412d-8c41-a11ebcef5039` |
| doping | `a5918cdb-5dca-4652-a37b-f613b2316e99` |
| drone | `9e24942b-bbe4-4a7c-b968-184050e83c6d` |
| etching | `7fc2733f-e0b4-4dd0-90f6-b0ff3e4fdaed` |
| gaming_pc | `21957fd3-3977-4d2f-8e61-e6a9d9b66429` (7x 정면, 구현사항 81) |
| germanium | `349b571e-6a8e-4b74-a953-88654ec0fedc` |
| gold | `fc61219d-eaae-4f39-9789-2b4d2e47c5e3` |
| gpu | `b143f388-d23d-4e78-9c1c-0c36688ea4a6` (8y 정면, 구현사항 135) |
| ic | `a849826c-7d69-488f-89bb-a4d37dd6b113` |
| indium | `f1320600-c762-4722-b6a0-20ca3d01269f` |
| mainboard | `6c90bf6b-c4a9-4742-826f-0dc571ad75d5` |
| pcb | `4c0daa42-06fe-4252-9ae5-c10d06122806` |
| psu | `328d79ee-3109-4198-a830-816002c257cd` |
| ram | `6b27caee-c580-4ada-aa79-7276bcc9ac44` (8y 정면, 구현사항 135) |
| resistor | `c3f4024b-7df0-4db9-af9c-bcfd6eccf0cc` |
| server | `bf2ad02e-691f-48ec-b1b8-117083f9a380` |
| silicon | `7be4d75d-c3da-4f36-9782-ea97e083c259` |
| silicon_wafer | `46d9632a-2e7c-45ff-acfa-c6d7b6122d3b` |
| smartphone | `36c911c3-62da-4f6a-8f62-58c952dbc674` |
| ssd | `da7faf59-34b1-4e86-a25a-ae4cd06d3342` |
| substrate | `c0d91dfc-11f6-4693-8ea8-d8afbb8de72b` |
| supercomp | `9b662056-d5c3-4b94-800d-0b7b24c6f4f6` |
| transistor | `2aff85a5-0ebe-407e-bfa6-c5ce884c7693` |
| tungsten | `a1ffaeda-4964-48ab-bc78-a717e6bb5a56` |

### 새 유닛 4종 (구현사항 309, 2026-10-05)

같은 길(`gen_units.py`). 인공위성만 공격 설명을 `unit_chars.json` `attack_by_unit`으로 따로 준다 (접시 안테나가 빛나며 아래로 신호 빔).

| 유닛 | character_id |
|------|--------------|
| npu | `3b4e5b2a-ca58-4f80-87b5-16aa4eb0ffe7` |
| battery | `8a65c38d-b3ac-4a4b-b534-a97a4840f08e` |
| game_console | `2f048832-94d2-4893-952f-57eb59bf35a2` |
| satellite | `2ab77b17-719c-45c8-80a7-76ec331f9276` (정면, 공격 애니메이션 이름 `attack2` — 아래) |

쓰지 않은 것: vr_headset `2e87064b…`·lan_card `b0876c6a…` (후보에서 빠짐), 첫 인공위성 `a4ad947b…` (헬멧 쓴 사람 얼굴 — 물건 마스코트가 아님).

**인공위성 정면 (2026-10-05, 309 §3):** 옛 그림 `cacfac47-5456-415a-a533-665b48ce2b83`은 비스듬한(3/4) 금박 상자였다 (좌우 대칭 0.15). 135와 같은 방법 — 정면 문구 후보 셋을 만들어 고름.
- 고름 b `2ab77b17-719c-45c8-80a7-76ec331f9276` (대칭 0.80) — 네모 금박 앞판이 몸, 가운데 얼굴, 양옆 파란 태양광 패널 팔, 머리 위 안테나. 내용 44×39로 다른 전설과 크기가 맞는다.
- 버림: a `e2e48458-e8d2-4847-8e23-6ec272774734` (0.85, 몸이 작고 안테나가 곤충 더듬이 같음), c `c31e7981-7ae6-4d90-8008-31038745dbf4` (0.21, 여전히 비스듬한 상자).
- 공격: 같은 캐릭터에 세 번 만들고(지우지 않음) `attack2`를 썼다 — `pack_unit_sheet.py satellite 2ab77b17-… attack2`. `attack`(패널을 펼치기만 하고 빔이 없음, 4번째 칸이 좌우 끝에 닿음)·`attack3`(뛰며 안테나 반짝 — 빔 없음)은 버림. `attack2`는 안테나가 빛나고 빔이 땅으로 내리꽂힌다 (궤도 폭격).

### 전설 전기차 (구현사항 345, 2026-11-21)

같은 길(`gen_units.py electric_car` → `pack_unit_sheet.py electric_car <id> attack`). 설명은 `unit_chars.json` (몸 = 민트색 작은 전기차 정면, 앞유리에 눈, 그릴 입, 지붕 위 번개 표시, 짧은 팔다리 — 사람 아님), 공격은 `attack_by_unit` (바퀴 둘레 불꽃, 앞으로 깡충 뛰었다 쿵 내려앉으며 노란 전기 고리).

| 유닛 | character_id |
|------|--------------|
| electric_car | `b3a85491-ddd1-46ac-a49c-6dfe686f24fd` |

- **`pack_unit_sheet.py` 고침:** PixelLab 답의 프레임 주소가 이제 `…/south/{i}.png?t=… (i=0..6)` 틀 하나로 온다 (예전에는 프레임마다 주소). `urls()`가 틀을 펼친다 — 예전 모양도 그대로 읽는다.
- 미니카 (`assets/sprites/fx/minicar.png`, 32×32 오른쪽 보는 옆모습, 길 위를 달리는 차 — `CarLayer`가 왼쪽으로 갈 때 뒤집음): `create_image_pixen` job `ec80be26-7f5d-46e3-bf23-114ccb934750`.
- 스킬 효과 아이콘 미니카 (`assets/sprites/ui/skill/car.png`, 32×32): `create_image_pixen` job `f7e4ad65-2962-4292-90c4-79fd3b98f362`. 설명은 `images.json`.

## 8l 카드 막대 (2026-09-26, 구현사항 109)

| 파일 | 도구 | id |
|------|------|----|
| `assets/sprites/ui/skin/bar_track.png` | create_ui_asset 688×384 가로 알약 (`ui_kit.json`) → `pack_ui_kit.py --k=4` | `43cc3a68-186e-4d42-bd53-ad5327ba0461` |
| `assets/sprites/ui/skin/bar_green.png` | 같음 | `18042e17-874f-4f6e-8105-cb6ef2ff05ce` |
| `assets/sprites/ui/skin/bar_blue.png` | 같음 | `fd147af0-9b25-414b-901c-962bfbc3f576` |
| `assets/sprites/ui/card.png` | create_image_pixen 32×32 no_background (`images.json`) | `d8ee551b-30f7-49fe-a942-a7af1ce79e85` |

## 8p 스킬 효과 아이콘 · 8q 웨이퍼 (2026-09-26, create_image_pixen 32×32, 설명 = `images.json`)

| 파일 | job_id |
|------|--------|
| `assets/sprites/ui/cur_wafer.png` | `3ed3e535-b4a2-4ffc-b7e2-5cb62e39963b` |
| `assets/sprites/ui/skill/aoe.png` | `7ee188aa-1806-4134-b23b-28c07a8931d9` |
| `assets/sprites/ui/skill/buff.png` | `a31bdead-79ff-41ee-bdd7-4f49066b2947` |
| `assets/sprites/ui/skill/burst.png` | `cc4e02e9-ad93-4a88-921b-cca92d1183ad` |
| `assets/sprites/ui/skill/chain.png` | `beba26cc-4291-4946-bad3-e62b880b2867` |
| `assets/sprites/ui/skill/coin.png` | `a916e8f3-a5a2-415f-a8f7-bdeef639c5b0` |
| `assets/sprites/ui/skill/crit.png` | `0cbef1a7-576c-455e-8947-6ba51e165ec1` |
| `assets/sprites/ui/skill/execute.png` | `f9a34410-6d60-4554-a641-ac960cd62172` |
| `assets/sprites/ui/skill/global.png` | `4a11491f-ada9-4e2c-9ee1-80c85fc1dd2f` |
| `assets/sprites/ui/skill/haste.png` | `6bcf7af3-e2e5-43d6-ad8f-aaea7e24f2de` |
| `assets/sprites/ui/skill/slow.png` | `28849e08-35dd-48d3-903e-bfb55cd8e34d` |
| `assets/sprites/ui/skill/stun.png` | `6308b564-1103-4f08-9916-45e12f7dec49` |

## 9f 유물 (2026-09-26, 구현사항 149 §8)

별 금화 `cur_gold.png`는 위 표의 id를 바꿨다. 유물 그림 64×64:

| 파일 | 도구 | id |
|---|---|---|
| `assets/sprites/ui/relic_cleanroom_filter.png` | create_image_pixen | `d346b83c-958b-4807-9581-4c1d522b0551` |
| `assets/sprites/ui/relic_gold_wire.png` | create_image_pixen | `4965f259-df5a-4e6a-96da-81c7712ac2a0` (9n 와이어 본더 (163 §2, 3장 중 가운데)) |
| `assets/sprites/ui/relic_probe_card.png` | create_image_pixen | `3b7dc525-ab75-4c4f-a522-2dbe753d1f4f` (9n 프로브 스테이션 (163 §2, 3장 중 세 번째)) |

## 9g 유물 확장 (2026-09-26, 구현사항 151 §6)

유물 그림 64×64, 배경 없음:

| 파일 | 도구 | id |
|---|---|---|
| `assets/sprites/ui/relic_chiller.png` | create_image_pixen | `87f27e54-e83c-4f64-835b-cc818da21702` |
| `assets/sprites/ui/relic_ion_implanter.png` | create_image_pixen | `3ccae621-065a-4db2-badd-b452137d2763` (두 번째 그림, 자석 빔관이 웨이퍼에 빔을 쏘는 장비) |
| `assets/sprites/ui/relic_etch_chamber.png` | create_image_pixen | `14843d53-eeff-4d95-a477-3cc0f47a6bca` |
| `assets/sprites/ui/relic_wafer_cassette.png` | create_image_pixen | `9e9b6d75-bf2e-494e-8967-9be6a72f303f` (9n 웨이퍼 이송 로봇 (163 §2, 3장 중 세 번째)) |

## 9p 반짝 팹 (2026-09-26, 구현사항 167 §5)

| 파일 | 도구 | id |
|---|---|---|
| `assets/sprites/ui/fab_sign.png` | create_image_pixen 128×36 (seed 11) → x 6 y 2 w 116 h 32로 자름 | `87e90280-a6e5-4531-b445-b5c21098cfcd` (2장 중 첫째, 다른 후보 `06977c5a-988c-42e8-9d6d-52c97faabd92`) |
| `assets/sprites/map/fab_chip.png` | create_image_pixen 32×32 (seed 5) | `51da69b7-bda4-4c60-bde8-116c6eace085` (2장 중 첫째, 다른 후보 `318827ad-c224-4221-9a06-24667144a9e8`) |

## 9q 반짝 팹 맵 2 (2026-09-26, 구현사항 169 §6)

| 파일 | 도구 | id |
|---|---|---|
| `assets/sprites/map/floor_plate.png` | `pixelart_workbench draw` 32×27 (픽셀 격자 직접, 회색조 클린룸 타공 바닥판) | `5f611a5c-b2ee-4a48-a643-fd5e5af3dd74` (짓는 식: 169 §2) |
| `assets/sprites/map/turn_chip.png` | create_image_pixen 24×24 (seed 5, 9p `fab_chip`과 같은 설명) | `df97df95-213d-4674-b789-35c070a85013` (2장 중 첫째, 다른 후보 `5f83a9a4-c312-4aec-b85c-de70a89b04b9`) |
| `tools/art/raw_map/match_backdrop_src.png` → `assets/sprites/bg/match_backdrop.png` | create_image_pixen 272×304 (seed 7) → `make_match_backdrop.py` (양옆 배관을 가장자리로, 세로 22픽셀 돌림) | `fee7f75e-9428-42fd-a18f-c144eb49f2ab` (2장 중 둘째, 다른 후보 `83c97756-a9cf-473e-bf24-9012e73579cd`) |

## 9x 패스 창 (2026-09-27, 구현사항 183 §4)

| 파일 | 도구 | id |
|---|---|---|
| `assets/sprites/ui/pass_lock.png` | create_image_pixen 32×32 (61 §2 설정) | `aefc90ef-7819-4ffa-afb0-7396a2c55dc1` (2장 중 둘째 은색, 다른 후보 금색 `a24b6650-9a86-4624-b7c2-4ead744e273d`) |
| `assets/sprites/ui/pass_check.png` | create_image_pixen 32×32 | `fa23211e-4cb2-42d3-95a2-0fc6bebcdff7` (2장 중 둘째, 다른 후보 흰 원 배지 `8c5f321b-c403-4be1-a060-ad1981cf81d2`) |
| `assets/sprites/ui/pass_crown.png` | create_image_pixen 32×32 | `9bcd596e-b407-4b6d-b2cc-e7e5ec4c9249` (2장 중 첫째, 다른 후보 파랑 보석 `457c7eb9-a81a-4eb9-acf9-946e5973a3b0`) |
| `assets/sprites/ui/pass_node_on.png`·`pass_node_off.png` | `tools/art/make_pass_parts.py` (스크립트, PixelLab 아님) | — |

- 후보 원본은 `tools/art/raw_ui/pass/`.

## 9y 패스 보상 (2026-09-27, 구현사항 185 §7)

| 파일 | 도구 | id |
|---|---|---|
| `assets/sprites/ui/emote_cheer.png` | create_image_pro 32×32 (참고 `emote_nice.png`, 177 공통 문장) → `emote_sticker.py` | `4d276e58-ba0a-4ca6-9f2f-d166ac7f53b6` (세트 한 번, 0번 채택) |
| `assets/sprites/ui/emote_crown.png` | create_image_pro 32×32 (같은 설정) → `emote_sticker.py` | `9502f14e-1f58-4b40-8260-d09076aa8af4` (세트 한 번, 8번 채택) |
| `assets/sprites/ui/pass_final.png` | create_image_pixen 32×32 | `b38fcda6-aaf3-45a4-aa6e-a8fe88c15e9f` (2장 중 트로피, 다른 후보 금 보물상자 `b8383ac7-612c-4845-8238-51411bcfd23a` — 상점 상자와 헷갈려 뺌) |

- 후보 원본은 `tools/art/raw_ui/pass_rewards/`.

## 출석 달력 아이콘 (217 §5)

| 파일 | 도구 | id |
|---|---|---|
| `assets/sprites/ui/calendar.png` | create_image_pixen 32×32 (`images.json`, 메시지 함·패치노트 아이콘과 같은 설정) | `45b4aa23-c6ba-4ce1-b485-4741cb4dc788` |
