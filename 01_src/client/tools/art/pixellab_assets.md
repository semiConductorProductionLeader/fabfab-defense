# PixelLab 에셋 기록 (구현사항 31 §7)

다시 만들거나 고칠 때 PixelLab에서 찾는 id. 토큰은 `~/.claude.json`의 pixellab MCP 설정에서 `pixellab.py`가 읽는다 (저장소에 넣지 않는다).

## 도구

| 파일 | 하는 일 |
|------|---------|
| `pixellab.py` | PixelLab MCP(HTTP) 호출. `pixellab.py <tool> '<json>'`, `pixellab.py --schema <tool>` |
| `pack_enemy_sheet.py <id> <character_id>` | 캐릭터 걷기 4방향 → `assets/sprites/enemies/enemy_<id>_walk.png` |
| `gen_images.py [이름 일부...]` | `images.json`의 타일·아이콘·연출 첫 프레임 생성 (결과 id → `generated.json`) |
| `pack_fx_sheet.py <name> <job_id> <n>` | `animate_image` 결과 n장 → `assets/sprites/fx/<name>.png` |

## 적 캐릭터 (2026-09-24, v3 48/64px, 걷기 = 템플릿 walk 6프레임)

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
| `assets/sprites/map/tile_floor.png` | create_image_pixflux | `1abe5a43-b8f4-4977-b008-4473b7918833` |
| `assets/sprites/map/tile_path.png` | create_image_pixflux | `2b7d7fb0-f79c-44d8-ae67-d4646604a8ea` |
| `assets/sprites/map/tile_shared.png` | create_image_pixflux | `ed2c3836-6232-46e3-9b59-050c37766c83` |
| `assets/sprites/ui/cur_cores.png` | create_image_pixen | `583d7b72-cd2f-4e8e-9bfa-cd96b7bad36c` |
| `assets/sprites/ui/cur_diamonds.png` | create_image_pixen | `369dc7fe-a4e7-4d9a-9989-4737ecd04f3d` |
| `assets/sprites/ui/cur_gold.png` | create_image_pixen | `76a09bb3-a59c-42ef-b215-b3458baf6bf8` |
| `assets/sprites/ui/cur_parts.png` | create_image_pixen | `4d68b806-0281-408d-a554-0dd260798af2` |
| `build/art/explode_0.png` | create_image_pixen | `3f4e9ced-ee6d-447d-8d7f-96da3a7f3b14` |
| `build/art/hit_spark_0.png` | create_image_pixen | `0b369447-3278-4b6f-90b0-272b7fccd7e1` |
| `assets/sprites/fx/hit_spark.png` | animate_image (4 → 5장) | `8c4e7c5b-3875-46ee-82b9-9973592fa5ca` |
| `assets/sprites/fx/explode.png` | animate_image (6 → 7장) | `266090b3-0e1c-4de5-83a0-c2ebddc3eb7f` |
