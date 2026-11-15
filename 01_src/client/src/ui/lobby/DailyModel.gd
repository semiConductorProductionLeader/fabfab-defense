class_name DailyModel
extends RefCounted
## 오늘의 도전 화면 글자·줄 (구현사항 340 §6). 노드 없는 계산만 — 전투 탭 버튼·오늘의 도전 창·판 화면·결과 창이 같이 쓴다.
## info = MetaContext.daily (daily_info 답, 342 §3-1)

## 수정자 아이콘 (32px UI 그림, 340 §2 표). 모르는 id는 경고 그림
const MOD_ICONS := {
	"rich_start": "coin", "cheap_slots": "slot", "fat_bounty": "sword", "lucky_slots": "tab_units",
	"tough_enemies": "enemy", "pricey_slots": "slot", "thin_bounty": "sword", "short_fuse": "clock",
	"tight_counter": "warning", "fast_waves": "fast",
}
## 트로피 (패스 최종 보상 그림 — 보라 보석 트로피, 185 §7) · 이긴 줄 왕관 (패스 프리미엄 왕관)
const TROPHY := "pass_final"
const CROWN := "pass_crown"
## 순위표 위 50줄 (340 §5)
const TOP := 50
## 1~3위 메달 색 (금·은·동)
const MEDALS: Array[Color] = [Color("ffc93c"), Color("c3ccd8"), Color("d9894a")]


static func _t(key: String) -> String:
	return String(TranslationServer.translate(key))


static func is_good(id: String) -> bool:
	return DailyRules.GOOD.has(id)


static func mod_icon(id: String) -> String:
	return MOD_ICONS.get(id, "warning")


## 수정자 이름 (DAILY_MOD_<ID>). 모르는 id는 id 그대로 — 새 수정자가 앱보다 먼저 나간 경우
static func mod_name(id: String) -> String:
	var k := "DAILY_MOD_" + id.to_upper()
	var t := _t(k)
	return id if t == k else t


static func mod_desc(id: String) -> String:
	var k := "DAILY_MOD_" + id.to_upper() + "_DESC"
	var t := _t(k)
	return "" if t == k else t


## [좋은 id, 나쁜 id] 차례로 (서버가 그렇게 주지만 섞여 와도 좋은 것 먼저)
static func ordered(mods: Array) -> Array:
	var good := mods.filter(func(m: Variant) -> bool: return is_good(str(m)))
	var bad := mods.filter(func(m: Variant) -> bool: return not is_good(str(m)))
	return (good + bad).map(func(m: Variant) -> String: return str(m))


## 결과 창 줄: "오늘의 규칙: 좋은, 나쁜"
static func rules_line(mods: Array) -> String:
	var o := ordered(mods)
	return _t("DAILY_RULES_LINE").format({"good": mod_name(o[0]) if o.size() > 0 else "-",
		"bad": mod_name(o[1]) if o.size() > 1 else "-"})


## 전투 탭 버튼 오른쪽 작은 글자 (340 §6): 오늘 기록 "27웨이브 · 12위" → 확인 중 → 무료 1회 → 없음
static func status_text(info: Dictionary, free: bool) -> String:
	var me: Variant = info.get("me")
	if me is Dictionary:
		return _t("DAILY_STATUS").format({"w": int(me.get("wave", 0)), "r": int(me.get("rank", 0))})
	if info.get("pending") == true:
		return _t("DAILY_STATUS_PENDING")
	if free:
		return _t("DAILY_FREE_RUN")
	return ""


## 창의 내 기록 줄: 기록 → (없고) 확인 중 → 없음
static func me_text(info: Dictionary) -> String:
	var me: Variant = info.get("me")
	if me is Dictionary:
		return _t("DAILY_ME").format({"w": int(me.get("wave", 0)), "r": int(me.get("rank", 0)),
			"p": maxi(int(info.get("players", 0)), int(me.get("rank", 0)))})
	if info.get("pending") == true:
		return _t("DAILY_PENDING")
	return _t("DAILY_ME_NONE")


## 날짜 번호(KST 날, MetaRules.dailyIndex) → "11월 15일"
static func date_text(day: int) -> String:
	var d := Time.get_date_dict_from_unix_time(day * 86400)
	return _t("DAILY_DATE").format({"m": d["month"], "d": d["day"]})


## 남은 시간 "남은 시간 05:12:09" (일일 상점 새 상품 시간과 같은 꼴, 221)
static func time_left_text(left_sec: int) -> String:
	var s := maxi(0, left_sec)
	return _t("DAILY_TIME_LEFT").format({"t": "%02d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60]})


## 다음 KST 0시까지 남은 초 (ends_at_ms − 지금). 정보가 없으면 −1
static func seconds_left(info: Dictionary, now_sec: int) -> int:
	if not info.has("ends_at_ms"):
		return -1
	return maxi(0, int(info["ends_at_ms"]) / 1000 - now_sec)


## 순위표 줄 (위 50줄, 순위 차례). 내 줄이 50위 밖이면 extra에 한 번 더 (340 §6). [rows, extra]
static func board(info: Dictionary) -> Array:
	var rows: Array = []
	var mine_shown := false
	var top: Variant = info.get("top")
	if top is Array:
		for r: Variant in top:
			if r is Dictionary and rows.size() < TOP:
				rows.append(r)
				mine_shown = mine_shown or r.get("me") == true
	var extra := {}
	var me: Variant = info.get("me")
	if me is Dictionary and not mine_shown:
		extra = {"rank": int(me.get("rank", 0)), "won": me.get("won") == true, "wave": int(me.get("wave", 0)), "me": true, "nick": null}
	return [rows, extra]


## 등급별 고정 레벨 (342 §3-1 levels_by_grade). 없거나 모양이 틀리면 []
static func levels(info: Dictionary) -> Array:
	var l: Variant = info.get("levels_by_grade")
	if not l is Array or l.size() != 5:
		return []
	return l.map(func(v: Variant) -> int: return int(v))
