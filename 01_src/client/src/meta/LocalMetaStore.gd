class_name LocalMetaStore
extends MetaStore
## 기기 로컬 저장 (user:// JSON). 임시 파일에 쓴 뒤 이름을 바꿔, 쓰다 꺼져도 옛 파일이 남는다.

var path: String


func _init(p_path: String = "user://profile.json") -> void:
	path = p_path


## 파일이 없거나 깨졌으면 새 프로필
func load_profile(meta: MetaDefs) -> Profile:
	if not FileAccess.file_exists(path):
		return Profile.new_from(meta)
	var json := JSON.new()
	var ok := json.parse(FileAccess.get_file_as_string(path)) == OK
	var d: Variant = json.data if ok else null
	if not d is Dictionary:
		printerr("profile file corrupt, starting new (kept as .corrupt): ", path)
		DirAccess.rename_absolute(path, path + ".corrupt")
		return Profile.new_from(meta)
	return Profile.from_dict(d, meta)


func save_profile(p: Profile) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(p.to_dict()))
	var err := f.get_error()
	f.close()
	if err != OK:
		return false
	return DirAccess.rename_absolute(tmp, path) == OK
