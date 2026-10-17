extends GutTest
## 구현사항 329 §4-1~§4-3·§4-6: 데이터 폴더 바꾸기(DataFiles), 묶음 풀기·검사(DataBundle), 저장·고르기·켜기 표시(DataCache)

const ROOT := "user://test_data_cache/"


func after_each() -> void:
	DataFiles.use_dir(DataFiles.DIR)
	DataCache.new(ROOT).clear_all()


static func base() -> Dictionary:
	return DataFiles.read_files(DataFiles.DIR)


## 앱 데이터에서 파일 하나의 글 한 곳을 바꾼 묶음
static func with_text(name: String, from: String, to: String, files: Dictionary = {}) -> Dictionary:
	var f := base() if files.is_empty() else files.duplicate()
	var text: String = (f[name] as PackedByteArray).get_string_from_utf8()
	assert(text.contains(from), "%s has %s" % [name, from])
	f[name] = text.replace(from, to).to_utf8_buffer()
	return f


## 앱 데이터에서 파일 하나를 JSON으로 고친 묶음 (fn(d)가 d를 바꾼다)
static func with_json(name: String, fn: Callable) -> Dictionary:
	var f := base()
	var d: Variant = JSON.parse_string((f[name] as PackedByteArray).get_string_from_utf8())
	fn.call(d)
	f[name] = JSON.stringify(d, "  ").to_utf8_buffer()
	return f


## 앱 데이터의 시작 코인 (시험은 이 값에 기대지 않는다 — 조정 배포가 시험을 깨지 않게)
static func app_coins() -> int:
	return int(DataFiles.load_raw_from(DataFiles.DIR)["rules"]["start_coins"])


static func coins_text(n: int) -> String:
	return "\"start_coins\": %d" % n


## 시작 코인만 바꾼 데이터 (숫자만 바꾼 밸런스 조정): 앱 값 + 15 (+ more)
static func tweaked(more := 0) -> Dictionary:
	return with_text("rules.json", coins_text(app_coins()), coins_text(app_coins() + 15 + more))


static func version_of(files: Dictionary) -> String:
	return ServerProtocol.version_of(DataFiles.hash_files(files))


# ── DataFiles ──


func test_use_dir_follows_folder_and_back() -> void:
	var app_version := ServerProtocol.logic_version()
	assert_eq(DataFiles.data_hash(), DataFiles.embedded_hash())
	assert_true(DataFiles.is_embedded())
	var files := tweaked()
	var cache := DataCache.new(ROOT)
	assert_true(cache.write(version_of(files), files))
	var gen := DataFiles.generation()
	DataFiles.use_dir(cache.dir_of(version_of(files)))
	assert_eq(DataFiles.generation(), gen + 1)
	assert_false(DataFiles.is_embedded())
	assert_eq(ServerProtocol.logic_version(), version_of(files), "hello 버전이 지금 폴더를 따른다")
	assert_eq(DataFiles.load_raw()["rules"]["start_coins"], app_coins() + 15)
	assert_eq(DataFiles.load_raw_from(DataFiles.DIR)["rules"]["start_coins"], app_coins())
	assert_eq(ServerProtocol.version_of(DataFiles.embedded_hash()), app_version, "앱 데이터 해시는 그대로")
	DataFiles.use_dir(DataFiles.DIR)
	assert_eq(ServerProtocol.logic_version(), app_version)


func test_hash_files_matches_folder_hash() -> void:
	assert_eq(DataFiles.hash_files(base()), DataFiles.data_hash_of(DataFiles.DIR))
	assert_ne(DataFiles.hash_files(tweaked()), DataFiles.hash_files(base()))


# ── DataBundle.decode ──


func test_encode_decode_round_trip() -> void:
	var files := tweaked()
	var v := version_of(files)
	var res := DataBundle.decode(v, DataBundle.encode(files))
	assert_false(res.has("error"), str(res.get("error", "")))
	for name in files:
		assert_eq(res["files"][name], files[name], name)


