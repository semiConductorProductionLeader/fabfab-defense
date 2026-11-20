class_name MetaContext
extends RefCounted
## 로비·결과 화면이 함께 쓰는 것 (구현사항 15 §3). 테스트는 setup으로 저장소·시계·난수를 넣는다.

signal profile_changed
## 결제가 끝났다. granted = 결제 성공 + 지급까지 됨 (15 §7)
## items: 받은 항목 (없으면 빈 배열, 175 리뷰 I-1)
signal purchase_finished(id: String, granted: bool, items: Array, code: String)
## 광고가 끝났다. 상점 광고(gold·free_box)는 지급까지 한 뒤 받은 항목을 넘긴다. double_reward·retry(339)는 items 빈 배열
signal ad_finished(kind: String, rewarded: bool, items: Array)
## 광고를 불러오는 동안 true (로비 기다림 창, 264 §5-2)
signal ad_loading(on: bool)
## 판 보상 응답 (구현사항 37 §7). 포기처럼 결과 화면이 없을 때 로비가 알린다
signal match_reward_done(match_id: String, ok: bool, reward: Dictionary, code: String)
## 결제 창이 닫히고 서버에 영수증을 보낸다 (224 §8: 로비가 "결제 확인 중…"을 띄운다 → purchase_finished)
signal purchase_verifying(id: String)
## 구매 복원이 끝났다 (224 §8): 찾은 거래를 모두 보냈고 RESTORE_QUIET초 동안 새 것이 없음, 또는 RESTORE_MAX초
signal restore_finished
## 서버 요청이 닿지 않았다 (code OFFLINE). 로비가 토스트로 알린다
signal request_failed(code: String)
## 메시지 함 목록이 바뀌었다 (179 §4)
signal mail_changed
## 연결된 외부 계정이 바뀌었다 (181 §5)
signal account_changed
## 받은 데이터로 바꿨다 (329 §4-5): 새 판 버전
signal data_changed(version: String)
## 오늘의 도전 정보를 새로 받았다 (342 §2-5, daily_info → daily)
signal daily_changed

## 데이터는 폴더를 바꿀 때만 바뀌므로 (329 §4-1) 폴더 세대마다 한 번만 읽는다
static var _raw_cache: Dictionary = {}
static var _defs_cache: Defs = null
static var _cache_gen := -1

## 구매 복원 (224 §8): 복원 중, 시작부터 초, 마지막 거래부터 초.
## 거래가 하나도 안 왔으면 RESTORE_MIN까지는 기다린다 (스토어 암호 창·느린 복원, 최종 리뷰 M6)
const RESTORE_QUIET := 3.0
const RESTORE_MIN := 8.0
const RESTORE_MAX := 20.0
var restoring := false
var _restore_seen := false
var _restore_age := 0.0
var _restore_quiet := 0.0
var raw: Dictionary
var meta: MetaDefs
var defs: Defs
var vd: ViewData
var store: MetaStore
var profile: Profile
var ads: AdService
var iap: IapService
## 스토어 평가 (313 §3): setup은 가짜, create_default는 플랫폼 것
var review: ReviewService
## 로컬 알림 (343 §5-0): setup은 가짜, create_default는 플랫폼 것
var notify: NotifyService
## 앱 이용 분석 — 안드로이드 Firebase (337 §3). 기본은 보내지 않음
var analytics: Analytics
var matchmaker: Matchmaker
## 서버 주소 ("" = 서버 없음, 가짜 매칭)
var server_url := ""
## 이 기기 OS 이름 (OS.get_name(), 테스트가 바꾼다). 쿠폰 입력을 iOS에서 숨긴다 (280 §1)
var os_name := OS.get_name()
## 재접속 정보 (구현사항 27 §6). 시계는 now()
var resume: ResumeStore
## 게스트 계정 (구현사항 29 §5). setup은 메모리, create_default만 파일
var accounts: AccountStore
## 서버 메타 연결 (구현사항 37 §7). 서버 주소가 있을 때만 (use_server). 있으면 재화는 서버만 바꾼다
var server: ServerMeta
## 업데이트 유도 (291 §5-1): 서버 앱 버전 정책·UPDATE_REQUIRED. 서버가 없으면 늘 아무것도 아님
var app_update := AppUpdate.new()
## 플레이 기록 (262 §3). 서버 모드에서만 모은다. setup은 메모리, create_default만 파일
var telemetry: Telemetry
## () -> ServerConnection (테스트가 가짜 연결로 바꾼다)
var connection_factory: Callable = func() -> ServerConnection: return ServerConnection.new()
var rng: RandomNumberGenerator
var clock: Callable
var utc_offset_sec := 0
## 알림 시각용 기기 시간대 (343 §2-3). `utc_offset_sec`은 서버에 붙으면 KST로 덮이므로(광고·상점 하루) 따로 둔다.
## null이면 그때마다 기기에서 읽는다 (서머타임이 바뀌어도 맞게) — 시험은 값을 넣어 고정한다
var device_utc_offset_override: Variant = null
## 결제 결과를 기다리는 상품 id ("" = 없음). 화면을 새로 만들어도 남도록 여기 둔다 (4b 최종 리뷰 I1)
var purchase_pending := ""
## 끝내지 않은 거래 줄 (215 §3-2의 4.): 로비가 뜨기 전에 찾은 것 [{id, receipt}]
var _unfinished: Array = []
## 서버에 보내는 중인 영수증 (같은 것을 두 번 보내지 않는다)
var _submitting := {} # 영수증 → {"button": 결제 버튼에서 왔나}
var _used_told := false # 찾은 거래의 "다른 계정" 알림을 이미 했나 (복원 때 비운다)
var _lobby_ready := false
## 결과를 기다리는 광고 종류 ("" = 없음) (4b 최종 리뷰 I2)
var ad_pending := ""
## 마지막 광고 실패 까닭 (AdService 코드 또는 서버 거절 AD_UNVERIFIED_CODE, 264 §4-4). "" = 성공
var ad_fail_code := ""
## 서버가 광고 확인으로 거절한 코드들 → ad_fail_code = AD_UNVERIFIED_CODE (264 §7-5)
const AD_SERVER_CODES := ["AD_PENDING", "AD_UNVERIFIED", "AD_USED"]
const AD_UNVERIFIED_CODE := "UNVERIFIED"
## 서버가 광고 보상을 거절함 (321 §1-1): 닿지 않음 / 그 밖 (DENIED 등)
const AD_OFFLINE_CODE := "OFFLINE"
const AD_SERVER_CODE := "SERVER"
## 닿지 않은 까닭이 요청이 잦아 끊김이면 (287 §6) — 로비 토스트(_note_failure)와 같은 글자
const AD_RATE_LIMITED_CODE := "RATE_LIMITED"
## AD_PENDING이면 이만큼 뒤에 다시, 이만큼 번 (264 §4-4)
const AD_PENDING_WAIT_SEC := 2.0
const AD_PENDING_TRIES := 5
## 광고 자리 → 이번 광고의 확인 번호 (서버 측 확인 custom_data, 264 §7-1). 광고 건너뛰기면 없음
var _ad_nonce := {}
var _ad_started_ms := 0
## AD_PENDING 다시 보내기 줄 [{t, op, args, cb, retry, node, left}]
var _ad_retries: Array = []
## 기다리는 일일 상점 새로 고침 {day, seen, cb} (221 바뀜: 광고 전용). 없으면 {}
var _refresh_req := {}
## 보이는 우편 (179 §4). refresh_mail로 채운다
var mails: Array = []
## 마지막으로 받은 오늘의 도전 정보 (342 §2-5 daily_info 답, 정수로). 없으면 {}
var daily := {}
## 이 앱에서 끝낸 오늘의 도전 판 중 가장 좋은 기록 {day, won, wave} (note_daily_result). 순위표의 내 줄은 재생 확인 뒤라 늦다
var daily_played := {}
## 기기 로그인 창 (181 §5)
var social: SocialAuth = SocialAuth.new()
## 이 계정에 연결된 제공자 ("google", "apple")
var linked: Array = []
## 계정 연결 중 (nonce → 로그인 창 → link). 다시 누르면 BUSY
var _linking := false
## 시작 로그인: 계정을 바꾼 뒤 새 프로필을 기다리는 중 (남은 초, 0이면 안 기다림 — 201 §2)
const LOGIN_WAIT_MS := 5000
var _login_wait := 0.0
var _login_cb := Callable()
## 받은 데이터 저장 (329 §4-3). create_default만 — setup은 null (시험이 넣는다), null이면 받지 않는다
var data_cache: DataCache
## 바꾸기를 기다리는 데이터 {version, files} 또는 앱 데이터로 돌아가기 {version, embedded: true} (329 §4-4). 없으면 {}
var _pending_data := {}
## 받는 중인 버전 ("" = 없음)
var _data_fetching := ""
## 이번 실행에 받다 실패한 버전 {버전: true} — 다시 묻지 않는다 (닿지 않음은 빼고)
var _data_failed := {}


static func create_default() -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# 329 §4-3: 데이터를 읽기 전에 받아 저장한 데이터를 고른다 (맞지 않으면 앱 데이터)
	var cache := DataCache.new()
	cache.pick()
	c.setup(LocalMetaStore.new(), func() -> int: return int(Time.get_unix_time_from_system()), rng)
	c.data_cache = cache
	c.utc_offset_sec = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	c.accounts = AccountStore.new(AccountStore.DEFAULT_PATH)
	c.telemetry = Telemetry.new(Telemetry.DEFAULT_PATH)
	c.social = SocialAuth.for_platform()
	c.review = ReviewService.for_platform()
	c.notify = NotifyService.for_platform()
	c.analytics = Analytics.for_platform()
	return c


