extends GutTest
## 구현사항 217 §2~§4: 일일 출석체크 (7일 순환, 빠져도 이어짐)

var meta: MetaDefs
var defs: Defs
var p: Profile
var rng: RandomNumberGenerator


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = DefsLoader.build(DataFiles.load_raw())


func before_each() -> void:
	p = Profile.new_from(meta)
	rng = RandomNumberGenerator.new()
	rng.seed = 4


func test_cycle_is_seven_days_without_legend_cards() -> void:
	var c := Attendance.cycle(meta)
	assert_eq(c.size(), 7)
	assert_eq(c[6]["kind"], "bundle", "7일째 코어 + 상자")
	for it in c:
		if it["kind"] == "cards":
			assert_true(it["grade"] < 4)


func test_claim_once_a_day_and_grants() -> void:
	assert_true(Attendance.can_claim(p, "2026-09-27"))
	assert_eq(Attendance.today_index(p), 0)
	var g0 := p.gold
	var items := Attendance.claim(p, meta, defs, "2026-09-27", rng)
	assert_eq(items, [{"kind": "gold", "amount": 500}])
	assert_eq(p.gold, g0 + 500)
	assert_eq(p.attendance_day, "2026-09-27")
	assert_eq(p.attendance_count, 1)
	assert_false(Attendance.can_claim(p, "2026-09-27"))
	assert_eq(Attendance.claim(p, meta, defs, "2026-09-27", rng), [], "같은 날 두 번째")
	assert_eq(p.attendance_count, 1)


func test_missed_days_do_not_skip_and_wraps() -> void:
	Attendance.claim(p, meta, defs, "2026-09-01", rng)
	var d0 := p.diamonds
	# 사흘을 빠져도 다음 칸(2일째 다이아 10)
	assert_eq(Attendance.today_index(p), 1)
	assert_eq(Attendance.claim(p, meta, defs, "2026-09-05", rng), [{"kind": "diamonds", "amount": 10}])
	assert_eq(p.diamonds, d0 + 10)
	for d in ["06", "07", "08", "09"]:
		Attendance.claim(p, meta, defs, "2026-09-" + d, rng)
	assert_eq(Attendance.today_index(p), 6)
	var c0 := p.cores
	var items := Attendance.claim(p, meta, defs, "2026-09-10", rng)
	assert_eq(p.cores, c0 + _cores(items), "코어 2 (+ 상자에서 나온 코어)")
	# 293 §4: 7일째 = 전설 카드 3 + 코어 2 + 일반 상자
	assert_eq((defs.unit_by_id[items[0]["unit_id"]] as UnitDef).grade, SimConst.Grade.LEGENDARY)
	assert_eq(items[0]["amount"], 3)
	assert_eq(items[1], {"kind": "cores", "amount": 2})
	assert_gt(items.size(), 1, "상자 내용")
	assert_eq(Attendance.today_index(p), 0, "7일째 뒤 1일째")
	assert_eq(p.attendance_count, 7)


func _cores(items: Array) -> int:
	var n := 0
	for it in items:
		if it["kind"] == "cores":
			n += it["amount"]
	return n


func test_bad_count_is_safe() -> void:
	p.attendance_count = -3
	assert_between(Attendance.today_index(p), 0, 6)


## 217 §5: 창에 보일 오늘 칸·받은 칸 수 (받은 날은 받은 칸이 오늘 칸)
func test_view() -> void:
	assert_eq(Attendance.view(p, "2026-09-27"), {"today": 0, "claimed": 0})
	Attendance.claim(p, meta, defs, "2026-09-27", rng)
	assert_eq(Attendance.view(p, "2026-09-27"), {"today": 0, "claimed": 1}, "받은 날")
	assert_eq(Attendance.view(p, "2026-09-28"), {"today": 1, "claimed": 1})
	p.attendance_count = 7
	assert_eq(Attendance.view(p, "2026-09-27"), {"today": 6, "claimed": 7}, "7일째를 받은 날은 모두 받음")
	assert_eq(Attendance.view(p, "2026-09-28"), {"today": 0, "claimed": 0}, "다음 날 새 바퀴")
