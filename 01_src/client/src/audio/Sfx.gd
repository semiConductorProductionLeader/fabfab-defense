class_name Sfx
extends Node
## 효과음·배경음 재생 (구현사항 256 §3). 보기 전용 — Sim은 소리를 모른다.
## autoload 없이 (01 §2): 처음 쓸 때 씬 트리 뿌리에 미뤄서 붙는다. 트리에 들기 전에도 판정(간격·동시 수)은 하고,
## 실제 소리만 트리 안에서 낸다. 파일이 없으면(아직 안 만듦) 조용히 넘어간다 — 판정은 파일과 무관하게 같다.

## 목소리 판 크기 (AudioStreamPlayer 수, 버스 SFX)
const POOL := 10
## 잦은 전투 소리(prio 0)는 모두 합쳐 이만큼까지
const LOW_VOICES := 5
## 배경음 엇갈려 흐리기 (초), 흐린 끝 크기
const FADE_SEC := 0.8
const BGM_FLOOR_DB := -40.0
## UiButton.sfx에 넣으면 소리 없음
const NONE := &"none"

## false면 아무 소리도 내지 않는다 (판정도 없음)
static var enabled := true
## 테스트: 켜 두면 판정을 통과한 효과음 id를 recorded에 적는다
static var record := false
static var recorded: Array[StringName] = []
static var _inst: Sfx

## 시계 (초). 테스트가 바꾼다
var now_fn := func() -> float: return Time.get_ticks_msec() / 1000.0
var _players: Array[AudioStreamPlayer] = []
## 나는 중인 목소리 {id, prio, start, until, p(플레이어 번호)}
var _voices: Array[Dictionary] = []
## id → 마지막으로 낸 때
var _last := {}
## 파일 자리 → 스트림 (없음 = null도 기억)
var _streams := {}
## 배경음: 플레이어 둘, 지금 자리, 흐리기 {from, to, t, stop}
var _bgm: Array[AudioStreamPlayer] = []
var _bgm_fade: Array[Dictionary] = [{}, {}]
var _bgm_cur := -1
var bgm_slot := &""
## 곡이 여럿인 자리 (256 바뀜 4): 지금 자리의 곡들, 지금 곡 번호, 자리 → 다음에 시작할 곡 번호
var _bgm_list: Array[AudioStream] = []
var _bgm_track := 0
var _track_next := {}


## 하나뿐인 재생 노드 (없으면 만들어 뿌리에 미뤄 붙인다). 씬 트리가 없으면 null
static func instance() -> Sfx:
	if _inst != null and is_instance_valid(_inst) and not _inst.is_queued_for_deletion():
		return _inst
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	_inst = Sfx.new()
	_inst.name = "Sfx"
	tree.root.add_child.call_deferred(_inst)
	return _inst


## 효과음 (256 §3). opts: db(더할 dB), pitch(곱할 높낮이). 판정을 통과했으면 true
static func play(id: StringName, opts: Dictionary = {}) -> bool:
	if not enabled or id == &"" or id == NONE:
		return false
	var s := instance()
	return s != null and s.play_id(id, opts)


## 배경음 자리 (256 §3-1). &"" = 흐려 멈춤
static func bgm(slot: StringName) -> void:
	var s := instance()
	if s != null:
		s.play_bgm(slot)


## 광고가 화면을 덮는 동안 (264 §5-3): 마스터 버스를 끄고 배경음을 멈춘다. 끄면 전의 마스터 상태로 되돌린다
static var ad_paused := false
static var _master_mute_before := false


static func ad_pause(on: bool) -> void:
	if on == ad_paused:
		return
	ad_paused = on
	var master := AudioServer.get_bus_index(&"Master")
	if master >= 0:
		if on:
			_master_mute_before = AudioServer.is_bus_mute(master)
			AudioServer.set_bus_mute(master, true)
		else:
			AudioServer.set_bus_mute(master, _master_mute_before)
	if _inst != null and is_instance_valid(_inst):
		for b in _inst._bgm:
			b.stream_paused = on