func setup(p_store: MetaStore, p_clock: Callable, p_rng: RandomNumberGenerator) -> void:
	_use_data()
	store = p_store
	clock = p_clock
	rng = p_rng
	profile = store.load_profile(meta)
	_fill_nickname()
	_set_ads(FakeAds.new())
	_set_iap(FakeIap.new())
	review = FakeReview.new()
	notify = FakeNotify.new()
	analytics = Analytics.new()
	matchmaker = FakeMatchmaker.new()
	resume = ResumeStore.new()
	accounts = AccountStore.new()
	telemetry = Telemetry.new()
	resume.now_unix_fn = func() -> int: return now()


## 지금 데이터 폴더의 데이터 (정적 캐시 — 폴더 세대가 바뀌었으면 다시 읽는다, 329 §4-5)
func _use_data() -> void:
	if _raw_cache.is_empty() or _cache_gen != DataFiles.generation():
		_raw_cache = DataFiles.load_raw()
		_defs_cache = DefsLoader.build(_raw_cache)
		_cache_gen = DataFiles.generation()
	raw = _raw_cache
	defs = _defs_cache
	meta = MetaDefs.new(raw["meta"])
	vd = ViewData.new(raw)


## 서버가 알린 데이터 버전 (329 §4-4): 다르면 받아(풀고 해시만 확인) 메모리에 둔다.
## 검사·바꾸기는 로비를 새로 열 때 (apply_pending_data) — 판 중에 온 welcome에서 무거운 검사로 프레임이 끊기지 않게
func _on_data_version(v: String) -> void:
	if data_cache == null or server == null or not v.begins_with(ServerProtocol.version_prefix()):
		return
	if v == ServerProtocol.logic_version():
		_pending_data = {}  # 서버가 지금 데이터로 돌아왔다 (받아 둔 것은 버린다)
		return
	if _data_failed.has(v) or _data_fetching == v or str(_pending_data.get("version", "")) == v or data_cache.is_blocked(v):
		return
	if v == ServerProtocol.version_of(DataFiles.embedded_hash()):
		_pending_data = {"version": v, "embedded": true}  # 서버를 되돌렸다: 앱 데이터로
		return
	_data_fetching = v
	server.request("data_get", {"version": v}, func(ok: bool, m: Dictionary) -> void: _on_data_got(v, ok, m))


func _on_data_got(v: String, ok: bool, m: Dictionary) -> void:
	if _data_fetching == v:
		_data_fetching = ""
	if not ok:
		# 서버에 없음·모양 틀림만 이번 실행에 다시 묻지 않는다. 닿지 않음·로그아웃 등은 다음 welcome에 다시
		if m.get("code", "") in ["NOT_FOUND", "BAD_REQUEST"]:
			_data_failed[v] = true
		print("data update %s: not received (%s)" % [v, m.get("code", "")])
		return
	var b: Variant = m.get("bundle")
	var res := {"error": "bundle"}
	if b is Dictionary and str(b.get("v", "")) == v:
		res = DataBundle.decode(v, str(b.get("z", "")))
	if res.has("error"):
		_data_failed[v] = true
		printerr("data update %s rejected: %s" % [v, res["error"]])
		return
	_pending_data = {"version": v, "files": res["files"]}


## 바꾸기를 기다리는 데이터 버전 ("" = 없음)
func pending_data_version() -> String:
	return str(_pending_data.get("version", ""))


## 받아 둔 데이터로 바꾼다 (329 §4-5). App.show_lobby가 로비를 만들기 전에 부른다. 바꿨으면 true.
## 돌아갈 판이 있거나(재접속은 같은 판 버전) 메타 연결이 답을 기다리면 다음 로비로 미룬다
func apply_pending_data() -> bool:
	if _pending_data.is_empty() or data_cache == null:
		return false
	if not resume.resumable(server_url).is_empty() or (server != null and not server.is_idle()):
		return false
	var v: String = _pending_data["version"]
	var back: bool = _pending_data.get("embedded", false)
	var files: Dictionary = _pending_data.get("files", {})
	_pending_data = {}
	var err := "" if back else DataBundle.check(files, DataFiles.read_files(DataFiles.DIR))
	if err != "":
		_data_failed[v] = true
		printerr("data update %s rejected: %s" % [v, err])
		return false
	if back:
		data_cache.clear()
		DataFiles.use_dir(DataFiles.DIR)
	elif not data_cache.write(v, files):
		_data_failed[v] = true
		printerr("data update %s: could not save" % v)
		return false
	else:
		data_cache.mark_booting(v)  # 이 데이터로 로비까지 못 가면 다음 실행은 앱 데이터·이 버전은 막음 (329 §4-6)
		DataFiles.use_dir(data_cache.dir_of(v))
		if ServerProtocol.logic_version() != v:
			_data_failed[v] = true
			printerr("data update %s: saved files differ, back to app data" % v)
			data_cache.clear()
			DataFiles.use_dir(DataFiles.DIR)
	_use_data()
	if server != null:
		server.reconnect()  # 다음 요청의 hello가 새 판 버전을 싣는다
	print("data now %s" % ServerProtocol.logic_version())
	data_changed.emit(ServerProtocol.logic_version())
	return true


## 로비까지 왔다 (329 §4-6): 켜기 표시를 지운다
func data_boot_done() -> void:
	if data_cache != null:
		data_cache.boot_done()


## 서버 매칭을 쓴다 (구현사항 25 §6). 빈 주소면 가짜 매칭 그대로
func use_server(url: String) -> void:
	if url == "":
		return
	server_url = url
	var mm := ServerMatchmaker.new(url)
	mm.connection_factory = func() -> ServerConnection: return connection_factory.call()
	mm.accounts = accounts
	matchmaker = mm
	server = ServerMeta.new(url, accounts)
	server.connection_factory = func() -> ServerConnection: return connection_factory.call()
	server.adopted.connect(_on_adopted)
	server.app_policy.connect(func(app: Dictionary) -> void: app_update.apply_policy(app, os_name))
	server.data_version.connect(_on_data_version)
	server.start()
	telemetry.server = server
	# 실제 결제는 서버가 있어야 한다 (영수증 확인·지급, 215 §3-1). 네이티브 결제가 없으면 가짜 그대로
	var store_iap := IapService.for_platform(true)
	if store_iap is StoreIap:
		_set_iap(store_iap)
		iap.start()
	# 진짜 광고는 서버가 있어야 한다 (지급·서버 측 확인, 264 §4-2). 출시 빌드에 광고가 없으면 "볼 수 없음"
	_set_ads(AdService.for_platform(true))
	# 광고 하루 = 서버 기준 (KST 자정). 화면의 "오늘 남은 횟수"가 서버와 같은 날로 센다
	utc_offset_sec = ServerProtocol.AD_DAY_OFFSET_SEC


func is_server() -> bool:
	return server != null


## 매 프레임 (App._process): 서버 메타 연결
func advance(delta_sec: float) -> void:
	if server != null:
		server.advance(delta_sec)
	telemetry.advance(delta_sec)
	CrashReport.advance(delta_sec, self)
	ads.tick(delta_sec)
	_advance_ad_retries(delta_sec)
	if _login_wait > 0.0:
		_login_wait -= delta_sec
		if _login_wait <= 0.0:
			_end_login_wait()


## 서버 프로필이 기준: 같은 Profile 객체에 넣고 로컬에 저장. 난이도·설정은 기기 값을 지킨다 (37 §7)
func _on_adopted(data: Dictionary, rev: int) -> void:
	var difficulty := profile.difficulty
	var settings := profile.settings.duplicate(true)
	profile.copy_from(Profile.from_dict(ServerProtocol.ints(data), meta))
	profile.difficulty = difficulty
	profile.settings = settings
	profile.rev = rev
	if not store.save_profile(profile):
		printerr("profile save failed")
	profile_changed.emit()
	_sync_nick_intro()


## 서버 프로필을 다시 받는다 (협동 판의 웨이퍼는 서버가 판 연결로 쓴다, 119 §3·8q 리뷰 I1). 서버가 없으면 아무것도 안 함
func refresh_profile() -> void:
	if server != null:
		server.refresh()


## 끊긴 판으로 돌아가기 (27 §6)
func new_rejoiner() -> Rejoiner:
	var r := Rejoiner.new()
	r.connection_factory = func() -> ServerConnection: return connection_factory.call()
	r.now_unix_fn = func() -> int: return now()
	return r


func now() -> int:
	return clock.call()


func day() -> String:
	return Shop.day_key(now(), utc_offset_sec)


## 프로필을 바꾼 뒤 부른다. 화면이 다시 그리도록 profile_changed를 낸다.
## 서버가 있으면 로컬 저장만 한다 (서버로 올리지 않는다 — 난이도·설정 변경만 부른다, 37 §7)
func save() -> bool:
	if server == null:
		profile.rev += 1
	var ok := store.save_profile(profile)
	if not ok:
		printerr("profile save failed")
	profile_changed.emit()
	return ok


# ── 동작 함수 (구현사항 37 §7). 화면은 규칙 함수 대신 이것만 부른다 ──────────
# cb(ok, res)는 한 번. 서버가 없으면 지금 규칙으로 바로 계산·저장하고 같은 모양으로 바로 부른다.


## fill = 전설 카드가 모자라면 퀀텀 코어로 채워 올린다 (구현사항 293 §2).
## cost = 화면이 보여 준 채우기 코어 값 (293 §3): 서버 값과 다르면 PRICE_CHANGED로 거절 — 보지 못한 값을 치르지 않게
func upgrade_unit(unit_id: String, cb: Callable, fill := false, cost := -1) -> void:
	if server != null:
		var args := {"unit": unit_id, "cores": fill}
		if fill and cost >= 0:
			args["cost"] = cost
		_request("unit_upgrade", args, cb)
		return
	if fill and cost >= 0 and defs.unit_by_id.has(unit_id) \
			and UnitUpgrade.fill_cost(profile, meta, defs.unit_by_id[unit_id]).get("cores", -1) != cost:
		_reply(cb, false, {"code": "PRICE_CHANGED"})
		return
	var ok := defs.unit_by_id.has(unit_id) and UnitUpgrade.upgrade(profile, meta, defs.unit_by_id[unit_id], fill)
	_local_done(ok, {}, cb)


