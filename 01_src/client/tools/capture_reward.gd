extends SceneTree
## 결과 창 보상 줄·로딩 표시 캡처 (구현사항 224 §8).
##   Godot --path . --resolution 540x960 -s tools/capture_reward.gd -- --out=<폴더> [--locale=ko]
## 찍는 것: result_<상태>.png (결과 창 보상 칸의 여러 상태), busy_*.png (공통 로딩 표시), result_coop.png (협동 판 결과의 동료 이름, 272 §4-5)

var _out := "user://capture_reward"
var _frame := 0
var _root: Control
var _shots: Array = []
var _i := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		if a.begins_with("--locale="):
			TranslationServer.set_locale(a.substr(9))
	DirAccess.make_dir_recursive_absolute(_out)
	_root = Control.new()
	_root.size = Vector2(1080, 1920)
	_root.theme = UiTheme.shared()  # 실제 젤리 스킨
	root.add_child(_root)
	root.content_scale_size = Vector2i(1080, 1920)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	_shots = _plan()


## [이름, 준비 함수]
func _plan() -> Array:
	var out := []
	for st in ["pending", "confirmed", "held", "failed", "double_busy", "coop"]:
		out.append(["result_" + st, _result.bind(st)])
	if ClassDB.class_exists("BusyOverlay") or ResourceLoader.exists("res://src/ui/BusyOverlay.gd"):
		out.append(["busy_purchase", _busy.bind("BUSY_PURCHASE", 0.0)])
		out.append(["busy_slow", _busy.bind("BUSY_PURCHASE", 11.0)])
		out.append(["busy_login", _busy.bind("BUSY_LOGIN", 0.5)])
		out.append(["busy_retry", _busy.bind("BUSY_RESTORE", 11.0, true)])
	return out


func _clear() -> void:
	for c in _root.get_children():
		c.queue_free()
	var bg := UiTheme.art_background(UiTheme.LOBBY_BG, Vector2(1080, 1920))
	_root.add_child(bg)


func _result(st: String) -> void:
	_clear()
	var sim := TestSim.make(7, true)
	sim.state.outcome = SimConst.Outcome.WIN
	sim.state.wave.number = 50
	sim.state.fast_boss_kills = 3
	var o := ResultOverlay.new()
	_root.add_child(o)
	if st == "coop":
		o.show_outcome(sim.state, 1234, false, {"a": 3, "n": 5, "num": 482})
	else:
		o.show_outcome(sim.state, 1234, true)
	var reward := {"gold": 1850, "xp": 110, "bonus_xp": 70, "items": [{"kind": "cards", "amount": 12, "unit_id": "copper"}], "first_win": true}
	var m := ResultRewardModel.new(reward)
	match st:
		"pending":
			# 224 §7-1: 기기 추정 (카드는 장수만) + 작은 로딩
			m.reward = {"gold": 1850, "xp": 110, "bonus_xp": 70, "cards": 12, "first_win": true, "items": []}
			m.pending = true
		"failed":
			m.failed = true
		"held":
			m.held = true
		_:
			m.confirmed = true
			m.double_busy = st == "double_busy"
	o.show_reward(m)
	o.reward_spinner.advance(0.35)
	o.double_spinner.advance(0.35)


func _busy(key: String, t: float, retry: bool = false) -> void:
	_clear()
	var s: GDScript = load("res://src/ui/BusyOverlay.gd")
	var b: Control = s.new()
	_root.add_child(b)
	var noop := Callable(func() -> void: pass)
	b.call("show_busy", tr(key), noop if retry else Callable(), noop)
	b.call("advance", t)
	if retry:
		b.call("show_retry")


func _process(_delta: float) -> bool:
	_frame += 1
	if _i >= _shots.size():
		return true
	var phase := _frame % 4
	if phase == 1:
		_shots[_i][1].call()
	elif phase == 3:
		var img := root.get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [_out, _shots[_i][0]]
		img.save_png(path)
		print("saved ", path)
		_i += 1
	return false
