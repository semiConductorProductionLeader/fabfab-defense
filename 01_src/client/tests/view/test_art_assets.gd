extends GutTest
## 구현사항 31 §3·§4·§5·§6: PixelLab 에셋이 모두 있고 형식이 맞다


func test_every_enemy_has_walk_sheet() -> void:
	for d in DataFiles.load_raw()["enemies"]:
		var id: String = d["id"]
		assert_true(ResourceLoader.exists(EnemyArt.sheet_path(id)), id)
		var tex := EnemyArt.load_sheet(id)
		if tex == null:
			continue
		assert_eq(tex.get_height() % EnemyArt.DIRS, 0, id + " 높이")
		var fs := EnemyArt.frame_size(tex)
		var want := 64 if d["is_boss"] and id != "boss_mini" else 48
		assert_eq(fs, want, id + " 프레임 크기")
		assert_eq(tex.get_width() % fs, 0, id + " 폭")
		assert_gte(EnemyArt.frame_count(tex), 2, id + " 프레임 수")


func test_map_tiles_exist() -> void:
	for n in MapArt.TILES:
		var tex := MapArt.texture(n)
		assert_not_null(tex, n)
		if tex:
			assert_eq(tex.get_size(), Vector2(32, 32), n)


func test_fx_sheets_exist() -> void:
	for n in [["hit_spark", 32], ["explode", 48]]:
		var tex := EffectLayer.fx_texture(n[0])
		assert_not_null(tex, n[0])
		if tex:
			assert_eq(tex.get_height(), n[1], n[0])
			assert_eq(tex.get_width() % tex.get_height(), 0, n[0])
			assert_gte(tex.get_width() / tex.get_height(), 4, n[0])


func test_currency_icons_exist() -> void:
	for k in LobbyModel.CURRENCIES:
		assert_true(ResourceLoader.exists(LobbyModel.currency_icon(k)), k)
