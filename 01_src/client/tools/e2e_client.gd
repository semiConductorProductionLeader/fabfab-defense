extends SceneTree
## 끝에서 끝 확인용 헤드리스 클라이언트 (구현사항 25 §7, 27 §7, 37 §8).
## 서버에서 랜덤 매칭 → PartnerBot 명령으로 N턴 진행 → 해시 비교가 있었고 desync가 없으면 종료 코드 0.
## 실행: Godot --headless --path . -s res://tools/e2e_client.gd -- --server=ws://localhost:8080/ws [--turns=600] [--leave-at=T] [--expect-abandon]
##   [--drop-at=T [--back-after=S] [--no-return]] [--expect-partner-drop] [--to-end] [--solo]
## 동료가 끊겨 있는 동안은 실제 시간 속도(턴 50ms)로 진행한다: 돌아오기 전에 판을 끝내지 않게.
## --to-end: 판이 끝날 때까지 하고 녹화를 올려 서버 보상 = 기기 계산인지 본다.
## --solo: 서버 재화(상자·가짜 결제·광고) → solo_start(tutorial) → 봇으로 판 끝까지 → match_result (두 번).
## 판 값은 새 계정의 서버 프로필(설비 0)이다. 봇 둘은 설비 0에서도 웨이브 17까지 간다.

const MATCH_TIMEOUT_MS := 15000
const PLAY_TIMEOUT_MS := 120000
const TO_END_TIMEOUT_MS := 400000
## 서버가 녹화를 재생하는 시간까지 (ServerMeta.RESULT_TIMEOUT_MS)
const META_TIMEOUT_MS := 200000


func _init() -> void:
	var o := _args(OS.get_cmdline_user_args())
	quit(_run(o))


func _args(args: PackedStringArray) -> Dictionary:
	var o := {"server": "", "turns": 600, "leave_at": -1, "expect_abandon": false,
		"drop_at": -1, "back_after": 2.0, "no_return": false, "expect_partner_drop": false,
		"to_end": false, "solo": false}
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
		elif a == "--to-end":
			o["to_end"] = true
		elif a == "--solo":
			o["solo"] = true
	return o


## 자리 순서 닉네임을 한 낱말로 ("3.4.482/10.2.7")
static func _nick_key(names: Array) -> String:
	var parts := []
	for n: Dictionary in names:
		parts.append("%d.%d.%d" % [n["a"], n["n"], n["num"]])
	return "/".join(parts)


func _run(o: Dictionary) -> int:
	var defs := DefsLoader.build(DataFiles.load_raw())
	if o["solo"]:
		return _run_solo(o, defs)
	var mm := ServerMatchmaker.new(o["server"])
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
	# 272 §7: 서버가 두 자리 닉네임을 준다 (판 설정 밖). 두 클라이언트가 같은 값을 받았는지는 e2e_coop.sh가 맞춰 본다
	var names: Array = m.get("names", [])
	if names.size() != 2 or not Nickname.valid(names[0]) or not Nickname.valid(names[1]):
		return _result(1, "bad names: %s" % [names])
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
	var limit_turns: int = 1 << 30 if o["to_end"] else o["turns"]
	var play_timeout := TO_END_TIMEOUT_MS if o["to_end"] else PLAY_TIMEOUT_MS
	while d.turn < limit_turns and d.sim.state.outcome == SimConst.Outcome.NONE:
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
		if Time.get_ticks_msec() - start > play_timeout:
			return _result(1, "timeout at turn %d" % d.turn)
		OS.delay_msec(50 if d.reconnect_seconds_left(partner) >= 0 else 1)
	# 동료의 마지막 해시를 조금 더 기다린다
	var until := Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < until:
		d.advance(0.0)
		OS.delay_msec(5)
	tr.close()
	# delay: 서버가 두 사람의 핑으로 정한 입력 지연 (29 §6, 같은 기기는 3)
	var info := "player %d turn %d hashes %d outcome %d abandoned %s partner_dropped %s rejoined_at %d delay %d nick %s" % [
		player, d.turn, d.hashes_compared, d.sim.state.outcome, d.is_abandoned(partner), partner_dropped[0], rejoined_at, m["delay"],
		_nick_key(names)]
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
	if d.hashes_compared <= 0:
		return _result(1, info)
	if o["to_end"]:
		# 37 §8 reward: 녹화를 올려 서버가 재생한 보상 = 기기 계산, 골드 = 시작 골드 + 보상
		var sm := ServerMeta.new(o["server"], mm.accounts)
		var gold0 := [-1]
		sm.adopted.connect(func(data: Dictionary, _rev: int) -> void:
			if gold0[0] < 0:
				gold0[0] = int(data["gold"]))
		var err := _check_reward(sm, defs, m["match_id"], d, gold0, true, str(m.get("node", "")))
		if err != "":
			return _result(1, err + " / " + info)
		info += " wave %d reward ok" % d.sim.state.wave.number
	return _result(0, info)


