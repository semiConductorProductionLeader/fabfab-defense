extends GutTest
## 구현사항 217 §6: 경제 시뮬레이션 (게임 규칙 함수로 가짜 프로필을 N일 돌린다)

var meta: MetaDefs
var defs: Defs


func before_all() -> void:
	meta = MetaDefs.load_default()
	defs = DefsLoader.build(DataFiles.load_raw())


func _run(opts: Dictionary) -> Array:
	var o := EconSim.defaults()
	o.merge(opts, true)
	return EconSim.run(meta, defs, o)


func test_report_days_and_counts() -> void:
	var rows := _run({"days": 30, "matches": 10, "win_bp": 2000})
	assert_eq(rows.map(func(r: Dictionary) -> int: return r["day"]), [1, 7, 14, 30])
	var last: Dictionary = rows[-1]
	assert_eq(last["matches"], 300)
	assert_eq(last["wins"], 60, "승률대로 고르게")
	assert_gt(last["cards_total"], 0)
	assert_gt(last["gold_total"], 0)
	assert_gt(last["deck_min"], 1, "강화한다")
	assert_true(last["deck_min"] <= last["deck_avg"] and last["deck_avg"] <= last["deck_max"])
	assert_gt(last["pass_tier"], 0)
	for k in ["gold", "diamonds", "cores", "legend"]:
		assert_true(last.has(k), k)


func test_attendance_adds_diamonds() -> void:
	var on: Dictionary = _run({"days": 7, "attendance": true})[-1]
	var off: Dictionary = _run({"days": 7, "attendance": false})[-1]
	assert_eq(on["diamonds"] - off["diamonds"], 30, "한 바퀴 다이아 10 + 20 (다이아는 쓰지 않는다)")
	assert_eq(on["attendance"], 7)
	assert_eq(off["attendance"], 0)


func test_deterministic() -> void:
	assert_eq(_run({"days": 14}), _run({"days": 14}))


func test_premium_pass_gives_more() -> void:
	var free: Dictionary = _run({"days": 30, "premium": false})[-1]
	var paid: Dictionary = _run({"days": 30, "premium": true})[-1]
	assert_gt(paid["diamonds"], free["diamonds"])


## 219 §5: 하루 10판은 30단계 뒤 보너스 상자를 받는다 (카드·골드가 는다, 다이아·코어는 그대로)
func test_pass_bonus_counted() -> void:
	var on: Dictionary = _run({"days": 30, "matches": 10})[-1]
	var off: Dictionary = _run({"days": 30, "matches": 10, "pass_bonus": false})[-1]
	assert_gt(on["pass_bonus"], 0)
	assert_eq(off["pass_bonus"], 0)
	assert_gt(on["cards_total"], off["cards_total"])
	assert_eq(on["diamonds"], off["diamonds"], "보너스에 다이아 없음")
