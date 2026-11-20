class_name Profile
extends RefCounted
## 영구 데이터 한 덩어리 (구현사항 13 §4). 재화를 바꾸는 규칙은 UnitUpgrade·Facility·BoxOpener 등이 맡는다.

const VERSION := 1

## 저장할 때마다 1씩 (MetaContext.save). 서버 사본과 어느 쪽이 새것인지 가른다 (구현사항 29 §5)
var rev := 0
var gold := 0
var diamonds := 0
var cores := 0
## 유닛 카드 {unit_id: 장수} (커먼~유니크)
var cards: Dictionary = {}
## 영구 레벨 {unit_id: 레벨}. 없으면 1
var unit_levels: Dictionary = {}
## 유물(코드 이름 설비) 레벨 {facility_id: 레벨}. 없으면 0 (미보유)
var facility_levels: Dictionary = {}
## 유물 조각 {facility_id: 개수} (구현사항 149 §2)
var facility_shards: Dictionary = {}
## 시즌 패스 (dict 키 "pass")
var pass_state: Dictionary = _default_pass()
## 광고 하루 횟수
var ads: Dictionary = {"day": "", "counts": {}}
var ad_free := false
var starter_pack_bought := false
## 튜토리얼 보상을 받았다 (구현사항 93 §4, 계정 값)
var tutorial_rewarded := false
## 일일 상점 오늘 산 칸 (구현사항 85 §3)
var daily: Dictionary = {"day": "", "bought": [], "refresh": 0}
## 웨이퍼 (판 시작 에너지, 구현사항 119 §2). −1 = 가득(쓴 적 없음). wafer_at = 그 값이 맞았던 유닉스 초
var wafers := -1
var wafer_at := 0
## 로비에서 고른 난이도 (0 보통, 1 어려움)
## 첫 버전은 보통만 (구현사항 113 §2). 어려움을 다시 열 때 1로
const MAX_DIFFICULTY := 0
var difficulty := 0
var settings: Dictionary = _default_settings()
## 받은 우편 id (구현사항 179 §2). 지금 목록에 없는 id는 받을 때 정리된다
var mail_claimed: Array = []
## 가진 전용 이모트 id (구현사항 185 §3-3). 영구 — 시즌이 바뀌어도 남는다
var emotes: Array = []
## 하루 첫 판 보너스를 마지막으로 받은 날 (구현사항 189 §2-1, Shop.day_key 모양). 처음 ""
var first_match_day := ""
## 하루 첫 승리 상자를 받은 날 (213 §4, day_key)
var first_win_day := ""
## 웨이브 돌파 보상 (335 §1): 지금까지 받은 가장 높은 단계 웨이브. 처음 0
var milestone_wave := 0
## 출석 (217 §2): 마지막으로 받은 날, 지금까지 받은 횟수
var attendance_day := ""
var attendance_count := 0
## 단어 조합 닉네임 {a, n, num} (구현사항 272 §2). 없으면 {}. 서버 모드면 서버가 정한다
var nickname: Dictionary = {}
## 처음 이름 정하기 창을 이 계정이 봤다 (구현사항 278 §1, 계정 값 — 서버 프로필에도). 기기 값 settings.nick_intro_done과 따로
var nick_intro_seen := false
## 오늘의 도전 무료 판을 쓴 날 번호 (340 §1, 서버 ProfileDoc.dailyFreeDay). 처음 −1. 서버만 바꾼다
var daily_free_day := -1


static func _default_pass() -> Dictionary:
	return {"season": -1, "xp": 0, "premium": false, "claimed_free": [], "claimed_premium": [], "bonus_claimed": 0}


static func _default_settings() -> Dictionary:
	# guide_*: 첫 판 안내 (구현사항 89 §3) — 기기 값. tutorial_claim: 튜토리얼 보상을 아직 못 받음 (93 §4)
	# patch_seen: 마지막으로 본 패치노트 버전 (179 §4)
	# start_login_done: 첫 실행 시작 로그인을 골랐다 (로그인 또는 게스트, 201 §2) — 기기 값
	# nick_intro_done: 처음 이름 정하기 창을 봤다 (274 §1) — 기기 값
	# coach_done: 혼자 하기 도우미 끝 (333 §2 — 혼자 판에서 5웨이브에 닿거나 건너뛰기) — 기기 값
	# tips_seen: 본 혼자 판 팁 id들 (344 §4 — upgrade·counter) — 기기 값
	# link_nudge_done: 계정 연결 권유 창을 봤거나 이미 연결돼 있었다 (338 §3) — 기기 값
	# review_*: 스토어 평가 요청 (313 §2) — 기기 값. matches·wins: 끝낸·이긴 판 수, due: 걸려 있는 계기, asked_n·asked_at: 부른 횟수·마지막 유닉스 초 (설치마다)
	# notify: 로컬 알림 켬 (OS 권한을 받음), notify_asked: "알림 받을까요?"를 물었다, notify_due: 튜토리얼 아닌 판을 끝내 물을 차례 (343 §3·§4) — 기기 값
	# sfx_volume·bgm_volume: 효과음·배경음 크기 0~100, *_restore: 끈 것을 다시 켤 때 돌아갈 크기 (15 §5 바뀜 1, 옛 "sound" 켜기/끄기를 바꿈)
	return {"locale": "", "sfx_volume": AudioSettings.DEFAULT_VOLUME, "bgm_volume": AudioSettings.DEFAULT_VOLUME,
		"sfx_restore": AudioSettings.DEFAULT_VOLUME, "bgm_restore": AudioSettings.DEFAULT_VOLUME,
		"vibration": true, "shake": true, "slot_skip": false, "guide_done": false, "guide_steps": [], "coach_done": false, "tips_seen": [], "tutorial_claim": false,
		"patch_seen": "", "start_login_done": false, "nick_intro_done": false, "link_nudge_done": false,
		"review_matches": 0, "review_wins": 0, "review_due": "", "review_asked_n": 0, "review_asked_at": 0,
		"notify": false, "notify_asked": false, "notify_due": false}


