extends GutTest
## 구현사항 15 §9: 로비 화면 순수 로직

const E := 1788220800
const D := 30 * 86400

var meta: MetaDefs
var defs: Defs
var vd: ViewData
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = TestSim.defs()
	vd = ViewData.new(DataFiles.load_raw())


func before_each() -> void:
	p = Profile.new_from(meta)
	TranslationServer.set_locale("ko")


func after_all() -> void:
	TranslationServer.set_locale("en")


func _u(id: String) -> UnitDef:
	return defs.unit_by_id[id]


func test_currency_icon_path() -> void:
	assert_eq(LobbyModel.currency_icon("gold"), "res://assets/sprites/ui/cur_gold.png")
	assert_eq(LobbyModel.currency_icon("wafers"), "res://assets/sprites/ui/cur_wafer.png", "웨이퍼 그림은 단수 이름")


func test_currency_order() -> void:
	p.gold = 1
	p.diamonds = 2
	p.cores = 3
	assert_eq(LobbyModel.CURRENCIES, ["gold", "diamonds", "cores", "wafers"], "149 §6: 부품 대신 웨이퍼")
	assert_eq(LobbyModel.currency(p, 17), [
		{"kind": "gold", "amount": 1}, {"kind": "diamonds", "amount": 2},
		{"kind": "cores", "amount": 3}, {"kind": "wafers", "amount": 17}])


func test_unit_rows_sorted_and_upgradable() -> void:
	var rows := LobbyModel.unit_rows(p, meta, defs)
	assert_eq(rows.size(), defs.units.size())
	var grades := rows.map(func(r: Dictionary) -> int: return r["grade"])
	var sorted := grades.duplicate()
	sorted.sort()
	assert_eq(grades, sorted, "등급 순")
	var cpu: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r["unit_id"] == "silicon")[0]
	assert_eq(cpu["level"], 1)
	assert_eq(cpu["max"], 20)
	assert_false(cpu["can_upgrade"], "카드 없음")
	p.cards["silicon"] = 2
	rows = LobbyModel.unit_rows(p, meta, defs)
	cpu = rows.filter(func(r: Dictionary) -> bool: return r["unit_id"] == "silicon")[0]
	assert_eq(cpu["owned"], 2)
	assert_true(cpu["can_upgrade"])
	p.cores = 5
	p.cards["server"] = 3
	var srv: Dictionary = LobbyModel.unit_rows(p, meta, defs).filter(func(r: Dictionary) -> bool: return r["unit_id"] == "server")[0]
	assert_eq(srv["owned"], 3, "293 §2: 전설도 그 유닛 카드 수")


## 107 §3: 카드 막대 — 다음 강화에 필요한 카드(전설도 카드, 293 §2), 최대 레벨은 0
func test_unit_rows_need() -> void:
	var ul := meta.unit_levels()
	var row := func(id: String) -> Dictionary:
		return LobbyModel.unit_rows(p, meta, defs).filter(func(r: Dictionary) -> bool: return r["unit_id"] == id)[0]
	assert_eq(row.call("silicon")["need"], ul["upgrade_cards"][0])
	p.unit_levels["server"] = 14
	assert_eq(row.call("server")["need"], 46, "전설 카드 130 × 0.35")
	p.unit_levels["silicon"] = ul["max_level"]
	assert_eq(row.call("silicon")["need"], 0, "최대")


func test_unit_stats_include_level_bonus() -> void:
	var u := _u("silicon")
	var base := LobbyModel.unit_stats(p, meta, defs, "silicon")
	assert_eq(base["damage"], u.damage)
	assert_eq(base["range_tiles_x10"], u.attack_range / 100)
	assert_eq(base["interval_ms"], u.attack_interval_ticks * 50)
	p.unit_levels["silicon"] = 20
	var up := LobbyModel.unit_stats(p, meta, defs, "silicon")
	assert_eq(up["damage"], u.damage * 73371 / 10000)
	assert_eq(up["interval_ms"], u.attack_interval_ticks * 50 * 10000 / 12000)


## 111 §3: 레벨마다 피해 자체가 오른다 — 상세에 다음 레벨 피해를 함께 보인다 (최대면 0)
func test_unit_stats_next_level_damage() -> void:
	var u := _u("silicon")
	var s1 := LobbyModel.unit_stats(p, meta, defs, "silicon")
	assert_eq(s1["next_damage"], u.damage * 11000 / 10000)
	p.unit_levels["silicon"] = 2
	var s2 := LobbyModel.unit_stats(p, meta, defs, "silicon")
	assert_eq(s2["damage"], s1["next_damage"])
	assert_eq(s2["next_damage"], u.damage * 12100 / 10000, "3레벨은 ×1.1 한 번 더 (구간은 4레벨부터, 161)")
	p.unit_levels["silicon"] = 20
	assert_eq(LobbyModel.unit_stats(p, meta, defs, "silicon")["next_damage"], 0, "최대 레벨")


## 297: 전설의 다음 레벨 피해도 시뮬레이션과 같은 규칙 — 8 → 9는 +5% (전 +10%), 다른 등급은 그대로 +10%
func test_unit_stats_next_level_damage_legendary_late() -> void:
	var g := _u("gaming_pc")
	p.unit_levels["gaming_pc"] = 8
	var s8 := LobbyModel.unit_stats(p, meta, defs, "gaming_pc")
	assert_eq(s8["damage"], g.damage * 21434 / 10000, "8레벨까지는 전처럼 1.1^7 × 1.1(4레벨 구간)")
	assert_eq(s8["next_damage"], g.damage * 22506 / 10000, "9레벨: 19486 × 1.05 = 20460 → × 1.1")
	p.unit_levels["gaming_pc"] = 9
	assert_eq(LobbyModel.unit_stats(p, meta, defs, "gaming_pc")["damage"], s8["next_damage"])
	var c := _u("silicon")
	p.unit_levels["silicon"] = 8
	assert_eq(LobbyModel.unit_stats(p, meta, defs, "silicon")["next_damage"], c.damage * 23577 / 10000, "커먼 9레벨은 1.1^8 × 1.1")


