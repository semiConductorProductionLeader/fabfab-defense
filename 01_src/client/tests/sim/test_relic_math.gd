extends GutTest
## 구현사항 151 §2: 유물 효과 값 = ceil(L / every) × per_level, 최대 레벨로 자름


func _f(effect: String, per_level: int, every := 1, max_level := 50) -> Dictionary:
	var f := {"id": "x", "effect": effect, "per_level": per_level, "max_level": max_level}
	if every != 1:
		f["every"] = every
	return f


func test_value_every_one() -> void:
	var f := _f("dmg_bp", 20)
	assert_eq([RelicMath.value(f, 0), RelicMath.value(f, 1), RelicMath.value(f, 50)], [0, 20, 1000])


func test_value_rounds_up() -> void:
	var c := _f("counter", 1, 5)
	assert_eq([RelicMath.value(c, 1), RelicMath.value(c, 5), RelicMath.value(c, 6), RelicMath.value(c, 50)], [1, 1, 2, 10])
	var b := _f("bench", 1, 25)
	assert_eq([RelicMath.value(b, 1), RelicMath.value(b, 25), RelicMath.value(b, 26), RelicMath.value(b, 50)], [1, 1, 2, 2])


func test_value_clamped() -> void:
	var f := _f("dmg_bp", 20)
	assert_eq(RelicMath.value(f, 80), 1000)
	assert_eq(RelicMath.value(f, -3), 0)


func test_total_sums_same_effect() -> void:
	var fs := [
		{"id": "a", "effect": "dmg_bp", "per_level": 20, "max_level": 50},
		{"id": "b", "effect": "dmg_bp", "per_level": 10, "max_level": 50},
		{"id": "c", "effect": "bench", "per_level": 1, "every": 25, "max_level": 50},
	]
	assert_eq(RelicMath.total(fs, {"a": 2, "b": 3, "c": 30}, "dmg_bp"), 70)
	assert_eq(RelicMath.total(fs, {"a": 2, "c": 30}, "bench"), 2)
	assert_eq(RelicMath.total(fs, {}, "dmg_bp"), 0)
	assert_eq(RelicMath.total(fs, {"a": 5}, "no_such"), 0)


func test_data_effects_known() -> void:
	var meta := MetaDefs.load_default()
	for f in meta.raw["facilities"]:
		assert_has(RelicMath.EFFECTS, f["effect"], f["id"])
