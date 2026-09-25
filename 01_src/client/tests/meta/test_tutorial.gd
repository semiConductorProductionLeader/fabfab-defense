extends GutTest
## 구현사항 93 §4: 튜토리얼 보상 (계정당 한 번)

var meta: MetaDefs


func before_all() -> void:
	meta = MetaDefs.load_default()


func test_grant_once() -> void:
	var p := Profile.new_from(meta)
	var g := p.gold
	var d := p.diamonds
	var items := Tutorial.grant(p, meta, TestSim.defs(), RandomNumberGenerator.new())
	assert_eq(items, [{"kind": "gold", "amount": 1000}, {"kind": "diamonds", "amount": 50}])
	assert_eq([p.gold, p.diamonds], [g + 1000, d + 50])
	assert_true(p.tutorial_rewarded)
	assert_eq(Tutorial.grant(p, meta, TestSim.defs(), RandomNumberGenerator.new()), [], "두 번째는 없음")
	assert_eq(p.gold, g + 1000)


func test_profile_round_trip() -> void:
	var p := Profile.new_from(meta)
	assert_false(p.tutorial_rewarded)
	p.tutorial_rewarded = true
	var q := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())), meta)
	assert_true(q.tutorial_rewarded)
	assert_false(Profile.from_dict({"version": 1}, meta).tutorial_rewarded)
	assert_false(Profile.from_dict({"tutorial_rewarded": "yes"}, meta).tutorial_rewarded)
