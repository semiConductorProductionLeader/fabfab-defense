class_name BoxResultOverlay
extends Overlay
## 상자 결과 (구현사항 15 §5, 23 §3, 165, 171): 상자가 흔들리다 빛과 함께 열리고(상자 단계),
## 받은 것이 뒷면(검은 칩) 카드로 깔린다(깔기). 카드를 눌러 뒤집는다 (모두 열기, 바깥 누름도).
## 흔한 것부터 좋은 것 순서, 뒷면에 등급 빛(희귀도 2+ 테두리, 3+ 도는 빛줄기), 좋은 것은 뜸 들이고 크게 뒤집힌다.
## 모양은 Tween 없이 시간 _t에서 바로 계산한다 (건너뛰기·테스트, 165 §4). 카드마다 뒤집기 시작 시각 _flip_at.

const PANEL_POS := Vector2(90, 400)
const PANEL_SIZE := Vector2(900, 1120)
const SCROLL_POS := Vector2(50, 130)
const SCROLL_SIZE := Vector2(800, 850)
const TILE := Vector2(200, 250)
const GAP := 30.0
const COLS := 3
const ICON := Vector2(160, 132)
## 카드 아래 어두운 띠 위까지만 글자 (칩 카드 틀)
const LABEL_BOTTOM := 16.0
const MARK := 96.0
const BOX_PX := 360.0
## 상자 단계 시간표 (초)
const DROP_END := 0.3
const SHAKES := [0.35, 0.6, 0.85]
const SHAKE_LEN := 0.18
const BURST := 1.05
const BOX_END := 1.4
const RAYS_END := 1.9
## 깔기 (171 §1-2)
const DEAL_STEP := 0.08
const DEAL_POP := 0.3
## 뒤집기 (171 §1-3·§3)
const FLIP := 0.3
const RARE_WAIT := 0.35
const SETTLE := 0.2
const RARE := 3
const AURA := 2
const GLOW_SPIN := 0.6
## 누름으로 치는 거리 (넘으면 스크롤 끌기)
const TAP_SLOP := 24.0
## 상자 단계는 바탕을 더 어둡게 (상자·빛줄기가 돋보이게)
const DIM_BOX := 0.8
const DIM_CARDS := 0.55
## 재화별 카드 틀 (165 §2). 카드는 등급 틀 (UiTheme.card_box)
const KIND_KITS := {"gold": "card_yellow", "diamonds": "card_blue", "cores": "card_orange",
		"relic_shards": "card_purple", "box": "card_green", "emote": "card_purple"}
const UI_DIR := "res://assets/sprites/ui/"
const BACK_KIT := "card_black"
const BACK_FALLBACK := Color(0.17, 0.19, 0.24)
const SPARKLE := "res://assets/sprites/fx_bg/sparkle.png"

var ctx: MetaContext
## 카드 앞면 글자 (보여 주는 순서)
var rows: Array[Label] = []
## 카드 (보여 주는 순서). 자식 Back(뒷면)·Front(앞면: Frame·Icon·글자)
var tiles: Array[Control] = []
## 카드에 담긴 항목 (보여 주는 순서)
var shown: Array = []
var list: Control
## 희귀도 3+ 카드 뒤 도는 빛 (카드 번호 → BoxRays), 희귀도 2+ 테두리 빛 (카드 번호 → Panel).
## 모두 카드들 밑 한 층(glow_layer)에 있어 옆 카드를 덮지 않는다
var glows: Dictionary = {}
var auras: Dictionary = {}
var glow_layer: Control
## 반짝이 층 (카드들 위)
var fx_layer: Control
var scroll: ScrollContainer
var ok_button: Button
## 뒷면이 남아 있을 때 확인 버튼 자리에 (171 §1-4)
var open_all_button: Button
## 끝(모두 뒤집힘 + 움직임 끝)까지 true
var playing := false
## 상자 단계
var box_layer: Control
var box_art: TextureRect
var rays: BoxRays
var flash: ColorRect
## 상자·깔기 중 어디를 눌러도 깔기 끝으로 (171 §1-6)
var tap_catcher: Control
var _t := 0.0
## 테두리 빛 숨쉬기 시계 (_t는 끝나면 멈추지만 빛은 계속 숨 쉰다, 리뷰 I-1)
var _glow_t := 0.0
var _has_box := false
var _rarity: Array[int] = []
## 카드마다 뒤집기 시작 시각 (-1 = 아직)
var _flip_at: Array[float] = []
var _burst_done: Array[bool] = []
## 모두 열기로 한꺼번에 뒤집는 카드 (205 §6): 뜸 들이기 없음, 스크롤 따라가지 않음
var _batch: Array[bool] = []
var _press_pos: Array[Vector2] = []


