class_name UpdateOverlay
extends Overlay
## 업데이트 창 (구현사항 291 §5-3). App이 화면 맨 위에 둔다.
## 강제: 짙은 덮개, [업데이트] 하나, 닫을 수 없음 (바깥·뒤로 가기로도). 권장: [나중에]·[업데이트], 바깥을 누르면 나중에.

## [업데이트]를 눌렀다 (App이 스토어를 연다)
signal update_pressed

const PANEL_SIZE := Vector2(900, 800)
const PANEL_POS := Vector2((1080 - PANEL_SIZE.x) / 2.0, (1920 - PANEL_SIZE.y) / 2.0)
const SIDE := 50.0
const ICON_Y := 100.0
const ICON := 220.0
const DESC_Y := 350.0
const DESC_H := 220.0
const BTN_Y := 610.0
const BTN_H := 136.0
const GAP := 30.0
const DIM_FORCED := 0.85
const DIM_RECOMMEND := 0.55
## 화면 안 z_index(로비 diamond_gain_label 2)보다 위에 그린다
const Z := 10

## "forced" | "recommend" | "" (닫힘)
var mode := ""
var icon_rect: TextureRect
var desc_label: Label
var update_button: Button
var later_button: Button


func _init() -> void:
	super()
	build_panel(PANEL_POS, PANEL_SIZE, tr("UPDATE_TITLE"))
	z_index = Z  # 로비의 떠오르는 재화 글(z 2)보다 위
	close_button.visible = false
	icon_rect = UiKit.icon_rect(panel, Vector2((PANEL_SIZE.x - ICON) / 2.0, ICON_Y), Vector2(ICON, ICON), "app_icon_192")
	desc_label = UiKit.label(panel, Vector2(SIDE, DESC_Y), Vector2(PANEL_SIZE.x - 2 * SIDE, DESC_H), 40,
		HORIZONTAL_ALIGNMENT_CENTER)
	desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	later_button = UiKit.button(panel, Vector2.ZERO, Vector2(10, BTN_H), tr("UPDATE_LATER"), 42)
	later_button.pressed.connect(close)
	update_button = UiKit.button(panel, Vector2.ZERO, Vector2(10, BTN_H), tr("UPDATE_NOW"), 44, "upgrade", &"PrimaryButton")
	update_button.pressed.connect(func() -> void: update_pressed.emit())


## 닫을 수 없는 업데이트 화면
func show_forced() -> void:
	mode = "forced"
	desc_label.text = tr("UPDATE_FORCED_DESC")
	later_button.visible = false
	update_button.position = Vector2(SIDE, BTN_Y)
	update_button.size = Vector2(PANEL_SIZE.x - 2 * SIDE, BTN_H)
	_dim.color.a = DIM_FORCED
	open()


## 권장 창 (나중에로 닫는다)
func show_recommend() -> void:
	mode = "recommend"
	desc_label.text = tr("UPDATE_RECOMMEND_DESC")
	var half := (PANEL_SIZE.x - 2 * SIDE - GAP) / 2.0
	later_button.visible = true
	later_button.position = Vector2(SIDE, BTN_Y)
	later_button.size = Vector2(half, BTN_H)
	update_button.position = Vector2(SIDE + half + GAP, BTN_Y)
	update_button.size = Vector2(half, BTN_H)
	_dim.color.a = DIM_RECOMMEND
	open()


func is_forced() -> bool:
	return visible and mode == "forced"


## 강제는 사람이 닫을 수 없다 (바깥 누름·뒤로 가기). App이 정책이 풀렸을 때 dismiss로 내린다
func close() -> void:
	if mode == "forced":
		return
	mode = ""
	super.close()


## 사람 동작이 아닌 내림 (강제가 풀림·판 화면으로 감)
func dismiss() -> void:
	mode = ""
	super.close()
