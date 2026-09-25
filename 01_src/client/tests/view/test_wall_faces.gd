extends GutTest
## 구현사항 79 §3: 벽 기계 얼굴 표정은 시간만으로 정해진다


func _exprs_over(i: int, seconds: float, step: float) -> Dictionary:
	var seen := {}
	var t := 0.0
	while t < seconds:
		var e: int = WallFaces.expr_at(i, t)
		seen[e] = seen.get(e, 0) + 1
		t += step
	return seen


func test_all_expressions_appear() -> void:
	var seen := {}
	for i in 12:
		var s := _exprs_over(i, 60.0, 0.05)
		for e: int in s:
			seen[e] = true
	for e in WallFaces.EXPRS:
		assert_true(seen.has(e), "표정 %d" % e)


func test_normal_face_most_of_the_time() -> void:
	# 대부분은 기본 표정 (정신없지 않게)
	var s := _exprs_over(3, 70.0, 0.05)
	var total := 0
	for e: int in s:
		total += s[e]
	assert_gt(float(s.get(WallFaces.NORMAL, 0)) / total, 0.6)


func test_machines_are_offset() -> void:
	# 같은 시각에 모든 기계가 같은 표정은 아니다 (웃음 시간대에)
	var found := false
	var t := 0.0
	while t < 14.0 and not found:
		var e0 := WallFaces.expr_at(0, t)
		for i in range(1, 12):
			if WallFaces.expr_at(i, t) != e0:
				found = true
		t += 0.1
	assert_true(found)
	# 웃음·놀람이 한 시각에 절반 넘게 겹치지 않는다
	t = 0.0
	var worst := 0
	while t < 240.0:
		var mood := 0
		for i in 12:
			if WallFaces.expr_at(i, t) >= WallFaces.HAPPY:
				mood += 1
		worst = maxi(worst, mood)
		t += 0.05
	assert_lte(worst, 3, "한 시각에 기분 표정 3대 이하")


func test_blink_is_short() -> void:
	# 깜빡임은 BLINK_TIME 만큼만 이어진다
	var run := 0
	var longest := 0
	var t := 0.0
	while t < 30.0:
		if WallFaces.expr_at(5, t) == WallFaces.BLINK:
			run += 1
			longest = maxi(longest, run)
		else:
			run = 0
		t += 0.01
	assert_gt(longest, 0)
	assert_lte(longest * 0.01, WallFaces.BLINK_TIME + 0.02)


func test_deterministic() -> void:
	for i in 12:
		assert_eq(WallFaces.expr_at(i, 12.34), WallFaces.expr_at(i, 12.34))


func test_load_reads_meta() -> void:
	var d := WallFaces.load_art()
	assert_false(d.is_empty())
	if d.is_empty():
		return
	assert_eq(d["cell"], Vector2(10, 7))
	assert_eq((d["faces"] as Array).size(), 12)
	assert_true(d["sheet"] is Texture2D)


## 7w 리뷰 I-2: 줄 전체가 정신없지 않게 — 표정이 바뀌는 횟수가 초당 6번 이하 (기계 12대 합)
func test_changes_are_calm() -> void:
	var changes := 0
	var seconds := 240.0
	for i in 12:
		var prev := WallFaces.expr_at(i, 0.0)
		var t := 0.02
		while t < seconds:
			var e := WallFaces.expr_at(i, t)
			if e != prev:
				changes += 1
			prev = e
			t += 0.02
	assert_lte(changes / seconds, 6.0)


## 7w 리뷰 I-2: 기분 표정 차례가 줄을 따라 고른 물결이 아니다 — 시작 칸이 서로 다르고 이웃 기계끼리 차례가 붙지 않는다.
## 깜빡임은 기계마다 주기가 다르다
func test_machines_have_own_rhythm() -> void:
	var slots := {}
	for i in 12:
		slots[WallFaces.mood_slot(i)] = true
		var d := absi(WallFaces.mood_slot(i) - WallFaces.mood_slot((i + 1) % 12))
		assert_gte(mini(d, 12 - d), 2, "이웃 %d·%d" % [i, (i + 1) % 12])
	assert_eq(slots.size(), 12)
	var blinks := {}
	for i in 12:
		blinks[WallFaces.blink_period(i)] = true
	assert_gte(blinks.size(), 8)
