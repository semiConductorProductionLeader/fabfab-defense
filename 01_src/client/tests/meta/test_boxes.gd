extends GutTest
## 구현사항 13 §7: 상자

var meta: MetaDefs
var defs: Defs
var p: Profile


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = TestSim.defs()


func before_each() -> void:
	p = Profile.new_from(meta)


func _rng(s: int = 1) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func _total(kind: String) -> int:
	match kind:
		"gold": return p.gold
		"diamonds": return p.diamonds
		"cores": return p.cores
	var n := 0
	for k in p.cards:
		n += p.cards[k]
	return n


func test_open_charges_diamonds() -> void:
	p.diamonds = 100
	var got := BoxOpener.open(p, meta, defs, "normal", _rng())
	assert_eq(got.size(), 4, "골드 확정 1 + 뽑기 3")
	assert_eq(p.diamonds, 40)


func test_not_enough_diamonds_changes_nothing() -> void:
	p.diamonds = 59
	var before := p.to_dict()
	assert_eq(BoxOpener.open(p, meta, defs, "normal", _rng()), [])
	assert_eq(p.to_dict(), before)
	assert_eq(BoxOpener.open(p, meta, defs, "no_such", _rng()), [])


func test_guaranteed_items_and_roll_count() -> void:
	p.diamonds = 480
	var got := BoxOpener.open(p, meta, defs, "legendary", _rng(3))
	assert_eq(got.size(), 10, "확정 4 (골드·전설 카드·코어·유니크 카드, 293 §4) + 뽑기 6")
	assert_eq(got[0], {"kind": "gold", "amount": 3500})
	assert_eq((defs.unit_by_id[got[1]["unit_id"]] as UnitDef).grade, SimConst.Grade.LEGENDARY, "전설 카드 확정")
	assert_eq(got[1]["amount"], 5)
	assert_eq(got[2], {"kind": "cores", "amount": 1})
	assert_eq(got[3]["kind"], "cards")
	assert_eq((defs.unit_by_id[got[3]["unit_id"]] as UnitDef).grade, 3, "유니크 카드 확정")
	assert_gte(p.cores, 1)


func test_results_added_to_profile() -> void:
	p.diamonds = 180
	var gold0 := p.gold
	var got := BoxOpener.open(p, meta, defs, "rare", _rng(9))
	var sums := {"gold": 0, "cards": 0, "relic_shards": 0, "cores": 0}
	for g in got:
		sums[g["kind"]] += g["amount"]
	assert_eq(p.gold - gold0, sums["gold"])
	assert_eq(_total("cards"), sums["cards"])
	var shards := 0
	for k in p.facility_shards:
		shards += p.facility_shards[k]
	assert_eq(shards, sums["relic_shards"])
	assert_eq(p.cores, sums["cores"])


func test_same_seed_same_result() -> void:
	p.diamonds = 1000
	var a := BoxOpener.open(p, meta, defs, "rare", _rng(42))
	var b := BoxOpener.open(p, meta, defs, "rare", _rng(42))
	assert_eq(a, b)


func test_distribution_close_to_table() -> void:
	var counts := {"gold": 0, "cores": 0, 0: 0, 1: 0, 2: 0, 3: 0, 4: 0}
	var r := _rng(7)
	var n := 20000
	for i in n:
		var it: Dictionary = BoxOpener.roll_item(meta.box("normal"), r)
		if it["kind"] == "gold" or it["kind"] == "cores":
			counts[it["kind"]] += 1
		else:
			counts[it["grade"]] += 1
	assert_eq(counts["gold"], 0, "골드는 뽑기가 아니라 확정")
	assert_almost_eq(counts[0] * 100.0 / n, 60.0, 1.5)
	assert_almost_eq(counts[1] * 100.0 / n, 27.0, 1.5)
	assert_almost_eq(counts[2] * 100.0 / n, 7.0, 1.5)
	assert_almost_eq(counts[3] * 100.0 / n, 1.0, 1.0)
	assert_eq(counts["cores"], 0, "293 §4: 뽑기 표의 코어 자리는 전설 카드")
	assert_almost_eq(counts[4] * 100.0 / n, 5.0, 1.5, "293 §4: 광고 상자(일반)에서 전설 카드 5%")


func test_cards_are_of_grade() -> void:
	var r := _rng(5)
	for i in 50:
		var got := BoxOpener.grant_item(p, meta, defs, {"kind": "cards", "grade": 3, "count": 1}, r)
		assert_eq((defs.unit_by_id[got[0]["unit_id"]] as UnitDef).grade, 3)


