class_name BoxResultOverlay
extends Overlay
## 상자 결과 (구현사항 15 §5, 23 §3, 165): 상자가 흔들리다 빛과 함께 열리고(상자 단계),
## 받은 것이 그림 카드로 하나씩 튀어나온다(카드 단계). 흔한 것부터 좋은 것 순서, 연출 중 누르면 건너뛴다.
## 나타남은 Tween 없이 시간 _t에서 바로 계산한다 (건너뛰기·테스트, 165 §4).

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
const BOX_PX := 360.0
## 상자 단계 시간표 (초)
const DROP_END := 0.3
const SHAKES := [0.35, 0.6, 0.85]
const SHAKE_LEN := 0.18
const BURST := 1.05
const BOX_END := 1.4
const RAYS_END := 1.9
## 카드 단계
const TILE_STEP := 0.12
const TILE_POP := 0.3
const RARE := 3
const GLOW_SPIN := 0.6
## 상자 단계는 바탕을 더 어둡게 (상자·빛줄기가 돋보이게)
const DIM_BOX := 0.8
const DIM_CARDS := 0.55
## 재화별 카드 틀 (165 §2). 카드는 등급 틀
const KIND_KITS := {"gold": "card_yellow", "diamonds": "card_blue", "cores": "card_orange",
		"relic_shards": "card_purple", "box": "card_green"}
const UI_DIR := "res://assets/sprites/ui/"

var ctx: MetaContext
## 카드 글자 (보여 주는 순서)
var rows: Array[Label] = []
## 카드 (보여 주는 순서)
var tiles: Array[Control] = []
## 카드에 담긴 항목 (보여 주는 순서)
var shown: Array = []
var list: Control
## 빛나는 카드의 빛 (카드 번호 → BoxRays). 모든 카드 밑 한 층(glow_layer)에 있어 옆 카드를 덮지 않는다
var glows: Dictionary = {}
var glow_layer: Control
var scroll: ScrollContainer
var ok_button: Button
var playing := false
## 상자 단계
var box_layer: Control
var box_art: TextureRect
var rays: BoxRays
var flash: ColorRect
## 연출 중 어디를 눌러도 건너뛰기 (165 §1-3)
var tap_catcher: Control
var _t := 0.0
var _has_box := false


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	build_panel(PANEL_POS, PANEL_SIZE, tr("BOX_RESULT"))
	scroll = ScrollContainer.new()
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
	ok_button = UiKit.button(panel, Vector2((PANEL_SIZE.x - 400) / 2.0, PANEL_SIZE.y - 124), Vector2(400, 100), tr("OK"), 40, "", &"PrimaryButton")
	ok_button.pressed.connect(close)
	box_layer = Control.new()
	box_layer.size = SCREEN
	box_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box_layer)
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


## title_key: 창 제목 (설비 뽑기는 RELIC_RESULT, 149 §7). box_id: 연 상자 (있으면 상자 단계부터, 165 §1)
func show_items(items: Array, title_key: String = "BOX_RESULT", box_id: String = "") -> void:
	set_title(tr(title_key))
	for t in tiles:
		t.queue_free()
	tiles.clear()
	for g in glows.values():
		(g as Node).queue_free()
	glows.clear()
	rows.clear()
	shown = LobbyModel.reveal_order(items, ctx.defs)
	var n_rows := ceili(shown.size() / float(COLS))
	var grid_h := n_rows * TILE.y + maxi(0, n_rows - 1) * GAP
	list.custom_minimum_size.y = grid_h + 20
	var top := maxf(10.0, (SCROLL_SIZE.y - grid_h) / 2.0)  # 적으면 세로 가운데
	for i in shown.size():
		_add_tile(i, shown[i], _tile_pos(i, shown.size(), top))
	scroll.scroll_vertical = 0
	var tex: Texture2D = ShopLayout.art("box_" + box_id) if box_id != "" else null
	_has_box = tex != null
	box_art.texture = tex
	_t = 0.0
	playing = true
	open()
	_apply()
	set_process(true)


## 카드 단계가 시작하는 시각 (상자가 없으면 0)
func cards_start() -> float:
	return BOX_END if _has_box else 0.0


func end_time() -> float:
	return cards_start() + maxi(0, shown.size() - 1) * TILE_STEP + TILE_POP


## 시간을 민다 (테스트, _process)
func advance(sec: float) -> void:
	_t += sec
	_apply()


## 끝 상태로 (모든 카드가 보임)
func skip() -> void:
	_t = maxf(_t, end_time())
	_apply()


func open() -> void:
	super.open()
	box_layer.size = size
	flash.size = size
	tap_catcher.size = size


func _process(delta: float) -> void:
	if not visible:
		return
	if playing:
		advance(delta)
	# 빛나는 카드의 빛은 늘 천천히 돈다
	for g in glows.values():
		(g as Control).rotation += delta * GLOW_SPIN


