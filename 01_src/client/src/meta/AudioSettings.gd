class_name AudioSettings
extends RefCounted
## 소리 크기 설정 → 오디오 버스 (구현사항 15 §5 바뀜 1). 게임에 소리는 아직 없다 (사운드는 뒤로 미룸) —
## 버스만 맞춰 두어 나중에 효과음은 SFX, 배경음은 BGM 버스로 내보내면 설정이 그대로 먹는다.
## 버스 배치는 res://default_bus_layout.tres (Master 아래 SFX·BGM). 파일을 못 읽으면 ensure_buses가 만든다.

const BUS_SFX := &"SFX"
const BUS_BGM := &"BGM"
## 설정 키 → 버스
const BUSES := {"sfx_volume": BUS_SFX, "bgm_volume": BUS_BGM}
## 기본 크기 (0~100). 처음부터 끝까지 올리지 않는다 — 휴대폰 스피커에서 첫 소리가 너무 크지 않게
const DEFAULT_VOLUME := 80
const MAX_VOLUME := 100
## 0이 아닌 가장 작은 값의 크기 (dB) 아래는 들리지 않는다. 0은 버스를 끈다(mute)
const MIN_DB := -60.0


## 0~100 → dB. 사람 귀에 고르게 들리도록 제곱 곡선 (50 → 약 -12dB, 80 → 약 -3.9dB), 0은 -80
static func volume_db(v: int) -> float:
	var c := clampi(v, 0, MAX_VOLUME)
	if c == 0:
		return -80.0
	return maxf(MIN_DB, linear_to_db(pow(c / float(MAX_VOLUME), 2.0)))


## 설정 값 읽기 (없거나 이상하면 기본, 범위 밖이면 자름)
static func volume(settings: Dictionary, key: String) -> int:
	return clamp_volume(settings.get(key, DEFAULT_VOLUME))


static func clamp_volume(v: Variant) -> int:
	if v is int or v is float:
		return clampi(int(round(v)), 0, MAX_VOLUME)
	return DEFAULT_VOLUME


## 버스가 없으면 Master 아래에 만든다 (레이아웃 파일이 없거나 다른 레이아웃이 들어온 경우)
static func ensure_buses() -> void:
	for bus: StringName in [BUS_SFX, BUS_BGM]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, &"Master")


## 설정의 두 크기를 버스에 넣는다 (앱 시작, 슬라이더를 움직일 때마다)
static func apply(settings: Dictionary) -> void:
	ensure_buses()
	for key: String in BUSES:
		set_bus(BUSES[key], volume(settings, key))


static func set_bus(bus: StringName, v: int) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i == -1:
		return
	AudioServer.set_bus_volume_db(i, volume_db(v))
	AudioServer.set_bus_mute(i, clampi(v, 0, MAX_VOLUME) == 0)


## 크기 키 → 다시 켤 때 돌아갈 크기 키 ("sfx_volume" → "sfx_restore")
static func restore_key(key: String) -> String:
	return key.trim_suffix("_volume") + "_restore"


## 슬라이더를 끄는 중 (저장하지 않음): 값만 바꾸고 버스에 바로 넣는다
static func preview(settings: Dictionary, key: String, v: int) -> void:
	settings[key] = clampi(v, 0, MAX_VOLUME)
	set_bus(BUSES[key], settings[key])


## 손을 뗐을 때: 0이 아니면 다시 켤 값으로 기억한다 (저장은 부르는 쪽)
static func commit(settings: Dictionary, key: String) -> void:
	var v := volume(settings, key)
	settings[key] = v
	if v > 0:
		settings[restore_key(key)] = v
	set_bus(BUSES[key], v)


## 아이콘을 눌렀을 때: 켜져 있으면 지금 값을 기억하고 0, 꺼져 있으면 기억한 값으로 (없으면 기본)
static func toggle_mute(settings: Dictionary, key: String) -> void:
	var v := volume(settings, key)
	var rk := restore_key(key)
	if v > 0:
		settings[rk] = v
		settings[key] = 0
	else:
		var r := clamp_volume(settings.get(rk, DEFAULT_VOLUME))
		settings[key] = r if r > 0 else DEFAULT_VOLUME
	set_bus(BUSES[key], settings[key])