func test_upgrade_button_states() -> void:
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "silicon")["state"], LobbyModel.NO_CARDS)
	p.cards["silicon"] = 2
	p.gold = 99
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "silicon")["state"], LobbyModel.NO_GOLD)
	p.gold = 100
	var b := LobbyModel.upgrade_button(p, meta, defs, "silicon")
	assert_eq(b["state"], LobbyModel.READY)
	assert_eq(b["cost"], {"gold": 100, "cards": 2, "cores": 0})
	assert_false(b.has("fill"), "전설이 아니면 채우기 없음")
	# 293 §5: 전설 카드가 모자라면 NO_CARDS + 코어로 채우기 정보
	var s := LobbyModel.upgrade_button(p, meta, defs, "server")
	assert_eq(s["state"], LobbyModel.NO_CARDS)
	assert_eq(s["fill"], {"cost": {"gold": 300, "cards": 0, "cores": 1}, "state": LobbyModel.NO_CORES})
	p.cores = 1
	p.gold = 300
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "server")["fill"]["state"], LobbyModel.READY)
	p.gold = 0
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "server")["fill"]["state"], LobbyModel.NO_GOLD)
	assert_eq(LobbyModel.fill_label(LobbyModel.upgrade_button(p, meta, defs, "server")["fill"]), {"key": "FILL_NEED_GOLD", "n": 300})
	p.gold = 300
	p.cores = 0
	assert_eq(LobbyModel.fill_label(LobbyModel.upgrade_button(p, meta, defs, "server")["fill"]), {"key": "FILL_NEED_CORES_ONE", "n": 1})
	p.cores = 1
	assert_eq(LobbyModel.fill_label(LobbyModel.upgrade_button(p, meta, defs, "server")["fill"]), {"key": "UPGRADE_FILL_ONE", "n": 1})
	var many := {"cost": {"gold": 1, "cards": 0, "cores": 12}}
	assert_eq(LobbyModel.fill_label(many.merged({"state": LobbyModel.READY})), {"key": "UPGRADE_FILL", "n": 12})
	assert_eq(LobbyModel.fill_label(many.merged({"state": LobbyModel.NO_CORES})), {"key": "FILL_NEED_CORES", "n": 12})
	p.gold = 100
	p.cards["server"] = 1
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "server")["state"], LobbyModel.NO_GOLD, "카드는 있음 — 골드 300")
	assert_false(LobbyModel.upgrade_button(p, meta, defs, "server").has("fill"), "카드가 있으면 채우기 없음")
	p.unit_levels["silicon"] = 20
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "silicon")["state"], LobbyModel.MAX)


func test_facility_button_states() -> void:
	p.facility_shards["gold_wire"] = 99
	assert_eq(LobbyModel.facility_button(p, meta, "cleanroom_filter")["state"], LobbyModel.NO_SHARDS, "다른 유물 조각은 안 셈")
	p.facility_shards["cleanroom_filter"] = 5
	p.gold = 199
	assert_eq(LobbyModel.facility_button(p, meta, "cleanroom_filter")["state"], LobbyModel.NO_GOLD)
	p.gold = 200
	var b := LobbyModel.facility_button(p, meta, "cleanroom_filter")
	assert_eq(b["state"], LobbyModel.ACQUIRE)
	assert_eq(b["cost"], {"shards": 5, "gold": 200})
	p.facility_levels["cleanroom_filter"] = 1
	p.facility_shards["cleanroom_filter"] = 99
	p.gold = 9999
	assert_eq(LobbyModel.facility_button(p, meta, "cleanroom_filter")["state"], LobbyModel.LEVEL_UP)
	p.facility_levels["cleanroom_filter"] = 50
	assert_eq(LobbyModel.facility_button(p, meta, "cleanroom_filter")["state"], LobbyModel.MAX)


func test_box_button_states() -> void:
	p.diamonds = 59
	assert_eq(LobbyModel.box_button(p, meta, "normal"), {"state": LobbyModel.NO_DIAMONDS, "price": 60})
	p.diamonds = 60
	assert_eq(LobbyModel.box_button(p, meta, "normal")["state"], LobbyModel.READY)
	assert_eq(LobbyModel.box_button(p, meta, "normal", 10), {"state": LobbyModel.NO_DIAMONDS, "price": 600}, "10개")
	p.diamonds = 600
	assert_eq(LobbyModel.box_button(p, meta, "normal", 10)["state"], LobbyModel.READY)


func test_ad_left_and_new_day() -> void:
	assert_eq(LobbyModel.ad_left(p, meta, "gold", "d1"), 3)
	assert_eq(LobbyModel.ad_left(p, meta, "double_reward", "d1"), 3, "285 §3: 보상 2배 하루 3번 (전 266 5번)")
	p.ads = {"day": "d1", "counts": {"gold": 2}}
	assert_eq(LobbyModel.ad_left(p, meta, "gold", "d1"), 1)
	assert_eq(LobbyModel.ad_left(p, meta, "gold", "d2"), 3, "다음 날은 전체")
	assert_eq(LobbyModel.ad_left(p, meta, "nope", "d1"), 0)


func test_ad_left_does_not_mutate() -> void:
	p.ads = {"day": "d1", "counts": {"gold": 2}}
	LobbyModel.ad_left(p, meta, "gold", "d2")
	assert_eq(p.ads, {"day": "d1", "counts": {"gold": 2}})


