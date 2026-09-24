class_name MatchScreen
extends Control
## 인게임 화면 루트 (구현사항 09 §2). 매 프레임 세션 진행 → 이벤트 연출 → 노드 동기화 → HUD.
## 화면은 Sim 상태를 읽기만 하고, 조작은 명령으로 session.submit()에 넘긴다.

const SCREEN := Vector2(1080, 1920)

## false면 _process에서 진행하지 않는다 (테스트가 step()을 직접 부른다)
var auto_process := true

var raw: Dictionary
var defs: Defs
var vd: ViewData
var session: LocalSession
var vt: ViewTransform
var mapper: InputMapper
var active_zone := 0

var map_view: MapView
var enemy_layer: EnemyLayer
var unit_layer: UnitLayer
var effect_layer: EffectLayer
var hud: Hud
var bench_bar: BenchBar
var action_bar: ActionBar
## 오버레이를 올리는 곳 (게임 화면 위)
var overlay_root: Control

var _built := false
var _press_pos := Vector2.ZERO
var _press_from := {"kind": "none"}
var _dragging := false
var _ghost: Sprite2D


func _ready() -> void:
	if session == null:
		start()


func _process(delta: float) -> void:
	if auto_process and session != null:
		step(delta)


## 새 판. config가 없으면 혼자 하기를 시간 시드로 시작한다.
func start(config: MatchConfig = null, local_player: int = 0) -> void:
	_ensure_built()
	if config == null:
		config = MatchConfig.new()
		config.solo = true
		config.seed_value = int(Time.get_ticks_usec() % 2147483647) + 1
	session = LocalSession.new()
	session.init(config, defs, local_player)
	vt = ViewTransform.for_player(defs.map, local_player)
	mapper = InputMapper.new(session.sim.state, defs, local_player)
	var zones := HudModel.controlled_zones(session.sim.state, local_player)
	active_zone = local_player if zones.has(local_player) else (zones[0] if zones.size() > 0 else local_player)
	enemy_layer.clear()
	unit_layer.clear()
	effect_layer.clear()
	map_view.setup(defs.map, vt, local_player)
	map_view.set_active_zone(active_zone)
	_on_started()
	_refresh()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	raw = DataFiles.load_raw()
	defs = DefsLoader.build(raw)
	vd = ViewData.new(raw)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var th := Theme.new()
	th.default_font_size = 36
	theme = th
	var bg := ColorRect.new()
	bg.color = ViewPalette.BACKGROUND
	bg.size = SCREEN
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	map_view = MapView.new()
	add_child(map_view)
	unit_layer = UnitLayer.new()
	add_child(unit_layer)
	enemy_layer = EnemyLayer.new()
	add_child(enemy_layer)
	effect_layer = EffectLayer.new()
	add_child(effect_layer)
	hud = Hud.new()
	add_child(hud)
	bench_bar = BenchBar.new()
	bench_bar.build(defs.rules.bench_size)
	add_child(bench_bar)
	action_bar = ActionBar.new()
	add_child(action_bar)
	_ghost = Sprite2D.new()
	_ghost.visible = false
	_ghost.modulate = Color(1, 1, 1, 0.75)
	add_child(_ghost)
	overlay_root = Control.new()
	overlay_root.size = SCREEN
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay_root)
	hud.speed_button.pressed.connect(_on_speed)
	action_bar.zone_pressed.connect(_on_zone)
	action_bar.slot_pressed.connect(_on_slot)
	action_bar.recipe_pressed.connect(_on_recipe)
	action_bar.upgrade_pressed.connect(_on_upgrade)
	action_bar.emote_pressed.connect(_on_emote)
	_build_overlays()


## 한 프레임 진행.
func step(delta: float) -> void:
	session.advance(delta)
	for ev in session.take_events():
		_on_event(ev)
	_refresh()


func _refresh() -> void:
	var st := session.sim.state
	enemy_layer.sync(session, vt)
	unit_layer.sync(st, vt, vd)
	hud.refresh(st, defs)
	bench_bar.refresh(st.players[active_zone], vd)
	action_bar.refresh(st, defs, active_zone, HudModel.controlled_zones(st, session.local_player))


func submit(cmd: PackedInt32Array) -> void:
	if cmd.size() > 0:
		session.submit(cmd)


# ── 이벤트 연출 ─────────────────────────────────────────────

