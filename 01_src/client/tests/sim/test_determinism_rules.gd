extends GutTest
## 구현사항 05 §3: src/sim/ 아래에서 결정론을 깨는 코드를 찾는다.

const SIM_DIR := "res://src/sim/"
const BANNED := {
	"float 타입": "\\bfloat\\b",
	"소수 리터럴": "(\\b\\d+\\.\\d*|(?<![\\w\\])])\\.\\d+|\\b\\d+[eE][+-]?\\d+\\b)",
	"randf": "\\brandf\\b",
	"randi": "\\brandi\\b",
	"RandomNumberGenerator": "RandomNumberGenerator",
	"Time.": "\\bTime\\.",
	"OS.": "\\bOS\\.",
	"Node": "\\bNode\\w*\\b",
	"get_tree": "\\bget_tree\\b",
	"sqrt": "\\bsqrt\\b",
	"sin": "\\bsin\\b",
	"cos": "\\bcos\\b",
	"파일 I/O": "\\b(FileAccess|DirAccess)\\b",
	"내장 hash()": "\\bhash\\(",
	"실수 벡터·도형": "\\b(Vector[234]|Rect2|Transform[23]D|Basis|Quaternion|Plane|AABB)\\b",
	"실수 상수": "\\b(PI|TAU|INF|NAN)\\b",
	"실수 함수": "\\b(pow|exp|log|tan|atan2?|lerp\\w*|inverse_lerp|remap|ease|fmod|fposmod|snappedf|deg_to_rad|rad_to_deg|randomize|seed)\\b",
	"Engine.": "\\bEngine\\.",
	"리소스 로드": "\\b(load|preload)\\(",
}


## 한 줄에서 주석과 문자열을 지운다. 문자열은 ""로 바꾸고, 따옴표 두 종류와 역슬래시 이스케이프를 처리한다.
static func strip_line(line: String) -> String:
	var out := ""
	var quote := ""
	var i := 0
	while i < line.length():
		var ch := line[i]
		if quote != "":
			if ch == "\\":
				i += 1
			elif ch == quote:
				out += "\"\""
				quote = ""
		elif ch == "\"" or ch == "'":
			quote = ch
		elif ch == "#":
			break
		else:
			out += ch
		i += 1
	return out


## 소스 텍스트에서 금지 패턴 위반 목록 ["줄번호: 이름"]
static func violations(source: String) -> Array[String]:
	var out: Array[String] = []
	var lines := source.split("\n")
	for i in lines.size():
		var code := strip_line(lines[i])
		for name in BANNED:
			if RegEx.create_from_string(BANNED[name]).search(code) != null:
				out.append("%d: %s" % [i + 1, name])
	return out


static func gd_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(gd_files(dir + d + "/"))
	return out


func test_checker_catches_banned_code() -> void:
	var bad := "var x: float = 1.5\nvar r = randi()\nvar t = Time.get_ticks_msec()\nvar n: Node\nvar s = sqrt(4)"
	assert_eq(violations(bad).size(), 6)


func test_checker_ignores_comments_and_strings() -> void:
	var ok := "# float 1.5 randi\nvar s := \"Node sqrt 2.5\"\nvar v := 3  # sin cos"
	assert_eq(violations(ok), [] as Array[String])


func test_checker_catches_other_float_sources() -> void:
	var probes := ["var a = 1e3", "var b = .5", "var c = 2.", "var v = Vector2(1, 2)", "var p = PI",
		"var w = pow(2, 3)", "var l = lerp(0, 1, 0)", "var e = Engine.get_frames_drawn()",
		"var d = load(\"res://x.gd\")", "var r = Rect2()"]
	for probe in probes:
		assert_eq(violations(probe).size(), 1, probe)


func test_checker_allows_integer_vectors() -> void:
	assert_eq(violations("var v := Vector2i(1, 2)\nvar seed_value := 3"), [] as Array[String])


func test_checker_sees_code_after_tricky_strings() -> void:
	assert_eq(violations("var s := '#'; var f: float").size(), 1)
	assert_eq(violations("var s := \"a\\\"#\"; var f: float").size(), 1)
	assert_eq(violations("var s := 'x \"# float'").size(), 0)


func test_sim_sources_are_deterministic() -> void:
	var files := gd_files(SIM_DIR)
	assert_gt(files.size(), 0, "src/sim 에 .gd 파일이 있어야 한다")
	var found: Array[String] = []
	for f in files:
		for v in violations(FileAccess.get_file_as_string(f)):
			found.append("%s:%s" % [f, v])
	assert_eq(found, [] as Array[String], "\n".join(found))