func test_product_button_owned() -> void:
	assert_eq(LobbyModel.product_button(p, meta, "starter_pack", E), {"state": LobbyModel.READY, "price_krw": 4900})
	p.starter_pack_bought = true
	assert_eq(LobbyModel.product_button(p, meta, "starter_pack", E)["state"], LobbyModel.OWNED)
	SeasonPass.buy_premium(p, meta, E)
	assert_eq(LobbyModel.product_button(p, meta, "pass_premium", E)["state"], LobbyModel.OWNED)
	assert_eq(LobbyModel.product_button(p, meta, "pass_premium", E + D)["state"], LobbyModel.READY, "다음 시즌")


func test_tier_rows_states() -> void:
	SeasonPass.add_xp(p, meta, E, 250)
	SeasonPass.claim(p, meta, defs, E, 1, false, RandomNumberGenerator.new())
	var rows := LobbyModel.tier_rows(p, meta, E)
	assert_eq(rows.size(), 30)
	assert_eq(rows[0]["tier"], 1)
	assert_eq(rows[0]["free"]["state"], LobbyModel.CLAIMED)
	assert_eq(rows[1]["free"]["state"], LobbyModel.CLAIMABLE)
	assert_eq(rows[2]["free"]["state"], LobbyModel.LOCKED)
	assert_eq(rows[1]["premium"]["state"], LobbyModel.PREMIUM_LOCKED)
	assert_eq(rows[2]["premium"]["state"], LobbyModel.LOCKED, "미도달이 먼저")
	assert_eq(rows[9]["premium"]["item"], {"kind": "box", "id": "legendary"})
	SeasonPass.buy_premium(p, meta, E)
	assert_eq(LobbyModel.tier_rows(p, meta, E)[1]["premium"]["state"], LobbyModel.CLAIMABLE)


func test_tier_rows_new_season_readonly() -> void:
	SeasonPass.add_xp(p, meta, E, 500)
	SeasonPass.buy_premium(p, meta, E)
	var before := p.pass_state.duplicate(true)
	var rows := LobbyModel.tier_rows(p, meta, E + D)
	assert_eq(rows[0]["free"]["state"], LobbyModel.LOCKED, "새 시즌 기준")
	assert_eq(rows[0]["premium"]["state"], LobbyModel.LOCKED)
	var s := LobbyModel.pass_summary(p, meta, E + D)
	assert_eq(s["tier"], 0)
	assert_false(s["premium"])
	assert_eq(p.pass_state, before, "프로필 불변")


func test_pass_summary_confirm_boundary() -> void:
	SeasonPass.add_xp(p, meta, E, 250)
	var s := LobbyModel.pass_summary(p, meta, E)
	assert_eq(s["tier"], 2)
	assert_eq(s["xp_in_tier"], 50)
	assert_eq(s["xp_per_tier"], 100)
	assert_eq(s["seconds_left"], D)
	assert_false(s["confirm_needed"])
	assert_false(LobbyModel.pass_summary(p, meta, E + D - 7 * 86400)["confirm_needed"], "7일 정각")
	assert_true(LobbyModel.pass_summary(p, meta, E + D - 7 * 86400 + 1)["confirm_needed"])
	SeasonPass.add_xp(p, meta, E, 5000)
	assert_eq(LobbyModel.pass_summary(p, meta, E)["xp_in_tier"], 100, "최대 단계면 가득")


func test_time_left_text() -> void:
	assert_eq(LobbyModel.time_left_text(3 * 86400 + 5 * 3600 + 59), "3일 5시간")
	assert_eq(LobbyModel.time_left_text(5 * 3600 + 7 * 60 + 1), "5시간 7분")
	assert_eq(LobbyModel.time_left_text(0), "0시간 0분")


func test_item_text() -> void:
	assert_eq(LobbyModel.item_text({"kind": "gold", "min": 200, "max": 200}, vd), "골드 200")
	assert_eq(LobbyModel.item_text({"kind": "gold", "min": 100, "max": 300}, vd), "골드 100~300")
	assert_eq(LobbyModel.item_text({"kind": "cards", "grade": 0, "count": 3}, vd), "커먼 카드 3")
	assert_eq(LobbyModel.item_text({"kind": "box", "id": "rare"}, vd), "희귀 상자")
	assert_eq(LobbyModel.item_text({"kind": "cores", "amount": 2}, vd), "퀀텀 코어 2")
	assert_eq(LobbyModel.item_text({"kind": "cards", "amount": 3, "unit_id": "silicon"}, vd), "실리콘 카드 3")
	assert_eq(LobbyModel.item_text({"kind": "relic_shards", "min": 3, "max": 6}, vd), "설비 부품 3~6")
	assert_eq(LobbyModel.item_text({"kind": "relic_shards", "min": 10, "max": 10}, vd), "설비 부품 10")
	assert_eq(LobbyModel.item_text({"kind": "relic_shards", "amount": 4, "facility_id": "gold_wire"}, vd), "와이어 본더 부품 4")


func test_counter_limit() -> void:
	assert_eq(LobbyModel.counter_limit(p, meta, defs), 100)
	p.facility_levels["cleanroom_filter"] = 12
	assert_eq(LobbyModel.counter_limit(p, meta, defs), 103, "5레벨마다 +1 올림 (151 §2)")


func test_room_code_valid() -> void:
	assert_true(LobbyModel.room_code_valid("ABC234"))
	assert_false(LobbyModel.room_code_valid("ABC23"), "5자")
	assert_false(LobbyModel.room_code_valid("ABCO23"), "O 제외")
	assert_false(LobbyModel.room_code_valid("abc234"), "소문자는 화면이 대문자로 바꾼 뒤 검사")


