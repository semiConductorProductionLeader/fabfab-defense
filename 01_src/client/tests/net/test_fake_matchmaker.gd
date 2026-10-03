extends GutTest
## 구현사항 15 §6: 가짜 매칭

var _got := []


func before_each() -> void:
	_got = []


func _mm() -> FakeMatchmaker:
	var m := FakeMatchmaker.new()
	m.matched.connect(func(lp: int) -> void: _got.append(["matched", lp]))
	m.room_created.connect(func(c: String) -> void: _got.append(["room", c]))
	m.failed.connect(func(r: String) -> void: _got.append(["failed", r]))
	return m


func test_random_matches_after_seconds() -> void:
	var m := _mm()
	m.find_random(0)
	m.advance(2.9)
	assert_eq(_got, [])
	m.advance(0.2)
	assert_eq(_got, [["matched", 0]])
	m.advance(10.0)
	assert_eq(_got.size(), 1, "한 번만")


func test_cancel_stops_match() -> void:
	var m := _mm()
	m.find_random(0)
	m.advance(1.0)
	m.cancel()
	m.advance(10.0)
	assert_eq(_got, [])


func test_create_room_code() -> void:
	var m := _mm()
	m.create_room(0)
	assert_eq(_got.size(), 1)
	assert_eq(_got[0][0], "room")
	assert_true(Matchmaker.code_valid(_got[0][1]), _got[0][1])
	m.advance(3.1)
	assert_eq(_got[1], ["matched", 0], "친구가 들어온 흉내")


func test_join_room_valid_and_invalid() -> void:
	var m := _mm()
	m.join_room("ABC12")
	assert_eq(_got, [["failed", "ROOM_NOT_FOUND"]])
	m.advance(5.0)
	assert_eq(_got.size(), 1)
	m.join_room("ABC234")
	m.advance(3.1)
	assert_eq(_got[1], ["matched", 0])


## 구현사항 17 §6: 실패한 코드 입장은 앞선 대기도 없앤다
func test_join_after_join_cancels_previous() -> void:
	var m := _mm()
	m.join_room("ABCDEF")
	m.join_room("bad")
	m.advance(10.0)
	assert_eq(_got, [["failed", "ROOM_NOT_FOUND"]])


## 272 §4-4: 가짜 동료도 그럴듯한 닉네임 (자리 1), 로컬 자리 0은 비움 (App이 프로필로)
func test_fake_match_gives_partner_nickname() -> void:
	var m := _mm()
	m.find_random(0)
	assert_eq(m.names, [])
	m.advance(3.1)
	assert_eq(m.names.size(), 2)
	assert_eq(m.names[0], {})
	assert_true(Nickname.valid(m.partner_name(0)), "동료 닉네임")