func _on_event(ev: Dictionary) -> void:
	var E := SimConst.Ev
	match ev["type"]:
		E.UNIT_ATTACK:
			var uv := unit_layer.view_of(ev["unit_id"])
			var tv := enemy_layer.view_of(ev["target_id"])
			if uv != null:
				uv.play_attack()
				if tv != null:
					effect_layer.attack_line(uv.position, tv.position)
		E.ENEMY_KILLED:
			var ekv := enemy_layer.view_of(ev["enemy_id"])
			if ekv != null:
				effect_layer.float_text(ekv.position, "+%d" % ev["reward"], Color(1, 0.85, 0.3))
		E.SKILL_TRIGGERED:
			var suv := unit_layer.view_of(ev["unit_id"])
			if suv != null:
				effect_layer.float_text(suv.position - Vector2(0, 50), vd.name_of("skills", ev["skill_id"]), ViewPalette.BUFF, 0.8)
		E.UNIT_HACKED:
			var huv := unit_layer.view_of(ev["unit_id"])
			if huv != null:
				effect_layer.float_text(huv.position - Vector2(0, 50), tr("HACKED"), ViewPalette.HACK, 0.8)
	_on_overlay_event(ev)


# ── 조작 ────────────────────────────────────────────────────

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event.position)
		else:
			_release(event.position)
		accept_event()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_motion(event.position)


## 화면 좌표 → 위치 딕셔너리 (InputMapper 형식)
func locate(pos: Vector2) -> Dictionary:
	var t := vt.screen_to_tile(pos)
	if t >= 0:
		return {"kind": "tile", "tile": t}
	if bench_bar.contains(pos):
		return {"kind": "bench", "index": bench_bar.slot_at(pos)}
	return {"kind": "none"}


func _unit_at(loc: Dictionary) -> UnitState:
	var st := session.sim.state
	match loc.get("kind"):
		"tile":
			var z := mapper.zone_of(loc["tile"])
			if z >= 0:
				return st.players[z].tiles.get(loc["tile"])
		"bench":
			var i: int = loc["index"]
			var b := st.players[active_zone].bench
			if i >= 0 and i < b.size():
				return b[i]
	return null


func _press(pos: Vector2) -> void:
	_press_pos = pos
	_press_from = locate(pos)
	_dragging = false


func _motion(pos: Vector2) -> void:
	var u := _unit_at(_press_from)
	if u == null:
		return
	if not _dragging and not mapper.is_tap(_press_pos, pos):
		_dragging = true
		_ghost.texture = vd.unit_texture(u.def.id)
		if _ghost.texture:
			_ghost.scale = Vector2.ONE * UnitView.SIZE / _ghost.texture.get_width()
		_ghost.visible = true
		var z: int = active_zone if _press_from["kind"] == "bench" else mapper.zone_of(_press_from["tile"])
		map_view.set_drop_zone(z if mapper.can_control(z) else -1)
	if _dragging:
		_ghost.position = pos


func _release(pos: Vector2) -> void:
	var to := locate(pos)
	var was_drag := _dragging
	_dragging = false
	_ghost.visible = false
	map_view.set_drop_zone(-1)
	if not was_drag and mapper.is_tap(_press_pos, pos):
		_on_tap(_press_from)
		return
	submit(mapper.drop(_press_from, to, active_zone))


## 테스트용: 실제 입력과 같은 경로로 드래그한다.
func debug_drag(from: Vector2, to: Vector2) -> void:
	_press(from)
	_motion(from.lerp(to, 0.5))
	_motion(to)
	_release(to)


func debug_tap(pos: Vector2) -> void:
	_press(pos)
	_release(pos)


func _on_speed() -> void:
	submit(Cmd.make(Cmd.SET_SPEED, session.local_player, -1, HudModel.next_speed(session.sim.state)))


func _on_zone() -> void:
	var zones := HudModel.controlled_zones(session.sim.state, session.local_player)
	if zones.size() < 2:
		return
	active_zone = zones[(zones.find(active_zone) + 1) % zones.size()]
	map_view.set_active_zone(active_zone)
	_refresh()


# ── 오버레이 연결 (작업 5에서 채운다) ─────────────────────────

func _build_overlays() -> void:
	pass


func _on_started() -> void:
	pass


func _on_overlay_event(_ev: Dictionary) -> void:
	pass


func _on_tap(_loc: Dictionary) -> void:
	pass


func _on_slot() -> void:
	if action_bar.slot_state == HudModel.SLOT_READY:
		submit(Cmd.make(Cmd.SPIN_SLOT, session.local_player, active_zone))


func _on_recipe() -> void:
	pass


func _on_upgrade() -> void:
	pass


func _on_emote() -> void:
	pass
