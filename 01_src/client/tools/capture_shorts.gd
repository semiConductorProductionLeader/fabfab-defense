extends SceneTree
## 쇼츠 영상 도구 (구현사항 327). 게임 코드는 그대로 쓰고 판 재생·장면 찾기만 이 도구 안에서 한다.
## 1) 녹화 (헤드리스): Godot --headless --path . -s tools/capture_shorts.gd -- --make-rec=<json> [--seed=7] [--grades=13,12,10,9,8]
##    조합 봇(balance_audit.gd의 AuditBot --recipe) 둘이 협동 판을 끝까지 둔다. 첫 턴 2배속, 이모트는 판 사건을 보고 붙인다 (§3-1).
## 2) 장면 찾기 (헤드리스): ... -- --scan=<json> --rec=<json>  → 사건 목록 (웨이브·보스·조합·슬롯·끝, 살아 있는 적 수)
## 3) 촬영 (창): Godot --path . --write-movie <폴더>/f.png --fixed-fps 30 --resolution 1080x1920 -s tools/capture_shorts.gd --
##    --rec=<json> --from=T0 --to=T1 [--locale=ko] [--window=1080x1920] [--recipe-min=3] [--no-ui] [--tail=90]
##    T0 턴의 상태를 재접속 스냅샷으로 열고(MatchScreen.rejoin), ShortsTransport가 턴마다 녹화의 두 플레이어 입력을 넣는다.
##    T1 턴에 닫는다 (판이 끝나면 --tail 프레임 뒤). 내 명령에 맞춰 슬롯 창·레시피북을 사람이 누른 것처럼 연다 (--no-ui면 안 연다).
## 보통은 tools/make_shorts.py가 이 셋을 차례로 부르고 자막·끝 카드를 겹친다.

const AuditScript := preload("res://tools/balance_audit.gd")
## 봇이 생각하는 턴 간격 (2배속 한 턴 = 4틱 → 8틱, BalanceBot.THINK_TICKS 10과 비슷)
const THINK_TURNS := 2
## 무료로 쓰는 가장 빠른 배속 (327 §5)
const SPEED := 2
const ME := {"a": 10, "n": 20, "num": 7}
## capture_match.gd의 CAPTURE_PARTNER와 같은 동료 이름
const PARTNER := {"a": 3, "n": 5, "num": 482}
## 이모트 번호 (EmotePicker.EMOTES 차례)
const EM_GOOD := 0
const EM_HELP := 1
const EM_NICE := 5
## 사건 뒤 이모트까지 턴 (약 0.75초·1.5초)
const EMOTE_LAG := 15
const EMOTE_LAG2 := 30
const MAX_TURNS := 40000
## 슬롯 결과가 나온 뒤 고를 때까지 턴 (사람처럼 약 1.4초 — 릴 셋이 멈추는 모습이 보이게)
const PICK_WAIT := 28
## 조합 명령 앞에 레시피북을 여는 턴 / 조합 뒤 닫을 때까지 턴
const RECIPE_LEAD := 30
const RECIPE_HOLD := 24
## 같은 사람의 조합과 조합 사이 턴 (유니크를 만든 뒤 전설 줄이 켜지는 것을 보고 누르게)
const COMBINE_WAIT := 30
## 앞 조합을 누른 뒤 다음 레시피 탭으로 넘어갈 때까지 턴
const RECIPE_NEXT := 10


## 녹화의 두 플레이어 입력을 턴마다 그대로 넣는다 (327 §3-3). 화면이 보낸 내 입력은 버린다 — 판은 녹화와 똑같이 간다
class ShortsTransport extends Transport:
	var recording: Recording
	var _inbox: Array = []

	func _init(rec: Recording, local_player: int) -> void:
		recording = rec
		player_id = local_player

	func send_turn(turn: int, _commands: PackedInt32Array) -> void:
		for p in SimConst.PLAYER_COUNT:
			_inbox.append(Transport.turn_msg(p, turn, recording.inputs_for(turn, p)))

	func poll() -> Array:
		var out := _inbox
		_inbox = []
		return out