func test_double_only_once() -> void:
	var m := ResultRewardModel.new({"gold": 300, "xp": 40})
	assert_true(m.can_double())
	assert_eq(m.extra_gold(), 0)
	m.mark_doubled()
	assert_false(m.can_double())
	assert_eq(m.extra_gold(), 300)
	var z := ResultRewardModel.new({"gold": 0, "xp": 10})
	assert_false(z.can_double(), "골드 0이면 2배 없음")


## 266 §3-3: 2배로 더 받은 카드, 하루 횟수를 다 쓰면 2배 없음
func test_double_extra_cards_and_daily_left() -> void:
	var m := ResultRewardModel.new({"gold": 300, "xp": 40})
	m.ads_left = 0
	assert_false(m.can_double(), "오늘 끝")
	m.ads_left = 2
	assert_true(m.can_double())
	assert_eq(m.extra_cards(), 0)
	var got := [{"kind": "cards", "amount": 3, "unit_id": "silicon"}, {"kind": "cards", "amount": 2, "unit_id": "copper"}]
	m.mark_doubled(got)
	assert_eq(m.extra_cards(), 5)
	assert_eq(m.extra_items, got)
	got.clear()
	assert_eq(m.extra_items.size(), 2, "사본을 둔다")


## 117 §3: 스탯 줄 — 아이콘·이름·값, 피해는 다음 레벨 차이를 초록 +d로
func test_stat_rows() -> void:
	var st := LobbyModel.unit_stats(p, meta, defs, "silicon")
	var rows := LobbyModel.stat_rows(p, meta, defs, "silicon")
	assert_eq(rows.map(func(r: Dictionary) -> String: return r["icon"]), ["sword", "range", "clock"])
	assert_eq(rows[0]["name"], "피해")
	assert_eq(rows[0]["value"], str(st["damage"]))
	assert_eq(rows[0]["plus"], "+%d" % (st["next_damage"] - st["damage"]))
	assert_eq(rows[1]["value"], "%s칸" % LobbyModel.num_text(st["range_tiles_x10"] / 10.0, 1))
	assert_eq(rows[2]["value"], "%s초" % LobbyModel.num_text(st["interval_ms"] / 1000.0, 2))
	for r in rows.slice(1):
		assert_eq(r["plus"], "")
	p.unit_levels["silicon"] = defs.unit_levels.max_level
	assert_eq(LobbyModel.stat_rows(p, meta, defs, "silicon")[0]["plus"], "", "최대 레벨")


func test_num_text() -> void:
	assert_eq(LobbyModel.num_text(3.0, 1), "3")
	assert_eq(LobbyModel.num_text(1.5, 2), "1.5")
	assert_eq(LobbyModel.num_text(10.0, 1), "10")
	assert_eq(LobbyModel.num_text(0.85, 2), "0.85")


func test_stat_rows_support_damage_dash() -> void:
	var rows := LobbyModel.stat_rows(p, meta, defs, "psu")
	assert_eq(rows[0]["value"], "—")
	assert_eq(rows[0]["plus"], "")


## 117 §4: 스킬 줄 — 효과 아이콘·종류 스킨·발동·설명
func test_skill_rows_icons_and_kits() -> void:
	var si := LobbyModel.skill_rows(p, defs, "silicon")
	assert_eq(si.map(func(r: Dictionary) -> String: return r["id"]), ["silicon_refine"], "143: 커먼도 6레벨 해금 스킬")
	var rows := LobbyModel.skill_rows(p, defs, "gaming_pc")
	assert_eq(rows.size(), 5)
	assert_eq(rows.map(func(r: Dictionary) -> String: return r["id"]),
		["gaming_pc_overheat", "gaming_pc_gpu_flare", "gaming_pc_fan_failure", "gaming_pc_rgb", "gaming_pc_meltdown"])
	assert_eq(rows.map(func(r: Dictionary) -> String: return r["icon"]), ["skill/burn", "skill/aoe", "skill/burn", "skill/haste", "skill/burn"])
	assert_eq(rows[0]["kit"], "btn_red")
	var psu := LobbyModel.skill_rows(p, defs, "psu")
	assert_eq(psu[0]["icon"], "skill/buff")
	assert_eq(psu[0]["kit"], "btn_green")
	assert_eq(psu[1]["icon"], "skill/slow", "311: 기절 → 감속")
	assert_eq(psu[1]["kit"], "btn_blue")
	assert_eq(LobbyModel.skill_rows(p, defs, "silicon_wafer")[0]["kit"], "btn_yellow")
	var alloy := LobbyModel.skill_rows(p, defs, "alloy")
	assert_eq([alloy[0]["icon"], alloy[0]["kit"]], ["skill/vuln", "btn_blue"], "141: 취약은 제어(파랑)")
	assert_eq(LobbyModel.SKILL_ICONS.size(), SimConst.Effect.size())
	for e in LobbyModel.SKILL_ICONS:
		assert_true(ResourceLoader.exists(UiKit.ICON_DIR + "skill/" + e + ".png"), e)


func test_skill_rows_trigger_text() -> void:
	assert_eq(LobbyModel.skill_rows(p, defs, "gaming_pc")[0]["trigger"], "공격 시 30%")
	assert_eq(LobbyModel.skill_rows(p, defs, "capacitor")[0]["trigger"], "4번째 공격마다")
	assert_eq(LobbyModel.skill_rows(p, defs, "psu")[0]["trigger"], "4초마다")
	assert_eq(LobbyModel.skill_rows(p, defs, "ssd")[0]["trigger"], "4번째 공격마다", "311: 25% → 4번째마다")
	assert_eq(LobbyModel.skill_rows(p, defs, "cooling_sys")[0]["trigger"], "1.5초마다")


