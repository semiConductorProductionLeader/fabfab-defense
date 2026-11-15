extends SceneTree
## 결과 창 보상 줄·로딩 표시 캡처 (구현사항 224 §8).
##   Godot --path . --resolution 540x960 -s tools/capture_reward.gd -- --out=<폴더> [--locale=ko]
## 찍는 것: result_<상태>.png (결과 창 보상 칸의 여러 상태), busy_*.png (공통 로딩 표시), result_coop.png (협동 판 결과의 동료 이름, 272 §4-5),
## result_ms_*.png (335 돌파 칸: 받음·다음만·모두 받음), lobby_milestone.png·milestone_overlay.png (335 §3-3 로비 알약·돌파 보상 창),
## lobby_daily*.png·daily_overlay*.png·result_daily*.png (340 §6 오늘의 도전: 전투 탭 버튼·창·결과 줄 — 가짜 서버 연결, 보내지 않음)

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
	for st in ["ms_got", "ms_next", "ms_done"]:
		out.append(["result_" + st, _milestone_result.bind(st)])
	out.append(["lobby_milestone", _lobby_milestone.bind(false)])
	# 340 §6: 무료 판 남음 · 기록 있음(50위 밖) · 창(내 줄 3위) · 창(50위 밖, 웨이퍼 판) · 창 불러오는 중 · 결과(최고·아님)
	out.append(["lobby_daily_free", _daily_lobby.bind("free", false)])
	out.append(["lobby_daily_rank", _daily_lobby.bind("rank", false)])
	out.append(["daily_overlay", _daily_lobby.bind("top", true)])
	out.append(["daily_overlay_outside", _daily_lobby.bind("rank", true)])
	out.append(["daily_overlay_loading", _daily_lobby.bind("loading", true)])
	out.append(["result_daily_best", _daily_result.bind(true)])
	out.append(["result_daily", _daily_result.bind(false)])
	out.append(["milestone_overlay", _lobby_milestone.bind(true)])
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


## 335 §3-2: 진 판의 돌파 칸 — 받음(12웨이브에서 짐, 처음) · 다음만(8웨이브에서 짐, 5까지 받음) · 모두 받음
func _milestone_result(st: String) -> void:
	_clear()
	var sim := TestSim.make(7, true)
	sim.state.outcome = SimConst.Outcome.WIN if st == "ms_done" else SimConst.Outcome.LOSE_COUNTER
	sim.state.wave.number = 50 if st == "ms_done" else 12 if st == "ms_got" else 8
	var o := ResultOverlay.new()
	_root.add_child(o)
	o.show_outcome(sim.state, 321, true)
	var m := ResultRewardModel.new({"gold": 156, "xp": 24, "bonus_xp": 0, "first_win": false, "milestones": [],
		"items": [{"kind": "cards", "amount": 4, "unit_id": "copper"}]})
	m.meta = MetaDefs.load_default()
	m.confirmed = true
	match st:
		"ms_got":
			m.cleared = 11
			m.reward["milestones"] = [5, 10]
		"ms_next":
			m.cleared = 7
			m.milestone_before = 5
		_:
			m.cleared = 50
			m.milestone_before = 50
	o.show_reward(m)


## 335 §3-3: 전투 탭의 돌파 알약, 돌파 보상 창 (10까지 받은 계정)
func _lobby_milestone(open: bool) -> void:
	_clear()
	var c := MetaContext.new()
	c.setup(LocalMetaStore.new("user://capture_reward_profile.json"), func() -> int: return 1788220800, RandomNumberGenerator.new())
	c.profile.milestone_wave = 10
	var b := BattleTab.new()
	b.setup(c)
	b.position.y = 170
	_root.add_child(b)
	if open:
		var o := MilestoneOverlay.new()
		o.setup(c)
		_root.add_child(o)
		o.open()


## 340 §6: 서버 모드 로비 (가짜 연결 — 진행하지 않아 아무것도 보내지 않는다). st: free·rank·top·loading
func _daily_lobby(st: String, open: bool) -> void:
	_clear()
	var now := 1788224400
	var c := MetaContext.new()
	c.setup(LocalMetaStore.new("user://capture_reward_daily.json"), func() -> int: return now, RandomNumberGenerator.new())
	c.profile.tutorial_rewarded = true
	c.profile.milestone_wave = 10
	c.profile.nickname = {"a": 4, "n": 9, "num": 2048}
	c.profile.settings["guide_done"] = true
	c.server = ServerMeta.new("ws://capture.invalid/ws", null)
	c.server.connection_factory = func() -> ServerConnection: return FakeServerConnection.new()
	var day := 20697
	var me: Variant = null
	match st:
		"rank":
			me = {"won": false, "wave": 27, "rank": 73}
			c.profile.daily_free_day = day
		"top":
			me = {"won": false, "wave": 38, "rank": 3}
			c.profile.daily_free_day = day
	if st != "loading":
		var top := []
		for i in 50:
			var r := {"rank": i + 1, "nick": {"a": (i * 7) % 20, "n": (i * 11) % 30, "num": 1000 + i * 37}, "won": i < 2,
				"wave": 50 if i < 2 else 46 - i / 2}
			if me is Dictionary and int(me["rank"]) == i + 1:
				r["me"] = true
				r["wave"] = me["wave"]
			if i == 6:
				r["nick"] = null
			top.append(r)
		c.daily = {"day": day, "ends_at_ms": (day + 1) * 86400000 - 32400000, "modifiers": ["lucky_slots", "tight_counter"],
			"levels_by_grade": [6, 5, 5, 4, 2], "free_left": 1 if st == "free" else 0, "unlocked": true, "me": me,
			"pending": false, "players": 412, "top": top}
	var l := LobbyScreen.new(c)
	l.auto_process = false
	_root.add_child(l)
	l.battle_tab.refresh_daily()
	if open:
		var o := l.daily_overlay
		o.fit_to_parent()
		o.visible = true
		o.loading = st == "loading"
		o.refresh()


## 340 §6: 오늘의 도전 판 결과 (최고 기록 도장 있음·없음)
func _daily_result(best: bool) -> void:
	_clear()
	var sim := TestSim.make(7, true)
	sim.state.outcome = SimConst.Outcome.LOSE_COUNTER
	sim.state.wave.number = 31
	sim.state.fast_boss_kills = 2
	var o := ResultOverlay.new()
	_root.add_child(o)
	o.show_outcome(sim.state, 812, true)
	o.show_daily(31, best, ["lucky_slots", "tight_counter"])
	var m := ResultRewardModel.new({"gold": 156, "xp": 24, "bonus_xp": 0, "first_win": false, "milestones": [],
		"items": [{"kind": "cards", "amount": 4, "unit_id": "copper"}]})
	m.meta = MetaDefs.load_default()
	m.cleared = 30
	m.confirmed = true
	o.show_reward(m)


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
