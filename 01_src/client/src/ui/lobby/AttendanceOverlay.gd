class_name AttendanceOverlay
extends Overlay
## 출석 창 (구현사항 217 §5): 칸 7개 (위 4 · 아래 3, 7일째 넓게), 받은 칸은 흐리게 + 체크, 오늘 칸은 금 테두리, 아래 받기 버튼

## 받은 항목 (로비가 결과 창으로 보여 준다)
signal rewarded(items: Array)

const PANEL_POS := Vector2(60, 400)
const PANEL_SIZE := Vector2(960, 1060)
const CELL := Vector2(200, 320)
const GAP := 20.0
const LEFT := 50.0
const TOP := 130.0
const GOLD := Color(1.0, 0.8, 0.2)

var ctx: MetaContext
var cells: Array[Panel] = []
## 칸마다 받음 체크·오늘 테두리
var checks: Array[TextureRect] = []
var today_frames: Array[Panel] = []
var claim_button: Button


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(PANEL_POS, PANEL_SIZE, tr("ATTENDANCE"))
	var c := Attendance.cycle(ctx.meta)
	for i in c.size():
		var row := 0 if i < 4 else 1
		var col := i if i < 4 else i - 4
		var w := CELL.x if i < 6 else 2 * CELL.x + GAP
		_cell(i, c[i], Vector2(LEFT + col * (CELL.x + GAP), TOP + row * (CELL.y + GAP)), Vector2(w, CELL.y))
	claim_button = UiKit.button(panel, Vector2(180, TOP + 2 * CELL.y + GAP + 60), Vector2(600, 120), tr("ATTENDANCE_CLAIM"), 44, "",
			&"PrimaryButton")
	claim_button.pressed.connect(_claim)
	ctx.profile_changed.connect(refresh)
	refresh()


func open() -> void:
	refresh()
	super.open()


func _cell(i: int, it: Dictionary, pos: Vector2, sz: Vector2) -> void:
	var c := UiKit.panel(panel, pos, sz, UiTheme.CARD)
	var day := UiKit.label(c, Vector2(0, 10), Vector2(sz.x, 50), 32, HORIZONTAL_ALIGNMENT_CENTER)
	day.text = tr("ATTENDANCE_DAY").format({"n": i + 1})
	var subs: Array = it["items"] if it["kind"] == "bundle" else [it]
	var slot_w := sz.x / subs.size()
	for k in subs.size():
		var sub: Dictionary = subs[k]
		var path := LobbyModel.pass_item_icon(sub)
		if ResourceLoader.exists(path):
			var ic := TextureRect.new()
			ic.texture = load(path)
			ic.position = Vector2(k * slot_w + (slot_w - 112) / 2, 70)
			ic.size = Vector2(112, 112)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.add_child(ic)
		# 카드는 등급 이름 줄 + 수 줄 (한 줄씩 줄여 맞춘다)
		var n := UiKit.label(c, Vector2(k * slot_w + 6, 246), Vector2(slot_w - 12, 56), 30, HORIZONTAL_ALIGNMENT_CENTER)
		n.text = LobbyModel.pass_item_amount(sub)
		if sub["kind"] == "cards":
			var who := UiKit.label(c, Vector2(k * slot_w + 6, 194), Vector2(slot_w - 12, 52), 28, HORIZONTAL_ALIGNMENT_CENTER)
			who.text = LobbyModel.pass_item_name(sub)
			UiKit.fit(who, 28)
		else:
			n.position.y = 214
	var check := UiKit.icon_rect(c, Vector2((sz.x - 96) / 2, 78), Vector2(96, 96), "pass_check")
	check.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var frame := Panel.new()
	frame.position = Vector2(-6, -6)
	frame.size = sz + Vector2(12, 12)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = GOLD
	box.set_border_width_all(8)
	box.set_corner_radius_all(18)
	box.shadow_color = Color(GOLD, 0.5)
	box.shadow_size = 12
	frame.add_theme_stylebox_override("panel", box)
	c.add_child(frame)
	cells.append(c)
	checks.append(check)
	today_frames.append(frame)


## 칸 상태·버튼을 프로필에 맞춘다
func refresh() -> void:
	var v := Attendance.view(ctx.profile, ctx.day())
	for i in cells.size():
		var got: bool = i < v["claimed"]
		checks[i].visible = got
		today_frames[i].visible = i == v["today"]
		cells[i].modulate = Color(1, 1, 1, 0.5) if got and i != v["today"] else Color.WHITE
	var can := Attendance.can_claim(ctx.profile, ctx.day())
	claim_button.disabled = not can
	claim_button.text = tr("ATTENDANCE_CLAIM" if can else "ATTENDANCE_TOMORROW")


func _claim() -> void:
	claim_button.disabled = true
	ctx.claim_attendance(func(ok: bool, res: Dictionary) -> void:
		refresh()
		var items: Array = res.get("items", [])
		if ok:
			close()
			if not items.is_empty():
				rewarded.emit(items))
