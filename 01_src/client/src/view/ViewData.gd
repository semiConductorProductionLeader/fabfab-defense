class_name ViewData
extends RefCounted
## 화면이 쓰는 이름·텍스처 (구현사항 09 §9). 데이터 파일의 name{ko,en,ja}와 유닛 스프라이트 (73: 의인화 치비, 정지 44 정사각·공격 3×2).

const ATTACK_ANIM := &"attack"
const ATTACK_FPS := 16.0
const GRADE_DIRS := ["common", "uncommon", "rare", "unique", "legendary"]
const SPRITE_ROOT := "res://assets/sprites/units/"

## kind → {id → {ko, en, ja}}
var _names := {}
## unit id → grade
var _grades := {}
var _margin_cache := {}
var _tex_cache := {}
var _frames_cache := {}


func _init(raw: Dictionary) -> void:
	for kind in ["units", "enemies", "skills"]:
		var m := {}
		for d in raw[kind]:
			m[d["id"]] = d.get("name", {})
		_names[kind] = m
	for u in raw["units"]:
		_grades[u["id"]] = u["grade"]


## 현재 언어 → 영어 → id 순서로 고른다.
func name_of(kind: String, id: String) -> String:
	var n: Dictionary = _names.get(kind, {}).get(id, {})
	var lang := TranslationServer.get_locale().substr(0, 2)
	if n.get(lang, "") != "":
		return n[lang]
	if n.get("en", "") != "":
		return n["en"]
	return id


func grade_of(id: String) -> int:
	return int(_grades.get(id, 0))


func _path(id: String, suffix: String) -> String:
	return "%s%s/unit_%s_sheet%s.png" % [SPRITE_ROOT, GRADE_DIRS[_grades.get(id, 0)], id, suffix]


func unit_texture(id: String) -> Texture2D:
	if not _tex_cache.has(id):
		_tex_cache[id] = load(_path(id, "")) if _grades.has(id) else null
	return _tex_cache[id]


## 정지 그림 아래 투명 여백 (px, 원본 크기). 그림이 없으면 0 (구현사항 33 §3)
func unit_foot_margin(id: String) -> int:
	if not _margin_cache.has(id):
		var tex := unit_texture(id)
		var img := tex.get_image() if tex else null
		_margin_cache[id] = img.get_height() - img.get_used_rect().end.y if img else 0
	return _margin_cache[id]


## 공격 시트: 3열 2행, 5프레임.
func unit_attack_frames(id: String) -> SpriteFrames:
	if _frames_cache.has(id):
		return _frames_cache[id]
	if not _grades.has(id):
		return null
	var sheet: Texture2D = load(_path(id, "_attack"))
	if sheet == null:
		return null
	var fw := sheet.get_width() / 3
	var fh := sheet.get_height() / 2
	var sf := SpriteFrames.new()
	sf.add_animation(ATTACK_ANIM)
	sf.set_animation_loop(ATTACK_ANIM, false)
	sf.set_animation_speed(ATTACK_ANIM, ATTACK_FPS)
	for i in 5:
		var at := AtlasTexture.new()
		at.atlas = sheet
		at.region = Rect2((i % 3) * fw, (i / 3) * fh, fw, fh)
		sf.add_frame(ATTACK_ANIM, at)
	_frames_cache[id] = sf
	return sf