## 앱 시작 때 (256 바뀜 2): 재생 노드를 바로 붙이고 효과음 파일을 모두 읽어 둔다.
## 그러지 않으면 처음 누를 때 노드를 만들어 한 박자 늦게 붙으니 첫 소리가 빠지고, 소리마다 처음 한 번은 디스크에서 읽느라 늦다
static func warm_up() -> void:
	var s := instance()  # 다음 틈에 뿌리에 붙는다 — 사람이 처음 누르기 전
	if s == null:
		return
	for id: String in SoundList.sfx_ids():
		s._stream(SoundList.sfx_path(StringName(id)))


## UiButton이 아닌 버튼에 누름 소리를 단다 (256 §5)
static func hook_button(b: BaseButton, id: StringName = &"ui_tap") -> void:
	b.pressed.connect(func() -> void: Sfx.play(id))


func _init() -> void:
	AudioSettings.ensure_buses()
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = AudioSettings.BUS_SFX
		add_child(p)
		_players.append(p)
	for i in 2:
		var b := AudioStreamPlayer.new()
		b.bus = AudioSettings.BUS_BGM
		b.finished.connect(_on_bgm_finished.bind(i))
		add_child(b)
		_bgm.append(b)


## 판정·나는 중 기록을 비운다 (테스트)
func reset() -> void:
	for p in _players:
		p.stop()
	_voices.clear()
	_last.clear()
	recorded.clear()


func voice_count(id: StringName = &"") -> int:
	_prune(now_fn.call())
	if id == &"":
		return _voices.size()
	return _voices.filter(func(v: Dictionary) -> bool: return v["id"] == id).size()


## 한 요청 (256 §3 1~6)
func play_id(id: StringName, opts: Dictionary = {}) -> bool:
	if not enabled:
		return false
	var row := SoundList.sfx(id)
	if row.is_empty():
		return false
	var now: float = now_fn.call()
	_prune(now)
	if now - float(_last.get(id, -INF)) < float(row["gap"]):
		return false
	var prio := int(row["prio"])
	var same := 0
	var low := 0
	for v in _voices:
		if v["id"] == id:
			same += 1
		if v["prio"] == 0:
			low += 1
	if same >= int(row["voices"]):
		# 조작·알림(prio 2)은 빠지면 "눌렀는데 소리가 안 난다" — 같은 소리 중 가장 오래된 것을 끊고 새로 낸다 (256 바뀜 3)
		if prio < 2 or not _restart_oldest(id):
			return false
	if prio == 0 and low >= LOW_VOICES:
		return false
	if _voices.size() >= POOL and not _steal(prio):
		return false
	var p := _free_player()
	var j := float(row["pitch"])
	var pitch := (1.0 + randf_range(-j, j)) * float(opts.get("pitch", 1.0))
	var stream := _stream(SoundList.sfx_path(id))
	var length: float = stream.get_length() if stream != null and stream.get_length() > 0.0 else float(row["sec"])
	_voices.append({"id": id, "prio": prio, "start": now, "until": now + length / maxf(0.1, pitch), "p": p, "pitch": pitch})
	_last[id] = now
	if record:
		recorded.append(id)
	if stream != null and is_inside_tree():
		var pl := _players[p]
		pl.stream = stream
		pl.pitch_scale = pitch
		pl.volume_db = float(row["db"]) + float(opts.get("db", 0.0))
		pl.play()
	return true


## 테스트·도구: 파일 대신 스트림을 끼운다 (null이면 없음으로)
func set_stream(path: String, stream: AudioStream) -> void:
	_streams[path] = stream


func player(i: int) -> AudioStreamPlayer:
	return _players[i]


## 가장 최근 목소리의 높낮이 (테스트)
func last_pitch() -> float:
	return _voices[-1]["pitch"] if not _voices.is_empty() else 1.0


func _prune(now: float) -> void:
	for i in range(_voices.size() - 1, -1, -1):
		if _voices[i]["until"] <= now:
			_voices.remove_at(i)


## 판이 찼을 때: 더 낮은 prio 중 가장 오래된 것을 끊는다
func _steal(prio: int) -> bool:
	var pick := -1
	for i in _voices.size():
		if _voices[i]["prio"] < prio and (pick < 0 or _voices[i]["start"] < _voices[pick]["start"]):
			pick = i
	if pick < 0:
		return false
	_players[_voices[pick]["p"]].stop()
	_voices.remove_at(pick)
	return true


