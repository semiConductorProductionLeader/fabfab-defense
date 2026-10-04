extends SceneTree
## 운영자 진행 프리셋 만들기 (구현사항 295 §4): econ_audit.gd(284·294 경제 점검)를 유형마다 돌려 그날 끝 프로필(--dump와 같은 값)을
## 서버 `01_src/server/src/main/resources/admin/presets.json`에 쓴다. 서버가 뜰 때 읽어 운영자 페이지 "계정 진행" 탭에 보인다.
## 사용: Godot --headless --path . -s tools/gen_admin_presets.gd [-- --check]
##   --check: 쓰지 않고 지금 파일과 같은지만 본다 (다르면 종료 코드 1). 클라이언트 테스트 test_admin_presets도 같은 비교를 한다
## 데이터(meta.json·units.json)나 econ_audit 판 결과 표(OUTCOME)가 바뀌면 다시 돌린다.

const EconAudit := preload("res://tools/econ_audit.gd")
const OUT := "res://../server/src/main/resources/admin/presets.json"

## 유형: econ_audit 설정 (기본값 위에 덮음) + 뽑을 날. 이름은 서버 API·로그에 쓰는 id (영문·숫자·_)
const KINDS := [
	{"kind": "f2p", "label": "무과금 (광고 봄)", "args": {}, "days": [7, 30, 60, 120]},
	{"kind": "payer", "label": "과금 (패스 프리미엄 + 스타터 팩)", "args": {"premium": true, "starter": true}, "days": [30, 90]},
]


func _init() -> void:
	var check := "--check" in OS.get_cmdline_user_args()
	var doc := build()
	var path := ProjectSettings.globalize_path(OUT)
	if check:
		var same := same_as_file(doc, path)
		print("presets.json ", "그대로" if same else "다름 — tools/gen_admin_presets.gd로 다시 만드세요")
		quit(0 if same else 1)
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("열 수 없음: ", path)
		quit(1)
		return
	f.store_string(JSON.stringify(doc, "\t") + "\n")
	f.close()
	for p: Dictionary in doc["presets"]:
		var s: Dictionary = p["summary"]
		print("%s  골드 %d 다이아 %d 코어 %d  등급 평균 %s  전설 최고 %s Lv%d  전설 카드 %d  도달 W%.1f" % [p["name"], p["gold"], p["diamonds"],
				p["cores"], str(s["grade_avg"]), s["legend_top"], s["legend_top_level"], s["legend_cards"], s["reach"]])
	print("씀: ", path)
	quit()


## 프리셋 문서 전체. 같은 데이터면 늘 같은 값 (econ_audit 난수는 씨앗 고정)
static func build() -> Dictionary:
	var meta := MetaDefs.load_default()
	var defs := DefsLoader.build(DataFiles.load_raw())
	var presets := []
	for k: Dictionary in KINDS:
		var o := {"days": 0, "matches": 3, "coop": true, "ads": true, "starter": false, "premium": false, "ad_free": false,
				"dia": "core", "shop_gold": false, "seed": 1, "outcome": "301c", "every": [], "focus": "", "buy": [], "dump": []}
		for a in k["args"]:
			o[a] = k["args"][a]
		o["dump"] = k["days"]
		o["days"] = (k["days"] as Array).max()
		var res: Dictionary = EconAudit.run(meta, defs, o)
		for day: int in k["days"]:
			var snap: Dictionary = res["dumps"][str(day)]
			var p := {"name": "%s_d%d" % [k["kind"], day], "label": "%s %d일" % [k["label"], day], "kind": k["kind"], "day": day}
			p.merge(snap)
			presets.append(p)
	return {
		"source": {"tool": "tools/econ_audit.gd", "generator": "tools/gen_admin_presets.gd", "outcome": "301c",
				"note": "판 3번/일·협동·광고 보상·다이아는 일일 상점 코어 칸 (econ_audit 기본). 패스 단계는 넣지 않는다 (295 §4-3)"},
		"presets": presets,
	}


## 파일과 내용이 같은가 (JSON으로 읽어 비교 — 공백·키 순서와 상관없이)
static func same_as_file(doc: Dictionary, path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var want: Variant = JSON.parse_string(JSON.stringify(doc))
	return got is Dictionary and got == want
