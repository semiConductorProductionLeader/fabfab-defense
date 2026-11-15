class_name DailyBanner
extends Toast
## 오늘의 도전 시작 띠 (구현사항 340 §6): 보스 경고 띠와 같은 화면 가운데 가로 띠, 보라 3초.
## 위 큰 "오늘의 도전!", 아래 오늘 규칙 두 이름 (좋은 것 · 나쁜 것). 1웨이브 "팹을 지켜라!" 띠 대신 뜬다

const BOX := Vector2(1080, 230)
const COLOR := Color(0.36, 0.16, 0.56, 0.9)
const SECONDS := 3.0
const TITLE_H := 140.0
const RULES_FONT := 40
## 규칙 줄 글자 색 (밝은 노랑 — 보라 위에서 제목과 갈리게)
const RULES_COLOR := Color("ffe58a")

var rules_label: Label


func _init() -> void:
	super(Vector2.ZERO, BOX, COLOR, 72)
	text_label.size = Vector2(BOX.x, TITLE_H)
	text_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	rules_label = UiKit.label(self, Vector2(40, TITLE_H - 20), Vector2(BOX.x - 80, 90), RULES_FONT, HORIZONTAL_ALIGNMENT_CENTER)
	rules_label.add_theme_color_override("font_color", RULES_COLOR)


## 띠를 띄운다. mods = [좋은 id, 나쁜 id] (차례가 섞여도 좋은 것 먼저)
func show_daily(mods: Array, seconds: float = SECONDS) -> void:
	text_label.text = tr("DAILY_BANNER")
	UiKit.fit(text_label, 72)
	var o := DailyModel.ordered(mods)
	rules_label.text = "  ·  ".join(PackedStringArray(o.map(func(id: String) -> String: return DailyModel.mod_name(id))))
	UiKit.fit(rules_label, RULES_FONT)
	_left = seconds
	visible = true
