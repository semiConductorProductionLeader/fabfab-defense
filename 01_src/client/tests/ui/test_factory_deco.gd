extends GutTest
## 구현사항 45 §4-1: 경고 줄무늬 (램프 줄 테스트는 203 §5에서 웨이브 진행 줄 test_wave_track으로 바뀜)


func test_hazard_strip() -> void:
	var parent := Control.new()
	add_child_autofree(parent)
	var r := FactoryDeco.hazard_strip(parent, Vector2(0, 130), 1080.0)
	assert_not_null(r)
	assert_eq(r.get_parent(), parent)
	assert_eq(r.position, Vector2(0, 130))
	assert_eq(r.size * r.scale, Vector2(1080, 18))
	assert_eq(r.stretch_mode, TextureRect.STRETCH_TILE)
	assert_eq(r.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(r.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_null(FactoryDeco.hazard_strip(parent, Vector2.ZERO, 100.0, null), "텍스처 없으면 없음")
	assert_eq(parent.get_child_count(), 1)


func test_hud_stripe_under_hud() -> void:
	var h := Hud.new()
	add_child_autofree(h)
	assert_not_null(h.stripe)
	assert_eq(h.stripe.position, Vector2(0, 130))
	assert_eq(h.stripe.size * h.stripe.scale, Vector2(1080, 18))
	assert_lt(h.stripe.get_index(), h.status_label.get_index(), "재접속 줄이 위에 그려진다")


## 판 화면 받침 회로기판 무늬: 판 크기를 따라가고, 그림보다 작은 판도 넘치지 않는다
func test_pcb_fill_follows_panel() -> void:
	var p := Panel.new()
	p.size = Vector2(1080, 170)
	add_child_autofree(p)
	var r := FactoryDeco.pcb_fill(p)
	assert_not_null(r)
	if r == null:
		return
	assert_eq(r.size * r.scale, Vector2(1080, 170), "HUD 띠 높이 그대로")
	assert_eq(r.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	p.size = Vector2(1080, 900)
	assert_eq(r.size * r.scale, Vector2(1080, 900))
	assert_null(FactoryDeco.pcb_fill(p, null))


## 세로로 되풀이해도 끊기지 않는다 (맨 위 줄 = 맨 아래 줄)
func test_pcb_texture_repeats_vertically() -> void:
	var img := (load("res://assets/sprites/bg/match_pcb.png") as Texture2D).get_image()
	for x in range(0, img.get_width(), 7):
		assert_eq(img.get_pixel(x, 0), img.get_pixel(x, img.get_height() - 1))