func setup(p_ctx: MetaContext) -> void:
	open_sfx = &""  # 상자·카드 소리가 따로 있다 (256 §5)
	ctx = p_ctx
	build_panel(PANEL_POS, PANEL_SIZE, tr("BOX_RESULT"))
	scroll = TouchScroll.new()
	scroll.position = SCROLL_POS
	scroll.size = SCROLL_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	list = Control.new()
	list.custom_minimum_size = Vector2(SCROLL_SIZE.x - 20, 0)
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(list)
	glow_layer = Control.new()
	glow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(glow_layer)
	fx_layer = Control.new()
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(fx_layer)
	var bpos := Vector2((PANEL_SIZE.x - 400) / 2.0, PANEL_SIZE.y - 124)
	ok_button = UiKit.button(panel, bpos, Vector2(400, 100), tr("OK"), 40, "", &"PrimaryButton")
	ok_button.pressed.connect(close)
	open_all_button = UiKit.button(panel, bpos, Vector2(400, 100), tr("OPEN_ALL"), 40, "", &"PrimaryButton")
	open_all_button.pressed.connect(flip_all)
	# 상자·빛줄기는 결과 창 밑 (빛줄기가 사라지는 동안 카드를 덮지 않게, 165 리뷰 M2)
	box_layer = Control.new()
	box_layer.size = SCREEN
	box_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box_layer)
	move_child(box_layer, panel.get_index())
	rays = BoxRays.new()
	box_layer.add_child(rays)
	box_art = TextureRect.new()
	box_art.size = Vector2(BOX_PX, BOX_PX)
	box_art.pivot_offset = box_art.size / 2.0
	box_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	box_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box_layer.add_child(box_art)
	flash = ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	flash.size = SCREEN
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	tap_catcher = Control.new()
	tap_catcher.size = SCREEN
	tap_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	tap_catcher.gui_input.connect(_on_catcher_input)
	add_child(tap_catcher)


## 숨어 있으면 돌지 않는다 (_process가 있으면 엔진이 트리에 들어올 때 켠다, 165 리뷰 M1)
func _ready() -> void:
	set_process(visible)


## title_key: 창 제목 (설비 뽑기는 RELIC_RESULT, 149 §7). box_id: 연 상자 (있으면 상자 단계부터, 165 §1)
## face_up: 뒤집기 없이 앞면으로 바로 (우편·출석 보상, 171 §1-7)
func show_items(items: Array, title_key: String = "BOX_RESULT", box_id: String = "", face_up := false) -> void:
	set_title(tr(title_key))
	for t in tiles:
		t.queue_free()
	tiles.clear()
	for g in glows.values() + auras.values():
		(g as Node).queue_free()
	glows.clear()
	auras.clear()
	for f in fx_layer.get_children():
		f.queue_free()
	rows.clear()
	shown = LobbyModel.reveal_order(items, ctx.defs)
	_rarity.clear()
	_flip_at.clear()
	_burst_done.clear()
	_batch.clear()
	_press_pos.clear()
	var best := 0
	for it in shown:
		var r := LobbyModel.item_rarity(it, ctx.defs)
		_rarity.append(r)
		_flip_at.append(-1.0)
		_burst_done.append(false)
		_batch.append(false)
		_press_pos.append(Vector2.ZERO)
		best = maxi(best, r)
	var n_rows := ceili(shown.size() / float(COLS))
	var grid_h := n_rows * TILE.y + maxi(0, n_rows - 1) * GAP
	list.custom_minimum_size.y = grid_h + 20
	var top := maxf(10.0, (SCROLL_SIZE.y - grid_h) / 2.0)  # 적으면 세로 가운데
	for i in shown.size():
		_add_tile(i, shown[i], _tile_pos(i, shown.size(), top))
	fx_layer.move_to_front()
	scroll.scroll_vertical = 0
	var tex: Texture2D = ShopLayout.art("box_" + box_id) if box_id != "" else null
	_has_box = tex != null
	box_art.texture = tex
	# 빛줄기 색 = 가장 좋은 항목의 등급 색 (171 §1-1)
	rays.color = Color(_grade_color(best), 0.55) if best >= AURA else BoxRays.DEFAULT_COLOR
	rays.queue_redraw()
	_t = 0.0
	playing = true
	open()
	_apply()
	if face_up:
		skip()
		Sfx.play(&"reward_get")  # 뒤집기 없이 바로 보이는 보상 (우편·출석, 256 §5)