## 녹화를 turn 턴까지 실행한 재접속 스냅샷 (LockstepDriver.rejoin이 읽는 모양)
static func snapshot_at(rec: Recording, turn: int) -> Dictionary:
	var d := rec.to_dict()
	var rows := []
	for row: Array in d["turns"]:
		if int(row[0]) < turn:
			rows.append(row)
	d["turns"] = rows
	d["final_turn"] = turn
	d["final_hash"] = 0
	return {"recording": d, "resume_turn": turn, "rejoin_turn": turn, "delay": 0, "pending": [], "system": []}


## 조합 봇 둘의 협동 판 녹화 (327 §3-1)
static func make_recording(defs: Defs, seed_value: int, grades: Array) -> Recording:
	var cfg := BalanceBot.config(seed_value, false, 1, 0, grades)
	var bot = AuditScript.AuditBot.new(cfg, defs, [], true)
	var sim: Simulation = bot.sim
	var rec := Recording.new()
	rec.config = cfg
	var later := {}  # 턴 → [[플레이어, 이모트]]
	var result_at := [-MAX_TURNS, -MAX_TURNS]
	var combined_at := [-MAX_TURNS, -MAX_TURNS]
	var ev := []
	var t := 0
	while sim.state.outcome == SimConst.Outcome.NONE and t < MAX_TURNS:
		var per := [PackedInt32Array(), PackedInt32Array()]
		if t == 0:
			per[0].append_array(Cmd.make(Cmd.SET_SPEED, 0, -1, SPEED))
		for pe: Array in later.get(t, []):
			per[pe[0]].append_array(Cmd.make(Cmd.EMOTE, pe[0], -1, pe[1]))
		later.erase(t)
		if t % THINK_TURNS == 0:
			for p: PlayerState in sim.state.players:
				if p.controlled_by >= 0 and p.id < defs.map.zone_tiles.size():
					var c: PackedInt32Array = bot.think_for(p)
					if c.is_empty():
						continue
					if c[0] == Cmd.PICK_SLOT and t < result_at[c[2]] + PICK_WAIT:
						continue
					if c[0] == Cmd.COMBINE and t < combined_at[c[2]] + COMBINE_WAIT:
						continue
					per[c[1]].append_array(c)
		var cmds := []
		for p in SimConst.PLAYER_COUNT:
			rec.add(t, p, per[p])
			cmds.append_array(Recording.split(per[p]))
		LockstepDriver.execute_turn(sim, cmds, ev)
		# 사람처럼: 전설을 만들면 동료가 "잘했어", 보스가 오면 "도와줘", 보스를 잡으면 둘 다 "좋아요"
		for e: Dictionary in ev:
			match e["type"]:
				SimConst.Ev.SLOT_RESULT:
					result_at[e["player"]] = t
				SimConst.Ev.COMBINED:
					combined_at[e["player"]] = t
					if (defs.unit_by_id[e["def_id"]] as UnitDef).grade == 4:
						later.get_or_add(t + EMOTE_LAG, []).append([1 - int(e["player"]), EM_NICE])
				SimConst.Ev.WAVE_STARTED:
					if e["boss"]:
						later.get_or_add(t + EMOTE_LAG2, []).append([t % 2, EM_HELP])
				SimConst.Ev.BOSS_CLEARED:
					later.get_or_add(t + EMOTE_LAG, []).append([0, EM_GOOD])
					later.get_or_add(t + EMOTE_LAG2, []).append([1, EM_GOOD])
		ev.clear()
		t += 1
	rec.final_turn = t
	rec.final_hash = sim.compute_hash()
	rec.data_hash = DataFiles.data_hash()
	return rec


