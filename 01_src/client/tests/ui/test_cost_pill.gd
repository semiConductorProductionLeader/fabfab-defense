extends GutTest
## 구현사항 193 §1: 비용 알약 — 아이콘 + "필요 / 가진 것"(줄여 쓰기), 모자라면 빨강


func _pill() -> CostPill:
	var p: CostPill = autofree(CostPill.new())
	p.size = Vector2(400, 64)
	add_child(p)
	return p


func test_text_and_enough() -> void:
	var p := _pill()
	p.set_cost(UiKit.icon("cur_gold"), 300, 123456)
	assert_eq(p.label.text, "300 / 123.4K")
	assert_false(p.short)
	assert_eq(p.label.get_theme_color(&"font_color"), UiTheme.INK)
	assert_eq(p.icon_rect.texture, UiKit.icon("cur_gold"))


func test_short_is_red() -> void:
	var p := _pill()
	p.set_cost(UiKit.icon("card"), 5, 3)
	assert_eq(p.label.text, "5 / 3")
	assert_true(p.short)
	assert_eq(p.label.get_theme_color(&"font_color"), UiTheme.DANGER_INK)
	p.set_cost(UiKit.icon("card"), 5, 5)
	assert_false(p.short, "딱 맞으면 넉넉")
	assert_eq(p.label.get_theme_color(&"font_color"), UiTheme.INK)


func test_parts_inside_pill() -> void:
	var p := _pill()
	p.set_cost(UiKit.icon("cur_gold"), 99999, 1234567890)
	var box := Rect2(Vector2.ZERO, p.size)
	assert_true(box.encloses(Rect2(p.icon_rect.position, p.icon_rect.size)), "아이콘 안")
	assert_true(box.encloses(Rect2(p.label.position, p.label.size)), "글자 칸 안")
	assert_lte(p.label.position.x, p.icon_rect.position.x + p.icon_rect.size.x + 16, "아이콘 바로 옆")
	var f := p.label.get_theme_font(&"font")
	var w := f.get_string_size(p.label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, p.label.get_theme_font_size(&"font_size")).x
	assert_lte(w, p.label.size.x, "글자가 칸 안: " + p.label.text)
