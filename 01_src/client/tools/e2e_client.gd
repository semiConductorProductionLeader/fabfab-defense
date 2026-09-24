extends SceneTree
## 끝에서 끝 확인용 헤드리스 클라이언트 (구현사항 25 §7).
## 서버에서 랜덤 매칭 → PartnerBot 명령으로 N턴 진행 → 해시 비교가 있었고 desync가 없으면 종료 코드 0.
## 실행: Godot --headless --path . -s res://tools/e2e_client.gd -- --server=ws://localhost:8080/ws [--turns=600] [--leave-at=T] [--expect-abandon]

const MATCH_TIMEOUT_MS := 15000
const PLAY_TIMEOUT_MS := 120000
## 봇 둘이 기본 한도로는 웨이브 2에서 지므로 설비 보너스를 준다 (make_partner_replay와 같다)
const FACILITY_BONUS := 50


func _init() -> void:
	var o := _args(OS.get_cmdline_user_args())
	quit(_run(o))


func _args(args: PackedStringArray) -> Dictionary:
	var o := {"server": "", "turns": 600, "leave_at": -1, "expect_abandon": false}
	for a in args:
		if a.begins_with("--server="):
			o["server"] = a.trim_prefix("--server=")
		elif a.begins_with("--turns="):
			o["turns"] = a.trim_prefix("--turns=").to_int()
		elif a.begins_with("--leave-at="):
			o["leave_at"] = a.trim_prefix("--leave-at=").to_int()
		elif a == "--expect-abandon":
			o["expect_abandon"] = true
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
	var tr: WebSocketTransport = m["transport"]
	var lost := [false]
	tr.connection_lost.connect(func() -> void: lost[0] = true)
	var d := LockstepDriver.new()
	d.halt_on_desync = true
	d.init(m["config"], defs, player, tr, m["delay"])
	var last_submit := -1
	start = Time.get_ticks_msec()
	while d.turn < o["turns"] and d.sim.state.outcome == SimConst.Outcome.NONE:
		if o["leave_at"] >= 0 and d.turn >= o["leave_at"]:
			tr.leave()
			return _result(0, "left at turn %d (player %d)" % [d.turn, player])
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
		OS.delay_msec(1)
	# 동료의 마지막 해시를 조금 더 기다린다
	var until := Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < until:
		d.advance(0.0)
		OS.delay_msec(5)
	tr.close()
	var partner := 1 - player
	var info := "player %d turn %d hashes %d outcome %d abandoned %s" % [player, d.turn, d.hashes_compared, d.sim.state.outcome, d.is_abandoned(partner)]
	if d.desynced:
		return _result(1, "desync: " + info)
	if o["expect_abandon"]:
		return _result(0 if d.is_abandoned(partner) else 1, info)
	return _result(0 if d.hashes_compared > 0 else 1, info)


func _result(code: int, text: String) -> int:
	print("E2E_RESULT %s %s" % ["OK" if code == 0 else "FAIL", text])
	return code