func test_skill_rows_desc_text() -> void:
	var g := LobbyModel.skill_rows(p, defs, "gaming_pc")
	assert_eq(g[0]["desc"], "과열: 3초 동안 피해 100%", "301: 주변 1.5칸 → 대상만")
	assert_eq(g[1]["desc"], "주변 1.5칸에 폭발 피해 80%", "282: 치명타 → 5번째 공격마다 큰 폭발. 301: 2.5칸 300% → 1.5칸 80%")
	assert_eq(g[1]["trigger"], "5번째 공격마다")
	assert_eq(g[2]["desc"], "주변 2.5칸 적 과열: 3초 동안 피해 30%", "311: 블루스크린(전체 피해) → 쿨러 고장(둘레 과열)")
	assert_eq(LobbyModel.skill_rows(p, defs, "etching")[0]["desc"], "과열: 3초 동안 피해 100%")
	assert_eq(LobbyModel.skill_rows(p, defs, "alloy")[0]["desc"], "적이 받는 피해 +15% (3초)")
	assert_eq(LobbyModel.skill_rows(p, defs, "supercomp")[1]["desc"], "주변 1.5칸 적이 받는 피해 +25% (4초)")
	var psu := LobbyModel.skill_rows(p, defs, "psu")
	assert_eq(psu[0]["desc"], "주변 2.5칸 아군 피해·속도 +25% (3초)", "282")
	assert_eq(psu[1]["desc"], "주변 2.5칸 적 이동 속도 -40% (2초)", "311: 과전압 마비 → 전압 강하")
	assert_eq(LobbyModel.skill_rows(p, defs, "resistor")[0]["desc"], "적 이동 속도 -35% (2초)")
	assert_eq(LobbyModel.skill_rows(p, defs, "diode")[0]["desc"], "적 기절 0.5초")
	assert_eq(LobbyModel.skill_rows(p, defs, "cooling_sys")[0]["desc"], "주변 2.5칸 적 이동 속도 -40% (1.8초)")
	assert_eq(LobbyModel.skill_rows(p, defs, "cooling_sys")[3]["desc"], "주변 2.5칸 아군 공격 속도 +25% (3초)", "282: 속도만 올리는 버프")
	assert_eq(LobbyModel.skill_rows(p, defs, "cpu")[0]["desc"], "1.5초 동안 공격 속도 +100%")
	assert_eq(LobbyModel.skill_rows(p, defs, "silicon_wafer")[0]["desc"], "코인 +2")
	assert_eq(LobbyModel.skill_rows(p, defs, "server")[0]["desc"], "주변 1칸에 폭발 피해 40%", "307: 1.5칸 100% → 1칸 40%")
	assert_eq(LobbyModel.skill_rows(p, defs, "server")[1]["desc"], "주변 1.2칸 적 기절 0.5초", "311: 메모리 누수(감속) → 트래픽 차단 (처치 시)")
	assert_eq(LobbyModel.skill_rows(p, defs, "server")[2]["desc"], "코인 +3")
	assert_eq(LobbyModel.skill_rows(p, defs, "drone")[2]["desc"], "3번 튕기는 공격 (튕길 때마다 35%)", "301: 5번 ×75% → 3번 ×35%")
	assert_eq(LobbyModel.skill_rows(p, defs, "ssd")[1]["desc"], "체력 15% 이하 적 즉시 처치")
	assert_eq(LobbyModel.skill_rows(p, defs, "ssd")[0]["trigger"], "4번째 공격마다")
	assert_eq(LobbyModel.skill_rows(p, defs, "ssd").size(), 3, "기본 2 + 해금 1")


## 117 §4: 영구 강화 스킬 위력·발동 확률 보너스가 설명의 수를 올린다
func test_skill_rows_reflect_meta_power_and_proc() -> void:
	p.unit_levels["gpu"] = 16  # 143, 161: 커먼~유니크 16레벨 스킬 위력 +20%
	var g := LobbyModel.skill_rows(p, defs, "gpu")
	assert_eq(g[0]["desc"], "주변 1.5칸에 폭발 피해 144%")
	assert_eq(g[1]["desc"], "2번 튕기는 공격 (튕길 때마다 70%)", "311: 치명타 → 튕김")
	p.unit_levels["npu"] = 16
	assert_eq(LobbyModel.skill_rows(p, defs, "npu")[0]["desc"], "치명타: 피해 280%", "치명타는 추가분에만 (×2.5 → 1 + 1.5 × 1.2)")
	p.unit_levels["server"] = 16  # 전설은 확률 보너스 없음
	assert_eq(LobbyModel.skill_rows(p, defs, "server")[0]["trigger"], "공격 시 30%")


## 143 §4: 해금 전 스킬은 잠김과 해금 레벨을 싣고, 발동 자리에 "Lv8 해금" (161)
func test_skill_rows_locked_until_unlock_level() -> void:
	var g := LobbyModel.skill_rows(p, defs, "gaming_pc")
	assert_eq(g.map(func(r: Dictionary) -> bool: return r["locked"]), [false, false, false, true, true])
	assert_eq(g.map(func(r: Dictionary) -> int: return r["unlock_level"]), [1, 1, 1, 8, 16])
	assert_eq(g[3]["trigger"], "Lv8 해금")
	assert_eq(g[3]["desc"], "2초 동안 공격 속도 +50%", "설명은 미리 보인다")
	p.unit_levels["gaming_pc"] = 8
	g = LobbyModel.skill_rows(p, defs, "gaming_pc")
	assert_eq([g[3]["locked"], g[4]["locked"]], [false, true])
	assert_eq(g[3]["trigger"], "5번째 공격마다")
	assert_eq(g[4]["trigger"], "Lv16 해금")


## 149 §7: 유물 뽑기 버튼 (값이 모자라면 비활성)
func test_relic_draw_button() -> void:
	p.diamonds = 499
	p.gold = 999999
	assert_eq(LobbyModel.relic_draw_button(p, meta, 1), {"state": LobbyModel.READY, "price": 50})
	assert_eq(LobbyModel.relic_draw_button(p, meta, 10), {"state": LobbyModel.NO_DIAMONDS, "price": 500}, "9h: 다이아로 뽑는다")