## 같은 id 중 가장 오래된 목소리를 끊는다
func _restart_oldest(id: StringName) -> bool:
	var pick := -1
	for i in _voices.size():
		if _voices[i]["id"] == id and (pick < 0 or _voices[i]["start"] < _voices[pick]["start"]):
			pick = i
	if pick < 0:
		return false
	_players[_voices[pick]["p"]].stop()
	_voices.remove_at(pick)
	return true


func _free_player() -> int:
	var used := {}
	for v in _voices:
		used[v["p"]] = true
	for i in POOL:
		if not used.has(i):
			return i
	return 0


func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path) as AudioStream if ResourceLoader.exists(path) else null
	return _streams[path]


# ── 배경음 (256 §3-1) ─────────────────────────────────────

func play_bgm(slot: StringName) -> void:
	if slot == bgm_slot:
		return
	bgm_slot = slot
	var old := _bgm_cur
	if old >= 0:
		_fade_to(old, BGM_FLOOR_DB, true)
		_bgm_cur = -1
	if slot == &"" or not enabled:
		return
	_bgm_list.clear()
	var row := SoundList.bgm(slot)
	if row.is_empty():
		return
	for path in SoundList.bgm_paths(slot):
		var st := _stream(path)
		if st != null:
			_bgm_list.append(st)
	if _bgm_list.is_empty():
		return  # 파일이 아직 없다: 조용히
	# 곡이 여럿이면 하나씩 끝까지 틀고 다음 곡으로 (반복 없이). 자리에 들 때마다 시작 곡이 하나씩 밀린다 — 판마다 다른 곡부터
	var many := _bgm_list.size() > 1
	_bgm_track = int(_track_next.get(slot, 0)) % _bgm_list.size()
	_track_next[slot] = _bgm_track + 1
	var stream := _bgm_list[_bgm_track]
	_set_loop(stream, bool(row["loop"]) and not many)
	# 흐려 나가는 쪽이 아닌 플레이어로 (둘이 엇갈린다)
	var i := 1 - old if old >= 0 else (1 if not _bgm_fade[0].is_empty() else 0)
	var b := _bgm[i]
	b.stream = stream
	b.volume_db = BGM_FLOOR_DB
	if is_inside_tree():
		b.play()
	_bgm_cur = i
	_fade_to(i, float(row["db"]), false)


## 지금 도는 배경음 플레이어 번호 (-1 = 없음, 테스트)
func bgm_player_index() -> int:
	return _bgm_cur


func bgm_player(i: int) -> AudioStreamPlayer:
	return _bgm[i]


## 지금 자리에서 도는 곡 번호 (테스트)
func bgm_track() -> int:
	return _bgm_track


## 곡 하나가 끝남: 곡이 여럿인 자리면 같은 플레이어로 다음 곡 (256 바뀜 4). 곡이 저마다 끝맺음이 있어 흐리지 않는다
func _on_bgm_finished(i: int) -> void:
	if i != _bgm_cur or _bgm_list.size() < 2:
		return
	_bgm_track = (_bgm_track + 1) % _bgm_list.size()
	var stream := _bgm_list[_bgm_track]
	_set_loop(stream, false)
	_bgm[i].stream = stream
	if is_inside_tree():
		_bgm[i].play()


static func _set_loop(stream: AudioStream, on: bool) -> void:
	if stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD if on else AudioStreamWAV.LOOP_DISABLED
		if on and (stream as AudioStreamWAV).loop_end <= 0:
			var w := stream as AudioStreamWAV
			w.loop_end = int(w.get_length() * w.mix_rate)
	elif "loop" in stream:
		stream.set("loop", on)


func _fade_to(i: int, to_db: float, stop: bool) -> void:
	_bgm_fade[i] = {"from": _bgm[i].volume_db, "to": to_db, "t": 0.0, "stop": stop}


func _process(delta: float) -> void:
	advance_bgm(delta)


## 흐리기를 민다 (테스트가 직접 부른다)
func advance_bgm(delta: float) -> void:
	for i in 2:
		var f: Dictionary = _bgm_fade[i]
		if f.is_empty():
			continue
		f["t"] = minf(FADE_SEC, float(f["t"]) + delta)
		var k := float(f["t"]) / FADE_SEC
		_bgm[i].volume_db = lerpf(float(f["from"]), float(f["to"]), k)
		if k >= 1.0:
			if f["stop"]:
				_bgm[i].stop()
				_bgm[i].stream = null
			_bgm_fade[i] = {}
