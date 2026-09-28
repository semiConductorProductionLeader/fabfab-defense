class_name ResumeStore
extends RefCounted
## 재접속 정보 (구현사항 27 §6). {url, match_id, token, player, node, alive_at(유닉스 초)}.
## url은 기본 서버 주소(비교용), node는 판이 사는 노드 (248 §7-5, 없으면 "").
## 프로필과 따로 둔다 (프로필은 6b-2에 서버로 간다).

## 서버 재접속 대기 (game.reconnect-wait-ms)와 같다
const WAIT_SEC := 60
const DEFAULT_PATH := "user://resume.json"

var path := DEFAULT_PATH
var now_unix_fn: Callable = func() -> int: return int(Time.get_unix_time_from_system())


func _init(p_path := DEFAULT_PATH) -> void:
	path = p_path


func save(url: String, match_id: String, token: String, player: int, node := "") -> void:
	_write({"url": url, "match_id": match_id, "token": token, "player": player, "node": node,
		"alive_at": now_unix_fn.call()})


## 판이 살아 있음 (5초마다·앱이 멈출 때)
func touch() -> void:
	var d := _read()
	if d.is_empty():
		return
	d["alive_at"] = now_unix_fn.call()
	_write(d)


func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## 돌아갈 수 있으면 정보, 아니면 {}
func resumable(url: String) -> Dictionary:
	var d := _read()
	if d.is_empty() or d["url"] != url:
		return {}
	if int(now_unix_fn.call()) - int(d["alive_at"]) >= WAIT_SEC:
		return {}
	return d


func _read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var d: Variant = json.data
	if not d is Dictionary:
		return {}
	d = ServerProtocol.ints(d)
	for k in ["url", "match_id", "token"]:
		if not d.get(k) is String:
			return {}
	for k in ["player", "alive_at"]:
		if not d.get(k) is int:
			return {}
	# 옛 파일(노드 없음)·모양이 틀린 노드는 "" (기본 주소로 붙는다)
	if not d.get("node") is String or not ServerProtocol.valid_node(d["node"]):
		d["node"] = ""
	return d


func _write(d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d))
	f.close()