## 카드 단계(깔기)가 시작하는 시각 (상자가 없으면 0)
func cards_start() -> float:
	return BOX_END if _has_box else 0.0


## 깔기가 끝나는 시각 (모두 뒷면으로 자리 잡음)
func intro_end() -> float:
	return cards_start() + maxi(0, shown.size() - 1) * DEAL_STEP + DEAL_POP


## 시간을 민다 (테스트, _process)
func advance(sec: float) -> void:
	var t0 := _t
	_t += sec
	_box_sfx(t0, _t)
	_apply()


## 상자 흔들림·열림 소리: 시간이 그 시각을 넘을 때 (256 §5). 건너뛴 시간(skip_intro)은 소리 없음
func _box_sfx(t0: float, t1: float) -> void:
	if not _has_box:
		return
	for at: float in SHAKES:
		if t0 < at and t1 >= at:
			Sfx.play(&"box_shake")
	if t0 < BURST and t1 >= BURST:
		Sfx.play(&"box_open")


## 상자·깔기를 건너뛰어 모두 뒷면으로 깔린 상태 (171 §1-6)
func skip_intro() -> void:
	_t = maxf(_t, intro_end())
	_apply()


## 끝 상태로 (모두 뒤집힘, 반짝이 없이)
func skip() -> void:
	skip_intro()
	for i in tiles.size():
		if _flip_at[i] < 0.0:
			_flip_at[i] = _t
	var end := _t
	for i in tiles.size():
		end = maxf(end, _flip_done(i))
		_burst_done[i] = true
	_t = end
	_apply()


func revealed(i: int) -> bool:
	return _flip_at[i] >= 0.0 and _t >= _flip_at[i] + _wait(i) + FLIP / 2.0


## 카드 하나를 뒤집기 시작한다 (이미 시작했으면 그대로)
func flip(i: int) -> void:
	if i < 0 or i >= tiles.size() or _flip_at[i] >= 0.0:
		return
	_flip_at[i] = maxf(_t, intro_end())
	_apply()


## 남은 뒷면 카드를 모두 같은 때 뒤집는다 (205 §6, 171 §1-4의 차례 뒤집기를 바꿈).
## 뜸 들이기는 없고, 좋은 것의 큰 튐·번쩍임·반짝이는 그대로 같은 때 나온다
func flip_all() -> void:
	var at := maxf(_t, intro_end())
	for i in tiles.size():
		if _flip_at[i] >= 0.0:
			continue
		_flip_at[i] = at
		_batch[i] = true
	_apply()


func open() -> void:
	super.open()
	box_layer.size = size
	flash.size = size
	tap_catcher.size = size
	set_process(true)


func close() -> void:
	set_process(false)
	super.close()


func _process(delta: float) -> void:
	if not visible:
		return
	_glow_t += delta
	if playing:
		advance(delta)
	# 빛나는 카드의 빛은 늘 천천히 돌고, 테두리 빛은 숨 쉬듯 밝아졌다 어두워진다
	for g in glows.values():
		(g as Control).rotation += delta * GLOW_SPIN
	if not playing:
		for i in auras:
			_apply_aura(i)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		super._gui_input(event)
		return
	if not playing:
		super._gui_input(event)
		return
	accept_event()
	if event.pressed:
		return
	# 바깥 누름: 연출 중 = 깔기 끝, 뒷면이 남았으면 = 모두 열기, 다 뒤집기 시작했으면 = 끝으로
	if _t < intro_end():
		skip_intro()
	elif _flip_at.has(-1.0):
		flip_all()
	else:
		skip()


func _on_catcher_input(event: InputEvent) -> void:
	if playing and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		skip_intro()


func _on_tile_input(event: InputEvent, i: int) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press_pos[i] = event.position
	elif event.position.distance_to(_press_pos[i]) <= TAP_SLOP:
		flip(i)


## 줄마다 가로 가운데 (덜 찬 마지막 줄도)
func _tile_pos(i: int, n: int, top: float) -> Vector2:
	var row := i / COLS
	var in_row := mini(COLS, n - row * COLS)
	var left := (list.custom_minimum_size.x - (in_row * TILE.x + (in_row - 1) * GAP)) / 2.0
	return Vector2(left + (i % COLS) * (TILE.x + GAP), top + row * (TILE.y + GAP))


