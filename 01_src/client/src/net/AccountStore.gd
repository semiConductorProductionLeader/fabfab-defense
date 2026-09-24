class_name AccountStore
extends RefCounted
## 게스트 계정 정보 (구현사항 29 §5). {url, account_id, secret} — 서버 주소별 계정.
## 경로가 빈 문자열이면 메모리에만 둔다 (테스트·e2e 클라이언트). 앱은 DEFAULT_PATH.

const DEFAULT_PATH := "user://account.json"

var path := ""
var _mem := {}


func _init(p_path := "") -> void:
	path = p_path


## 이 서버의 계정 {account_id, secret}, 없으면 {}
func creds(url: String) -> Dictionary:
	var d := _read()
	if d.is_empty() or d["url"] != url:
		return {}
	return {"account_id": d["account_id"], "secret": d["secret"]}


func save(url: String, account_id: String, secret: String) -> void:
	var d := {"url": url, "account_id": account_id, "secret": secret}
	if path == "":
		_mem = d
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d))
	f.close()


func clear() -> void:
	_mem = {}
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _read() -> Dictionary:
	if path == "":
		return _mem
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var d: Variant = json.data
	if not d is Dictionary:
		return {}
	for k in ["url", "account_id", "secret"]:
		if not d.get(k) is String:
			return {}
	return d
