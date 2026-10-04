extends GutTest
## 구현사항 295 §4: 운영자 진행 프리셋 — econ_audit --dump 값과 서버 admin/presets.json이 같은가 (데이터가 바뀌면 다시 만들라고 알림)

const Gen := preload("res://tools/gen_admin_presets.gd")
const EconAudit := preload("res://tools/econ_audit.gd")


func test_committed_presets_match_econ_audit() -> void:
	var doc: Dictionary = Gen.build()
	assert_true(Gen.same_as_file(doc, ProjectSettings.globalize_path(Gen.OUT)),
			"presets.json이 지금 데이터와 다르다 — Godot --headless --path . -s tools/gen_admin_presets.gd 로 다시 만든다")


func test_preset_names_and_shape() -> void:
	var doc: Dictionary = Gen.build()
	var names: Array = (doc["presets"] as Array).map(func(p: Dictionary) -> String: return p["name"])
	assert_eq(names, ["f2p_d7", "f2p_d30", "f2p_d60", "f2p_d120", "payer_d30", "payer_d90"])
	for p: Dictionary in doc["presets"]:
		for k in ["gold", "diamonds", "cores", "unit_levels", "cards", "facility_levels", "facility_shards", "attendance_count",
				"pass_premium", "summary"]:
			assert_true(p.has(k), "%s.%s" % [p["name"], k])
		for id in p["unit_levels"]:
			assert_between(int(p["unit_levels"][id]), 2, 20, id)
	var payer: Dictionary = doc["presets"][4]
	assert_true(payer["pass_premium"], "과금 유형은 패스 프리미엄")
	assert_false(doc["presets"][0]["pass_premium"])


func test_dump_grows_with_days() -> void:
	var meta := MetaDefs.load_default()
	var defs := DefsLoader.build(DataFiles.load_raw())
	var o := {"days": 30, "matches": 3, "coop": true, "ads": true, "starter": false, "premium": false, "ad_free": false,
			"dia": "core", "shop_gold": false, "seed": 1, "outcome": "294", "every": [], "focus": "", "buy": [], "dump": [7, 30]}
	var res: Dictionary = EconAudit.run(meta, defs, o)
	var d7: Dictionary = res["dumps"]["7"]
	var d30: Dictionary = res["dumps"]["30"]
	assert_gt(d30["summary"]["grade_avg"][0], d7["summary"]["grade_avg"][0], "30일이 7일보다 강하다")
	assert_eq(d7["attendance_count"], 7)
	assert_false(res["dumps"].has("8"), "고른 날만")
