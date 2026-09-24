extends SceneTree
## 끝에서 끝 확인용 헤드리스 클라이언트 (구현사항 25 §7, 27 §7).
## 서버에서 랜덤 매칭 → PartnerBot 명령으로 N턴 진행 → 해시 비교가 있었고 desync가 없으면 종료 코드 0.
## 실행: Godot --headless --path . -s res://tools/e2e_client.gd -- --server=ws://localhost:8080/ws [--turns=600] [--leave-at=T] [--expect-abandon]
##   [--drop-at=T [--back-after=S] [--no-return]] [--expect-partner-drop]
## 동료가 끊겨 있는 동안은 실제 시간 속도(턴 50ms)로 진행한다: 돌아오기 전에 판을 끝내지 않게.

const MATCH_TIMEOUT_MS := 15000
const PLAY_TIMEOUT_MS := 120000
## 봇 둘이 기본 한도로는 웨이브 2에서 지므로 설비 보너스를 준다 (make_partner_replay와 같다)
const FACILITY_BONUS := 50


func _init() -> void:
	var o := _args(OS.get_cmdline_user_args())
	quit(_run(o))


func _args(args: PackedStringArray) -> Dictionary:
	var o := {"server": "", "turns": 600, "leave_at": -1, "expect_abandon": false,
		"drop_at": -1, "back_after": 2.0, "no_return": false, "expect_partner_drop": false}
	for a in args:
		if a.begins_with("--server="):
			o["server"] = a.trim_prefix("--server=")
		elif a.begins_with("--turns="):
			o["turns"] = a.trim_prefix("--turns=").to_int()
		elif a.begins_with("--leave-at="):
			o["leave_at"] = a.trim_prefix("--leave-at=").to_int()
		elif a == "--expect-abandon":
			o["expect_abandon"] = true
		elif a.begins_with("--drop-at="):
			o["drop_at"] = a.trim_prefix("--drop-at=").to_int()
		elif a.begins_with("--back-after="):
			o["back_after"] = a.trim_prefix("--back-after=").to_float()
		elif a == "--no-return":
			o["no_return"] = true
		elif a == "--expect-partner-drop":
			o["expect_partner_drop"] = true
	return o


func _run(o: Dictionary) -> int:
	var defs := DefsLoader.build(DataFiles.load_raw())
	var meta := {"facility_bonus": FACILITY_BONUS, "max_speed": 2, "unit_meta_levels": {}}
	var mm := ServerMatchmaker.new(o["server"], func() -> Dictionary: return meta)
	var failed := [""]
	mm.failed.connect(func(r: String) -> void: failed[0] = r)
	mm.find_random(0)
	var start := Time.get_ticks_msec()
	var m := {}
	while m.is_empty():
		mm.advance(0.0)
		m = mm.take_match()
		if failed[0] != "" or Time.get_ticks_msec() - start > MATCH_TIMEOUT_MS:
			return _result(1, "match failed: %s" % failed[0])
		OS.delay_msec(5)
	var player: int = m["player"]
	var partner := 1 - player
	var tr: WebSocketTransport = m["transport"]
	var lost := [false]
	var partner_dropped := [false]
	tr.connection_lost.connect(func() -> void: lost[0] = true)
	tr.peer_disconnected.connect(func(_p: int) -> void: partner_dropped[0] = true)
	var d := LockstepDriver.new()
	d.halt_on_desync = true
	d.init(m["config"], defs, player, tr, m["delay"])
	var last_submit := -1
	var rejoined_at := -1
	start = Time.get_ticks_msec()
	while d.turn < o["turns"] and d.sim.state.outcome == SimConst.Outcome.NONE:
		if o["leave_at"] >= 0 and d.turn >= o["leave_at"]:
			tr.leave()
			return _result(0, "left at turn %d (player %d)" % [d.turn, player])
		if o["drop_at"] >= 0 and rejoined_at < 0 and d.turn >= o["drop_at"]:
			# leave 없이 연결만 닫는다 (27 §7)
			tr.close()
			if o["no_return"]:
				return _result(0, "dropped at turn %d (player %d)" % [d.turn, player])
			OS.delay_msec(int(o["back_after"] * 1000.0))
			var res := _rejoin(o["server"], m)
			if res.is_empty():
				return _result(1, "rejoin failed after turn %d" % d.turn)
			tr = res["transport"]
			tr.connection_lost.connect(func() -> void: lost[0] = true)
			d = LockstepDriver.new()
			d.halt_on_desync = true
			d.rejoin(res["snapshot"], defs, player, tr)
			rejoined_at = d.turn
			last_submit = -1
			continue
		if d.turn != last_submit:
			last_submit = d.turn
			for c in PartnerBot.commands(d.sim.state, defs, player):
				d.submit(c)
		d.advance(0.05)
		if d.desynced:
			return _result(1, "desync at turn %d" % d.desync_turn)
		if lost[0]:
			return _result(1, "connection lost at turn %d" % d.turn)
		if Time.get_ticks_msec() - start > PLAY_TIMEOUT_MS:
			return _result(1, "timeout at turn %d" % d.turn)
		OS.delay_msec(50 if d.reconnect_seconds_left(partner) >= 0 else 1)
	# 동료의 마지막 해시를 조금 더 기다린다
	var until := Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < until:
		d.advance(0.0)
		OS.delay_msec(5)
	tr.close()
	# delay: 서버가 두 사람의 핑으로 정한 입력 지연 (29 §6, 같은 기기는 3)
	var info := "player %d turn %d hashes %d outcome %d abandoned %s partner_dropped %s rejoined_at %d delay %d" % [
		player, d.turn, d.hashes_compared, d.sim.state.outcome, d.is_abandoned(partner), partner_dropped[0], rejoined_at, m["delay"]]
	if d.desynced:
		return _result(1, "desync: " + info)
	if o["expect_abandon"]:
		return _result(0 if d.is_abandoned(partner) else 1, info)
	if o["expect_partner_drop"]:
		var ok: bool = partner_dropped[0] and not d.is_abandoned(partner) and d.reconnect_seconds_left(partner) < 0 and d.hashes_compared > 0
		return _result(0 if ok else 1, info)
	if o["drop_at"] >= 0:
		# 돌아온 쪽: 새 드라이버가 재접속 뒤 해시를 비교했다
		return _result(0 if rejoined_at >= 0 and d.hashes_compared > 0 and not d.is_abandoned(partner) else 1, info)
	return _result(0 if d.hashes_compared > 0 else 1, info)


## 끊긴 판으로 돌아간다 (27 §6). 실패면 {}
func _rejoin(url: String, m: Dictionary) -> Dictionary:
	var r := Rejoiner.new()
	var out := [{}, false]
	r.rejoined.connect(func(res: Dictionary) -> void: out[0] = res)
	r.failed.connect(func(code: String) -> void:
		print("rejoin failed: ", code)
		out[1] = true)
	r.start(url, {"match_id": m["match_id"], "token": m["token"]}, int(Time.get_unix_time_from_system()) + ResumeStore.WAIT_SEC)
	var until := Time.get_ticks_msec() + 20000
	while (out[0] as Dictionary).is_empty() and not out[1] and Time.get_ticks_msec() < until:
		r.advance(0.01)
		OS.delay_msec(10)
	r.cancel()
	return out[0]


func _result(code: int, text: String) -> int:
	print("E2E_RESULT %s %s" % ["OK" if code == 0 else "FAIL", text])
	return code
