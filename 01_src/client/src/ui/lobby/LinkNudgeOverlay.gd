class_name LinkNudgeOverlay
extends Overlay
## 계정 연결 권유 (구현사항 338 §3-2): 10웨이브 돌파 뒤 로비에서 한 번. "진행을 지켜요!" + 설명,
## 제공자 버튼(애플은 HIG 버튼 — 201 바뀜 1, 구글은 젤리 + G) → link_requested, 아래 "나중에".
## 연결 흐름(다른 계정이면 바꿀지 확인)은 로비가 설정과 같은 길로 한다 (181 §5).

## 제공자를 눌렀다 (창은 이미 닫힘)
signal link_requested(provider: String)

const PANEL_W := 900.0
const SIDE := 40.0
const DESC_Y := 100.0
const DESC_H := 150.0
const DESC_FONT := 32
const BTN_Y := 280.0
const BTN_H := 120.0
const BTN_GAP := 24.0
const BTN_FONT := 38
const LATER_H := 100.0
const BOTTOM := 40.0

var desc_label: Label
var provider_buttons: Array[Button] = []
var later_button: Button


## providers: 이 기기에서 쓸 수 있는 제공자 (SocialAuth.providers 순서)
func setup(providers: Array) -> void:
	var n := providers.size()
	var h := BTN_Y + n * (BTN_H + BTN_GAP) + LATER_H + BOTTOM
	build_panel(Vector2((SCREEN.x - PANEL_W) / 2.0, (SCREEN.y - h) / 2.0), Vector2(PANEL_W, h), tr("LINK_NUDGE_TITLE"))
	var w := PANEL_W - 2 * SIDE
	desc_label = UiKit.label(panel, Vector2(SIDE, DESC_Y), Vector2(w, DESC_H), DESC_FONT, HORIZONTAL_ALIGNMENT_CENTER)
	desc_label.text = tr("LINK_NUDGE_DESC")
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_label.add_theme_color_override("font_color", UiTheme.DIM_INK)
	for i in n:
		var p: String = providers[i]
		var at := Vector2(SIDE, BTN_Y + i * (BTN_H + BTN_GAP))
		var b: Button = AppleSignInButton.make(panel, at, Vector2(w, BTN_H), tr("ACCOUNT_LINK_APPLE"), BTN_FONT) if p == "apple" \
				else UiKit.button(panel, at, Vector2(w, BTN_H), tr("ACCOUNT_LINK_GOOGLE"), BTN_FONT, "google_logo")
		b.pressed.connect(func() -> void:
			close()
			link_requested.emit(p))
		provider_buttons.append(b)
	later_button = UiKit.button(panel, Vector2(SIDE, BTN_Y + n * (BTN_H + BTN_GAP)), Vector2(w, LATER_H), tr("LINK_NUDGE_LATER"),
		34, "", &"TealButton")
	later_button.pressed.connect(close)