func level_up_facility(id: String, cb: Callable) -> void:
	if server != null:
		_request("facility_up", {"facility": id}, cb)
		return
	_local_done(Facility.level_up(profile, meta, id), {}, cb)


## n = 1 또는 10. res.items = 원래 목록 (합치지 않음)
func open_box(id: String, n: int, cb: Callable) -> void:
	if server != null:
		_request("box_open", {"box": id, "n": n}, cb)
		return
	var items := BoxOpener.open(profile, meta, defs, id, rng, true) if n == 1 else BoxOpener.open_many(profile, meta, defs, id, rng, n)
	_local_done(not items.is_empty(), {"items": items}, cb)


## 닉네임 바꾸기 (구현사항 272 §4-2·§4-3): 무료, 번호는 그대로. 이 기기 목록 범위 밖이면 DENIED
func set_nickname(a: int, n: int, cb: Callable) -> void:
	if server != null:
		_request("nickname", {"adj": a, "noun": n}, cb)
		return
	var nick := {"a": a, "n": n, "num": profile.nickname.get("num", 0)}
	var ok := Nickname.valid(nick)
	if ok:
		profile.nickname = nick
	_local_done(ok, {}, cb)


## 닉네임이 없는 프로필 (처음·옛 저장)에 무작위 닉네임 (272 §4-2). 서버 모드면 서버 프로필을 받을 때 서버 값으로 바뀐다.
## 상자·뽑기 난수(rng)를 건드리지 않게 따로 뽑는다. rev는 올리지 않는다
func _fill_nickname() -> void:
	if not profile.nickname.is_empty():
		return
	var r := RandomNumberGenerator.new()
	r.randomize()
	profile.nickname = Nickname.random(r)
	store.save_profile(profile)


## 유물 뽑기 (구현사항 149 §4). n = 1 또는 10. res.items = [{kind: relic_shards, amount, facility_id}]
func draw_relics(n: int, cb: Callable) -> void:
	if server != null:
		_request("relic_draw", {"n": n}, cb)
		return
	var items := RelicDraw.draw(profile, meta, rng, n)
	_local_done(not items.is_empty(), {"items": items}, cb)


## 일일 상점 칸 사기 (구현사항 85 §5). day = 화면이 보여 준 날짜 번호 — 오늘과 다르면 거절 (리뷰 I-1).
## res.items = [{kind, amount, unit_id?}]
## seen: 화면이 품목을 채울 때의 오늘 새로 고친 횟수 (221 §3 — 다르면 거절)
func buy_daily(slot: int, day: int, cb: Callable, seen: int = 0) -> void:
	if server != null:
		_request("daily_buy", {"slot": slot, "day": day, "refresh": seen}, cb)
		return
	if day != DailyShop.day_index(now(), utc_offset_sec) or seen != DailyShop.refresh_count(profile, self.day()):
		_local_done(false, {}, cb)
		return
	var items := DailyShop.buy(profile, meta, defs, now(), utc_offset_sec, slot)
	_local_done(not items.is_empty(), {"items": items}, cb)


## 일일 상점 새로 고침 (221 §2·§3, 바뀜 2). day·seen = 화면이 본 날짜 번호·오늘 횟수.
## 무료 차례(`daily_shop.refresh.free`)는 광고 없이 바로, 그 뒤는 보상형 광고를 끝까지 보면 (광고 건너뛰기면 바로)
## 새로 고친다 — 서버면 `daily_refresh`.
## 본 날·횟수가 지금과 다르거나, 광고를 못 띄우거나 (다른 광고 기다림·오늘 끝), 끝까지 안 보면 cb(false)
func refresh_daily(day: int, seen: int, cb: Callable) -> void:
	if not _refresh_req.is_empty() or day != DailyShop.day_index(now(), utc_offset_sec) \
			or seen != DailyShop.refresh_count(profile, self.day()):
		_reply(cb, false, {"code": "DENIED"})
		return
	_refresh_req = {"day": day, "seen": seen, "cb": cb}
	if DailyShop.next_refresh_free(profile, meta, self.day()):
		_do_refresh(false)
		return
	if not show_ad(DailyShop.AD_KIND):
		_refresh_req = {}
		_reply(cb, false, {"code": "DENIED"})


## 새로 고침 광고가 끝남: 봤으면 새로 고치고, ad_pending은 결과까지 둔다 (두 번 누름 막기)
func _finish_refresh(rewarded: bool) -> void:
	var req := _refresh_req
	_refresh_req = {}
	var cb: Callable = req.get("cb", Callable())
	var kind := DailyShop.AD_KIND
	if not rewarded or req.is_empty():
		ad_pending = ""
		profile_changed.emit()
		ad_finished.emit(kind, false, [])
		_reply(cb, false, {"code": "AD_NOT_FINISHED"})
		return
	_refresh_req = req
	_do_refresh(true)


## 새로 고침 실행 (_refresh_req). by_ad: 광고 뒤 — ad_pending을 결과까지 두고 ad_finished를 알린다
func _do_refresh(by_ad: bool) -> void:
	var req := _refresh_req
	_refresh_req = {}
	var cb: Callable = req["cb"]
	var kind := DailyShop.AD_KIND
	if server != null:
		var args := {"day": req["day"], "refresh": req["seen"]}
		if by_ad:
			_put_nonce(args, kind)
		_ad_request("daily_refresh", args, func(ok: bool, res: Dictionary) -> void:
			if by_ad:
				ad_pending = ""
				profile_changed.emit()
				var refused := _ad_refused(ok, res)
				ad_finished.emit(kind, not refused, [])
			_reply(cb, ok, res))
		return
	if by_ad:
		ad_pending = ""
	var ok: bool = req["day"] == DailyShop.day_index(now(), utc_offset_sec) \
			and req["seen"] == DailyShop.refresh_count(profile, self.day()) \
			and DailyShop.refresh(profile, meta, now(), utc_offset_sec)
	if not ok:
		profile_changed.emit()
	if by_ad:
		ad_finished.emit(kind, true, [])
	_local_done(ok, {}, cb)


func claim_pass(tier: int, premium: bool, cb: Callable) -> void:
	if server != null:
		_request("pass_claim", {"tier": tier, "premium": premium}, cb)
		return
	var items := SeasonPass.claim(profile, meta, defs, now(), tier, premium, rng)
	_local_done(not items.is_empty(), {"items": items}, cb)


## 패스 모두 받기 (189 §4-2). 서버면 pass_claim_all 한 요청 (도중 실패 없음). res.items = 받은 항목 (합치지 않음)
func claim_pass_all(cb: Callable) -> void:
	if server != null:
		_request("pass_claim_all", {}, cb)
		return
	# 성공 = 받을 칸이 있었음 (서버와 같게: 항목이 비어도 칸은 받은 것, 리뷰 사소 1)
	var n := SeasonPass.claimable_count(profile, meta, now())
	var items := SeasonPass.claim_all(profile, meta, defs, now(), rng)
	_local_done(n > 0, {"items": items}, cb)


## 출석 자동 창을 띄운 날 (217 §5, 최종 리뷰 I-2: 판 뒤 로비마다 다시 뜨지 않게). 기기 메모리만
var attendance_offered_day := ""


## 출석 받기 (217 §4). res.items = 받은 항목. 이미 받았으면 실패
func claim_attendance(cb: Callable) -> void:
	if server != null:
		_request("attendance_claim", {}, cb)
		return
	var ok := Attendance.can_claim(profile, day())
	var items := Attendance.claim(profile, meta, defs, day(), rng)
	_local_done(ok, {"items": items}, cb)


## 메시지 함 새로 받기 (179 §4). 서버면 mail_list, 아니면 빈 함 (우편은 서버에만 있다)
func refresh_mail() -> void:
	if server != null:
		_request("mail_list", {}, func(ok: bool, m: Dictionary) -> void:
			if ok and m.get("mails") is Array:
				mails = m["mails"]
				mail_changed.emit())
		return
	mails = []
	mail_changed.emit()


## 우편 받기. id = 우편 id 또는 "*"(모두). res.items = 받은 항목
func claim_mail(id: String, cb: Callable) -> void:
	if server != null:
		_request("mail_claim", {"mail": id}, func(ok: bool, m: Dictionary) -> void:
			if ok:
				mails = [] if id == "*" else mails.filter(func(x: Dictionary) -> bool: return x["id"] != id)
				mail_changed.emit()
			_reply(cb, ok, m))
		return
	# 서버가 없으면 지금 들고 있는 목록(테스트가 넣은 것)에서만 받는다
	var res := Mailbox.claim(profile, meta, defs, mails, id, now(), rng)
	if res["ok"]:
		mails = Mailbox.visible(profile, mails, now())
		mail_changed.emit()
	_local_done(res["ok"], {"items": res["items"]}, cb)


## 구글·애플 로그인 연결을 쓸 수 있나 (181 §5): 서버이고 이 기기에 제공자가 있다
func can_link() -> bool:
	return server != null and not social.providers().is_empty()


## 계정 연결 권유 (338 §3-1): 10웨이브 돌파 보상을 받은 계정, 튜토리얼 뒤, 이 기기에서 아직 안 봄, 이번 로비에 평가 요청이 없음.
## 연결 상태는 따로 묻는다 (fetch_linked)
const LINK_NUDGE_WAVE := 10


func needs_link_nudge() -> bool:
	return can_link() and not needs_tutorial() and profile.milestone_wave >= LINK_NUDGE_WAVE \
		and not profile.settings.get("link_nudge_done", false) and review_due() == ""


## 권유를 봤다 (또는 이미 연결) — 이 기기에서 다시 띄우지 않는다
func finish_link_nudge() -> void:
	profile.settings["link_nudge_done"] = true
	save()


