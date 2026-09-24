extends GutTest
## 구현사항 31 §5: 시트 연출 재생·자동 삭제·개수 제한

var layer: EffectLayer


func before_each() -> void:
	layer = EffectLayer.new()
	add_child_autofree(layer)


func _sheet(size := 24, frames := 4) -> Texture2D:
	return ImageTexture.create_from_image(Image.create(size * frames, size, false, Image.FORMAT_RGBA8))


func test_play_sheet_makes_node_and_frees_it() -> void:
	var s := layer.play_sheet(_sheet(), Vector2(10, 20), 0.1, 3.0)
	assert_not_null(s)
	assert_eq(s.hframes, 4)
	assert_eq(s.position, Vector2(10, 20))
	assert_eq(layer.fx_count(), 1)
	await wait_seconds(0.3)
	assert_eq(layer.fx_count(), 0)
	assert_eq(layer.get_child_count(), 0)


func test_null_texture_makes_nothing() -> void:
	assert_null(layer.play_sheet(null, Vector2.ZERO, 0.1, 1.0))
	assert_eq(layer.get_child_count(), 0)


func test_limit_stops_new_fx_but_not_text() -> void:
	var tex := _sheet()
	for i in EffectLayer.MAX_FX:
		assert_not_null(layer.play_sheet(tex, Vector2.ZERO, 5.0, 1.0))
	assert_null(layer.play_sheet(tex, Vector2.ZERO, 5.0, 1.0))
	var before := layer.get_child_count()
	layer.float_text(Vector2.ZERO, "+1")
	assert_eq(layer.get_child_count(), before + 1)


func test_clear_resets_count() -> void:
	layer.play_sheet(_sheet(), Vector2.ZERO, 5.0, 1.0)
	layer.clear()
	assert_eq(layer.fx_count(), 0)


## 프레임마다 같은 시간(1/n)을 준다 — 첫 프레임과 마지막 프레임(연기 사라짐)이 반만 보이지 않는다
func test_frames_get_equal_time() -> void:
	var s := layer.play_sheet(_sheet(), Vector2.ZERO, 1.0, 1.0)
	await wait_seconds(0.2)
	assert_eq(s.frame, 0)
	await wait_seconds(0.6)
	assert_true(is_instance_valid(s))
	assert_eq(s.frame, 3)