## 녹화를 다시 돌린 사건 목록 (327 §3-2). alive = 20턴마다 [턴, 살아 있는 적 수]
static func scan(rec: Recording, defs: Defs) -> Dictionary:
	var sim := Simulation.new()
	sim.init(rec.config, defs)
	var out := []
	var alive := []
	var ev := []
	for t in rec.final_turn:
		LockstepDriver.execute_turn(sim, rec.commands_for(t), ev)
		for e: Dictionary in ev:
			match e["type"]:
				SimConst.Ev.WAVE_STARTED:
					out.append({"t": t, "type": "wave", "wave": e["wave"], "boss": e["boss"]})
				SimConst.Ev.BOSS_CLEARED:
					out.append({"t": t, "type": "boss_cleared", "wave": e["wave"]})
				SimConst.Ev.COMBINED:
					out.append({"t": t, "type": "combined", "player": e["player"], "def_id": e["def_id"],
						"grade": (defs.unit_by_id[e["def_id"]] as UnitDef).grade})
				SimConst.Ev.SLOT_PICKED:
					out.append({"t": t, "type": "slot", "player": e["player"], "def_id": e["def_id"]})
				SimConst.Ev.EMOTE:
					out.append({"t": t, "type": "emote", "player": e["player"], "emote": e["emote"]})
				SimConst.Ev.OUTCOME:
					out.append({"t": t, "type": "outcome", "outcome": e["outcome"]})
		ev.clear()
		if t % 20 == 0:
			alive.append([t, sim.state.enemies.size()])
	return {"final_turn": rec.final_turn, "turn_ms": LockstepDriver.TURN_USEC / 1000, "events": out, "alive": alive}


var _screen: MatchScreen
var _to := -1
var _frames := 0
## 판이 끝난 뒤 더 찍는 프레임 (결과 창이 뜨는 모습, 30fps 약 3초) / 그 뒤 센 프레임
var _tail := 90
var _after := 0
## 찍을 프레임 상한 (턴 수 × 1.5 + 여유 — 턴 50ms·30fps면 한 턴 1.5프레임)
var _max_frames := 0
## 내 구역(플레이어 0) 명령에 맞춰 사람이 누른 것처럼 게임 창을 연다 — 창은 게임 것 그대로 (327 §3-3)
## 화면 턴 → [[종류, 값]]. 사람이 누르면 입력 지연 뒤에 명령이 실행되므로 명령 턴 − 입력 지연에 누른다
var _ui := {}
var _ui_turns: Array = []
var _ui_next := 0
var _recipe_close_at := -1
var _scroll_to := -1


## recipe_min: 이 등급 이상을 만드는 조합만 레시피북을 연다 (레어 조합은 잦아 판을 가린다)
func _plan_ui(rec: Recording, defs: Defs, from: int, to: int, recipe_min: int) -> void:
	var d := defs.rules.input_delay_turns
	var last_press := -MAX_TURNS
	for t in range(from, to + d + 1):  # 끝 턴 전에 누른 것까지 (명령은 누른 뒤 입력 지연 턴에 실행)
		for c: PackedInt32Array in Recording.split(rec.inputs_for(t, 0)):
			match c[0]:
				Cmd.SPIN_SLOT:
					_ui.get_or_add(t - d, []).append(["spin", 0])
				Cmd.PICK_SLOT:
					_ui.get_or_add(t - d, []).append(["pick", c[3]])
				Cmd.COMBINE:
					var r: RecipeDef = defs.recipes[c[3]]
					# 끝 턴 전에 레시피북이 닫히지 않을 조합은 열지 않는다 (클립이 창으로 끝나지 않게 — 조합은 판에서 그대로 된다)
					if (defs.unit_by_id[r.result] as UnitDef).grade < recipe_min or t - d + RECIPE_HOLD > to:
						continue
					# 앞 조합을 누른 다음에 탭을 넘긴다 (전설 줄이 켜지는 것이 보이게)
					_ui.get_or_add(maxi(t - d - RECIPE_LEAD, last_press + RECIPE_NEXT), []).append(["recipe", c[3]])
					_ui.get_or_add(t - d, []).append(["combine", c[3]])
					last_press = t - d
	_ui_turns = _ui.keys()
	_ui_turns.sort()
	while _ui_next < _ui_turns.size() and _ui_turns[_ui_next] < from:
		_ui_next += 1