## 서버에 연결 상태를 묻는다 (338 §3-1). cb(ok, linked) — 성공이면 linked도 새로 (account_changed)
func fetch_linked(cb: Callable) -> void:
	if server == null:
		cb.call(false, [])
		return
	server.auth("status", {}, func(ok: bool, m: Dictionary) -> void:
		var got: Variant = m.get("linked")
		if ok and got is Array:
			linked = got
			account_changed.emit()
			cb.call(true, linked)
		else:
			cb.call(false, []))


## 연결된 제공자를 다시 받는다
func refresh_account() -> void:
	if server == null:
		return
	server.auth("status", {}, func(ok: bool, m: Dictionary) -> void:
		if ok and m.get("linked") is Array:
			linked = m["linked"]
			account_changed.emit())


## nonce → 로그인 창 → link. cb({ok, code, ticket}). 로그인 창을 닫으면 code = CANCELLED,
## 다른 계정에 붙어 있으면 code = LINKED_ELSEWHERE와 ticket (switch_account에 넘긴다)
func link_social(provider: String, cb: Callable) -> void:
	if server == null:
		cb.call({"ok": false, "code": "OFFLINE", "ticket": ""})
		return
	# 연결 중 다시 누르면 nonce를 또 받지 않는다 (187 §3)
	if _linking:
		cb.call({"ok": false, "code": "BUSY", "ticket": ""})
		return
	_linking = true
	server.auth("nonce", {}, func(ok: bool, m: Dictionary) -> void:
		if not ok:
			_link_done(cb, false, m)
			return
		social.sign_in(provider, str(m.get("nonce", "")), func(signed: bool, token_or_code: String) -> void:
			if not signed:
				_linking = false
				var code := token_or_code if token_or_code != "" else "CANCELLED"
				cb.call({"ok": false, "code": code, "ticket": ""})
				return
			var args := {"provider": provider, "id_token": token_or_code}
			# 애플 인가 코드: 서버가 리프레시 토큰으로 바꿔 두고 계정 삭제 때 폐기한다 (244 §3). 애플이고 값이 있을 때만
			var auth_code := social.last_auth_code()
			if provider == "apple" and auth_code != "":
				args["auth_code"] = auth_code
			server.auth("link", args, func(ok2: bool, m2: Dictionary) -> void:
				if ok2 and m2.get("linked") is Array:
					linked = m2["linked"]
					account_changed.emit()
				_link_done(cb, ok2, m2))))


func _link_done(cb: Callable, ok: bool, m: Dictionary) -> void:
	_linking = false
	_note_failure(m)
	cb.call({"ok": ok, "code": str(m.get("code", "")), "ticket": str(m.get("ticket", ""))})


## 첫 실행 시작 로그인 판을 띄울까 (201 §2): 서버 모드, 이 기기에 제공자가 있고, 아직 고르지 않았다
func needs_start_login() -> bool:
	return can_link() and not profile.settings.get("start_login_done", false)


## 지금 게스트에 잃을 진행이 있다: 안내를 끝냈거나, 새 프로필과 진행 칸이 하나라도 다르다 (201 §2, 최종 리뷰 M2).
## 기기 설정·rev·웨이퍼 시계·광고 횟수·난이도·패스 시즌 번호는 저절로 바뀌어 진행으로 보지 않는다
const PROGRESS_KEYS := ["gold", "diamonds", "cores", "cards", "unit_levels", "facility_levels", "facility_shards",
	"ad_free", "starter_pack_bought", "tutorial_rewarded", "mail_claimed", "emotes", "first_match_day", "first_win_day",
	"attendance_day", "attendance_count", "milestone_wave"]
const PASS_PROGRESS_KEYS := ["xp", "premium", "claimed_free", "claimed_premium", "bonus_claimed"]


func guest_has_progress() -> bool:
	if profile.settings.get("guide_done", false):
		return true
	var fresh := Profile.new_from(meta).to_dict()
	var mine := profile.to_dict()
	for k in PROGRESS_KEYS:
		if mine[k] != fresh[k]:
			return true
	for k in PASS_PROGRESS_KEYS:
		if mine["pass"][k] != fresh["pass"][k]:
			return true
	return not (mine["daily"]["bought"] as Array).is_empty()


## 시작 로그인을 골랐다 (로그인 성공·게스트). 이 기기에서는 다시 묻지 않는다
func finish_start_login() -> void:
	profile.settings["start_login_done"] = true
	save()


## 시작 로그인 (201 §2): 지금 게스트에 붙이고, 다른 계정이 있으면 빈 게스트는 바로 바꾼다. cb({ok, code, ticket})
## 진행이 있는 게스트면 code = "CONFIRM_SWITCH" (확인 뒤 confirm_start_switch)
func start_login(provider: String, cb: Callable) -> void:
	link_social(provider, func(res: Dictionary) -> void:
		if res["ok"]:
			finish_start_login()
			cb.call(res)
		elif res["code"] == "LINKED_ELSEWHERE":
			if guest_has_progress():
				cb.call({"ok": false, "code": "CONFIRM_SWITCH", "ticket": res["ticket"]})
			else:
				confirm_start_switch(res["ticket"], cb)
		else:
			cb.call(res))


## 계정을 바꾸고 새 프로필을 받은 뒤(최대 LOGIN_WAIT_MS) 끝낸다. 로비가 옛 게스트 프로필로 튜토리얼을 띄우지 않게
func confirm_start_switch(ticket: String, cb: Callable) -> void:
	switch_account(ticket, func(ok: bool) -> void:
		if not ok:
			cb.call({"ok": false, "code": "SWITCH_FAILED", "ticket": ""})
			return
		_login_cb = cb
		_login_wait = LOGIN_WAIT_MS / 1000.0
		# 새 계정 프로필(서버 adopted)만 기다린다. profile_changed는 save()도 내서 옛 게스트로 끝난다 (최종 리뷰 I1)
		if server != null and not server.adopted.is_connected(_on_login_adopted):
			server.adopted.connect(_on_login_adopted, CONNECT_ONE_SHOT))


func _on_login_adopted(_data: Dictionary, _rev: int) -> void:
	_end_login_wait()


func _end_login_wait() -> void:
	if server != null and server.adopted.is_connected(_on_login_adopted):
		server.adopted.disconnect(_on_login_adopted)
	_login_wait = 0.0
	var cb := _login_cb
	_login_cb = Callable()
	if not cb.is_valid():
		return
	finish_start_login()
	cb.call({"ok": true, "code": "", "ticket": ""})


## 표의 계정으로 바꾼다 (181 §4). 성공이면 계정 정보는 ServerMeta가 저장했고, 프로필·우편·연결 상태를 다시 받는다. cb(ok)
## 기다리는 요청(판 결과 등)이 있으면 바꾸지 않는다: 보상이 버린 게스트로 가고 옛 프로필이 새 계정을 덮는다 (최종 리뷰 I2)
func switch_account(ticket: String, cb: Callable) -> void:
	if server == null or not server.can_switch():
		cb.call(false)
		return
	server.auth("switch", {"ticket": ticket}, func(ok: bool, m: Dictionary) -> void:
		if ok:
			refresh_profile()
			refresh_mail()
			refresh_account()
			# 오늘의 도전 내 기록·무료 판은 계정 것 (340): 비우면 로비가 다시 묻는다
			daily = {}
			daily_played = {}
			daily_changed.emit()
		else:
			_note_failure(m)
		cb.call(ok))


## 쿠폰 입력을 보일까 (280 §1·§5-1): 서버 모드이고 iOS가 아니다 (앱 스토어 3.1.1 — iOS는 앱 안 입력·안내 없음)
func can_redeem_coupon() -> bool:
	return server != null and os_name != "iOS"


## 쿠폰 쓰기 (280 §5-1). cb(ok, res) — 실패면 res.code (EMPTY·OFFLINE·NOT_FOUND·EXPIRED …).
## 보상은 서버가 우편함으로 보낸다 → 성공이면 메시지 함을 새로 받는다
func redeem_coupon(code: String, cb: Callable) -> void:
	var c := code.strip_edges()
	if c == "":
		_reply(cb, false, {"code": "EMPTY"})
		return
	if server == null:
		_reply(cb, false, {"code": "OFFLINE"})
		return
	_request("coupon", {"code": c.substr(0, 64)}, func(ok: bool, m: Dictionary) -> void:
		if ok:
			refresh_mail()
		_reply(cb, ok, m))


## 계정 삭제를 보일까 (240 §3-2): 서버 모드 (서버가 없으면 서버 계정이 없다)
func can_delete_account() -> bool:
	return server != null


## 저장된 이 서버의 계정 id ("" = 아직 없음)
func account_id() -> String:
	return str(accounts.creds(server_url).get("account_id", ""))


## 계정 삭제 (240 §3-2). cb({ok, code}). 성공이면 새 프로필(언어·소리 크기·진동·흔들림·슬롯 건너뛰기만 남김)로 바꾸고 연결·우편을 비운다.
## 프로필을 싣고 올 요청이 남아 있으면 BUSY: 그 답(지운 계정 프로필)이 새 게스트를 덮는다
const KEEP_SETTINGS_ON_DELETE := ["locale", "sfx_volume", "bgm_volume", "sfx_restore", "bgm_restore", "vibration", "shake", "slot_skip",
	"review_asked_n", "review_asked_at",  # 평가 요청 횟수는 설치마다 (313 §2-2)
	"notify", "notify_asked"]  # 알림 켜기·물어봤음도 기기 값 (343 §3·§4)


func delete_account(cb: Callable) -> void:
	if server == null:
		cb.call({"ok": false, "code": "OFFLINE"})
		return
	if not server.can_switch():
		cb.call({"ok": false, "code": "BUSY"})
		return
	server.auth("delete", {}, func(ok: bool, m: Dictionary) -> void:
		if not ok:
			_note_failure(m)
			cb.call({"ok": false, "code": str(m.get("code", ""))})
			return
		_reset_to_new_guest()
		cb.call({"ok": true, "code": ""}))