func test_probability_rows_text() -> void:
	var rows := BoxOpener.probability_rows(meta, "normal")
	assert_eq(rows.size(), 6, "골드 확정 + 뽑기 표 5줄")
	assert_eq(rows[0]["item"], {"kind": "gold", "min": 200, "max": 200})
	assert_eq(rows[0]["guaranteed"], true)
	assert_eq(rows[0]["percent_text"], "100.00%")
	assert_eq(rows[1]["percent_text"], "60.00%")
	assert_eq(rows[3]["percent_text"], "7.00%")
	assert_eq(rows[3]["item"], {"kind": "cards", "grade": 2, "count": 1})
	assert_eq(rows[4]["item"], {"kind": "cards", "grade": 3, "count": 1})
	assert_eq(rows[4]["percent_text"], "1.00%")
	assert_eq(rows[5]["item"], {"kind": "cards", "grade": 4, "count": 2}, "293 §4")
	assert_eq(rows[5]["percent_text"], "5.00%")
	var leg := BoxOpener.probability_rows(meta, "legendary")
	assert_eq(leg[0]["guaranteed"], true)
	assert_eq(leg[0]["percent_text"], "100.00%")
	assert_eq(BoxOpener.percent_text(1), "0.01%")
	assert_eq(BoxOpener.percent_text(3333), "33.33%")


func test_free_open_does_not_charge() -> void:
	p.diamonds = 0
	var got := BoxOpener.open(p, meta, defs, "normal", _rng(), false)
	assert_eq(got.size(), 4)
	assert_eq(p.diamonds, 0)


func test_box_item_opens_nested_box() -> void:
	var got := BoxOpener.grant_item(p, meta, defs, {"kind": "box", "id": "normal"}, _rng())
	assert_eq(got.size(), 4, "상자 항목은 공짜로 열어 내용물을 돌려준다")


# ── 10개 열기 (구현사항 23 §2) ───────────────────────────────

func test_open_many_charges_ten_times() -> void:
	p.diamonds = 700
	var got := BoxOpener.open_many(p, meta, defs, "normal", _rng(), 10)
	assert_eq(got.size(), 40, "(골드 확정 1 + 뽑기 3) × 10")
	assert_eq(p.diamonds, 100)


func test_open_many_not_enough_changes_nothing() -> void:
	p.diamonds = 599
	var before := p.to_dict()
	assert_eq(BoxOpener.open_many(p, meta, defs, "normal", _rng(), 10), [])
	assert_eq(p.to_dict(), before, "일부만 열지 않는다")
	p.diamonds = 600
	assert_eq(BoxOpener.open_many(p, meta, defs, "normal", _rng(), 10).size(), 40, "딱 맞으면 열린다")
	assert_eq(p.diamonds, 0)


func test_open_many_equals_ten_opens() -> void:
	p.diamonds = 4800
	var q := Profile.new_from(meta)
	q.diamonds = 4800
	var a := BoxOpener.open_many(p, meta, defs, "legendary", _rng(5), 10)
	var r := _rng(5)
	var b := []
	for i in 10:
		b.append_array(BoxOpener.open(q, meta, defs, "legendary", r))
	assert_eq(a, b)
	assert_eq(p.to_dict(), q.to_dict())


func test_merge_sums_same_items() -> void:
	var items := [
		{"kind": "gold", "amount": 100},
		{"kind": "cards", "amount": 3, "unit_id": "silicon"},
		{"kind": "gold", "amount": 250},
		{"kind": "cards", "amount": 2, "unit_id": "copper"},
		{"kind": "cards", "amount": 3, "unit_id": "silicon"},
	]
	items.append({"kind": "cards", "amount": 1, "unit_id": "cpu"})
	items.append({"kind": "relic_shards", "amount": 4, "facility_id": "gold_wire"})
	items.append({"kind": "relic_shards", "amount": 2, "facility_id": "probe_card"})
	items.append({"kind": "relic_shards", "amount": 3, "facility_id": "gold_wire"})
	assert_eq(BoxOpener.merge(items, defs), [
		{"kind": "gold", "amount": 350},
		{"kind": "cards", "amount": 1, "unit_id": "cpu"},
		{"kind": "cards", "amount": 6, "unit_id": "silicon"},
		{"kind": "cards", "amount": 2, "unit_id": "copper"},
		{"kind": "relic_shards", "amount": 7, "facility_id": "gold_wire"},
		{"kind": "relic_shards", "amount": 2, "facility_id": "probe_card"},
	], "재화 먼저, 카드는 높은 등급 먼저, 유물 조각은 카드 다음")
	assert_eq(items[0]["amount"], 100, "원본은 그대로")


## 149 §5: 유물 조각 항목 = 유물 하나를 고르게 + min~max
func test_grant_relic_shards() -> void:
	var ids: Array = meta.raw["facilities"].map(func(f: Dictionary) -> String: return f["id"])
	var seen := {}
	for i in 40:
		var got := BoxOpener.grant_item(p, meta, defs, {"kind": "relic_shards", "min": 3, "max": 6}, _rng(i))
		assert_eq(got.size(), 1)
		assert_eq(got[0]["kind"], "relic_shards")
		assert_has(ids, got[0]["facility_id"])
		assert_between(got[0]["amount"], 3, 6)
		seen[got[0]["facility_id"]] = true
	assert_eq(seen.size(), ids.size())


