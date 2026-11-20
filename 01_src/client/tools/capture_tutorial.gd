extends SceneTree
## 튜토리얼 캡처 (구현사항 344 §8). 창 모드로 실행한다:
##   Godot --path . --resolution 540x960 -s tools/capture_tutorial.gd -- --out=<폴더> [--locale=en]
## 임시 프로필(<폴더>/capture_tutorial_profile.json, 실제 프로필은 건드리지 않음)로 타이틀 → 로비 → 바로 시작 → 튜토리얼 판을 열고
## 단계마다 한 장: tut_slot(첫 장면) · tut_place(놓기 손짓) · tut_deploy(조합 유닛 놓기) · tut_fight(끝 단계) · tut_done(완료 창).
## 유닛은 Sim에 바로 넣는다 (TestSim) — 말풍선·손짓·칸 고르기만 본다.

var _out := "user://capture"
var _app: App
var _s: MatchScreen
var _frame := 0
var _step := 0
const DT := 1.0 / 60.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--locale="):
			TranslationServer.set_locale(a.substr(9))
	DirAccess.make_dir_recursive_absolute(_out)
	var path := _out + "/capture_tutorial_profile.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var c := MetaContext.new()
	c.setup(LocalMetaStore.new(path), func() -> int: return int(Time.get_unix_time_from_system()), RandomNumberGenerator.new())
	_app = App.new()
	_app.ctx = c
	_app.auto_boot = false
	_app.auto_process = false
	_app.splash_enabled = false
	root.add_child(_app)
	_app.boot(PackedStringArray(["--server="]))
	c.profile.settings["patch_seen"] = PatchNotes.latest_version()
	(_app.current as TitleScreen).tap()
	var l := _app.current as LobbyScreen
	l.step(DT)
	l.battle_tab.solo_button.pressed.emit()
	_s = _app.current as MatchScreen


func _process(_delta: float) -> bool:
	_frame += 1
	if _s != null and is_instance_valid(_s):
		_s.step(DT)
	var sim := _s.session.sim
	match _frame:
		30:
			_shot("tut_slot")
			TestSim.give(sim, 0, "silicon")
		70:
			_shot("tut_place")
			print("place drop tile ", _s._drag_drop_tile("place"))
			TestSim.put(sim, 0, "copper", _s._drag_drop_tile("place"))
			_s.guide = MatchGuide.new(["slot", "place", "more", "combine"], true)
			for i in sim.state.players[0].bench.size():
				sim.state.players[0].bench[i] = null
			TestSim.give(sim, 0, "transistor")
		110:
			_shot("tut_deploy")
			print("deploy drop tile ", _s._drag_drop_tile("deploy"))
			for i in sim.state.players[0].bench.size():
				sim.state.players[0].bench[i] = null
			TestSim.put(sim, 0, "transistor", _s._drag_drop_tile("deploy"))
		150:
			_shot("tut_fight")
			_s.session.kills += 1
		200:
			_shot("tut_done")
			return true
	return false


func _shot(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	var p := _out + "/" + name + ".png"
	img.save_png(p)
	print("saved ", ProjectSettings.globalize_path(p))