## 로그아웃을 보일까 (252 §3-2): 로그인 제공자가 있는 서버 모드이고 이 계정에 구글·애플이 붙어 있다.
## 게스트는 다시 들어올 길이 없어 숨긴다 (로그아웃 = 진행을 잃음). 제공자가 없으면 시작 로그인 판이 나오지 않는다
func can_logout() -> bool:
	return can_link() and not linked.is_empty()


## 로그아웃 (252 §3-2). 서버 요청 없이 바로 cb({ok, code}). 성공이면 이 기기의 계정 정보·연결을 지우고
## 계정 삭제 뒤처럼 새 프로필로 → 타이틀에서 시작 로그인 판이 다시 나온다.
## 프로필을 싣고 올 요청이 남았거나 로그인 연결 중이면 BUSY (그 답이 새 게스트를 덮거나 연결이 풀리지 않는다)
func logout(cb: Callable) -> void:
	if server == null:
		cb.call({"ok": false, "code": "OFFLINE"})
		return
	if linked.is_empty():
		cb.call({"ok": false, "code": "NOT_LINKED"})
		return
	if not server.can_switch() or _linking or _login_cb.is_valid():
		cb.call({"ok": false, "code": "BUSY"})
		return
	server.logout()
	_reset_to_new_guest()
	cb.call({"ok": true, "code": ""})


## 계정 삭제·로그아웃 뒤 (240 §3-2, 252 §3-2): 새 프로필에 언어·소리 크기·진동·흔들림·난이도만 남기고 연결·우편·재접속 정보를 비운다
func _reset_to_new_guest() -> void:
	# 스토어 거래는 다음 로비(계정을 고른 뒤)까지 붙들어 둔다 — 타이틀에서 임시 게스트로 들어가지 않게 (252 최종 리뷰 L1)
	_lobby_ready = false
	var fresh := Profile.new_from(meta)
	for k: String in KEEP_SETTINGS_ON_DELETE:
		fresh.settings[k] = profile.settings.get(k, fresh.settings[k])
	fresh.difficulty = profile.difficulty
	profile.copy_from(fresh)
	profile.rev = 0
	linked = []
	mails = []
	daily = {}  # 오늘의 도전 내 기록·무료 판도 계정 것 (340)
	daily_played = {}
	daily_changed.emit()
	resume.clear()
	telemetry.clear()  # 지운·나간 계정의 기록이 새 게스트로 가지 않게 (262 §3-1)
	if not store.save_profile(profile):
		printerr("profile save failed")
	profile_changed.emit()
	account_changed.emit()
	mail_changed.emit()


## 첫 실행 튜토리얼 판을 열까 (93 §1): 안내가 끝나지 않았고 계정이 보상을 받지 않았다
func needs_tutorial() -> bool:
	return not profile.settings.get("guide_done", false) and not profile.tutorial_rewarded


## 처음 이름 정하기 창을 띄울까 (274 §1, 278 §2): 튜토리얼이 끝났고(건너뛰기 포함), 이 기기에서도(기기 값)
## 이 계정으로도(계정 값) 아직 안 봤고, 닉네임이 있다
func needs_nick_intro() -> bool:
	return not needs_tutorial() and not profile.settings.get("nick_intro_done", false) \
		and not profile.nick_intro_seen and not Nickname.parse(profile.nickname).is_empty()


## 처음 이름 정하기 창을 봤다 (열 때 저장, 274 §1). 기기 값·계정 값 둘 다, 서버면 조용히 올린다 (278 §2)
func finish_nick_intro() -> void:
	profile.settings["nick_intro_done"] = true
	profile.nick_intro_seen = true
	save()
	if server != null:
		_send_nick_intro_seen()


# ── 스토어 평가 요청 (구현사항 313 §2) ──────────────────────────────────────

## 설치마다 최대 이만큼
const REVIEW_MAX_ASKS := 3
## 요청 사이 간격 (초) — 60일
const REVIEW_GAP_SEC := 60 * 86400
## 이 판에 받은 돌파 보상 웨이브가 이만큼 이상이면 계기 (336 §5 — 전 313의 5번째 판)
const REVIEW_MILESTONE_WAVE := 10


## 판이 승패로 끝나 결과 창을 닫고 로비로 나왔다 (튜토리얼·포기·끊김은 부르지 않는다, 313 §2-1).
## 끝낸·이긴 판을 세고 계기(first_win·milestone)가 있고 물을 수 있으면 review_due에 적어 둔다. 적은 계기, 없으면 ""
## best_milestone = 이 판에 받은 돌파 보상 중 가장 큰 웨이브 (없으면 0, 335)
func note_match_done(won: bool, best_milestone: int = 0) -> String:
	var s := profile.settings
	s["review_matches"] = int(s.get("review_matches", 0)) + 1
	if won:
		s["review_wins"] = int(s.get("review_wins", 0)) + 1
	var trigger := ""
	if won and int(s["review_wins"]) == 1:
		trigger = "first_win"
	elif best_milestone >= REVIEW_MILESTONE_WAVE:
		trigger = "milestone"
	if trigger != "" and review_can_ask():
		s["review_due"] = trigger
	if not s.get("notify_asked", false):
		s["notify_due"] = true  # 알림 받을까요? — 튜토리얼 아닌 판을 처음 끝낸 뒤 로비 (343 §3)
	save()
	return trigger


## 포기·끊김·결과 없이 나온 판 (313 §2-1): 걸려 있던 요청을 지운다
func clear_review_due() -> void:
	if str(profile.settings.get("review_due", "")) == "":
		return
	profile.settings["review_due"] = ""
	save()


## 로비가 띄울 계기 ("" = 없음)
func review_due() -> String:
	return str(profile.settings.get("review_due", ""))


## 설치마다 3번, 60일 간격 (313 §2-2)
func review_can_ask() -> bool:
	var s := profile.settings
	if int(s.get("review_asked_n", 0)) >= REVIEW_MAX_ASKS:
		return false
	var at := int(s.get("review_asked_at", 0))
	return at == 0 or now() - at >= REVIEW_GAP_SEC


## 로비 차례가 왔다 (313 §2-3): 물을 수 있으면 횟수·시각을 적고 OS 평가 창을 요청한다. 부른 계기, 안 불렀으면 ""
func take_review_ask() -> String:
	var trigger := review_due()
	if trigger == "":
		return ""
	profile.settings["review_due"] = ""
	if not review_can_ask():
		save()
		return ""
	var n := int(profile.settings.get("review_asked_n", 0)) + 1
	profile.settings["review_asked_n"] = n
	profile.settings["review_asked_at"] = now()
	save()
	telemetry.track("review", "prompt", trigger, n)
	review.request_review()
	return trigger


## 설정의 "평가 남기기" (313 §6): 스토어 평가 쓰기 쪽. 횟수와 무관. 열었으면 true
func open_store_page(trigger := "manual") -> bool:
	telemetry.track("review", "store_page", trigger)
	return review.open_store_page() != ""


# ── 로컬 알림 (구현사항 343) ──────────────────────────────────────────────

## 권한 답을 기다리는 콜백들 (cb(granted)). 비어 있으면 기다리지 않는다
var _notify_waiting: Array[Callable] = []
## 마지막으로 push scheduled를 적은 플레이 기록 세션 (세션마다 처음 한 번, 343 §7)
var _notify_session := "-"


## 알림이 켜져 있다 (플러그인이 있고 권한을 받았다)
func notify_on() -> bool:
	return notify.available() and profile.settings.get("notify", false) == true


## 로비가 "알림 받을까요?"를 띄울까 (343 §3): 플러그인이 있고, 튜토리얼 뒤, 튜토리얼 아닌 판을 끝냈고, 이 기기에서 아직 안 물었다
func notify_ask_due() -> bool:
	var s := profile.settings
	return notify.available() and not needs_tutorial() and s.get("notify_due", false) == true \
		and not s.get("notify_asked", false)


## 묻는 창을 열었다: 기기마다 한 번 (열 때 저장)
func mark_notify_asked() -> void:
	profile.settings["notify_asked"] = true
	profile.settings["notify_due"] = false
	save()
	telemetry.track("push", "ask_shown")


## 묻는 창의 답 (343 §3): 알림 받기 → OS 권한 → 허용이면 켬. 괜찮아요·닫기 → 끔. cb(granted)
func answer_notify_ask(yes: bool, cb := Callable()) -> void:
	telemetry.track("push", "ask_yes" if yes else "ask_no")
	if yes:
		_request_notify_permission(cb)
		return
	_set_notify(false)
	if cb.is_valid():
		cb.call(false)


## 설정 "알림" 줄 (343 §4): 끄기 → 끄고 예약을 지움. 켜기 → OS 권한 → 허용이면 켬. cb(on) — 켜기를 거부당하면 false
func set_notify_enabled(on: bool, cb := Callable()) -> void:
	telemetry.track("push", "toggle_on" if on else "toggle_off")
	if on:
		_request_notify_permission(cb)
		return
	_set_notify(false)
	notify.cancel_all()
	if cb.is_valid():
		cb.call(false)


func _request_notify_permission(cb: Callable) -> void:
	if not notify.permission_result.is_connected(_on_notify_permission):
		notify.permission_result.connect(_on_notify_permission)
	_notify_waiting.append(cb)
	notify.request_permission()  # 앞 요청의 답이 오지 않았어도 다시 묻는다 — 첫 답이 기다리는 것을 모두 푼다


func _on_notify_permission(granted: bool) -> void:
	if _notify_waiting.is_empty():
		return
	var cbs := _notify_waiting
	_notify_waiting = []
	telemetry.track("push", "granted" if granted else "denied")
	_set_notify(granted)
	for cb: Callable in cbs:
		if cb.is_valid():
			cb.call(granted)


func _set_notify(on: bool) -> void:
	profile.settings["notify"] = on
	save()