func test_decode_rejects_bad_bundles() -> void:
	var files := tweaked()
	var z := DataBundle.encode(files)
	assert_eq(DataBundle.decode(version_of(base()), z).get("error"), "hash", "다른 데이터 버전")
	assert_eq(DataBundle.decode("p5-" + version_of(files).trim_prefix("p6-"), z).get("error"), "prefix", "다른 PROTOCOL")
	assert_eq(DataBundle.decode(version_of(files), "").get("error"), "empty")
	var plain := Marshalls.raw_to_base64("not gzip".to_utf8_buffer())
	assert_eq(DataBundle.decode(version_of(files), plain).get("error"), "gzip")
	var one := Marshalls.raw_to_base64(JSON.stringify({"units.json": "[]"}).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	assert_eq(DataBundle.decode(version_of(files), one).get("error"), "missing recipes.json")
	var arr := Marshalls.raw_to_base64("[1]".to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	assert_eq(DataBundle.decode(version_of(files), arr).get("error"), "json")


# ── DataBundle.check ──


func test_check_accepts_app_data_and_balance_changes() -> void:
	assert_eq(DataBundle.check(base(), base()), "", "앱 데이터 그대로")
	assert_eq(DataBundle.check(tweaked(), base()), "", "숫자만")
	var tiers := with_json("meta.json", func(d: Dictionary) -> void:
		var o: Dictionary = d["pass"]["free_overrides"]
		o["15"] = o["10"]
		o.erase("10"))
	assert_eq(DataBundle.check(tiers, base()), "", "패스 단계 표(숫자 키) 바꾸기")
	var skill := with_json("skills.json", func(d: Array) -> void:
		var s: Dictionary = (d[0] as Dictionary).duplicate(true)
		s["id"] = "new_skill_x"
		d.append(s))
	assert_eq(DataBundle.check(skill, base()), "", "있는 종류로 새 스킬")
	var wave := with_json("waves.json", func(d: Array) -> void:
		(d[0]["entries"] as Array).append((d[0]["entries"][0] as Dictionary).duplicate()))
	assert_eq(DataBundle.check(wave, base()), "", "웨이브 칸 더하기")
	var extra := with_json("rules.json", func(d: Dictionary) -> void: d["new_rule_key"] = 3)
	assert_eq(DataBundle.check(extra, base()), "", "새 키는 옛 코드가 무시")


func _rejects(files: Dictionary, hint: String) -> void:
	var err := DataBundle.check(files, base())
	assert_ne(err, "", "거절: " + hint)
	assert_string_contains(err, hint)


func test_check_rejects_format_changes() -> void:
	var c := coins_text(app_coins())
	_rejects(with_text("rules.json", c, c + ".5"), "not an integer")
	_rejects(with_text("rules.json", c, "\"start_coins\": \"%d\"" % app_coins()), "start_coins")
	_rejects(with_json("rules.json", func(d: Dictionary) -> void: d.erase("bench_size")), "missing bench_size")
	_rejects(with_text("rules.json", "{", "{{"), "not JSON")
	_rejects(with_json("units.json", func(d: Array) -> void:
		(d[0] as Dictionary).erase("damage")), "missing damage")


func test_check_rejects_new_ids_and_maps() -> void:
	_rejects(with_json("units.json", func(d: Array) -> void:
		var u: Dictionary = (d[0] as Dictionary).duplicate(true)
		u["id"] = "new_unit_x"
		d.append(u)), "ids differ")
	_rejects(with_json("enemies.json", func(d: Array) -> void: d.pop_back()), "ids differ")
	_rejects(with_json("meta.json", func(d: Dictionary) -> void: (d["boxes"] as Array).pop_back()), "boxes")
	var map: String = (base()["map_fig8.json"] as PackedByteArray).get_string_from_utf8()
	_rejects(with_text("map_fig8.json", map, map + " "), "map changed")


func test_check_rejects_unknown_kinds_and_refs() -> void:
	_rejects(with_json("meta.json", func(d: Dictionary) -> void:
		d["attendance"]["cycle"][0]["kind"] = "skin"), "unknown value skin")
	_rejects(with_json("units.json", func(d: Array) -> void: d[0]["attack_type"] = 9), "attack_type")
	_rejects(with_json("enemies.json", func(d: Array) -> void:
		for e: Dictionary in d:
			if e["gimmick"] is Dictionary:
				e["gimmick"]["type"] = "teleport"
				return), "unknown value teleport")
	_rejects(with_json("meta.json", func(d: Dictionary) -> void:
		(d["unit_levels"]["milestones"] as Array).append([4, "crit", 1000])), "unknown value crit")
	_rejects(with_json("meta.json", func(d: Dictionary) -> void:
		for e: Dictionary in d["pass"]["premium_cycle"]:
			if e.has("id"):
				e["id"] = "golden_box"
				return), "unknown golden_box")
	_rejects(with_json("units.json", func(d: Array) -> void: d[0]["skill_ids"] = ["no_such_skill"]), "no skill")
	_rejects(with_json("recipes.json", func(d: Array) -> void: d[0]["result"] = "no_such_unit"), "no unit")
	# 등급은 그림 경로에 든다 (ViewData.GRADE_DIRS) — 숫자지만 바꿀 수 없다
	_rejects(with_json("units.json", func(d: Array) -> void: d[0]["grade"] = int(d[0]["grade"]) + 1), "grade changed")
	_rejects(with_json("waves.json", func(d: Array) -> void: d[0]["entries"][0]["enemy"] = "ghost"), "no enemy")


# ── DataCache ──


func test_write_then_pick_uses_saved_data_and_marks_booting() -> void:
	var files := tweaked()
	var v := version_of(files)
	var cache := DataCache.new(ROOT)
	assert_true(cache.write(v, files))
	assert_true(DataFiles.is_embedded(), "쓰기만으로는 바꾸지 않는다")
	var next := DataCache.new(ROOT)
	assert_eq(next.pick(), v)
	assert_eq(DataFiles.active_dir(), ROOT + v + "/")
	assert_eq(ServerProtocol.logic_version(), v)
	assert_true(next.is_booting(), "로비까지 가면 지운다")
	next.boot_done()
	assert_false(next.is_booting())
	DataFiles.use_dir(DataFiles.DIR)
	assert_eq(DataCache.new(ROOT).pick(), v, "표시를 지웠으면 다음에도 고른다")


func test_pick_falls_back_after_failed_boot() -> void:
	var files := tweaked()
	var v := version_of(files)
	var cache := DataCache.new(ROOT)
	cache.write(v, files)
	cache.mark_booting(v)
	assert_eq(DataCache.new(ROOT).pick(), "", "지난번에 로비까지 못 갔다")
	assert_true(DataFiles.is_embedded())
	assert_false(DirAccess.dir_exists_absolute(ROOT), "저장을 지운다")
	assert_true(cache.is_blocked(v), "그 버전을 막는다 (같은 데이터로 매번 멈추지 않게)")
	assert_false(cache.is_blocked(version_of(tweaked(1))))
	cache.write(v, files)
	assert_eq(DataCache.new(ROOT).pick(), "", "막은 버전은 저장이 있어도 고르지 않는다")
	# 앱 데이터가 바뀌면 (앱 업데이트) 막음을 푼다
	var f := FileAccess.open(cache.blocked_path(), FileAccess.WRITE)
	f.store_string(JSON.stringify({"embedded": 1, "versions": [v]}))
	f.close()
	assert_false(cache.is_blocked(v))


func test_pick_drops_data_for_other_app_data_or_broken_files() -> void:
	var files := tweaked()
	var v := version_of(files)
	var cache := DataCache.new(ROOT)
	cache.write(v, files)
	var f := FileAccess.open(ROOT + DataCache.CURRENT, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": v, "embedded": 1, "app": "1.0.0"}))
	f.close()
	assert_eq(DataCache.new(ROOT).pick(), "", "앱 데이터가 바뀌었다 (앱 업데이트·편집기)")
	assert_true(DataFiles.is_embedded())
	cache.write(v, files)
	var g := FileAccess.open(ROOT + v + "/rules.json", FileAccess.WRITE)
	g.store_string("{}")
	g.close()
	assert_eq(DataCache.new(ROOT).pick(), "", "저장 파일 해시가 버전과 다르다")
	assert_false(DirAccess.dir_exists_absolute(ROOT))
	assert_eq(DataCache.new(ROOT).pick(), "", "저장 없음")


func test_pick_removes_other_versions() -> void:
	var one := tweaked()
	var two := tweaked(1)
	var cache := DataCache.new(ROOT)
	cache.write(version_of(one), one)
	cache.write(version_of(two), two)
	assert_true(DirAccess.dir_exists_absolute(ROOT + version_of(one)), "쓰기는 옛 폴더를 지우지 않는다")
	assert_eq(DataCache.new(ROOT).pick(), version_of(two), "마지막에 쓴 것")
	assert_false(DirAccess.dir_exists_absolute(ROOT + version_of(one)), "켤 때 치운다")
	assert_true(DirAccess.dir_exists_absolute(ROOT + version_of(two)))