func _gui_input(event: InputEvent) -> void:
	if playing:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			skip()
		accept_event()
		return
	super._gui_input(event)


func _on_catcher_input(event: InputEvent) -> void:
	if playing and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		skip()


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
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(t)
	var rarity := LobbyModel.item_rarity(item, ctx.defs)
	var kit := _kit_of(item, rarity)
	if rarity >= RARE:
		var glow := BoxRays.new()
		glow.radius = TILE.y * 0.72
		glow.count = 10
		glow.fill = 0.55
		glow.color = Color(ViewPalette.grade_color(mini(rarity, UiTheme.GRADE_KITS.size() - 1)), 0.9)
		glow.position = t.position + TILE / 2.0
		glow.visible = false
		glow_layer.add_child(glow)
		glows[i] = glow
	var frame := Panel.new()
	frame.name = "Frame"
	frame.size = TILE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", UiTheme.kit_box(kit, ViewPalette.grade_color(clampi(rarity, 0, 4))))
	t.add_child(frame)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.position = Vector2((TILE.x - ICON.x) / 2.0, 12)
	icon.size = ICON
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = _icon_of(item)
	t.add_child(icon)
	var ly := 12 + ICON.y
	var l := UiKit.label(t, Vector2(8, ly), Vector2(TILE.x - 16, TILE.y - LABEL_BOTTOM - ly), 28, HORIZONTAL_ALIGNMENT_CENTER)
	l.theme = UiTheme.shared()  # 등급 색 틀 위: 흰 글자 + 외곽선
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text = LobbyModel.item_text(item, ctx.vd)
	_fit_two_lines(l)
	rows.append(l)
	tiles.append(t)


func _kit_of(item: Dictionary, rarity: int) -> String:
	var kind: String = item["kind"]
	if kind == "cards":
		return "card_" + UiTheme.GRADE_KITS[clampi(rarity, 0, UiTheme.GRADE_KITS.size() - 1)].trim_prefix("btn_")
	return KIND_KITS.get(kind, "card_grey")


func _icon_of(item: Dictionary) -> Texture2D:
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


## 시간 _t에 맞춰 상자·빛·카드를 놓는다
func _apply() -> void:
	var t := _t
	var in_box := _has_box and t < BOX_END
	_dim.color.a = DIM_BOX if in_box else DIM_CARDS
	panel.visible = not in_box
	box_art.visible = in_box
	var c := size / 2.0
	rays.position = c
	if _has_box:
		_apply_box(t, c)
	else:
		rays.visible = false
		flash.color.a = 0.0
	var start := cards_start()
	var last_shown := -1
	for i in tiles.size():
		var k := (t - start - i * TILE_STEP) / TILE_POP
		var tile := tiles[i]
		tile.visible = k > 0.0
		if glows.has(i):
			(glows[i] as Control).visible = tile.visible
		if not tile.visible:
			continue
		last_shown = i
		k = minf(k, 1.0)
		var peak := 1.3 if LobbyModel.item_rarity(shown[i], ctx.defs) >= RARE else 1.15
		# 작게 시작 → 60%에서 가장 크게 → 제자리
		var s := lerpf(0.2, peak, k / 0.6) if k < 0.6 else lerpf(peak, 1.0, (k - 0.6) / 0.4)
		tile.scale = Vector2(s, s)
		tile.modulate.a = minf(1.0, k / 0.4)
		if glows.has(i):
			(glows[i] as Control).scale = Vector2(s, s)
			(glows[i] as Control).modulate.a = tile.modulate.a
	# 새 카드가 나오면 창 안에서 따라 내려간다
	if playing and last_shown >= 0:
		var bottom := tiles[last_shown].position.y + TILE.y + 20
		scroll.scroll_vertical = maxi(scroll.scroll_vertical, int(bottom - SCROLL_SIZE.y))
	if playing and t >= end_time():
		playing = false
	ok_button.visible = not playing
	tap_catcher.visible = playing
	set_process(visible)


func _apply_box(t: float, c: Vector2) -> void:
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
	# 번쩍임: 터지는 순간 가장 밝고 BOX_END까지 사라진다
	var f := 0.0
	if t >= BURST and t < BOX_END:
		f = 0.85 * (1.0 - (t - BURST) / (BOX_END - BURST))
	flash.color.a = f
	# 빛줄기: 터지면서 커지며 돌고, RAYS_END까지 사라진다
	rays.visible = t >= BURST - 0.1 and t < RAYS_END
	if rays.visible:
		var r := clampf((t - (BURST - 0.1)) / 0.35, 0.0, 1.0)
		rays.scale = Vector2(r, r) * 1.2
		rays.rotation = t * 0.9
		rays.modulate.a = 1.0 if t < BOX_END else 1.0 - (t - BOX_END) / (RAYS_END - BOX_END)