## 앱이 뒤로 갈 때 (343 §2-1): 알림이 켜져 있으면 계획을 모두 예약한다. 예약한 수 (꺼져 있으면 0)
func notify_schedule() -> int:
	if not notify_on():
		return 0
	var plan := NotifyPlan.make(now(), device_utc_offset(), wafer_count(), Wafers.max_of(profile, meta), wafer_next_in(),
		int(meta.raw["wafers"]["regen_sec"]), daily_unlocked(), profile.milestone_wave)
	notify.cancel_all()  # 앞서 예약한 것 중 이번 계획에 없는 것(웨이퍼)이 남지 않게
	for it: Dictionary in plan:
		notify.schedule(it["id"], it["at"], it["title"], it["body"])
	if telemetry.session != _notify_session:
		_notify_session = telemetry.session
		telemetry.track("push", "scheduled", "", plan.size())
	return plan.size()


## 기기 시간대 오프셋(초). 서버 KST(`utc_offset_sec`)와 상관없이 알림은 기기 시각 기준 (343 §2-3, 1.0.10 최종 리뷰)
func device_utc_offset() -> int:
	if device_utc_offset_override != null:
		return int(device_utc_offset_override)
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


## 앱 시작·앞으로 올 때 (343 §2-1): 예약된 것과 떠 있는 것을 모두 지운다 (켜기와 상관없이)
func notify_clear() -> void:
	if notify.available():
		notify.cancel_all()


## 이름 창 "봤음" 요청: 보내는 중 (한 번에 하나), 거절되어 이번 실행 동안 멈춤 (278 §3·§5)
var _nick_intro_sending := false
var _nick_intro_off := false


## 서버 프로필을 받을 때 (278 §3): 기기 값만 참이면 서버에도 올린다 (이전 기기 사용자·실패한 요청 다시 보내기)
func _sync_nick_intro() -> void:
	if server != null and profile.settings.get("nick_intro_done", false) and not profile.nick_intro_seen:
		_send_nick_intro_seen()


## 조용한 meta nick_intro_seen (278 §4): 토스트·결과 화면 없음. BAD_REQUEST(op를 모르는 옛 서버)면 이번 실행 멈춤,
## 그 밖 실패(OFFLINE·LOGGED_OUT 등)는 다음 프로필 받기에서 다시
func _send_nick_intro_seen() -> void:
	if _nick_intro_sending or _nick_intro_off:
		return
	_nick_intro_sending = true
	server.request("nick_intro_seen", {}, func(ok: bool, m: Dictionary) -> void:
		_nick_intro_sending = false
		if not ok and m.get("code") == "BAD_REQUEST":
			_nick_intro_off = true)


## 안내·튜토리얼을 끝으로 저장 (완료·건너뛰기 모두, 93 §4·95 §3)
func finish_guide() -> void:
	profile.settings["guide_done"] = true
	var steps: Array = profile.settings["guide_steps"]
	for st in MatchGuide.TUTORIAL_STEPS:
		if not steps.has(st):
			steps.append(st)
	save()


## 튜토리얼 보상 (93 §4). 이미 받았으면 실패(DENIED)
func claim_tutorial(cb: Callable) -> void:
	if server != null:
		_request("tutorial_reward", {}, cb)
		return
	var items := Tutorial.grant(profile, meta, defs, rng)
	_local_done(not items.is_empty(), {"items": items}, cb)


## 판이 사는 노드 (248 §7-4): 판 결과·광고 2배는 판 장부가 있는 그 노드로 보낸다. 이 기기에서 연 판만, 몇 개만 기억
var _match_nodes := {}
const MATCH_NODES_MAX := 16


func note_match_node(match_id: String, node: String) -> void:
	if match_id == "" or not ServerProtocol.valid_node(node):
		return
	if _match_nodes.size() >= MATCH_NODES_MAX and not _match_nodes.has(match_id):
		_match_nodes.erase(_match_nodes.keys()[0])
	_match_nodes[match_id] = node


func match_node(match_id: String) -> String:
	return _match_nodes.get(match_id, "")


## 혼자 하기 설정. res = {match_id (서버 없으면 ""), config: MatchConfig}
func start_solo(cb: Callable) -> void:
	if server == null:
		# 판을 시작하며 웨이퍼를 쓴다 (119 §1). 모자라면 NO_WAFERS
		if not Wafers.spend(profile, meta, now()):
			_reply(cb, false, {"code": "NO_WAFERS"})
			return
		save()
		var c := MatchSetup.solo(profile, meta, defs, now(), rng.randi_range(1, 2147483646))
		_reply(cb, true, {"match_id": "", "config": c})
		return
	server.request("solo_start", {"difficulty": profile.difficulty}, func(ok: bool, m: Dictionary) -> void:
		if not ok or not m.get("config") is Dictionary:
			_failed(cb, m)
			return
		note_match_node(str(m.get("match_id", "")), str(m.get("node", "")))
		_reply(cb, true, {"match_id": str(m.get("match_id", "")), "config": ServerProtocol.config_from(m["config"])}))


## 오늘의 도전 (340 §1): 서버와 같은 조건 — 튜토리얼 보상을 받았거나, 건너뛰었어도 보상 판을 한 번 했다
func daily_unlocked() -> bool:
	return profile.tutorial_rewarded or profile.first_match_day != ""


## 오늘의 도전 보기 (342 §2-5). 서버가 있어야 한다 (없으면 OFFLINE). 받으면 daily에 두고 daily_changed.
## res = {day, ends_at_ms, modifiers, levels_by_grade, free_left, unlocked, me: {won, wave, rank} | null, pending, players,
## top: [{rank, nick: {a, n, num} | null (Nickname.full_text), won, wave, me?}]}
## quiet: 닿지 않아도 request_failed(로비 "서버에 닿지 않음" 토스트)를 내지 않는다 — 로비가 뒤에서 묻는 것 (342 §6-1 "조용히")
func daily_info(cb: Callable = Callable(), quiet := false) -> void:
	if server == null:
		_reply(cb, false, {"code": "OFFLINE"})
		return
	server.request("daily_info", {}, func(ok: bool, m: Dictionary) -> void:
		if not ok and not quiet:
			_note_failure(m)
		var d: Dictionary = ServerProtocol.ints(m)
		if ok:
			daily = d
			daily_changed.emit()
		_reply(cb, ok, d))


## 오늘의 도전 판 설정 (342 §2-2). 서버만 (없으면 OFFLINE). 하루 첫 판은 무료, 그 뒤 웨이퍼 (NO_WAFERS).
## res = {match_id, config: MatchConfig (modifiers 있음), day, modifiers, free}
func start_daily(cb: Callable) -> void:
	if server == null:
		_reply(cb, false, {"code": "OFFLINE"})
		return
	server.request("daily_start", {}, func(ok: bool, m: Dictionary) -> void:
		if not ok or not m.get("config") is Dictionary:
			_failed(cb, m)
			return
		note_match_node(str(m.get("match_id", "")), str(m.get("node", "")))
		var d: Dictionary = ServerProtocol.ints(m)
		_reply(cb, true, {"match_id": str(d.get("match_id", "")), "config": ServerProtocol.config_from(d["config"]),
			"day": int(d.get("day", -1)), "modifiers": d.get("modifiers", []), "free": d.get("free") == true}))


## 전투 탭 "오늘의 도전" 버튼을 보이나 (340 §6): 서버에 붙었고 열린 계정
func daily_visible() -> bool:
	return is_server() and daily_unlocked()


## 오늘 무료 판이 남았나 (342 §3-5): 마지막 daily_info의 날짜 번호(서버 값)와 프로필의 무료 판 날.
## daily_start 답의 프로필이 무료 판 날을 바꾸므로 다시 묻지 않아도 맞다. 정보가 없으면 false
func daily_free_left() -> bool:
	return daily.has("day") and profile.daily_free_day != int(daily["day"])


## 그날 알던 가장 좋은 내 기록 {won, wave} (없으면 {}): 순위표의 내 줄(재생 확인 뒤)과 이 앱에서 끝낸 판 중 좋은 것
func daily_best(p_day: int) -> Dictionary:
	var best := {}
	var me: Variant = daily.get("me") if int(daily.get("day", -1)) == p_day else null
	if me is Dictionary:
		best = {"won": me.get("won") == true, "wave": int(me.get("wave", 0))}
	if int(daily_played.get("day", -1)) == p_day and daily_beats(daily_played["won"], daily_played["wave"], best):
		best = {"won": daily_played["won"], "wave": daily_played["wave"]}
	return best


## 오늘의 도전 판이 끝났다 (340 §6 결과 창 "최고 기록!"): 그날 알던 가장 좋은 기록보다 좋으면 true. 이 앱의 기록을 고친다
func note_daily_result(p_day: int, won: bool, wave: int) -> bool:
	var better := daily_beats(won, wave, daily_best(p_day))
	if better:
		daily_played = {"day": p_day, "won": won, "wave": wave}
	return better


## 순위 기준 (340 §5): 이김이 먼저, 그다음 닿은 웨이브. best가 비면 늘 참
static func daily_beats(won: bool, wave: int, best: Dictionary) -> bool:
	if best.is_empty():
		return true
	var bw: bool = best.get("won", false)
	if won != bw:
		return won
	return wave > int(best.get("wave", 0))


## 서버 없이 가짜 협동(랜덤·친구)을 열 때 웨이퍼를 쓴다 (119 §4). 서버가 있으면 서버가 매칭 성립 때 쓰므로 참
func spend_coop_local() -> bool:
	if server != null:
		return true
	if not Wafers.spend(profile, meta, now()):
		return false
	save()
	return true


## 다이아로 웨이퍼 충전 (119 §2)
func refill_wafers(cb: Callable) -> void:
	if server != null:
		_request("wafer_refill", {}, cb)
		return
	_local_done(Wafers.refill(profile, meta, now()), {}, cb)


func wafer_count() -> int:
	return Wafers.count(profile, meta, now())


func wafer_next_in() -> int:
	return Wafers.next_in(profile, meta, now())


func can_play() -> bool:
	return Wafers.can_play(profile, meta, now())