func _run_ui(now: int) -> void:
	var s := _screen
	while _ui_next < _ui_turns.size() and _ui_turns[_ui_next] <= now:
		for a: Array in _ui[_ui_turns[_ui_next]]:
			match a[0]:
				"spin":
					# 레시피북을 보는 중이면 슬롯 창은 열지 않는다 (사람도 둘을 함께 못 연다)
					if not s.recipe_overlay.visible:
						s.slot_overlay.open_spinning(0)
						Sfx.play(&"slot_spin")
				"pick":
					if s.slot_overlay.visible and s.slot_overlay.revealed > a[1]:
						s.slot_overlay._on_reel(a[1])
					elif s.slot_overlay.visible:
						s.slot_overlay.close()
				"recipe":
					var r: RecipeDef = s.defs.recipes[a[1]]
					var g: int = (s.defs.unit_by_id[r.result] as UnitDef).grade
					if s.slot_overlay.visible:
						s.slot_overlay.close()
					if not s.recipe_overlay.visible:
						s._on_recipe()
					if s.recipe_overlay.grade != g:
						s.recipe_overlay.select_grade(g)
						s.recipe_overlay.refresh(s.session.sim.state, s.defs, 0)
					var rows := RecipeBookModel.rows(s.session.sim.state, s.defs, 0, g)
					for k in rows.size():
						if rows[k]["recipe_index"] == a[1]:
							_scroll_to = maxi(0, int((k - 1) * RecipeOverlay.ROW_H))
					_recipe_close_at = -1
				"combine":
					if s.recipe_overlay.visible:
						s.recipe_overlay.combine_pressed.emit(a[1])
						_recipe_close_at = now + RECIPE_HOLD
		_ui_next += 1
	if _scroll_to >= 0 and s.recipe_overlay.visible:
		s.recipe_overlay.scroll.scroll_vertical = _scroll_to
		_scroll_to = -1
	if _recipe_close_at >= 0 and now >= _recipe_close_at:
		s.recipe_overlay.dismiss()
		_recipe_close_at = -1


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var defs := DefsLoader.build(DataFiles.load_raw())
	if args.has("make-rec"):
		var grades := []
		for g in String(args.get("grades", "13,12,10,9,8")).split(","):
			grades.append(int(g))
		var rec := make_recording(defs, int(args.get("seed", "7")), grades)
		rec.save(args["make-rec"])
		var sim := rec.replay(defs)
		print("shorts rec: turns=%d wave=%d outcome=%d hash_ok=%s" % [rec.final_turn, sim.state.wave.number, sim.state.outcome,
			str(sim.compute_hash() == rec.final_hash)])
		quit()
		return
	var rec := Recording.load_file(args["rec"])
	if args.has("scan"):
		var f := FileAccess.open(args["scan"], FileAccess.WRITE)
		f.store_string(JSON.stringify(scan(rec, defs)))
		f.close()
		print("shorts scan: " + args["scan"])
		quit()
		return
	# 촬영
	if args.has("window"):
		var wh := String(args["window"]).split("x")
		var size := Vector2i(int(wh[0]), int(wh[1]))
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_size(size)
		root.size = size
	if args.get("locale", "") != "":
		TranslationServer.set_locale(args["locale"])
		UiTheme.apply_locale_font(args["locale"])
	var from := int(args.get("from", "0"))
	_to = int(args.get("to", str(rec.final_turn)))
	_tail = int(args.get("tail", str(_tail)))
	_max_frames = int((_to - from) * 1.5) + _tail + 60
	_screen = load("res://scenes/Match.tscn").instantiate()
	root.add_child(_screen)
	_screen.names = [ME, PARTNER]
	_screen.rejoin(snapshot_at(rec, from), 0, ShortsTransport.new(rec, 0))
	if not args.has("no-ui"):
		_plan_ui(rec, defs, from, _to, int(args.get("recipe-min", "3")))


func _process(_delta: float) -> bool:
	_frames += 1
	if _screen != null and _screen.session != null:
		_run_ui(_screen.session.turn)
	if _screen == null or _screen.session == null:
		return false
	if _screen.session.sim.state.outcome != SimConst.Outcome.NONE:
		_after += 1
	if _screen.session.turn >= _to or _after >= _tail or _frames >= _max_frames:
		print("shorts shot: turn=%d frames=%d" % [_screen.session.turn, _frames])
		return true
	return false