## 켜기/끄기 설정의 기본값 (299 §3: 키마다 다르다 — slot_skip만 끔)
static func setting_default(key: String) -> Variant:
	return _default_settings().get(key)


static func new_from(meta: MetaDefs) -> Profile:
	var p := Profile.new()
	var s: Dictionary = meta.raw["start_profile"]
	p.gold = s["gold"]
	p.diamonds = s["diamonds"]
	p.cores = s["cores"]
	return p


func unit_level(id: String) -> int:
	return unit_levels.get(id, 1)


func facility_level(id: String) -> int:
	return facility_levels.get(id, 0)


func card_count(id: String) -> int:
	return cards.get(id, 0)


func shard_count(id: String) -> int:
	return facility_shards.get(id, 0)


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"rev": rev,
		"gold": gold, "diamonds": diamonds, "cores": cores,
		"cards": cards.duplicate(), "unit_levels": unit_levels.duplicate(), "facility_levels": facility_levels.duplicate(),
		"facility_shards": facility_shards.duplicate(),
		"pass": pass_state.duplicate(true), "ads": ads.duplicate(true),
		"ad_free": ad_free, "starter_pack_bought": starter_pack_bought, "tutorial_rewarded": tutorial_rewarded,
		"daily": daily.duplicate(true),
		"wafers": wafers, "wafer_at": wafer_at,
		"difficulty": difficulty, "settings": settings.duplicate(true),
		"mail_claimed": mail_claimed.duplicate(),
		"emotes": emotes.duplicate(),
		"first_match_day": first_match_day,
		"first_win_day": first_win_day,
		"milestone_wave": milestone_wave,
		"attendance_day": attendance_day,
		"attendance_count": attendance_count,
		"nickname": nickname.duplicate(),
		"nick_intro_seen": nick_intro_seen,
		"daily_free_day": daily_free_day,
	}