## 녹화를 올려 서버 보상이 기기 계산과 같은지 본다. 같은 요청을 다시 보내면 같은 보상·지급 없음. 오류 글자 또는 ""
## 213: 판 카드 수 = 기기 계산 (coop = 협동 판), 전설 없음. 첫 승리 상자는 카드·골드를 더한다
## node: 판 노드 (248 §7-4, 한 대 서버면 "")
## tutorial: 튜토리얼 판은 돌파 보상이 없다 (335 §1)
func _check_reward(sm: ServerMeta, defs: Defs, match_id: String, d: LockstepDriver, gold0: Array, coop: bool,
		node := "", tutorial := false) -> String:
	sm.start()
	var rec := d.finalize_recording().to_dict()
	var result := MatchRewards.result_from_state(d.sim.state)
	# 224 §3-1: 기기 결과를 청구로 같이 보낸다 → 서버는 싼 검사 뒤 바로 지급, 재생은 뒤에서 (e2e는 모두 뽑아 재생)
	var args := {"match_id": match_id, "recording": rec, "forfeit": false, "result": MatchRewards.claim(result)}
	var res := _meta(sm, "match_result", args, true, node)
	if res.get("ok") != true:
		return "match_result failed: %s" % res.get("code", "")
	var meta := MetaDefs.new(DataFiles.load_raw()["meta"])
	var expect := MatchRewards.compute(meta, result)
	# 189 §2-1: 새 계정의 첫 판이라 하루 첫 판 보너스가 붙는다 (보상 있는 판만)
	expect = MatchRewards.first_match_bonus(Profile.new(), meta, "e2e", expect)
	var full: Dictionary = ServerProtocol.ints(res["reward"])
	var got := full.duplicate()
	got.erase("items")
	got.erase("first_win")
	got.erase("milestones")
	if got != expect:
		return "reward %s != device %s" % [got, expect]
	# 335: 돌파 보상 — 답의 단계 = 항목 꼬리표, 깬 웨이브를 넘지 않고, 받은 뒤 프로필에 남은 단계가 없다
	var cleared := MatchRewards.cleared(result, false)
	var steps: Array = full.get("milestones", [])
	if steps != MatchRewards.milestones_of(full.get("items", [])):
		return "milestones %s != item tags %s" % [steps, MatchRewards.milestones_of(full.get("items", []))]
	for w in steps:
		if int(w) > cleared:
			return "milestone %d beyond cleared %d" % [w, cleared]
	var granted := int(ServerProtocol.ints(res.get("data", {})).get("milestone_wave", -1))
	if tutorial:
		if not steps.is_empty() or granted != 0:
			return "tutorial match gave milestones %s (profile %d)" % [steps, granted]
	elif not MatchRewards.pending_milestones(meta, granted, cleared).is_empty():
		return "milestones left: profile %d, cleared %d" % [granted, cleared]
	var cards := 0
	var box_gold := 0
	for it in full.get("items", []):
		if it.has(MatchRewards.MILESTONE):
			continue
		if it["kind"] == "cards":
			cards += int(it["amount"])
			if defs.unit_by_id[it["unit_id"]].grade >= 4:
				return "legend card %s" % it
		elif it["kind"] == "gold":
			box_gold += int(it["amount"])
	var want_cards := MatchRewards.card_count(meta, result, coop)
	var first_win: bool = full.get("first_win", false)
	if first_win != (result["outcome"] == SimConst.Outcome.WIN):
		return "first_win %s for outcome %d" % [first_win, result["outcome"]]
	if cards < want_cards or (not first_win and cards != want_cards):
		return "cards %d != device %d" % [cards, want_cards]
	var gold := int(res["data"]["gold"])
	if gold != gold0[0] + expect["gold"] + box_gold:
		return "gold %d != %d + %d + %d" % [gold, gold0[0], expect["gold"], box_gold]
	# 119 §6: 새 계정이 한 판 = 30 − 5 (판이 6분을 넘기면 1개 충전되어 26)
	var wafers := int(res["data"]["wafers"])
	if wafers < 25 or wafers > 26:
		return "wafers %d != 25 after one match" % wafers
	var again := _meta(sm, "match_result", args, true, node)
	if again.get("ok") != true or ServerProtocol.ints(again["reward"]) != full or int(again["data"]["gold"]) != gold:
		return "resend changed reward: %s" % again
	return ""


