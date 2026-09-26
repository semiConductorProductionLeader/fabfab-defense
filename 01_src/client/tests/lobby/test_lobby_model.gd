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
	assert_eq(LobbyModel.currency_icon("parts"), "res://assets/sprites/ui/cur_parts.png")


func test_currency_order() -> void:
	p.gold = 1
	p.diamonds = 2
	p.cores = 3
	p.parts = 4
	assert_eq(LobbyModel.currency(p), [
		{"kind": "gold", "amount": 1}, {"kind": "diamonds", "amount": 2},
		{"kind": "cores", "amount": 3}, {"kind": "parts", "amount": 4}])


func test_unit_rows_sorted_and_upgradable() -> void:
	var rows := LobbyModel.unit_rows(p, meta, defs)
	assert_eq(rows.size(), defs.units.size())
	var grades := rows.map(func(r: Dictionary) -> int: return r["grade"])
	var sorted := grades.duplicate()
	sorted.sort()
	assert_eq(grades, sorted, "등급 순")
	var cpu: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r["unit_id"] == "silicon")[0]
	assert_eq(cpu["level"], 1)
	assert_eq(cpu["max"], 15)
	assert_false(cpu["can_upgrade"], "카드 없음")
	p.cards["silicon"] = 2
	rows = LobbyModel.unit_rows(p, meta, defs)
	cpu = rows.filter(func(r: Dictionary) -> bool: return r["unit_id"] == "silicon")[0]
	assert_eq(cpu["owned"], 2)
	assert_true(cpu["can_upgrade"])
	p.cores = 5
	var srv: Dictionary = LobbyModel.unit_rows(p, meta, defs).filter(func(r: Dictionary) -> bool: return r["unit_id"] == "server")[0]
	assert_eq(srv["owned"], 5, "전설은 코어 수")


## 107 §3: 카드 막대 — 다음 강화에 필요한 카드(전설은 코어), 최대 레벨은 0
func test_unit_rows_need() -> void:
	var ul := meta.unit_levels()
	var row := func(id: String) -> Dictionary:
		return LobbyModel.unit_rows(p, meta, defs).filter(func(r: Dictionary) -> bool: return r["unit_id"] == id)[0]
	assert_eq(row.call("silicon")["need"], ul["upgrade_cards"][0])
	assert_eq(row.call("server")["need"], ul["upgrade_cores"][0], "전설은 코어")
	p.unit_levels["silicon"] = ul["max_level"]
	assert_eq(row.call("silicon")["need"], 0, "최대")


func test_unit_stats_include_level_bonus() -> void:
	var u := _u("silicon")
	var base := LobbyModel.unit_stats(p, meta, defs, "silicon")
	assert_eq(base["damage"], u.damage)
	assert_eq(base["range_tiles_x10"], u.attack_range / 100)
	assert_eq(base["interval_ms"], u.attack_interval_ticks * 50)
	p.unit_levels["silicon"] = 15
	var up := LobbyModel.unit_stats(p, meta, defs, "silicon")
	assert_eq(up["damage"], u.damage * 28000 / 10000)
	assert_eq(up["interval_ms"], u.attack_interval_ticks * 50 * 10000 / 12000)


## 111 §3: 레벨마다 피해 자체가 오른다 — 상세에 다음 레벨 피해를 함께 보인다 (최대면 0)
func test_unit_stats_next_level_damage() -> void:
	var u := _u("silicon")
	var s1 := LobbyModel.unit_stats(p, meta, defs, "silicon")
	assert_eq(s1["next_damage"], u.damage * 11000 / 10000)
	p.unit_levels["silicon"] = 2
	var s2 := LobbyModel.unit_stats(p, meta, defs, "silicon")
	assert_eq(s2["damage"], s1["next_damage"])
	assert_eq(s2["next_damage"], u.damage * 13000 / 10000, "3레벨은 +10% 한 번 더 + 구간 보너스 +10%")
	p.unit_levels["silicon"] = 15
	assert_eq(LobbyModel.unit_stats(p, meta, defs, "silicon")["next_damage"], 0, "최대 레벨")


func test_upgrade_button_states() -> void:
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "silicon")["state"], LobbyModel.NO_CARDS)
	p.cards["silicon"] = 2
	p.gold = 99
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "silicon")["state"], LobbyModel.NO_GOLD)
	p.gold = 100
	var b := LobbyModel.upgrade_button(p, meta, defs, "silicon")
	assert_eq(b["state"], LobbyModel.READY)
	assert_eq(b["cost"], {"gold": 100, "cards": 2, "cores": 0})
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "server")["state"], LobbyModel.NO_CORES)
	p.unit_levels["silicon"] = 15
	assert_eq(LobbyModel.upgrade_button(p, meta, defs, "silicon")["state"], LobbyModel.MAX)


func test_facility_button_states() -> void:
	p.parts = 0
	assert_eq(LobbyModel.facility_button(p, meta, "cleanroom_filter")["state"], LobbyModel.NO_PARTS)
	p.parts = 5
	p.gold = 199
	assert_eq(LobbyModel.facility_button(p, meta, "cleanroom_filter")["state"], LobbyModel.NO_GOLD)
	p.gold = 200
	var b := LobbyModel.facility_button(p, meta, "cleanroom_filter")
	assert_eq(b["state"], LobbyModel.ACQUIRE)
	assert_eq(b["cost"], {"parts": 5, "gold": 200})
	p.facility_levels["cleanroom_filter"] = 1
	p.parts = 99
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
	assert_eq(LobbyModel.ad_left(p, meta, "double_reward", "d1"), -1)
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


func test_counter_limit() -> void:
	assert_eq(LobbyModel.counter_limit(p, meta, defs), 100)
	p.facility_levels["cleanroom_filter"] = 12
	assert_eq(LobbyModel.counter_limit(p, meta, defs), 112)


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