## 149 §7: 유물 칸 행 (조각 막대: 가진 조각/필요, 올릴 수 있으면 true, 최대면 need 0)
func test_relic_rows() -> void:
	p.facility_shards["gold_wire"] = 7
	p.gold = 200
	p.facility_levels["probe_card"] = 50
	var rows := LobbyModel.relic_rows(p, meta)
	assert_eq(rows.size(), 7)
	assert_eq(rows[0], {"id": "cleanroom_filter", "level": 0, "owned": 0, "need": 5, "can_upgrade": false})
	assert_eq(rows[6], {"id": "gold_wire", "level": 0, "owned": 7, "need": 5, "can_upgrade": true})
	assert_eq(rows[2], {"id": "probe_card", "level": 50, "owned": 0, "need": 0, "can_upgrade": false})


## 149 §7, 151 §5: 유물 효과 글자 (효과 종류별)
func test_relic_effect_text() -> void:
	p.facility_levels["cleanroom_filter"] = 3
	p.facility_levels["gold_wire"] = 2
	p.facility_levels["probe_card"] = 50
	p.facility_levels["ion_implanter"] = 3
	p.facility_levels["chiller"] = 7
	p.facility_levels["etch_chamber"] = 1
	p.facility_levels["wafer_cassette"] = 3
	var fx := func(id: String) -> String: return LobbyModel.relic_effect(p, meta.facility(id))
	assert_eq(fx.call("cleanroom_filter"), "카운터 한도 +1")
	assert_eq(fx.call("gold_wire"), "판 보상 골드 +0.8%")
	assert_eq(fx.call("probe_card"), "모든 유닛 공격력 +10%")
	assert_eq(fx.call("ion_implanter"), "보스에게 주는 피해 +1.2%")
	assert_eq(fx.call("chiller"), "보스 제한 시간 +1.4초")
	assert_eq(fx.call("etch_chamber"), "내 루프 적 이동 속도 -0.2%")
	assert_eq(fx.call("wafer_cassette"), "보관함 +3칸", "226: 레벨마다 +1칸")


## 151 §5: bp → 뒤 0을 뗀 퍼센트, ms → 초
func test_bp_and_ms_text() -> void:
	assert_eq([LobbyModel.bp_text(20), LobbyModel.bp_text(1000), LobbyModel.bp_text(2000), LobbyModel.bp_text(0)], ["0.2%", "10%", "20%", "0%"])
	assert_eq([LobbyModel.bp_text(125), LobbyModel.bp_text(1234), LobbyModel.bp_text(5)], ["1.25%", "12.34%", "0.05%"])
	assert_eq([LobbyModel.sec_text(200), LobbyModel.sec_text(10000), LobbyModel.sec_text(1400), LobbyModel.sec_text(0)], ["0.2", "10", "1.4", "0"])


## 151 §5: 다음 레벨 값 (최대면 빈 글자)
func test_relic_next_text() -> void:
	assert_eq(LobbyModel.relic_next(p, meta.facility("probe_card")), "다음 레벨: 모든 유닛 공격력 +0.2%")
	p.facility_levels["cleanroom_filter"] = 5
	assert_eq(LobbyModel.relic_next(p, meta.facility("cleanroom_filter")), "다음 레벨: 카운터 한도 +2")
	p.facility_levels["probe_card"] = 50
	assert_eq(LobbyModel.relic_next(p, meta.facility("probe_card")), "")


## 리뷰 I-1: 항목 아이콘 — 유물 조각은 그 유물 그림
func test_item_icon() -> void:
	assert_eq(LobbyModel.item_icon({"kind": "gold"}), "res://assets/sprites/ui/cur_gold.png")
	assert_eq(LobbyModel.item_icon({"kind": "relic_shards", "facility_id": "gold_wire"}), "res://assets/sprites/ui/relic_gold_wire.png")
	# 175 §2: 무작위 부품은 물음표 설비 그림
	assert_eq(LobbyModel.item_icon({"kind": "relic_shards", "min": 10, "max": 10}), "res://assets/sprites/ui/relic_any.png")
	assert_true(ResourceLoader.exists("res://assets/sprites/ui/relic_any.png"))


## 165 §3: 희귀도 — 골드·다이아 0, 카드는 등급, 설비 부품·상자 2, 코어 4
func test_item_rarity() -> void:
	assert_eq(LobbyModel.item_rarity({"kind": "gold", "amount": 10}, defs), 0)
	assert_eq(LobbyModel.item_rarity({"kind": "diamonds", "amount": 10}, defs), 0)
	assert_eq(LobbyModel.item_rarity({"kind": "cards", "unit_id": "silicon", "amount": 3}, defs), 0)
	assert_eq(LobbyModel.item_rarity({"kind": "cards", "unit_id": "cpu", "amount": 3}, defs), 3)
	assert_eq(LobbyModel.item_rarity({"kind": "cards", "unit_id": "gaming_pc", "amount": 1}, defs), 4)
	assert_eq(LobbyModel.item_rarity({"kind": "cards", "grade": 2, "count": 1}, defs), 2)
	assert_eq(LobbyModel.item_rarity({"kind": "relic_shards", "facility_id": "chiller", "amount": 3}, defs), 2)
	assert_eq(LobbyModel.item_rarity({"kind": "box", "id": "normal"}, defs), 2)
	assert_eq(LobbyModel.item_rarity({"kind": "cores", "amount": 1}, defs), 4)


