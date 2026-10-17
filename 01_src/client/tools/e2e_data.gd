extends SceneTree
## 데이터 핫 업데이트 끝에서 끝 확인용 헤드리스 클라이언트 (구현사항 329 §6). tools/e2e_data.sh가 부른다.
## 실행: Godot --headless --path . -s res://tools/e2e_data.gd -- --server=ws://127.0.0.1:8080/ws --data=<서버 데이터 폴더> --phase=fetch|restart
## fetch: 저장 없이 앱 데이터로 켠다 → welcome.data를 받아 data_get·검사 → 바꾸기 전 solo_start는 UPDATE_REQUIRED
##   (서버가 모르는 앱 데이터) → apply_pending_data 뒤 hello 버전 = 서버 버전·Defs가 서버 데이터·solo_start 성공
## restart: 다시 켠다 → 저장한 데이터를 고르고(pick) 받기 없이 solo_start 성공. 끝나면 저장을 지운다
## 파일은 모두 e2e 전용 (user://e2e_data_*) — 앱의 저장·프로필을 건드리지 않는다

const ROOT := "user://e2e_data_cache/"
const PROFILE := "user://e2e_data_profile.json"
const RESUME := "user://e2e_data_resume.json"
const TIMEOUT_MS := 20000


func _init() -> void:
	var o := {"server": "", "data": "", "phase": ""}
	for a in OS.get_cmdline_user_args():
		for k in o:
			if a.begins_with("--%s=" % k):
				o[k] = a.trim_prefix("--%s=" % k)
	quit(_run(o))


func _run(o: Dictionary) -> int:
	if o["server"] == "" or o["data"] == "" or not o["phase"] in ["fetch", "restart"]:
		return _result(1, "usage: --server=<ws> --data=<dir> --phase=fetch|restart")
	var dir: String = o["data"] if o["data"].ends_with("/") else o["data"] + "/"
	if not FileAccess.file_exists(dir + DataFiles.FILES["rules"]):
		return _result(1, "no data in " + dir)
	var expect := ServerProtocol.version_of(DataFiles.data_hash_of(dir))
	var coins: int = DataFiles.load_raw_from(dir)["rules"]["start_coins"]
	var fetch: bool = o["phase"] == "fetch"
	if expect == ServerProtocol.version_of(DataFiles.embedded_hash()):
		return _result(1, "server data is the app data")
	var cache := DataCache.new(ROOT)
	if fetch:
		cache.clear_all()
		_remove(PROFILE)
	var picked := cache.pick()
	if picked != ("" if fetch else expect):
		return _result(1, "pick: %s" % picked)
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	c.setup(LocalMetaStore.new(PROFILE), func() -> int: return int(Time.get_unix_time_from_system()), rng)
	c.resume.path = RESUME
	c.resume.clear()
	c.data_cache = cache
	c.use_server(o["server"])
	if fetch:
		if ServerProtocol.logic_version() == expect:
			return _result(1, "started on server data")
		if not _wait(c, func() -> bool: return c.pending_data_version() == expect):
			return _result(1, "no data from server (pending %s)" % c.pending_data_version())
		var before := _solo(c)
		if before.get("code") != "UPDATE_REQUIRED":
			return _result(1, "solo_start on app data: %s" % before)
		if not c.apply_pending_data():
			return _result(1, "apply_pending_data")
	if ServerProtocol.logic_version() != expect:
		return _result(1, "logic version %s, server %s" % [ServerProtocol.logic_version(), expect])
	if c.defs.rules.start_coins != coins or c.raw["rules"]["start_coins"] != coins:
		return _result(1, "defs start_coins %d, server data %d" % [c.defs.rules.start_coins, coins])
	var solo := _solo(c)
	if solo.get("ok") != true:
		return _result(1, "solo_start on server data: %s" % solo)
	if c.pending_data_version() != "":
		return _result(1, "asked for data again: %s" % c.pending_data_version())
	c.data_boot_done()
	if not fetch:
		cache.clear_all()
		_remove(PROFILE)
	_remove(RESUME)
	return _result(0, "%s %s start_coins %d" % [o["phase"], expect, coins])


## 조건이 참이 될 때까지 MetaContext를 돌린다
func _wait(c: MetaContext, cond: Callable) -> bool:
	var until := Time.get_ticks_msec() + TIMEOUT_MS
	while not cond.call():
		if Time.get_ticks_msec() > until:
			return false
		c.advance(0.016)
		OS.delay_msec(10)
	return true


## 첫 판 슬롯 (튜토리얼) solo_start — 서버가 hello 판 버전을 받는지
func _solo(c: MetaContext) -> Dictionary:
	var out := [{}]
	c.server.request("solo_start", {"difficulty": 0, "tutorial": true}, func(ok: bool, m: Dictionary) -> void:
		out[0] = m.duplicate()
		out[0]["ok"] = ok)
	if not _wait(c, func() -> bool: return not (out[0] as Dictionary).is_empty()):
		return {"ok": false, "code": "TIMEOUT"}
	return out[0]


func _remove(path: String) -> void:
	for p in [path, path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _result(code: int, text: String) -> int:
	print("E2E_RESULT %s %s" % ["OK" if code == 0 else "FAIL", text])
	return code