## 판 보상. 서버가 있으면 녹화와 결과 청구를 올리고, 서버가 싼 검사 뒤 바로 지급한다 (224 §3, 재생은 뒤에서).
## 보류면 ok=false, code HELD.
## 서버가 없으면 result(MatchRewards.result_from_state)로 계산한다 (19 §4 포기 규칙 포함). res.reward = {gold, xp, bonus_xp, items, first_win}
func match_reward(match_id: String, recording: Dictionary, result: Dictionary, forfeit: bool, cb: Callable) -> void:
	if server == null:
		var reward := MatchRewards.boosted(profile, meta, MatchRewards.forfeit_or_result(meta, result, forfeit))
		reward = MatchRewards.first_match_bonus(profile, meta, day(), reward)  # 189 §2-1
		MatchRewards.apply(profile, meta, now(), reward, false)
		_local_cards(recording, result, forfeit, reward)
		save()
		_reply(cb, true, {"reward": reward})
		match_reward_done.emit(match_id, true, reward, "")
		return
	if match_id == "":
		_reply(cb, false, {"code": "UNKNOWN_MATCH"})
		return
	# 224 §3-1: 기기가 계산한 결과(청구)를 같이 보낸다. 서버는 싼 검사 뒤 바로 지급하고 재생은 뒤에서
	var args := {"match_id": match_id, "recording": recording, "forfeit": forfeit, "result": MatchRewards.claim(result)}
	server.request("match_result", args, func(ok: bool, m: Dictionary) -> void:
		var reward: Dictionary = ServerProtocol.ints(m.get("reward", {})) if ok else {}
		if not ok:
			_note_failure(m)
		_reply(cb, ok, ServerProtocol.ints(m))
		match_reward_done.emit(match_id, ok, reward, "" if ok else str(m.get("code", ""))), true, match_node(match_id))


## 결과 창에 바로 보일 추정 보상 (224 §7-1). 서버가 없으면 match_reward가 곧바로 확정하므로 쓰지 않아도 된다
func estimate_reward(recording: Dictionary, result: Dictionary, forfeit: bool) -> Dictionary:
	var cfg: Dictionary = recording.get("config", {})
	var coop: bool = cfg.has("solo") and not cfg["solo"] and not cfg.get("tutorial", false)
	# 335: 튜토리얼·오늘의 도전(340 §1 — 녹화 설정에 modifiers)은 돌파 보상을 세지 않는다 (서버와 같다)
	var no_milestone: bool = cfg.get("tutorial", false) or cfg.has("modifiers")
	return MatchRewards.estimate(profile, meta, day(), result, forfeit, coop, no_milestone)


## 판 보상 카드·하루 첫 승리 상자 (213 §2~§4)를 지급하고 reward에 items·first_win을 더한다.
## 협동 = 녹화 설정이 혼자·튜토리얼이 아님, 쓴 유닛 = result.units[result.seat]
func _local_cards(recording: Dictionary, result: Dictionary, forfeit: bool, reward: Dictionary) -> void:
	var cfg: Dictionary = recording.get("config", {})
	var coop: bool = cfg.has("solo") and not cfg["solo"] and not cfg.get("tutorial", false)
	var units: Array = result.get("units", [])
	var seat: int = result.get("seat", 0)
	var used: Array = units[seat] if seat < units.size() else []
	var items := MatchRewards.pick_cards(meta, defs, MatchRewards.card_count(meta, result, coop, forfeit), used, rng)
	MatchRewards.grant_cards(profile, items)
	# 266 §3-2: 광고 보상 2배의 보너스 카드는 상자 아이템과 합치기 전에 판 카드로 정한다
	reward["double_cards"] = MatchRewards.double_cards(defs, items)
	var win: bool = not forfeit and result["outcome"] == SimConst.Outcome.WIN
	var box := MatchRewards.first_win_items(profile, meta, defs, win, day(), rng)
	reward["items"] = BoxOpener.merge(items + box, defs)
	reward["first_win"] = not box.is_empty()
	# 335 §1: 웨이브 돌파 보상 (튜토리얼 판 제외). 꼬리표가 남게 합친 뒤에 붙인다
	var got := [] if cfg.get("tutorial", false) else \
			MatchRewards.grant_milestones(profile, meta, defs, MatchRewards.cleared(result, forfeit), rng)
	reward["items"] += got
	reward["milestones"] = MatchRewards.milestones_of(got)


## 광고 보상 2배 지급 (광고는 이미 봤다, 266 §3-2): 골드 한 번 더 + 판 카드 전부 한 번 더.
## res.reward = {gold: 더 받은 골드, xp: 0, items: 보너스 카드}, res.items = 보너스 카드. 하루 횟수를 넘으면 DENIED
func double_reward(match_id: String, reward: Dictionary, cb: Callable) -> void:
	if server == null:
		if not Shop.ad_available(profile, meta, "double_reward", day()):
			_reply(cb, false, {"code": "DENIED"})
			return
		Shop.grant_ad(profile, meta, defs, "double_reward", day(), rng)
		var extra := MatchRewards.apply(profile, meta, now(), {"gold": reward["gold"], "xp": 0}, false)
		var cards: Array = reward.get("double_cards", [])
		MatchRewards.grant_cards(profile, cards)
		extra["items"] = cards.duplicate(true)
		save()
		_reply(cb, true, {"reward": extra, "items": cards.duplicate(true)})
		return
	var args := {"kind": "double_reward", "match_id": match_id}
	_put_nonce(args, "double_reward")
	_ad_request("ad_reward", args, func(ok: bool, res: Dictionary) -> void:
		_ad_refused(ok, res)
		_reply(cb, ok, res), true, match_node(match_id))


## 광고 뒤 서버 요청 (264 §4-4): 서버가 AD_PENDING(서버 측 확인 콜백이 아직)이면 잠깐 뒤 다시, AD_PENDING_TRIES번까지
func _ad_request(op: String, args: Dictionary, cb: Callable, retry := false, node := "", left := AD_PENDING_TRIES) -> void:
	server.request(op, args, func(ok: bool, m: Dictionary) -> void:
		if not ok and m.get("code") == "AD_PENDING" and left > 0:
			_ad_retries.append({"t": AD_PENDING_WAIT_SEC, "op": op, "args": args, "cb": cb, "retry": retry,
				"node": node, "left": left - 1})
			return
		if not ok:
			_note_failure(m)
		_reply(cb, ok, ServerProtocol.ints(m)), retry, node)


func _advance_ad_retries(delta_sec: float) -> void:
	if _ad_retries.is_empty() or server == null:
		return
	var due := []
	for r: Dictionary in _ad_retries:
		r["t"] = float(r["t"]) - delta_sec
		if float(r["t"]) <= 0.0:
			due.append(r)
	for r: Dictionary in due:
		_ad_retries.erase(r)
		_ad_request(r["op"], r["args"], r["cb"], r["retry"], r["node"], r["left"])


## 이번 광고의 확인 번호를 요청에 싣고 지운다 (한 번만 쓴다)
func _put_nonce(args: Dictionary, kind: String) -> void:
	var n: String = _ad_nonce.get(kind, "")
	_ad_nonce.erase(kind)
	if n != "":
		args["nonce"] = n


## 서버가 광고 확인으로 거절했나 → ad_fail_code (264 §5-2 "광고 확인이 늦어지고 있어요")
func _ad_refused(ok: bool, res: Dictionary) -> bool:
	if ok or not AD_SERVER_CODES.has(res.get("code")):
		return false
	ad_fail_code = AD_UNVERIFIED_CODE
	return true


## 실패 안내 글자 키 (264 §5-2)
func ad_fail_text() -> String:
	match ad_fail_code:
		AdService.NO_FILL, AdService.FAILED, AdService.TIMEOUT:
			return "AD_LOAD_FAILED"
		AdService.UNAVAILABLE:
			return "AD_UNAVAILABLE"
		AD_UNVERIFIED_CODE:
			return "AD_CHECK_FAILED"
		AD_OFFLINE_CODE:
			return "SERVER_UNREACHABLE"
		AD_RATE_LIMITED_CODE:
			return "RATE_LIMITED"
		AD_SERVER_CODE:
			return "AD_UNAVAILABLE"
	return "AD_NOT_FINISHED"


## 플레이 기록 `ad`의 결과 낱말: 실패 까닭을 알면 `failed_<자세히>` (336 §1)
static func ad_result_word(code: String, detail: String) -> String:
	if code == AdService.FAILED and detail != "":
		return "failed_" + detail
	return code.to_lower()


## 플레이 기록 `ad` (264 §8): 자리, 결과, 누름부터 ms
func _track_ad(kind: String, result: String) -> void:
	telemetry.track("ad", kind, result, maxi(0, Time.get_ticks_msec() - _ad_started_ms))


func _set_ads(a: AdService) -> void:
	if ads != null:
		for c in [[ads.finished, _on_ads_finished], [ads.loading, _on_ads_loading]]:
			if (c[0] as Signal).is_connected(c[1]):
				(c[0] as Signal).disconnect(c[1])
	ads = a
	ads.finished.connect(_on_ads_finished)
	ads.loading.connect(_on_ads_loading)


func _on_ads_loading(on: bool) -> void:
	ad_loading.emit(on)


func _request(op: String, args: Dictionary, cb: Callable, retry := false, node := "") -> void:
	server.request(op, args, func(ok: bool, m: Dictionary) -> void:
		if not ok:
			_note_failure(m)
		_reply(cb, ok, ServerProtocol.ints(m)), retry, node)


func _local_done(ok: bool, res: Dictionary, cb: Callable) -> void:
	if ok:
		save()
	else:
		res["code"] = "DENIED"
	_reply(cb, ok, res)


func _failed(cb: Callable, m: Dictionary) -> void:
	_note_failure(m)
	_reply(cb, false, m)


func _note_failure(m: Dictionary) -> void:
	if m.get("code") == "OFFLINE":
		# 서버가 요청이 잦다고 끊었으면 그 까닭을 (287 §6), 아니면 OFFLINE
		request_failed.emit(str(m.get("reason", "OFFLINE")))


