extends GutTest
## 구현사항 203 §12: 긴 화면에서 판 화면을 안전 영역 높이로 펴고 남는 높이를 칸 높이에 준다

var screen: MatchScreen


func _make(coop: bool) -> MatchScreen:
	var s: MatchScreen = load("res://scenes/Match.tscn").instantiate()
	s.auto_process = false
	if coop:
		s.start_fake_coop(0, {})
	else:
		s.start(TestSim.config(5, true), 0)
	add_child_autofree(s)
	return s


func before_each() -> void:
	screen = _make(true)


## 16:9 (1920 이하)는 전과 같다
func test_short_keeps_1920() -> void:
	screen.fit_height(1800)
	assert_eq(screen.screen_h, 1920.0)
	assert_eq(screen.tile_h, ViewTransform.TILE_H)
	assert_eq(screen.bench_bar.position.y, BenchBar.Y)
	assert_eq(screen.action_bar.position.y, ActionBar.Y)
	assert_eq(screen.wave_track.position.y, WaveTrack.Y)
	assert_eq(screen.dock.position.y, ViewTransform.MAP_AREA.end.y)
	assert_eq(screen.vt.map_rect().size.y, 9 * ViewTransform.TILE_H)


## 아이폰 13 mini 안전 영역 높이 2090: 칸 126, 판 아래 칸들이 162 내려간다
func test_mini_grows_board() -> void:
	screen.fit_height(2090)
	assert_eq(screen.screen_h, 2090.0)
	assert_eq(screen.tile_h, 126.0)
	assert_eq(screen.vt.tile_h, 126.0)
	var g := 162.0
	assert_eq(screen.grow(), g)
	assert_eq(screen.vt.map_rect().size, Vector2(1024, 9 * 126))
	var c := g + 4.0  # 남은 8의 반
	assert_eq(screen.controls_shift(), c)
	assert_eq(screen.bench_bar.position.y, BenchBar.Y + c)
	assert_eq(screen.action_bar.position.y, ActionBar.Y + c)
	assert_eq(screen.wave_track.position.y, WaveTrack.Y + c)
	assert_eq(screen.dock.position.y, ViewTransform.MAP_AREA.end.y + g)
	assert_eq(screen.dock_stripe.position.y, screen.dock.position.y)
	assert_gte(screen.dock.position.y + screen.dock.size.y, screen.screen_h + 100.0, "받침이 아래 여백까지")
	assert_lte(screen.wave_track.position.y + screen.wave_track.size.y, screen.screen_h, "진행 줄이 화면 안")
	if screen.belt != null:
		assert_eq(screen.belt.position.y, MapArt.BELT_RECT.position.y + g, "컨베이어가 판 앞면 바로 아래")
	var slab_bottom := screen.vt.map_rect().end.y + ViewTransform.SLAB
	assert_almost_eq(slab_bottom, MapArt.BELT_RECT.position.y + g + 1.0, 1.0, "판 앞면 아래 = 컨베이어 위")
	assert_eq(screen.map_view.ground_rect().end.y, ViewTransform.MAP_AREA.end.y + g)
	assert_eq(screen.overlay_root.size.y, 2090.0)


## 칸이 커져도 누른 자리 → 같은 칸, 유닛은 새 칸 자리로
func test_mini_taps_and_units_follow() -> void:
	var tile: int = screen.defs.map.zone_tiles[0][0]
	TestSim.put(screen.session.sim, 0, "silicon", tile)
	screen.fit_height(2090)
	assert_eq(screen.vt.screen_to_tile(screen.vt.tile_center_px(tile)), tile)
	screen.step(0.05)
	var found := false
	for v in screen.unit_layer.get_children():
		if (v as Node2D).position == screen.vt.unit_foot_px(tile):
			found = true
	assert_true(found, "유닛이 새 발밑 자리")
	screen.debug_tap(screen.vt.tile_center_px(tile))
	assert_eq(screen.map_view.selected_tile, tile, "새 칸 자리로 누름")


## 칸 높이 상한에 걸리면 남는 높이는 받침 안 조작 칸 위아래로 반씩
func test_very_tall_splits_leftover() -> void:
	screen.fit_height(2400)
	assert_eq(screen.tile_h, ViewTransform.TILE_H_MAX)
	var g := ViewTransform.grow_for(ViewTransform.TILE_H_MAX)
	assert_eq(screen.controls_shift(), g + floorf((480.0 - g) / 2.0))
	var below := screen.screen_h - (screen.wave_track.position.y + screen.wave_track.size.y)
	var above := screen.bench_bar.position.y - screen.dock.position.y
	assert_almost_eq(below - (1920.0 - WaveTrack.Y - 56.0), above - (BenchBar.Y - ViewTransform.MAP_AREA.end.y), 1.0, "위아래 같게 더해진다")


## 새 판을 시작해도(다시 하기) 칸 높이가 남는다
func test_restart_keeps_tile_h() -> void:
	screen.fit_height(2200)
	screen.start(TestSim.config(6, true), 0)
	assert_eq(screen.vt.tile_h, screen.tile_h)
	assert_eq(screen.tile_h, ViewTransform.TILE_H_MAX, "108 + floor(280 / 9) = 139 → 상한 128")