## 165 §3: 흔한 것부터 좋은 것 순서, 같은 희귀도는 원래 순서
func test_reveal_order() -> void:
	var a := {"kind": "cores", "amount": 1}
	var b := {"kind": "cards", "unit_id": "cpu", "amount": 2}
	var c := {"kind": "gold", "amount": 100}
	var d := {"kind": "cards", "unit_id": "silicon", "amount": 5}
	var e := {"kind": "cards", "unit_id": "transistor", "amount": 2}
	assert_eq(LobbyModel.reveal_order([a, b, c, d, e], defs), [c, d, e, b, a])


# ---- 9x 패스 창 (구현사항 183) ----

## 183 §3-7: 받을 칸이 있는 가장 낮은 단계, 없으면 다음 단계 (최대 30)
func test_pass_focus_tier() -> void:
	assert_eq(LobbyModel.pass_focus_tier(p, meta, E), 1, "0단계 → 다음 1")
	SeasonPass.add_xp(p, meta, E, 350)
	assert_eq(LobbyModel.pass_focus_tier(p, meta, E), 1, "1단계부터 받을 수 있음")
	for t in [1, 2, 3]:
		SeasonPass.claim(p, meta, defs, E, t, false, RandomNumberGenerator.new())
	assert_eq(LobbyModel.pass_focus_tier(p, meta, E), 4, "다음 단계 (프리미엄 없음)")
	SeasonPass.buy_premium(p, meta, E)
	assert_eq(LobbyModel.pass_focus_tier(p, meta, E), 1, "프리미엄 1단계 받을 수 있음")
	p.pass_state["xp"] = 99999
	p.pass_state["claimed_free"] = range(1, 31)
	p.pass_state["claimed_premium"] = range(1, 31)
	assert_eq(LobbyModel.pass_focus_tier(p, meta, E), 30, "모두 받음 → 마지막")


## 183 §3-6: 칸 이름·수량·그림·틀
func test_pass_item_cells() -> void:
	var gold := {"kind": "gold", "min": 200, "max": 200}
	assert_eq(LobbyModel.pass_item_name(gold), tr("CUR_GOLD"))
	assert_eq(LobbyModel.pass_item_amount(gold), "×200")
	assert_eq(LobbyModel.pass_item_icon(gold), "res://assets/sprites/shop/gold_pile.png")
	assert_eq(LobbyModel.pass_item_kit(gold), "card_yellow")
	var cards := {"kind": "cards", "grade": 2, "count": 2}
	assert_eq(LobbyModel.pass_item_name(cards), tr("PASS_CARD_NAME").format({"who": tr("GRADE_2")}))
	assert_eq(LobbyModel.pass_item_amount(cards), "×2")
	assert_eq(LobbyModel.pass_item_icon(cards), "res://assets/sprites/ui/card.png")
	assert_eq(LobbyModel.pass_item_kit(cards), "card_blue", "레어 = 파랑 칩 틀")
	var box := {"kind": "box", "id": "legendary"}
	assert_eq(LobbyModel.pass_item_name(box), tr("BOX_LEGENDARY"))
	assert_eq(LobbyModel.pass_item_amount(box), "×1")
	assert_eq(LobbyModel.pass_item_amount({"kind": "gold", "min": 100, "max": 300}), "×100~300", "범위면 item_text처럼 a~b (최종 리뷰 I1)")
	assert_eq(LobbyModel.pass_item_icon(box), "res://assets/sprites/shop/box_legendary.png")
	assert_eq(LobbyModel.pass_item_kit(box), "card_green")
	var cores := {"kind": "cores", "min": 1, "max": 1}
	assert_eq(LobbyModel.pass_item_name(cores), tr("CUR_CORES"))
	assert_eq(LobbyModel.pass_item_icon(cores), "res://assets/sprites/ui/cur_cores.png")
	assert_eq(LobbyModel.pass_item_kit(cores), "card_orange")
	assert_eq(LobbyModel.pass_item_icon({"kind": "diamonds", "min": 30, "max": 30}), "res://assets/sprites/shop/dia_s.png")


## 183 §3-6: 패스의 모든 보상 칸이 그림을 가진다
func test_pass_item_icons_exist() -> void:
	for t in range(1, 31):
		for premium in [false, true]:
			var path := LobbyModel.pass_item_icon(SeasonPass.reward(meta, t, premium))
			assert_true(ResourceLoader.exists(path), "%d %s %s" % [t, premium, path])


## 185 §4-2: 이모트·묶음 칸
func test_pass_item_emote_and_bundle() -> void:
	var em := SeasonPass.reward(meta, 15, true)
	assert_eq(LobbyModel.pass_item_name(em), "가자!")
	assert_eq(LobbyModel.pass_item_amount(em), "×1")
	assert_eq(LobbyModel.pass_item_icon(em), "res://assets/sprites/ui/emote_cheer.png")
	assert_eq(LobbyModel.pass_item_kit(em), "card_purple")
	var fin := SeasonPass.reward(meta, 30, true)
	assert_eq(LobbyModel.pass_item_name(fin), "최종 보상")
	assert_eq(LobbyModel.pass_item_amount(fin), "", "묶음은 수량 없음")
	assert_eq(LobbyModel.pass_item_icon(fin), "res://assets/sprites/ui/pass_final.png")
	assert_eq(LobbyModel.pass_item_kit(fin), "card_orange")
	assert_true(LobbyModel.pass_exclusive(em))
	assert_true(LobbyModel.pass_exclusive(fin))
	assert_false(LobbyModel.pass_exclusive(SeasonPass.reward(meta, 10, true)))
	# 받은 결과 글자·희귀도 (상자 결과 창)
	assert_eq(LobbyModel.item_text({"kind": "emote", "id": "crown"}, vd), "'최고야!' 이모트")
	assert_eq(LobbyModel.item_rarity({"kind": "emote", "id": "crown"}, defs), 4)


