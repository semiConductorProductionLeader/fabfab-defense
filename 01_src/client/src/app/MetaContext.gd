class_name MetaContext
extends RefCounted
## 로비·결과 화면이 함께 쓰는 것 (구현사항 15 §3). 테스트는 setup으로 저장소·시계·난수를 넣는다.

signal profile_changed
## 결제가 끝났다. granted = 결제 성공 + 지급까지 됨 (15 §7)
signal purchase_finished(id: String, granted: bool)
## 광고가 끝났다. 상점 광고(gold·free_box)는 지급까지 한 뒤 받은 항목을 넘긴다. double_reward는 items 빈 배열
signal ad_finished(kind: String, rewarded: bool, items: Array)

## 데이터는 바뀌지 않으므로 프로세스에서 한 번만 읽는다
static var _raw_cache: Dictionary = {}
static var _defs_cache: Defs = null

var raw: Dictionary
var meta: MetaDefs
var defs: Defs
var vd: ViewData
var store: MetaStore
var profile: Profile
var ads: AdService
var iap: IapService
var matchmaker: Matchmaker
## 서버 주소 ("" = 서버 없음, 가짜 매칭)
var server_url := ""
## 재접속 정보 (구현사항 27 §6). 시계는 now()
var resume: ResumeStore
## 게스트 계정 (구현사항 29 §5). setup은 메모리, create_default만 파일
var accounts: AccountStore
## 프로필 서버 동기화. 서버 주소가 있을 때만 (use_server)
var sync: ProfileSync
## () -> ServerConnection (테스트가 가짜 연결로 바꾼다)
var connection_factory: Callable = func() -> ServerConnection: return ServerConnection.new()
var rng: RandomNumberGenerator
var clock: Callable
var utc_offset_sec := 0
## 결제 결과를 기다리는 상품 id ("" = 없음). 화면을 새로 만들어도 남도록 여기 둔다 (4b 최종 리뷰 I1)
var purchase_pending := ""
## 결과를 기다리는 광고 종류 ("" = 없음) (4b 최종 리뷰 I2)
var ad_pending := ""


static func create_default() -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	c.setup(LocalMetaStore.new(), func() -> int: return int(Time.get_unix_time_from_system()), rng)
	c.utc_offset_sec = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	c.accounts = AccountStore.new(AccountStore.DEFAULT_PATH)
	return c


func setup(p_store: MetaStore, p_clock: Callable, p_rng: RandomNumberGenerator) -> void:
	if _raw_cache.is_empty():
		_raw_cache = DataFiles.load_raw()
		_defs_cache = DefsLoader.build(_raw_cache)
	raw = _raw_cache
	defs = _defs_cache
	meta = MetaDefs.new(raw["meta"])
	vd = ViewData.new(raw)
	store = p_store
	clock = p_clock
	rng = p_rng
	profile = store.load_profile(meta)
	ads = FakeAds.new()
	iap = FakeIap.new()
	matchmaker = FakeMatchmaker.new()
	resume = ResumeStore.new()
	accounts = AccountStore.new()
	resume.now_unix_fn = func() -> int: return now()
	iap.purchased.connect(_on_purchased)
	ads.finished.connect(_on_ad_finished)


## 서버 매칭을 쓴다 (구현사항 25 §6). 빈 주소면 가짜 매칭 그대로
func use_server(url: String) -> void:
	if url == "":
		return
	server_url = url
	var mm := ServerMatchmaker.new(url, func() -> Dictionary: return ServerProtocol.meta_of(profile, meta, defs, now()))
	mm.connection_factory = func() -> ServerConnection: return connection_factory.call()
	mm.accounts = accounts
	matchmaker = mm
	sync = ProfileSync.new(url, accounts, func() -> Profile: return profile)
	sync.connection_factory = func() -> ServerConnection: return connection_factory.call()
	sync.adopted.connect(_on_adopted)
	sync.start()


## 매 프레임 (App._process): 프로필 동기화
func advance(delta_sec: float) -> void:
	if sync != null:
		sync.advance(delta_sec)


## 서버 프로필이 더 새것: 같은 Profile 객체에 넣고 로컬에 저장 (rev를 올리지 않는다, 29 §5)
func _on_adopted(data: Dictionary, rev: int) -> void:
	profile.copy_from(Profile.from_dict(ServerProtocol.ints(data), meta))
	profile.rev = rev
	if not store.save_profile(profile):
		printerr("profile save failed")
	profile_changed.emit()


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


## 프로필을 바꾼 뒤 부른다. rev를 올리고 서버 동기화를 표시한다 (29 §5).
## 화면이 다시 그리도록 profile_changed를 낸다
func save() -> bool:
	profile.rev += 1
	var ok := store.save_profile(profile)
	if not ok:
		printerr("profile save failed")
	if sync != null:
		sync.mark_dirty()
	profile_changed.emit()
	return ok


## 결제 요청 (15 §7). 이미 기다리는 결제가 있거나 살 수 없으면 false
func purchase(id: String) -> bool:
	if purchase_pending != "" or not Shop.can_buy(profile, meta, id, now()):
		return false
	purchase_pending = id
	profile_changed.emit()
	iap.purchase(id)
	return true


func _on_purchased(id: String, ok: bool) -> void:
	if id != purchase_pending:
		return
	purchase_pending = ""
	var granted := ok and Shop.grant_product(profile, meta, defs, id, now(), rng)
	if granted:
		save()
	else:
		profile_changed.emit()
	purchase_finished.emit(id, granted)


## 보상형 광고 요청 (15 §7). 다른 광고를 기다리는 중이거나 오늘 끝났으면 false.
## ad_free면 광고 없이 바로 끝난 것으로 처리한다
func show_ad(kind: String) -> bool:
	if ad_pending != "" or not Shop.ad_available(profile, meta, kind, day()):
		return false
	ad_pending = kind
	if profile.ad_free:
		_on_ad_finished(kind, true)
		return true
	profile_changed.emit()
	ads.show_rewarded(kind)
	return true


func _on_ad_finished(kind: String, rewarded: bool) -> void:
	if kind != ad_pending:
		return
	ad_pending = ""
	var items := []
	if rewarded and kind != "double_reward":
		items = Shop.grant_ad(profile, meta, defs, kind, day(), rng)
		save()
	else:
		profile_changed.emit()
	ad_finished.emit(kind, rewarded, items)