## 저장 dict → 프로필. 없거나 타입이 틀린 값은 기본값 (옛 저장·깨진 값도 읽는다).
static func from_dict(d: Dictionary, _meta: MetaDefs) -> Profile:
	var p := Profile.new()
	p.rev = _int(d, "rev")
	p.gold = _int(d, "gold")
	p.diamonds = _int(d, "diamonds")
	p.cores = _int(d, "cores")
	p.cards = _int_map(d.get("cards"))
	p.unit_levels = _int_map(d.get("unit_levels"))
	p.facility_levels = _int_map(d.get("facility_levels"))
	p.facility_shards = _int_map(d.get("facility_shards"))
	# 옛 공용 설비 부품 → 클린룸 필터 조각 (149 §2: 그때 유물은 그것 하나뿐)
	var old_parts := _int(d, "parts")
	if old_parts > 0:
		p.facility_shards["cleanroom_filter"] = p.shard_count("cleanroom_filter") + old_parts
	var ps: Variant = d.get("pass")
	if ps is Dictionary:
		p.pass_state["season"] = _int(ps, "season", -1)
		p.pass_state["xp"] = _int(ps, "xp")
		p.pass_state["premium"] = ps.get("premium", false) == true
		p.pass_state["claimed_free"] = _int_list(ps.get("claimed_free"))
		p.pass_state["claimed_premium"] = _int_list(ps.get("claimed_premium"))
		p.pass_state["bonus_claimed"] = maxi(0, _int(ps, "bonus_claimed"))
	var ad: Variant = d.get("ads")
	if ad is Dictionary:
		p.ads["day"] = str(ad.get("day", ""))
		p.ads["counts"] = _int_map(ad.get("counts"))
	p.ad_free = d.get("ad_free", false) == true
	p.starter_pack_bought = d.get("starter_pack_bought", false) == true
	var tr_done: Variant = d.get("tutorial_rewarded")
	p.tutorial_rewarded = tr_done is bool and tr_done
	var dl: Variant = d.get("daily")
	if dl is Dictionary:
		p.daily["day"] = str(dl.get("day", ""))
		p.daily["bought"] = _int_list(dl.get("bought"))
		p.daily["refresh"] = maxi(0, _int(dl, "refresh"))
	p.wafers = maxi(-1, _int(d, "wafers", -1))
	p.wafer_at = _int(d, "wafer_at")
	p.difficulty = clampi(_int(d, "difficulty"), 0, MAX_DIFFICULTY)
	var mc: Variant = d.get("mail_claimed")
	if mc is Array:
		for x: Variant in mc:
			if x is String:
				p.mail_claimed.append(x)
	var em: Variant = d.get("emotes")
	if em is Array:
		for x: Variant in em:
			if x is String and not p.emotes.has(x):
				p.emotes.append(x)
	var fd: Variant = d.get("first_match_day")
	p.first_match_day = fd if fd is String else ""
	var fw: Variant = d.get("first_win_day")
	p.first_win_day = fw if fw is String else ""
	p.milestone_wave = maxi(_int(d, "milestone_wave"), 0)
	var atd: Variant = d.get("attendance_day")
	p.attendance_day = atd if atd is String else ""
	p.attendance_count = maxi(_int(d, "attendance_count"), 0)
	p.nickname = Nickname.parse(d.get("nickname"))
	var nis: Variant = d.get("nick_intro_seen")
	p.nick_intro_seen = nis is bool and nis
	p.daily_free_day = maxi(_int(d, "daily_free_day", -1), -1)
	var st: Variant = d.get("settings")
	if st is Dictionary:
		p.settings["locale"] = str(st.get("locale", ""))
		# 소리 크기 (15 §5 바뀜 1): 옛 저장의 "sound": false(끔)는 둘 다 0으로 옮긴다. "sound" 키는 더 쓰지 않아 남기지 않는다
		var muted_old: bool = st.get("sound", true) == false
		for k: String in AudioSettings.BUSES:
			p.settings[k] = AudioSettings.clamp_volume(st[k]) if st.has(k) else (0 if muted_old else AudioSettings.DEFAULT_VOLUME)
			var rk := AudioSettings.restore_key(k)
			var rv := AudioSettings.clamp_volume(st.get(rk, AudioSettings.DEFAULT_VOLUME))
			p.settings[rk] = rv if rv > 0 else AudioSettings.DEFAULT_VOLUME
		p.settings["vibration"] = st.get("vibration", true) == true
		p.settings["shake"] = st.get("shake", true) == true  # 254 §5-1
		var sk: Variant = st.get("slot_skip", false)  # 299 §3: bool true만 켬
		p.settings["slot_skip"] = sk is bool and sk
		var gd: Variant = st.get("guide_done", false)
		p.settings["guide_done"] = gd is bool and gd
		var cd: Variant = st.get("coach_done", false)  # 333 §2
		p.settings["coach_done"] = cd is bool and cd
		var ts: Variant = st.get("tips_seen")  # 344 §4: 글자 id만
		if ts is Array:
			for x: Variant in ts:
				if x is String and not p.settings["tips_seen"].has(x):
					p.settings["tips_seen"].append(x)
		p.settings["tutorial_claim"] = st.get("tutorial_claim", false) == true
		p.settings["patch_seen"] = str(st.get("patch_seen", ""))
		p.settings["start_login_done"] = st.get("start_login_done", false) == true
		var ni: Variant = st.get("nick_intro_done", false)
		p.settings["nick_intro_done"] = ni is bool and ni
		var ln: Variant = st.get("link_nudge_done", false)  # 338 §3
		p.settings["link_nudge_done"] = ln is bool and ln
		for k: String in ["review_matches", "review_wins", "review_asked_n", "review_asked_at"]:  # 313 §2: 0 이상 정수
			var rv: Variant = st.get(k, 0)
			p.settings[k] = maxi(int(rv), 0) if (rv is int or rv is float) else 0
		p.settings["review_due"] = str(st.get("review_due", ""))
		for k: String in ["notify", "notify_asked", "notify_due"]:  # 343: bool true만 켬
			var nv: Variant = st.get(k, false)
			p.settings[k] = nv is bool and nv
		var steps: Variant = st.get("guide_steps")
		if steps is Array:
			for x: Variant in steps:
				if x is String:
					p.settings["guide_steps"].append(x)
	return p


## 모든 필드를 제자리에 복사한다 (서버 것을 받을 때, 29 §5). 화면·판이 들고 있는 참조가 그대로 맞다
func copy_from(other: Profile) -> void:
	for prop in get_property_list():
		if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = other.get(prop["name"])
			set(prop["name"], v.duplicate(true) if v is Dictionary or v is Array else v)


static func _int(d: Dictionary, k: String, default: int = 0) -> int:
	var v: Variant = d.get(k)
	if v is int or v is float:
		return int(v)
	return default


static func _int_map(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			if v[k] is int or v[k] is float:
				out[str(k)] = int(v[k])
	return out


static func _int_list(v: Variant) -> Array:
	var out := []
	if v is Array:
		for x in v:
			if x is int or x is float:
				out.append(int(x))
	return out