## 옛 부품 항목은 데이터 어디에도 없다 (149 §5)
func test_no_parts_items_left() -> void:
	var text := JSON.stringify(meta.raw)
	assert_false(text.contains("\"parts"), "parts 항목·필드 없음")


## 리뷰 I-2: 정의에 facility_id가 있으면 그 유물로 정해진다 (결제·패스 보상)
func test_grant_fixed_relic() -> void:
	for i in 10:
		var got := BoxOpener.grant_item(p, meta, defs, {"kind": "relic_shards", "min": 5, "max": 5, "facility_id": "probe_card"}, _rng(i))
		assert_eq(got, [{"kind": "relic_shards", "amount": 5, "facility_id": "probe_card"}])
	assert_eq(p.shard_count("probe_card"), 50)


## 149 리뷰 I-2 → 175 §2: 패스에는 부품이 없고, 결제 상품의 부품은 정한 설비이거나 무작위(배너에 확률 공개, 로비 테스트)
func test_paid_and_pass_relic_items_are_fixed() -> void:
	var ids: Array = meta.raw["facilities"].map(func(f: Dictionary) -> String: return f["id"])
	var items := []
	for pr in meta.raw["products"]:
		items.append_array(pr.get("grants", []))
	for k in meta.raw["pass"]:
		var v: Variant = meta.raw["pass"][k]
		if v is Array:
			items.append_array(v)
		elif v is Dictionary:
			items.append_array(v.values())
	for it in items:
		if it is Dictionary and it.get("kind") == "relic_shards":
			assert_true(not it.has("facility_id") or ids.has(it["facility_id"]), str(it))
	for k in meta.raw["pass"]:
		var v: Variant = meta.raw["pass"][k]
		for it in (v if v is Array else (v.values() if v is Dictionary else [])):
			if not it is Dictionary:
				continue  # value_diamonds 같은 숫자 표 (185 §5)
			# 최종 묶음(185 §3-2)은 안까지 본다
			for sub in (it["items"] if it.get("kind") == "bundle" else [it]):
				assert_ne(sub.get("kind"), "relic_shards", "175 §1: 패스에는 부품이 없다")


## 2026-10-01 (13 §7 바뀜): 상자마다 골드는 확정, 커먼~유니크가 다 나온다 (293 §4: 전설 카드도)
func test_every_box_has_all_card_grades_and_fixed_gold() -> void:
	for b in meta.raw["boxes"]:
		var grades := {}
		for row in b["table"]:
			assert_ne(row["item"]["kind"], "gold", "%s: 골드는 표가 아니라 확정" % b["id"])
			if row["item"]["kind"] == "cards":
				grades[int(row["item"]["grade"])] = true
		assert_eq(grades.keys().size(), 5, "%s: 커먼~전설 모두" % b["id"])
		var has_gold := false
		for g in b["guaranteed"]:
			has_gold = has_gold or g["kind"] == "gold"
		assert_true(has_gold, "%s: 골드 확정" % b["id"])


## 173 §1: 설비 부품은 설비 뽑기로. 상자에는 부품이 없고, 각 상자 확률 합은 10000
func test_boxes_have_no_facility_parts() -> void:
	for b in meta.raw["boxes"]:
		var bp := 0
		for row in b["table"]:
			assert_ne(row["item"]["kind"], "relic_shards", b["id"])
			bp += int(row["bp"])
		for g in b["guaranteed"]:
			assert_ne(g["kind"], "relic_shards", b["id"])
		assert_eq(bp, 10000, b["id"])
	var rare := BoxOpener.probability_rows(meta, "rare")
	var texts := []
	for r in rare:
		texts.append(r["percent_text"])
	assert_eq(texts, ["100.00%", "35.00%", "30.00%", "20.00%", "10.00%", "5.00%"])
	var leg := BoxOpener.probability_rows(meta, "legendary")
	assert_eq(leg.size(), 9, "확정 4 + 뽑기 표 5줄 (293 §4)")
	assert_eq(leg[4]["percent_text"], "27.00%")
	assert_eq(leg[8]["percent_text"], "7.00%")



## 189 §4-4: 합치기 — amount 없는 이모트는 따로 두고, 다이아는 합친다
func test_merge_keeps_emotes_apart() -> void:
	var got := BoxOpener.merge([{"kind": "emote", "id": "cheer"}, {"kind": "diamonds", "amount": 150},
			{"kind": "emote", "id": "crown"}, {"kind": "diamonds", "amount": 200}], defs)
	assert_has(got, {"kind": "emote", "id": "cheer"})
	assert_has(got, {"kind": "emote", "id": "crown"})
	assert_has(got, {"kind": "diamonds", "amount": 350})
	assert_eq(got.size(), 3)
