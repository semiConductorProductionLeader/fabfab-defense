class_name MetaContext
extends RefCounted
## 로비·결과 화면이 함께 쓰는 것 (구현사항 15 §3). 테스트는 setup으로 저장소·시계·난수를 넣는다.

signal profile_changed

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
var rng: RandomNumberGenerator
var clock: Callable
var utc_offset_sec := 0


static func create_default() -> MetaContext:
	var c := MetaContext.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	c.setup(LocalMetaStore.new(), func() -> int: return int(Time.get_unix_time_from_system()), rng)
	c.utc_offset_sec = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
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


func now() -> int:
	return clock.call()


func day() -> String:
	return Shop.day_key(now(), utc_offset_sec)


## 프로필을 바꾼 뒤 부른다. 화면이 다시 그리도록 profile_changed를 낸다
func save() -> bool:
	var ok := store.save_profile(profile)
	if not ok:
		printerr("profile save failed")
	profile_changed.emit()
	return ok
