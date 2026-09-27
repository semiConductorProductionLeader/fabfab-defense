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
