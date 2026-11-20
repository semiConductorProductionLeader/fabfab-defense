extends GutTest
## 구현사항 09 §9 에셋과 글자

var vd: ViewData


func before_all() -> void:
	vd = ViewData.new(DataFiles.load_raw())


func after_each() -> void:
	TranslationServer.set_locale("ko")


func test_every_unit_has_sprites() -> void:
	var n := 0
	for u in DataFiles.load_raw()["units"]:
		assert_not_null(vd.unit_texture(u["id"]), u["id"])
		assert_not_null(vd.unit_attack_frames(u["id"]), u["id"])
		n += 1
	assert_eq(n, 35)  # 309, 345


func test_attack_frames_are_five() -> void:
	var f := vd.unit_attack_frames("silicon")
	assert_eq(f.get_frame_count(ViewData.ATTACK_ANIM), 5)
	var tex: AtlasTexture = f.get_frame_texture(ViewData.ATTACK_ANIM, 0)
	assert_eq(tex.region.size, vd.unit_texture("silicon").get_size(), "공격 칸 = 정지 크기 (73 §3)")
	var last: AtlasTexture = vd.unit_attack_frames("tungsten").get_frame_texture(ViewData.ATTACK_ANIM, 4)
	assert_eq(last.region, Rect2(48, 48, 48, 48), "5번째 프레임 = 2행 2열")


func test_name_of_uses_locale() -> void:
	TranslationServer.set_locale("ko")
	assert_eq(vd.name_of("units", "silicon"), "실리콘")
	TranslationServer.set_locale("en")
	assert_eq(vd.name_of("units", "silicon"), "Silicon")
	assert_eq(vd.name_of("enemies", "basic"), "Spy")
	TranslationServer.set_locale("fr")
	assert_eq(vd.name_of("units", "silicon"), "Silicon")
	assert_eq(vd.name_of("units", "nope"), "nope")


func test_skill_names_available() -> void:
	TranslationServer.set_locale("en")
	assert_ne(vd.name_of("skills", "cpu_burst"), "cpu_burst")


func test_strings_csv_has_ko_en_ja() -> void:
	var f := FileAccess.open("res://assets/i18n/strings.csv", FileAccess.READ)
	var header := f.get_csv_line()
	assert_eq(Array(header), ["keys", "ko", "en", "ja"])
	var n := 0
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2:
			continue
		assert_ne(row[1], "", row[0] + " ko")
		assert_ne(row[2], "", row[0] + " en")
		assert_true(row.size() > 3 and row[3] != "", row[0] + " ja")
		n += 1
	assert_gt(n, 20)


func test_translations_loaded() -> void:
	TranslationServer.set_locale("ko")
	assert_eq(tr("RETRY"), "다시 하기")
	TranslationServer.set_locale("en")
	assert_eq(tr("RETRY"), "Play again")


## 공격 시트는 정지 스프라이트와 같은 픽셀 배율 (공격 때 캐릭터 크기가 바뀌지 않는다, 구현사항 09 §5)
func test_attack_anim_same_pixel_scale_as_static() -> void:
	var sim := TestSim.make()
	for u in DataFiles.load_raw()["units"]:
		var st := sim.state.new_unit(sim.defs.unit_by_id[u["id"]], 0)
		var v := UnitView.new()
		v.setup(st, vd)
		var s: Sprite2D = v.get_child(0)
		var a: AnimatedSprite2D = v.get_child(1)
		assert_eq(a.scale, s.scale, u["id"])
		v.free()