func _add_tile(i: int, item: Dictionary, pos: Vector2) -> void:
	var t := Control.new()
	t.position = pos
	t.size = TILE
	t.pivot_offset = TILE / 2.0
	t.mouse_filter = Control.MOUSE_FILTER_PASS  # 끌면 스크롤, 누르면 뒤집기
	t.gui_input.connect(_on_tile_input.bind(i))
	list.add_child(t)
	var rarity := _rarity[i]
	var col := _grade_color(rarity)
	if rarity >= AURA:
		var aura := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(18)
		sb.shadow_color = Color(col.lightened(0.2), 1.0)
		sb.shadow_size = 40
		aura.add_theme_stylebox_override("panel", sb)
		aura.position = pos - Vector2(4, 4)
		aura.size = TILE + Vector2(8, 8)
		aura.pivot_offset = aura.size / 2.0
		aura.mouse_filter = Control.MOUSE_FILTER_IGNORE
		aura.visible = false
		glow_layer.add_child(aura)
		auras[i] = aura
	if rarity >= RARE:
		var glow := BoxRays.new()
		glow.radius = TILE.y * 0.72
		glow.count = 10
		glow.fill = 0.55
		glow.color = Color(col, 0.9)
		glow.position = pos + TILE / 2.0
		glow.visible = false
		glow_layer.add_child(glow)
		glows[i] = glow
	# 뒷면: 검은 칩 + 금색 반짝 표시 (171 §2)
	var back := _face(t, "Back")
	var bframe := Panel.new()
	bframe.name = "Frame"
	bframe.size = TILE
	bframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bframe.add_theme_stylebox_override("panel", UiTheme.kit_box(BACK_KIT, BACK_FALLBACK))
	back.add_child(bframe)
	var mark := TextureRect.new()
	mark.name = "Mark"
	mark.texture = _load(UI_DIR + "card_back_mark.png")
	mark.size = Vector2(MARK, MARK)
	mark.position = (TILE - mark.size) / 2.0
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(mark)
	# 앞면
	var front := _face(t, "Front")
	var frame := Panel.new()
	frame.name = "Frame"
	frame.size = TILE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_front: StyleBox = UiTheme.card_box(rarity) if item["kind"] == "cards" \
			else UiTheme.kit_box(KIND_KITS.get(item["kind"], "card_grey"), col)
	frame.add_theme_stylebox_override("panel", sb_front)
	front.add_child(frame)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.position = Vector2((TILE.x - ICON.x) / 2.0, 12)
	icon.size = ICON
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = _icon_of(item)
	front.add_child(icon)
	var ly := 12 + ICON.y
	var l := UiKit.label(front, Vector2(8, ly), Vector2(TILE.x - 16, TILE.y - LABEL_BOTTOM - ly), 28, HORIZONTAL_ALIGNMENT_CENTER)
	l.theme = UiTheme.shared()  # 등급 색 틀 위: 흰 글자 + 외곽선
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text = LobbyModel.item_text(item, ctx.vd)
	_fit_two_lines(l)
	rows.append(l)
	tiles.append(t)


static func _face(t: Control, face_name: String) -> Control:
	var c := Control.new()
	c.name = face_name
	c.size = TILE
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(c)
	return c


static func _grade_color(rarity: int) -> Color:
	return ViewPalette.grade_color(clampi(rarity, 0, UiTheme.GRADE_KITS.size() - 1))


func _icon_of(item: Dictionary) -> Texture2D:
	return icon_for(item, ctx)


## 항목 그림 (결과 카드·확률 표가 함께 쓴다)
static func icon_for(item: Dictionary, ctx: MetaContext) -> Texture2D:
	match String(item["kind"]):
		"cards":
			if item.has("unit_id"):
				return ctx.vd.unit_texture(item["unit_id"])
			return _load(UI_DIR + "card.png")
		"gold", "diamonds", "cores":
			return _load(UI_DIR + "cur_%s.png" % item["kind"])
		"relic_shards":
			var fid: String = item.get("facility_id", "")
			if fid == "":
				fid = ctx.meta.raw["facilities"][0]["id"]
			return _load(UI_DIR + "relic_%s.png" % fid)
		"box":
			return ShopLayout.art("box_" + String(item["id"]))
		"emote":
			return _load(UI_DIR + "emote_%s.png" % item["id"])  # 185 §4-2
	return null


