class_name DataCache
extends RefCounted
## 받은 데이터 저장 (구현사항 329 §4-3·§4-6): root/<버전>/ 9파일 + current.json {version, embedded, app} + 켜기 표시 booting(버전).
## 쓰기는 임시 폴더 → 이름 바꾸기, current.json은 임시 파일 → 이름 바꾸기 (LocalMetaStore.save_profile과 같게).
## 켤 때 pick()이 고른다: 앱 데이터 해시가 그때와 같고, 폴더 해시가 버전과 같고, 켜기 표시가 없어야 한다.
## 켜기 표시가 남아 있으면(그 데이터로 로비까지 못 갔다) 그 버전을 막는다 — root 밖 <root>_blocked.json
## {embedded, versions}. 막은 버전은 이 앱 데이터(앱 버전)인 동안 다시 받지 않는다 (같은 데이터로 매번 멈추지 않게)

const DEFAULT_ROOT := "user://data_cache/"
const CURRENT := "current.json"
const BOOTING := "booting"

var root := DEFAULT_ROOT


func _init(p_root := DEFAULT_ROOT) -> void:
	root = p_root if p_root.ends_with("/") else p_root + "/"


func dir_of(version: String) -> String:
	return root + version + "/"


func blocked_path() -> String:
	return root.trim_suffix("/") + "_blocked.json"


## 켤 때 (MetaContext.create_default, 데이터를 읽기 전): 맞는 저장 데이터가 있으면 그 폴더를 쓰고 켜기 표시를 남긴다.
## 아니면 저장을 모두 지우고 앱 데이터 그대로. 고른 버전 (없으면 "")
func pick() -> String:
	if not DirAccess.dir_exists_absolute(root):
		return ""
	if is_booting():
		var bad := booting_version()
		printerr("data cache: last start with saved data %s did not reach the lobby, using app data" % bad)
		block(bad)
		clear()
		return ""
	var cur := _read_current()
	var v: String = str(cur.get("version", ""))
	var ok := v.begins_with(ServerProtocol.version_prefix()) and v.trim_prefix(ServerProtocol.version_prefix()).is_valid_int() \
		and int(cur.get("embedded", -1)) == DataFiles.embedded_hash() and not is_blocked(v)
	var h := DataFiles.data_hash_of(dir_of(v)) if ok else -1
	if not ok or ServerProtocol.version_of(h) != v:
		if not cur.is_empty():
			print("data cache: saved data %s no longer fits this app, using app data" % v)
		clear()
		return ""
	_remove_others(v)
	mark_booting(v)
	DataFiles.use_dir(dir_of(v), h)
	return v


## 받은 데이터를 쓰고 고른 것으로 (329 §4-3). 실패하면 false — 그때 고른 것은 그대로
func write(version: String, files: Dictionary) -> bool:
	var dir := dir_of(version)
	var tmp := root + version + ".tmp/"
	_remove_tree(tmp)
	if DirAccess.make_dir_recursive_absolute(tmp) != OK:
		return false
	for key in DataFiles.FILES:
		var name: String = DataFiles.FILES[key]
		var f := FileAccess.open(tmp + name, FileAccess.WRITE)
		if f == null:
			_remove_tree(tmp)
			return false
		f.store_buffer(files[name])
		var err := f.get_error()
		f.close()
		if err != OK:
			_remove_tree(tmp)
			return false
	if DataFiles.active_dir() == dir:
		# 지금 쓰는 폴더는 지우지 않는다 (같은 버전을 다시 받을 일은 없다 — 해시가 같으면 같은 바이트)
		_remove_tree(tmp)
	else:
		_remove_tree(dir)
		if DirAccess.rename_absolute(tmp.trim_suffix("/"), dir.trim_suffix("/")) != OK:
			_remove_tree(tmp)
			return false
	var cur := {"version": version, "embedded": DataFiles.embedded_hash(),
		"app": str(ProjectSettings.get_setting("application/config/version", ""))}
	return _write_atomic(root + CURRENT, JSON.stringify(cur))


## 저장을 모두 지운다 (앱 데이터로 돌아가기, 329 §4-5)
func clear() -> void:
	_remove_tree(root)


## 저장 데이터로 켠다·바꾼다: 로비가 끝나면(또는 앱을 끄거나 내릴 때) boot_done으로 지운다 (329 §4-6)
func mark_booting(version: String) -> void:
	DirAccess.make_dir_recursive_absolute(root)
	var f := FileAccess.open(root + BOOTING, FileAccess.WRITE)
	if f != null:
		f.store_string(version)
		f.close()


func booting_version() -> String:
	return FileAccess.get_file_as_string(root + BOOTING).strip_edges()


## 그 데이터로 켜다 멈췄다: 이 앱 데이터인 동안 그 버전을 받지 않는다
func block(version: String) -> void:
	if not version.begins_with(ServerProtocol.version_prefix()):
		return
	var versions: Array = _read_blocked()
	if not version in versions:
		versions.append(version)
	_write_atomic(blocked_path(), JSON.stringify({"embedded": DataFiles.embedded_hash(), "versions": versions}))


func is_blocked(version: String) -> bool:
	return version in _read_blocked()


## 막은 버전 (앱 데이터가 바뀌었으면 — 앱 업데이트 — 빈 목록)
func _read_blocked() -> Array:
	var text := FileAccess.get_file_as_string(blocked_path())
	var json := JSON.new()
	if text == "" or json.parse(text) != OK or not json.data is Dictionary:
		return []
	var d: Dictionary = json.data
	if int(d.get("embedded", -1)) != DataFiles.embedded_hash() or not d.get("versions") is Array:
		return []
	var out := []
	for x in d["versions"]:
		out.append(str(x))
	return out


## 시험: 막은 목록까지 지운다
func clear_all() -> void:
	clear()
	for p in [blocked_path(), blocked_path() + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func boot_done() -> void:
	if FileAccess.file_exists(root + BOOTING):
		DirAccess.remove_absolute(root + BOOTING)


func is_booting() -> bool:
	return FileAccess.file_exists(root + BOOTING)


func _read_current() -> Dictionary:
	var text := FileAccess.get_file_as_string(root + CURRENT)
	var json := JSON.new()
	if text == "" or json.parse(text) != OK or not json.data is Dictionary:
		return {}
	return json.data


static func _write_atomic(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	var err := f.get_error()
	f.close()
	if err != OK:
		return false
	return DirAccess.rename_absolute(tmp, path) == OK


## 고른 버전 폴더·current·표시 말고 모두 지운다
func _remove_others(keep: String) -> void:
	for d in DirAccess.get_directories_at(root):
		if d != keep:
			_remove_tree(root + d + "/")


static func _remove_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	var d := dir if dir.ends_with("/") else dir + "/"
	for sub in DirAccess.get_directories_at(d):
		_remove_tree(d + sub + "/")
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d + f)
	DirAccess.remove_absolute(d.trim_suffix("/"))