func _reply(cb: Callable, ok: bool, res: Dictionary) -> void:
	if cb.is_valid():
		cb.call(ok, res)


## 결제 요청 (15 §7). 이미 기다리는 결제가 있거나 살 수 없으면 false
func purchase(id: String) -> bool:
	if purchase_pending != "" or not Shop.can_buy(profile, meta, id, now()):
		return false
	purchase_pending = id
	profile_changed.emit()
	iap.purchase(id)
	return true


func _set_iap(s: IapService) -> void:
	if iap != null:
		for c in [[iap.purchased, _on_purchased], [iap.unfinished, _on_unfinished],
				[iap.products_changed, _on_products_changed]]:
			if (c[0] as Signal).is_connected(c[1]):
				(c[0] as Signal).disconnect(c[1])
	iap = s
	iap.purchased.connect(_on_purchased)
	iap.unfinished.connect(_on_unfinished)
	iap.products_changed.connect(_on_products_changed)


## 결제 창 결과 (215 §3-2의 2.)
func _on_purchased(id: String, ok: bool, receipt: String, code: String) -> void:
	if id != purchase_pending:
		# 화면을 오가는 사이 늦게 온 성공: 돈을 냈으니 끝나지 않은 거래처럼 보낸다
		if ok and receipt != "":
			_on_unfinished(id, receipt)
		return
	if not ok:
		purchase_pending = ""
		profile_changed.emit()
		if code == "ALREADY_OWNED":
			# 구글: 같은 상품의 끝나지 않은 구매가 있다 → 찾아서 보내면 지급·소비된다
			iap.restore()
		purchase_finished.emit(id, false, [], code if code != "" else "FAILED")
		return
	if server != null:
		purchase_verifying.emit(id)
		_submit(id, receipt, true)
		return
	purchase_pending = ""
	var items := []
	var granted := Shop.grant_product(profile, meta, defs, id, now(), rng, items)
	if granted:
		save()
		iap.finish(id, receipt)
	else:
		profile_changed.emit()
	purchase_finished.emit(id, granted, items, "" if granted else "DENIED")


## 서버가 영수증을 확인하고 지급한다 (retry: 다시 보내도 한 번만 준다). 답이 와야 거래를 끝낸다 (215 §3-2의 3.)
## 같은 영수증이 이미 가는 중이면 다시 보내지 않고 "버튼에서 왔음"만 더한다 — iOS는 시작 때의 끝나지 않은 거래 목록이
## 방금 산 거래를 결제 창 결과보다 먼저 알릴 수 있다 (최종 리뷰 I1: 버튼 대기가 풀리지 않던 것)
func _submit(id: String, receipt: String, from_button: bool) -> void:
	if _submitting.has(receipt):
		_submitting[receipt]["button"] = _submitting[receipt]["button"] or from_button
		return
	var state := {"button": from_button}
	_submitting[receipt] = state
	server.request("purchase", {"product": id, "receipt": receipt}, func(granted: bool, m: Dictionary) -> void:
		_submitting.erase(receipt)
		_on_purchase_reply(id, receipt, state["button"], granted, m), true)


func _on_purchase_reply(id: String, receipt: String, from_button: bool, granted: bool, m: Dictionary) -> void:
	var code := "" if granted else str(m.get("code", "FAILED"))
	# 지급됨(처음·이미) 또는 다른 계정에 이미 지급 → 끝낸다. 확인 못 함·틀림·살 수 없음 → 스토어가 다음에 다시 준다
	if granted or code == "RECEIPT_USED":
		iap.finish(id, receipt)
	if from_button and purchase_pending == id:
		purchase_pending = ""
	profile_changed.emit()
	var dup: bool = granted and m.get("dup") == true
	# 시작·복원 때 찾은 것: 새로 받았거나 다른 계정 것일 때만 알린다 (이미 받은 것·다음에 다시 할 것은 조용히).
	# 다른 계정 것은 한 번만 — iOS 복원은 지난 시즌 패스까지 모두 다시 준다 (최종 리뷰 M6)
	var used_quiet := not from_button and code == "RECEIPT_USED" and _used_told
	if code == "RECEIPT_USED" and not from_button:
		_used_told = true
	if (from_button or (granted and not dup) or code == "RECEIPT_USED") and not used_quiet:
		purchase_finished.emit(id, granted, ServerProtocol.ints(m.get("items", [])) if granted else [], code)


## 끝나지 않은 거래 (215 §3-2의 4.): 로비가 뜬 뒤 서버에 보낸다. 서버가 없으면 무시 (가짜 결제는 내지 않는다)
func _on_unfinished(id: String, receipt: String) -> void:
	_restore_quiet = 0.0
	_restore_seen = true
	if server == null or receipt == "":
		return
	if not _lobby_ready:
		for u in _unfinished:
			if u["receipt"] == receipt:
				return
		_unfinished.append({"id": id, "receipt": receipt})
		return
	_submit(id, receipt, false)


## 로비가 떴다 (App.show_lobby): 시작 로그인(201)에서 계정을 고른 뒤라 모아 둔 거래를 보낸다
func lobby_ready() -> void:
	_lobby_ready = true
	var q := _unfinished
	_unfinished = []
	for u in q:
		_on_unfinished(u["id"], u["receipt"])


## 설정 "구매 복원" (215 §3-5). 복원할 수 없으면 false
func restore_purchases() -> bool:
	if not iap.can_restore():
		return false
	_used_told = false
	restoring = true
	_restore_seen = false
	_restore_age = 0.0
	_restore_quiet = 0.0
	iap.restore()
	return true


## 복원 끝 판단 (224 §8): 로비 step이 부른다. 보내는 중인 영수증이 있으면 조용한 시간을 세지 않는다
func restore_step(delta: float) -> void:
	if not restoring:
		return
	_restore_age += delta
	if _submitting.is_empty():
		_restore_quiet += delta
	else:
		_restore_quiet = 0.0
	var quiet := _restore_quiet >= RESTORE_QUIET and (_restore_seen or _restore_age >= RESTORE_MIN)
	if quiet or _restore_age >= RESTORE_MAX:
		restoring = false
		restore_finished.emit()


func _on_products_changed() -> void:
	profile_changed.emit()


## 광고 자리를 쓸 수 있나 (264 §5-1): 광고 건너뛰기 보유자이거나 이 기기에서 광고를 보여 줄 수 있다
func ad_usable() -> bool:
	return profile.ad_free or ads.available()


## 보상형 광고 요청 (15 §7). 다른 광고를 기다리는 중이거나 오늘 끝났거나 광고를 쓸 수 없으면 false.
## ad_free면 광고 없이 바로 끝난 것으로 처리한다. 진짜 광고면 확인 번호를 만들어 싣는다 (264 §4-4)
func show_ad(kind: String) -> bool:
	if ad_pending != "" or not Shop.ad_available(profile, meta, kind, day()) or not ad_usable():
		return false
	ad_pending = kind
	ad_fail_code = ""
	_ad_started_ms = Time.get_ticks_msec()
	if profile.ad_free:
		_ad_nonce.erase(kind)
		_track_ad(kind, "skip")
		_on_ad_finished(kind, true)
		return true
	var nonce := new_ad_nonce()
	_ad_nonce[kind] = nonce
	ads.set_verification(account_id(), "%s.%s" % [kind, nonce])
	profile_changed.emit()
	ads.show_rewarded(kind)
	return true


## 광고 확인 번호: 16바이트 난수 → 32자 16진수 (264 §7-1)
static func new_ad_nonce() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


## 광고 서비스가 끝냄: 기록·까닭을 남기고 흐름으로
func _on_ads_finished(kind: String, rewarded: bool) -> void:
	if kind != ad_pending:
		return
	if not rewarded:
		ad_fail_code = ads.last_code if ads.last_code != "" else AdService.CANCELLED
		_ad_nonce.erase(kind)
	_track_ad(kind, "rewarded" if rewarded else ad_result_word(ad_fail_code, ads.last_detail))
	_on_ad_finished(kind, rewarded)


func _on_ad_finished(kind: String, rewarded: bool) -> void:
	if kind != ad_pending:
		return
	if kind == DailyShop.AD_KIND:
		_finish_refresh(rewarded)
		return
	# 결과 창 2배(지급은 double_reward 요청)·다시 도전(339 §7)은 광고 끝만 알린다 — 서버 ad_reward·로컬 지급 없음
	var notify_only := kind == "double_reward" or kind == Shop.RETRY_AD_KIND
	if kind == Shop.RETRY_AD_KIND:
		_ad_nonce.erase(kind)  # 뒤따르는 요청이 없다 (SSV 콜백은 서버가 ad_views에 적기만, 339 §6)
	if rewarded and not notify_only and server != null:
		# 서버가 하루 횟수를 보고 지급한다. 응답까지 ad_pending을 둔다 (두 번 요청 막기)
		var args := {"kind": kind}
		_put_nonce(args, kind)
		_ad_request("ad_reward", args, func(ok: bool, m: Dictionary) -> void:
			ad_pending = ""
			profile_changed.emit()
			if not _ad_refused(ok, m) and not ok:
				# 321 §1-1: 확인 거절 밖의 실패(DENIED·OFFLINE…)도 받은 것이 없다 — 빈 보상 창 대신 안내
				ad_fail_code = AD_SERVER_CODE
				if m.get("code") == "OFFLINE":
					ad_fail_code = AD_RATE_LIMITED_CODE if m.get("reason") == "RATE_LIMITED" else AD_OFFLINE_CODE
			var got: Array = m.get("items", []) if ok else []
			ad_finished.emit(kind, ok, got))
		return
	ad_pending = ""
	var items := []
	if rewarded and not notify_only:
		items = Shop.grant_ad(profile, meta, defs, kind, day(), rng, now())
		save()
	else:
		profile_changed.emit()
	ad_finished.emit(kind, rewarded, items)
