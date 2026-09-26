extends GutTest
## 147·161: 스토어 문구는 게임과 같은 해금 레벨을 말하고, 옛 이름(유물)을 쓰지 않는다


func _listing(lang: String) -> String:
	var path := ProjectSettings.globalize_path("res://").path_join("../store/listing_%s.md" % lang)
	assert_true(FileAccess.file_exists(path), path)
	return FileAccess.get_file_as_string(path)


func _unlock_levels() -> Array:
	var ul: Dictionary = DataFiles.load_raw()["meta"]["unit_levels"]
	var out := []
	for m in ul["milestones"]:
		if m[1] == "unique1" or m[1] == "unique2":
			out.append(int(m[0]))
	return out


func test_listing_unlock_levels_match_data() -> void:
	var lv := _unlock_levels()
	assert_eq(lv.size(), 2)
	var want := {
		"ko": ["%d레벨에 새 스킬" % lv[0], "%d레벨에 각성" % lv[1]],
		"en": ["at level %d" % lv[0], "second skill at level %d" % lv[1]],
		"ja": ["Lv%dで新スキル" % lv[0], "Lv%dで覚醒" % lv[1]],
	}
	for lang: String in want:
		var t := _listing(lang)
		for w: String in want[lang]:
			assert_string_contains(t, w, lang)


func test_listing_uses_equipment_name() -> void:
	for lang in ["ko", "en", "ja"]:
		var t := _listing(lang)
		for word in ["유물", "Relic", "relic", "遺物", "facility"]:
			assert_false(t.contains(word), "%s: %s" % [lang, word])
