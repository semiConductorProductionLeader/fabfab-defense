class_name MilestoneOverlay
extends Overlay
## 웨이브 돌파 보상 창 (구현사항 335 §3-3): 단계마다 한 줄 — 웨이브, 보상, 받았으면 체크·흐리게, 다음 단계는 금 테두리.
## 받기 버튼은 없다 (판이 끝날 때 저절로 받는다).

const PANEL_POS := Vector2(60, 270)
const PANEL_W := 960.0
const TOP := 176.0
const ROW := Vector2(860, 100)
const GAP := 10.0
const LEFT := 50.0
const BOTTOM := 50.0
const GOLD := Color(1.0, 0.8, 0.2)

var ctx: MetaContext
var rows: Array[Panel] = []
var checks: Array[TextureRect] = []
var next_frames: Array[Panel] = []
var waves: Array[int] = []


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	var steps := MatchRewards.milestones(ctx.meta)
	build_panel(PANEL_POS, Vector2(PANEL_W, TOP + steps.size() * (ROW.y + GAP) - GAP + BOTTOM), tr("MILESTONE_TITLE"))
	var hint := UiKit.label(panel, Vector2(LEFT, 92), Vector2(ROW.x, 64), 28, HORIZONTAL_ALIGNMENT_CENTER)
	hint.text = tr("MILESTONE_HINT")
	hint.add_theme_color_override("font_color", UiTheme.DIM_INK)
	UiKit.fit(hint, 28)
	for i in steps.size():
		_row(steps[i], Vector2(LEFT, TOP + i * (ROW.y + GAP)))
	ctx.profile_changed.connect(refresh)
	refresh()


func open() -> void:
	refresh()
	super.open()


func _row(step: Dictionary, pos: Vector2) -> void:
	var r := UiKit.panel(panel, pos, ROW, UiTheme.CARD)
	# 칸 스킨의 아래 턱(약 12)을 빼고 세로 가운데. 글자는 크림 칸 위 짙은 색 (창 테마 기본)
	var w := UiKit.label(r, Vector2(24, 0), Vector2(200, ROW.y - 12), 36)
	w.text = tr("MILESTONE_ROW").format({"w": int(step["wave"])})
	UiKit.fit(w, 36)
	var sum := UiKit.label(r, Vector2(240, 0), Vector2(ROW.x - 240 - 96, ROW.y - 12), 30)
	sum.text = LobbyModel.milestone_sum_text(MatchRewards.milestone_summary([step]))
	UiKit.fit(sum, 30)
	var check := UiKit.icon_rect(r, Vector2(ROW.x - 88, (ROW.y - 12 - 72) / 2.0), Vector2(72, 72), "pass_check")
	check.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var frame := Panel.new()
	frame.position = Vector2(-5, -5)
	frame.size = ROW + Vector2(10, 10)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = GOLD
	box.set_border_width_all(6)
	box.set_corner_radius_all(16)
	frame.add_theme_stylebox_override("panel", box)
	r.add_child(frame)
	rows.append(r)
	checks.append(check)
	next_frames.append(frame)
	waves.append(int(step["wave"]))


## 줄 상태를 프로필에 맞춘다: 받은 줄은 체크·흐리게, 다음 줄은 금 테두리
func refresh() -> void:
	var got := ctx.profile.milestone_wave
	var next := MatchRewards.next_milestone(ctx.meta, got)
	var next_wave := int(next.get("wave", -1))
	for i in rows.size():
		var done := waves[i] <= got
		checks[i].visible = done
		next_frames[i].visible = waves[i] == next_wave
		rows[i].modulate = Color(1, 1, 1, 0.5) if done else Color.WHITE