## 요청 하나를 보내고 응답까지 기다린다. 실패·시간 초과면 {ok: false, code}
func _meta(sm: ServerMeta, op: String, args: Dictionary, retry := false, node := "") -> Dictionary:
	var out := [{}]
	sm.request(op, args, func(_ok: bool, m: Dictionary) -> void: out[0] = m, retry, node)
	var until := Time.get_ticks_msec() + META_TIMEOUT_MS
	while (out[0] as Dictionary).is_empty() and Time.get_ticks_msec() < until:
		sm.advance(0.01)
		OS.delay_msec(10)
	if (out[0] as Dictionary).is_empty():
		return {"ok": false, "code": "TIMEOUT"}
	return out[0]


## 37 §8 solo: 서버 재화 동작과 혼자 하기 보상
func _run_solo(o: Dictionary, defs: Defs) -> int:
	var sm := ServerMeta.new(o["server"], AccountStore.new())
	var prof := [{}]
	sm.adopted.connect(func(data: Dictionary, _rev: int) -> void: prof[0] = ServerProtocol.ints(data))
	sm.start()
	var until := Time.get_ticks_msec() + MATCH_TIMEOUT_MS
	while (prof[0] as Dictionary).is_empty() and Time.get_ticks_msec() < until:
		sm.advance(0.01)
		OS.delay_msec(10)
	if (prof[0] as Dictionary).is_empty():
		return _result(1, "no profile")
	var p0: Dictionary = prof[0]
	var box := _meta(sm, "box_open", {"box": "normal", "n": 1})
	if box.get("ok") != true or int(box["data"]["diamonds"]) != int(p0["diamonds"]) - 60 or (box["items"] as Array).size() < 3:
		return _result(1, "box_open: %s" % box)
	var d1 := int(box["data"]["diamonds"])
	var receipt := "fake:diamonds_s:e2e%d" % randi()
	var buy := _meta(sm, "purchase", {"product": "diamonds_s", "receipt": receipt}, true)
	if buy.get("ok") != true or int(buy["data"]["diamonds"]) != d1 + 120:
		return _result(1, "purchase: %s" % buy)
	var buy2 := _meta(sm, "purchase", {"product": "diamonds_s", "receipt": receipt}, true)
	if buy2.get("ok") != true or int(buy2["data"]["diamonds"]) != d1 + 120:
		return _result(1, "same receipt granted again: %s" % buy2)
	var g1 := int(buy2["data"]["gold"])
	var ad := _meta(sm, "ad_reward", {"kind": "gold"})
	if ad.get("ok") != true or int(ad["data"]["gold"]) != g1 + 200:
		return _result(1, "ad_reward: %s" % ad)
	# 85: 일일 상점 무료 칸 → 카드 +5, 같은 날 다시 → DENIED
	var today := DailyShop.day_index(int(Time.get_unix_time_from_system()), ServerProtocol.AD_DAY_OFFSET_SEC)
	var daily := _meta(sm, "daily_buy", {"slot": 0, "day": today})
	var got: Array = daily.get("items", [])
	if daily.get("ok") != true or got.size() != 1 or int(got[0]["amount"]) != 5 \
			or int(daily["data"]["cards"].get(got[0]["unit_id"], 0)) != int(ad["data"]["cards"].get(got[0]["unit_id"], 0)) + 5:
		return _result(1, "daily_buy: %s" % daily)
	var daily2 := _meta(sm, "daily_buy", {"slot": 0, "day": today})
	if daily2.get("ok") != false or daily2.get("code") != "DENIED":
		return _result(1, "daily_buy twice: %s" % daily2)
	# 221 (바뀜 2): 첫 새로 고침(무료 차례) → refresh 1·다이아 그대로, 같은 본 횟수로 다시 → DENIED
	var rf := _meta(sm, "daily_refresh", {"day": today, "refresh": 0})
	if rf.get("ok") != true or int(rf["data"]["daily"]["refresh"]) != 1 \
			or int(rf["data"]["diamonds"]) != int(daily["data"]["diamonds"]):
		return _result(1, "daily_refresh: %s" % rf)
	var rf2 := _meta(sm, "daily_refresh", {"day": today, "refresh": 0})
	if rf2.get("ok") != false or rf2.get("code") != "DENIED":
		return _result(1, "daily_refresh stale: %s" % rf2)
	# 광고 차례 둘(2·3번째) → 성공, 4번째 → DENIED (하루 무료 1 + 광고 2)
	for k in [1, 2]:
		var rfa := _meta(sm, "daily_refresh", {"day": today, "refresh": k})
		if rfa.get("ok") != true or int(rfa["data"]["daily"]["refresh"]) != k + 1:
			return _result(1, "daily_refresh ad %d: %s" % [k, rfa])
	var rf4 := _meta(sm, "daily_refresh", {"day": today, "refresh": 3})
	if rf4.get("ok") != false or rf4.get("code") != "DENIED":
		return _result(1, "daily_refresh max: %s" % rf4)
	# 첫 판 슬롯 (91 §3): 켠 판을 서버가 같은 규칙으로 재생 검증하는지
	var solo := _meta(sm, "solo_start", {"difficulty": 0, "tutorial": true})
	if solo.get("ok") != true:
		return _result(1, "solo_start: %s" % solo)
	var d := LockstepDriver.new()
	d.init(ServerProtocol.config_from(solo["config"]), defs, 0, LocalTransport.new(0), 0)
	if not d.sim.state.tutorial:
		return _result(1, "solo_start tutorial: %s" % solo["config"])
	var start := Time.get_ticks_msec()
	var last_submit := -1
	while d.sim.state.outcome == SimConst.Outcome.NONE:
		if d.turn != last_submit:
			last_submit = d.turn
			for c in PartnerBot.commands(d.sim.state, defs, 0):
				d.submit(c)
		d.advance(0.05)
		if Time.get_ticks_msec() - start > TO_END_TIMEOUT_MS:
			return _result(1, "solo timeout at turn %d" % d.turn)
	var gold0 := [int(ad["data"]["gold"])]
	var err := _check_reward(sm, defs, solo["match_id"], d, gold0, false, str(solo.get("node", "")), true)
	if err != "":
		return _result(1, err)
	# 217 §8: 새 계정 출석 → 1일째 골드 500, 같은 날 다시 → DENIED
	var att := _meta(sm, "attendance_claim", {})
	var att_items: Array = att.get("items", [])
	if att.get("ok") != true or att_items.size() != 1 or att_items[0].get("kind") != "gold" or int(att_items[0]["amount"]) != 500 \
			or int(att["data"]["attendance_count"]) != 1:
		return _result(1, "attendance_claim: %s" % att)
	var att2 := _meta(sm, "attendance_claim", {})
	if att2.get("ok") != false or att2.get("code") != "DENIED":
		return _result(1, "attendance_claim twice: %s" % att2)
	return _result(0, "solo turn %d wave %d outcome %d reward ok" % [d.turn, d.sim.state.wave.number, d.sim.state.outcome])


## 끊긴 판으로 돌아간다 (27 §6). 실패면 {}
func _rejoin(url: String, m: Dictionary) -> Dictionary:
	var r := Rejoiner.new()
	var out := [{}, false]
	r.rejoined.connect(func(res: Dictionary) -> void: out[0] = res)
	r.failed.connect(func(code: String) -> void:
		print("rejoin failed: ", code)
		out[1] = true)
	r.start(url, {"match_id": m["match_id"], "token": m["token"], "node": str(m.get("node", ""))}, int(Time.get_unix_time_from_system()) + ResumeStore.WAIT_SEC)
	var until := Time.get_ticks_msec() + 20000
	while (out[0] as Dictionary).is_empty() and not out[1] and Time.get_ticks_msec() < until:
		r.advance(0.01)
		OS.delay_msec(10)
	r.cancel()
	return out[0]


func _result(code: int, text: String) -> int:
	print("E2E_RESULT %s %s" % ["OK" if code == 0 else "FAIL", text])
	return code
