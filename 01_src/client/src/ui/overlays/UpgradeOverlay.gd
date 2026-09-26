class_name UpgradeOverlay
extends Overlay
## 등급 강화 (구현사항 09 §8): 등급 5줄 — 현재 단계/최대, 다음 비용(칩), 보유 칩. 최대거나 칩 부족이면 비활성.
## 위에 칩 뽑기 버튼 (129 §3): 코인을 내고 칩을 뽑는다. 뽑은 결과는 그 아래 한 줄로 잠깐.

signal upgrade_pressed(grade: int)
signal draw_pressed

## 뽑은 결과 글자가 보이는 시간 (초)
const DRAW_SHOW := 1.4
## 대박 글자 (크림 바탕에서 읽히게 짙은 주황)
const JACKPOT := Color(0.85, 0.35, 0.02)

var chips_label: Label
var draw_button: UiButton
var draw_result: Label
## 등급 이름 글자 (69 §4 외곽선)
var grade_names: Array[Label] = []
var _levels: Array[Label] = []
var _buttons: Array[Button] = []
var _draw_tween: Tween


func _init() -> void:
	super()
	build_panel(Vector2(60, 360), Vector2(960, 1040), tr("UPGRADE"))
	chips_label = UiKit.label(panel, Vector2(30, 110), Vector2(440, 70), 36)
	draw_button = UiKit.button(panel, Vector2(480, 100), Vector2(450, 90), "", 32, "coin", &"PrimaryButton")
	draw_button.pressed.connect(func() -> void: draw_pressed.emit())
	draw_result = UiKit.label(panel, Vector2(30, 190), Vector2(900, 70), 34, HORIZONTAL_ALIGNMENT_CENTER)
	draw_result.visible = false
	for g in 5:
		var y := 280 + g * 145
		# 단계 글자와 띄우도록 250칸에 맞춘다 (107 §1)
		var name := UiKit.label(panel, Vector2(30, y), Vector2(250, 120), 36)
		name.text = tr("GRADE_%d" % g)
		UiKit.fit(name, 36)
		UiKit.grade_text(name, g)
		grade_names.append(name)
		_levels.append(UiKit.label(panel, Vector2(300, y), Vector2(280, 120), 36))
		var b := UiKit.button(panel, Vector2(600, y + 10), Vector2(330, 100), "", 32, "chip")
		b.pressed.connect(func() -> void: upgrade_pressed.emit(g))
		_buttons.append(b)


func open() -> void:
	draw_result.visible = false
	super.open()


func refresh(state: MatchState, defs: Defs, zone: int) -> void:
	var p := state.players[zone]
	var mx := defs.rules.grade_upgrade_max
	chips_label.text = tr("CHIPS").format({"n": p.chips})
	var dc := ChipSystem.cost(defs, p)
	draw_button.text = tr("CHIP_DRAW").format({"n": dc})
	draw_button.disabled = p.coins < dc
	for g in 5:
		var lv: int = p.grade_levels[g]
		_levels[g].text = tr("UPGRADE_LEVEL").format({"lv": lv, "max": mx})
		if lv >= mx:
			_buttons[g].text = tr("UPGRADE_MAX")
			_buttons[g].disabled = true
		else:
			var cost: int = defs.rules.grade_upgrade_chip_costs[g][lv]
			_buttons[g].text = tr("UPGRADE_COST").format({"n": cost})
			_buttons[g].disabled = p.chips < cost


## 뽑은 칩 수를 잠깐 보여 준다. 표의 가장 큰 칸이면 "대박" (129 §3)
func show_draw(chips: int, best: bool) -> void:
	draw_result.text = tr("CHIP_JACKPOT" if best else "CHIP_DRAWN").format({"n": chips})
	if best:
		draw_result.add_theme_color_override("font_color", JACKPOT)
	else:
		draw_result.remove_theme_color_override("font_color")
	draw_result.add_theme_font_size_override("font_size", 40 if best else 34)
	draw_result.visible = true
	draw_result.modulate.a = 1.0
	if _draw_tween != null:
		_draw_tween.kill()
	_draw_tween = create_tween()
	_draw_tween.tween_interval(DRAW_SHOW * 0.6)
	_draw_tween.tween_property(draw_result, "modulate:a", 0.0, DRAW_SHOW * 0.4)
	_draw_tween.tween_callback(func() -> void: draw_result.visible = false)


func upgrade_button(g: int) -> Button:
	return _buttons[g]