static func _load(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


## 두 줄 안에 들어가게 띄어쓰기에서만 줄을 바꾸고, 넘치면 글자를 줄인다 (165 §2).
## 글꼴 자동 줄바꿈은 한글 낱말 가운데서도 끊어서 ("도핑재료 카/드") 직접 나눈다
func _fit_two_lines(l: Label) -> void:
	var font := l.get_theme_font(&"font")
	var src := l.text
	var fs := UiTheme.fs(28)
	var lines := _wrap_words(src, font, fs, l.size.x)
	while fs > 18 and (lines.size() > 2 or not _lines_fit(lines, font, fs, l.size.x)):
		fs -= 2
		lines = _wrap_words(src, font, fs, l.size.x)
	if lines.size() > 2:  # 가장 작아도 넘치면 뒤를 둘째 줄에 모은다
		lines = [lines[0], " ".join(lines.slice(1))]
	l.text = "\n".join(lines)
	l.add_theme_font_size_override("font_size", fs)


static func _wrap_words(text: String, font: Font, fs: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for w in text.split(" ", false):
		var next := w if cur == "" else cur + " " + w
		if cur != "" and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(cur)
			cur = w
		else:
			cur = next
	if cur != "":
		out.append(cur)
	return out


static func _lines_fit(lines: PackedStringArray, font: Font, fs: int, width: float) -> bool:
	for line in lines:
		if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			return false
	return true


## 좋은 것은 뒤집기 전 뜸 들이기 (171 §3). 모두 열기로 한꺼번에 뒤집을 때는 없다 (205 §6)
func _wait(i: int) -> float:
	return RARE_WAIT if _rarity[i] >= RARE and not _batch[i] else 0.0


## 뒤집기와 튐이 모두 끝나는 시각
func _flip_done(i: int) -> float:
	return _flip_at[i] + _wait(i) + FLIP + SETTLE


## 시간 _t에 맞춰 상자·빛·카드를 놓는다
func _apply() -> void:
	var t := _t
	var in_box := _has_box and t < BOX_END
	_dim.color.a = DIM_BOX if in_box else DIM_CARDS
	panel.visible = not in_box
	box_art.visible = in_box
	var c := size / 2.0
	rays.position = c
	var fl := 0.0
	if _has_box:
		fl = _apply_box(t, c)
	else:
		rays.visible = false
	var start := cards_start()
	var follow := -1
	var all_done := true
	for i in tiles.size():
		var tile := tiles[i]
		var k := (t - start - i * DEAL_STEP) / DEAL_POP
		tile.visible = k > 0.0
		if glows.has(i):
			(glows[i] as Control).visible = tile.visible
		if auras.has(i):
			(auras[i] as Control).visible = tile.visible
		if _flip_at[i] < 0.0 or t < _flip_done(i):
			all_done = false
		if not tile.visible:
			continue
		# 깔기: 작게 시작 → 60%에서 가장 크게 → 제자리 (뒷면)
		var s := 1.0
		var a := 1.0
		if k < 1.0:
			s = lerpf(0.2, 1.15, k / 0.6) if k < 0.6 else lerpf(1.15, 1.0, (k - 0.6) / 0.4)
			a = minf(1.0, k / 0.4)
			follow = i
		var sx := s
		var rot := 0.0
		var front := false
		var f := _flip_at[i]
		if f >= 0.0 and t >= f:
			var w := _wait(i)
			var u := t - f
			if u < w:
				# 뜸 들이기: 점점 세게 떨림
				rot = sin(u * 60.0) * 0.1 * (u / w)
			elif u < w + FLIP / 2.0:
				sx = s * (1.0 - (u - w) / (FLIP / 2.0))
			elif u < w + FLIP:
				front = true
				sx = s * ((u - w - FLIP / 2.0) / (FLIP / 2.0))
			else:
				front = true
				var p := clampf((u - w - FLIP) / SETTLE, 0.0, 1.0)
				var peak := 1.35 if _rarity[i] >= RARE else 1.15
				s *= 1.0 + (peak - 1.0) * sin(p * PI)
				sx = s
			if front and not _burst_done[i]:
				_burst_done[i] = true
				_burst(i)
			if _rarity[i] >= RARE and u >= w + FLIP / 2.0:
				# 좋은 것이 나오는 순간 번쩍 (171 §3)
				fl = maxf(fl, 0.35 * (1.0 - clampf((u - w - FLIP / 2.0) / 0.3, 0.0, 1.0)))
			if u < w + FLIP and not _batch[i]:
				follow = i
		elif _rarity[i] >= RARE and fmod(t, 1.2) < 0.2:
			# 뒷면일 때 좋은 것은 가끔 살짝 떨린다 (171 §2)
			rot = sin(fmod(t, 1.2) * 70.0) * 0.04
		tile.scale = Vector2(sx, s)
		tile.rotation = rot
		tile.modulate.a = a
		tile.get_node("Back").visible = not front
		tile.get_node("Front").visible = front
		if glows.has(i):
			(glows[i] as Control).scale = Vector2(s, s)
			(glows[i] as Control).modulate.a = a
		if auras.has(i):
			_apply_aura(i)
			(auras[i] as Control).scale = Vector2(sx, s)
	flash.color.a = fl
	# 나오거나 뒤집히는 카드가 창 안에 보이게 따라간다
	if follow >= 0:
		_scroll_to(follow)
	var intro := t < intro_end()
	if playing and all_done and tiles.size() > 0:
		playing = false
	elif tiles.is_empty() and not intro:
		playing = false
	ok_button.visible = not playing
	open_all_button.visible = playing and not intro and _flip_at.has(-1.0)
	tap_catcher.visible = playing and intro


## 테두리 빛은 숨 쉬듯 (1.6초 주기)
func _apply_aura(i: int) -> void:
	var aura: Control = auras[i]
	aura.modulate.a = (0.75 + 0.25 * sin(_glow_t * TAU / 1.6)) * tiles[i].modulate.a


func _scroll_to(i: int) -> void:
	var top := int(tiles[i].position.y) - 20
	var bottom := int(tiles[i].position.y + TILE.y) + 20
	if bottom > scroll.scroll_vertical + SCROLL_SIZE.y:
		scroll.scroll_vertical = bottom - int(SCROLL_SIZE.y)
	elif top < scroll.scroll_vertical:
		scroll.scroll_vertical = maxi(0, top)


## 뒤집힐 때 등급 색 반짝이 (171 §1-3). 좋은 것은 두 배
func _burst(i: int) -> void:
	Sfx.play(&"card_rare" if _rarity[i] >= RARE else &"card_flip")
	var p := CPUParticles2D.new()
	p.position = tiles[i].position + TILE / 2.0
	p.texture = _load(SPARKLE)
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 28 if _rarity[i] >= RARE else 14
	p.lifetime = 0.6
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 220.0
	p.initial_velocity_max = 480.0
	p.gravity = Vector2(0, 600)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	p.color = _grade_color(_rarity[i]).lightened(0.3) if _rarity[i] >= 1 else Color(1, 0.95, 0.7)
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.finished.connect(p.queue_free)
	fx_layer.add_child(p)
	p.emitting = true


## 상자 단계 모양. 번쩍임 값을 돌려준다
func _apply_box(t: float, c: Vector2) -> float:
	# 떨어지듯 나타남
	var drop := clampf(t / DROP_END, 0.0, 1.0)
	var y := lerpf(-260.0, 0.0, 1.0 - pow(1.0 - drop, 3))
	var rot := 0.0
	for i in SHAKES.size():
		var u: float = (t - SHAKES[i]) / SHAKE_LEN
		if u >= 0.0 and u < 1.0:
			rot = sin(u * TAU * 2.0) * (0.08 + 0.05 * i) * (1.0 - u)
	var sc := 1.0
	if t >= BURST:
		var b := clampf((t - BURST) / (BOX_END - BURST), 0.0, 1.0)
		sc = 1.0 + 0.6 * b
		box_art.modulate.a = 1.0 - b
	else:
		box_art.modulate.a = drop
	box_art.position = c - box_art.size / 2.0 + Vector2(0, y)
	box_art.rotation = rot
	box_art.scale = Vector2(sc, sc)
	# 빛줄기: 터지면서 커지며 돌고, RAYS_END까지 사라진다
	rays.visible = t >= BURST - 0.1 and t < RAYS_END
	if rays.visible:
		var r := clampf((t - (BURST - 0.1)) / 0.35, 0.0, 1.0)
		rays.scale = Vector2(r, r) * 1.2
		rays.rotation = t * 0.9
		rays.modulate.a = 1.0 if t < BOX_END else 1.0 - (t - BOX_END) / (RAYS_END - BOX_END)
	# 번쩍임: 터지는 순간 가장 밝고 BOX_END까지 사라진다
	if t >= BURST and t < BOX_END:
		return 0.85 * (1.0 - (t - BURST) / (BOX_END - BURST))
	return 0.0