## 185 §5: 다이아어치 합과 비
func test_pass_value() -> void:
	# 293 §4: 전설 카드 1장 60다이아어치 — 무료 10·30단계가 코어 1개(100)에서 전설 카드 4장(240)이 되어 비가 5 → 4
	assert_eq(LobbyModel.pass_value(meta, false), 1330)
	assert_eq(LobbyModel.pass_value(meta, true), 5850)
	assert_eq(LobbyModel.pass_value_ratio(meta), 4)
	assert_eq(LobbyModel.item_value(meta, {"kind": "gold", "min": 100, "max": 300}), 20, "범위는 가운데")
	assert_eq(LobbyModel.item_value(meta, {"kind": "emote", "id": "cheer"}), 0, "이모트는 값 없음")


## 185 §4-4: 혜택 창 숫자는 데이터에서
func test_pass_benefits() -> void:
	var b := LobbyModel.pass_benefits(meta)
	assert_eq(b["emotes"], ["cheer", "crown"])
	assert_eq(b["legendary"], 3)
	assert_eq(b["cores"], 7, "293 §4: 확정 코어 4 + 전설 상자 확정 1 × 3")
	assert_eq(b["legend_cards"], 27, "전설 카드 3+4+5 + 전설 상자 확정 5 × 3")
	assert_eq(b["ratio"], 4)
	assert_eq(b["final"], SeasonPass.reward(meta, 30, true))


## 191 §2-1: 위 재화 줄 큰 수 줄여 쓰기 (내림)
func test_short_amount() -> void:
	var want := {0: "0", 500: "500", 9999: "9,999", 99999: "99,999", 100000: "100K", 123456: "123.4K",
		999999: "999.9K", 1000000: "1M", 1234567: "1.23M", 1200000: "1.2M", 9999999: "9.99M",
		12345678: "12.3M", 123456789: "123M", 999999999: "999M", 1000000000: "1B", 1234567890: "1.23B", -5: "-5", -1200: "-1,200",
		-1234567: "-1.23M"}
	for n in want:
		assert_eq(LobbyModel.short_amount(n), want[n], str(n))


## 246 §4-2: 환불 회수로 코어가 음수여도 코어 안 드는 강화는 된다, 골드 음수면 막힘
func test_upgrade_button_negative_balance() -> void:
	var p := Profile.new_from(meta)
	p.gold = 100000
	p.cards["silicon"] = 1000
	p.cores = -5
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "silicon")["state"], LobbyModel.READY)
	p.cards["server"] = 1
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "server")["state"], LobbyModel.READY, "293 §2: 전설도 카드로 — 코어 음수여도")
	p.cards["server"] = 0
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "server")["fill"]["state"], LobbyModel.NO_CORES)
	p.gold = -1
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "silicon")["state"], LobbyModel.NO_GOLD)


## 205 §4: 무작위 항목이 든 결제 상품 / 확률 줄 (확정 + 설비마다)
func test_product_probability_rows() -> void:
	assert_true(LobbyModel.product_has_random(meta, "starter_pack"))
	for id in ["diamonds_s", "ad_free", "pass_premium"]:
		assert_false(LobbyModel.product_has_random(meta, id), id)
	var rows := LobbyModel.product_probability_rows(meta, "starter_pack")
	var fs: Array = meta.raw["facilities"]
	assert_eq(rows.size(), 2 + fs.size())
	assert_true(rows[0]["guaranteed"])
	assert_eq(rows[0]["item"]["kind"], "diamonds")
	assert_true(rows[1]["guaranteed"])
	assert_eq(rows[1]["item"]["kind"], "gold")
	var pct := BoxOpener.percent_text((10000 + fs.size() / 2) / fs.size())
	assert_eq(pct, "14.29%")
	for i in fs.size():
		var r: Dictionary = rows[2 + i]
		assert_false(r["guaranteed"])
		assert_eq(r["item"]["kind"], "relic_shards")
		assert_eq(r["item"]["facility_id"], fs[i]["id"])
		assert_eq(r["percent_text"], pct)
		assert_string_contains(LobbyModel.item_text(r["item"], vd), "10")
	assert_string_contains(LobbyModel.relic_each_text(meta), pct, "머리 글과 줄이 같은 값")


## 205 §5: 받은 것이 모두 다이아면 합, 아니면 0
func test_diamonds_only() -> void:
	assert_eq(LobbyModel.diamonds_only([{"kind": "diamonds", "amount": 120}]), 120)
	assert_eq(LobbyModel.diamonds_only([{"kind": "diamonds", "amount": 100}, {"kind": "diamonds", "amount": 20}]), 120)
	assert_eq(LobbyModel.diamonds_only([{"kind": "diamonds", "amount": 300}, {"kind": "gold", "amount": 3000}]), 0)
	assert_eq(LobbyModel.diamonds_only([]), 0)


## 293 §5 (리뷰): 영어 단수·복수, 일본어는 CUR_CORES와 같은 "Qコア"
func test_fill_strings_plural_and_core_name() -> void:
	var en := TranslationServer.get_translation_object("en")
	var ja := TranslationServer.get_translation_object("ja")
	assert_eq(String(en.get_message("UPGRADE_FILL_ONE")).format({"n": 1}), "Fill with 1 Core")
	assert_eq(String(en.get_message("UPGRADE_FILL")).format({"n": 3}), "Fill with 3 Cores")
	assert_eq(String(en.get_message("FILL_NEED_CORES_ONE")).format({"n": 1}), "Need 1 Core")
	for k in ["UPGRADE_FILL", "UPGRADE_FILL_ONE", "FILL_NEED_CORES", "FILL_NEED_CORES_ONE"]:
		assert_true(String(ja.get_message(k)).begins_with(ja.get_message("CUR_CORES")), k)
