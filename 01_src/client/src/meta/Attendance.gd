class_name Attendance
## 일일 출석체크 (217 §2~§4). 7일 한 바퀴, 하루 빠져도 끊기지 않는다. 서버 MetaRules.claimAttendance와 같은 규칙


static func cycle(meta: MetaDefs) -> Array:
	return meta.raw["attendance"]["cycle"]


## 오늘 받을 칸 (0부터). attendance_count % 7
static func today_index(p: Profile) -> int:
	return posmod(p.attendance_count, 7)


static func can_claim(p: Profile, day: String) -> bool:
	return p.attendance_day != day


## 받을 수 있으면 칸 항목을 지급하고 받은 것을 돌려준다. 받을 수 없으면 빈 배열
static func claim(p: Profile, meta: MetaDefs, defs: Defs, day: String, rng: RandomNumberGenerator) -> Array:
	if not can_claim(p, day):
		return []
	var c := cycle(meta)
	var it: Dictionary = c[today_index(p) % c.size()]
	p.attendance_day = day
	p.attendance_count = maxi(p.attendance_count, 0) + 1
	return BoxOpener.grant_item(p, meta, defs, it, rng)


## 창에 보일 상태 (217 §5): today = 금 테두리 칸, claimed = 앞에서부터 받은 칸 수. 오늘 받았으면 받은 칸이 오늘 칸
static func view(p: Profile, day: String) -> Dictionary:
	if can_claim(p, day):
		var t := today_index(p)
		return {"today": t, "claimed": t}
	var last := posmod(p.attendance_count - 1, 7)
	return {"today": last, "claimed": last + 1}
