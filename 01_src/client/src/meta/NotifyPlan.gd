class_name NotifyPlan
## 로컬 알림 계획 (구현사항 343 §2-2): 앱이 뒤로 갈 때 예약할 알림 목록. 순수 함수 — 시각·글만 정하고 예약은 NotifyService가.
## 시각은 기기 로컬(유닉스 초 + 시간대 오프셋)로 정하고, 돌려주는 at은 절대 시각(유닉스 초)이다 (§2-3).
## 보내는 시각은 08:00~21:00뿐, 하루에 하나까지 (웨이퍼는 나간 그날만, 19:00 알림은 날짜가 모두 다르다).

const DAY := 86400
## 19:00 알림의 시각 (로컬, 하루 시작부터 초)
const EVENING := 19 * 3600
## 보내도 되는 때 (로컬, 하루 시작부터 초) — 08:00~21:00 (§6)
const QUIET_END := 8 * 3600
const QUIET_START := 21 * 3600
## 웨이퍼 알림은 차는 때가 지금 + 이만큼 뒤일 때만 (곧 차면 앱에 있는 동안이라 보낼 까닭이 없다)
const WAFER_MIN_LEAD := 3600
## 최고 돌파가 이만큼 이상이면 id 3에 기록 글
const BEST_MIN_WAVE := 5
## id → 며칠 뒤 19:00 (id 1은 웨이퍼)
const EVENING_DAYS := {2: 1, 3: 2, 4: 4, 5: 7}


## now: 유닉스 초, offset_sec: 기기 시간대 (UTC보다 빠르면 +, KST +32400)
## wafers·wafer_max·wafer_next(다음 하나까지 초, 가득이면 0)·wafer_regen(하나 차는 초)
## daily: 오늘의 도전이 열린 계정인가 (MetaContext.daily_unlocked), best_wave: 최고 돌파 웨이브 (profile.milestone_wave, 없으면 0)
## → [{id, at, title, body, key}] (key = 글 키 — 시험용). 글은 tr()을 거친 문자열 (예약 때 언어)
static func make(now: int, offset_sec: int, wafers: int, wafer_max: int, wafer_next: int, wafer_regen: int,
		daily: bool, best_wave: int) -> Array:
	var out: Array = []
	var full_at := wafer_full_at(now, wafers, wafer_max, wafer_next, wafer_regen)
	if full_at > 0 and full_at - now >= WAFER_MIN_LEAD and local_day(full_at, offset_sec) == local_day(now, offset_sec) \
			and _sendable(local_time(full_at, offset_sec)):
		out.append(_item(1, full_at, "NOTIFY_WAFERS"))
	var invite := "NOTIFY_DAILY" if daily else "NOTIFY_DEFEND"
	for id: int in EVENING_DAYS:
		var key := invite
		var n := 0
		match id:
			3:
				if best_wave >= BEST_MIN_WAVE:
					key = "NOTIFY_BEST"
					n = best_wave
				else:
					key = "NOTIFY_DEFEND"
			4:
				key = "NOTIFY_BUDDIES"
		out.append(_item(id, evening_at(now, offset_sec, EVENING_DAYS[id]), key, n))
	return out


## 웨이퍼가 가득 차는 유닉스 초. 이미 가득이면 0
static func wafer_full_at(now: int, wafers: int, wafer_max: int, wafer_next: int, wafer_regen: int) -> int:
	if wafers >= wafer_max or wafer_next <= 0:
		return 0
	return now + wafer_next + (wafer_max - wafers - 1) * wafer_regen


## 오늘부터 days일 뒤 19:00 (로컬)의 유닉스 초
static func evening_at(now: int, offset_sec: int, days: int) -> int:
	return (local_day(now, offset_sec) + days) * DAY + EVENING - offset_sec


## 로컬 날짜 번호 (1970-01-01부터 날 수)
static func local_day(t: int, offset_sec: int) -> int:
	return floori(float(t + offset_sec) / DAY)


## 로컬 하루 시작부터 초 (0~86399)
static func local_time(t: int, offset_sec: int) -> int:
	return posmod(t + offset_sec, DAY)


static func _sendable(local_sec: int) -> bool:
	return local_sec >= QUIET_END and local_sec <= QUIET_START


static func _item(id: int, at: int, key: String, n := 0) -> Dictionary:
	var body := TranslationServer.translate(key)
	if key == "NOTIFY_BEST" and body.contains("%d"):
		body = body % n
	return {"id": id, "at": at, "title": TranslationServer.translate("NOTIFY_TITLE"), "body": body, "key": key}
