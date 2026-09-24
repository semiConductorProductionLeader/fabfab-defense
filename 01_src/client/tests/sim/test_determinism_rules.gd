extends GutTest
## 구현사항 05 §3: src/sim/ 아래에서 결정론을 깨는 코드를 찾는다.

const SIM_DIR := "res://src/sim/"
const BANNED := {
	"float 타입": "\\bfloat\\b",
	"소수 리터럴": "\\b\\d+\\.\\d+",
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
}


## 한 줄에서 주석과 문자열을 지운다.
static func strip_line(line: String) -> String:
	var no_str := RegEx.create_from_string("\"[^\"]*\"").sub(line, "\"\"", true)
	var hash_pos := no_str.find("#")
	return no_str if hash_pos < 0 else no_str.substr(0, hash_pos)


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


func test_sim_sources_are_deterministic() -> void:
	var files := gd_files(SIM_DIR)
	assert_gt(files.size(), 0, "src/sim 에 .gd 파일이 있어야 한다")
	var found: Array[String] = []
	for f in files:
		for v in violations(FileAccess.get_file_as_string(f)):
			found.append("%s:%s" % [f, v])
	assert_eq(found, [] as Array[String], "\n".join(found))
