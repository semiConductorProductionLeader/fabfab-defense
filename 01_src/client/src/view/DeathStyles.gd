class_name DeathStyles
extends RefCounted
## 적마다 죽음 부품 (구현사항 254 §3). 보기 전용 표라 data/ 밖 (236 §2와 같은 까닭).
## 한 줄 = {a: 주 색, b: 보조 색, parts: [[ShotArt 칸, 개수, 색 글자], …]}.
## 색 글자: a 주 · b 보조 · m 금속 · g 금. 주·보조 색은 걷기 시트 앞모습의 가장 많은 색에서 골랐다.

const METAL := Color("c8d0da")
const GOLD := Color("ffd24a")
const COLOR_KEYS := ["a", "b", "m", "g"]
## 표에 없는 적 (254 §3): 주 색 = ViewPalette.enemy_color
const FALLBACK_PARTS := [["screw", 2, "m"], ["cog", 1, "a"], ["spring", 1, "m"], ["hexnut", 1, "m"]]
## 표에 없는 큰 보스는 대비책 개수 × 이만큼
const FALLBACK_BIG_K := 2.5

const STYLES := {
	"basic": {"a": Color("60a8d8"), "b": Color("303048"),
		"parts": [["screw", 2, "m"], ["cog", 1, "a"], ["spring", 1, "m"], ["antenna", 1, "a"], ["plate", 1, "b"]]},
	"fast": {"a": Color("f06018"), "b": Color("f0f0d8"),
		"parts": [["screw", 2, "m"], ["cog", 1, "a"], ["spring", 1, "m"], ["lens", 1, "b"]]},
	"tank": {"a": Color("787890"), "b": Color("a8a8b8"),
		"parts": [["plate", 2, "a"], ["hexnut", 1, "m"], ["screw", 2, "m"], ["gear", 1, "b"]]},
	"elite": {"a": Color("7830a8"), "b": Color("30c048"),
		"parts": [["screw", 2, "m"], ["cog", 1, "a"], ["spring", 1, "m"], ["plate", 1, "b"], ["led", 1, "b"]]},
	"overheat": {"a": Color("d81830"), "b": Color("f04818"),
		"parts": [["screw", 2, "m"], ["cog", 1, "a"], ["spring", 1, "m"], ["flame", 2, "b"]]},
	"carrier": {"a": Color("3a9a58"), "b": Color("d8d8d8"),
		"parts": [["screw", 2, "m"], ["cog", 1, "a"], ["plate", 1, "a"], ["hexnut", 1, "m"], ["spring", 1, "m"]]},
	"boss_mini": {"a": Color("f01878"), "b": Color("9090a8"),
		"parts": [["screw", 2, "m"], ["cog", 1, "a"], ["spring", 1, "m"], ["plate", 1, "a"], ["led", 1, "a"], ["hexnut", 1, "b"]]},
	"boss_scout": {"a": Color("909098"), "b": Color("e03838"),
		"parts": [["gear", 2, "a"], ["cog", 2, "a"], ["screw", 3, "m"], ["spring", 2, "m"], ["plate", 2, "a"], ["lens", 1, "b"], ["antenna", 1, "m"]]},
	"boss_splitter": {"a": Color("d83078"), "b": Color("903048"),
		"parts": [["gear", 2, "a"], ["cog", 2, "b"], ["screw", 3, "m"], ["spring", 2, "m"], ["plate", 2, "a"], ["hexnut", 1, "m"]]},
	"boss_commander": {"a": Color("d8a830"), "b": Color("187848"),
		"parts": [["medal", 1, "g"], ["crown", 1, "g"], ["antenna", 2, "a"], ["gear", 2, "a"], ["screw", 3, "m"], ["spring", 2, "m"], ["plate", 2, "b"]]},
	"boss_hacker": {"a": Color("c048d8"), "b": Color("9078c0"),
		"parts": [["keycap", 4, "b"], ["chip", 3, "a"], ["screw", 3, "m"], ["cog", 2, "a"], ["spring", 1, "m"]]},
	"boss_overlord": {"a": Color("a01820"), "b": Color("484860"),
		"parts": [["crown", 1, "g"], ["chip", 2, "b"], ["gear", 3, "a"], ["cog", 2, "a"], ["screw", 3, "m"], ["spring", 2, "m"], ["plate", 2, "b"], ["hexnut", 1, "m"]]},
}


static func has(id: String) -> bool:
	return STYLES.has(id)


## 그 적의 줄. 없으면 대비책 (big이면 개수 × FALLBACK_BIG_K)
static func style(id: String, big := false) -> Dictionary:
	if STYLES.has(id):
		return STYLES[id]
	var c := ViewPalette.enemy_color(id)
	var parts := []
	for p in FALLBACK_PARTS:
		parts.append([p[0], int(ceil(int(p[1]) * (FALLBACK_BIG_K if big else 1.0))), p[2]])
	return {"a": c, "b": c.darkened(0.35), "parts": parts}


static func part_total(st: Dictionary) -> int:
	var n := 0
	for p in st["parts"]:
		n += int(p[1])
	return n


## 색 글자 → [곱할 주 색, 곱할 보조 색]. 보조 층(렌즈 테·칩 다리)은 다른 쪽 색
static func colors(st: Dictionary, key: String) -> Array:
	match key:
		"b":
			return [st["b"], st["a"]]
		"m":
			return [METAL, st["a"]]
		"g":
			return [GOLD, st["b"]]
	return [st["a"], st["b"]]
