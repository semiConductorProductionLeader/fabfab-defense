class_name ShotStyles
extends RefCounted
## 유닛마다 보통 공격 탄·맞음 모양 (구현사항 236 §2·§4). 보기 전용 — Sim·서버가 읽는 data/에 두지 않는다.
## 표에 없는 유닛은 10w 구슬(ShotFx 옛 길, 234 §2)로 쏜다.
##
## 줄 값 (없으면 DEFAULT):
##   motion  "travel" 날아가는 그림 / "beam" 뻗는 선 (236 §3-1·§3-2)
##   a, b    주 색·보조 색 (ShotArt 층에 곱함)
##   travel: sprite, px, arc, arc_max, spin(rad/s), orient, copies, lag(초), tail("dots"/"none"), trail{s, every, life, col, drift}, glow, over(px)
##   beam:   width(px), wave("none"/"sine"/"square"/"zigzag"), amp, wl, rider, riders, edge(색 또는 null), over(px),
##           seg(px, 0 = 유닛에서 대상까지 긴 선 / > 0 = 이 길이의 짧은 토막이 날아간다 — 236 §12)
##   hop:    관통 연쇄 튐(236 §12)에 쓸 그림 (빈 값 = sprite). 관통형만 쓴다
##   hit:    flash, ring, wide(px, 범위형 넓은 고리), parts[{s, n, d:[최소, 최대], life, col, grav, spin, px}]
##   col 값: "a"·"b"·"w"(흰)·"gold" 또는 색 배열 (조각마다 하나를 고른다)

const DEFAULT := {
	"motion": "travel", "a": Color.WHITE, "b": Color.WHITE,
	"sprite": "orb2", "px": 4.0, "arc": 0.15, "arc_max": 30.0, "spin": 0.0, "orient": false,
	"copies": 1, "lag": 0.035, "tail": "dots", "trail": {}, "glow": true, "over": 0.0,
	"width": 8.0, "wave": "none", "amp": 6.0, "wl": 40.0, "rider": "", "riders": 2, "edge": null, "seg": 0.0,
	"hop": "", "hit": {},
}
const HIT_DEFAULT := {"flash": true, "ring": true, "wide": 0.0, "parts": []}
const PART_DEFAULT := {"s": "star", "n": 6, "d": [40.0, 70.0], "life": 0.3, "col": "a", "grav": 0.0, "spin": 0.0, "px": 4.0}

const RAINBOW := [Color("ff8fd0"), Color("b07cff"), Color("4a8cff"), Color("6fe3ff"), Color("5ad06a"), Color("ffe45a")]
const RGB := [Color("ff4a5a"), Color("4ade6a"), Color("4a8cff")]

const STYLES := {
	# ── 커먼 (원소) ──
	"silicon": {"a": Color("8ec5e8"), "b": Color("e6f6ff"), "sprite": "shard", "orient": true,
		"hit": {"parts": [{"s": "tri", "n": 5, "d": [40, 66], "grav": 160.0, "spin": 9.0}, {"s": "glint", "n": 2, "d": [20, 34], "col": "w", "life": 0.22}]}},
	"copper": {"motion": "beam", "a": Color("ff8a3a"), "b": Color("ffe26a"), "wave": "zigzag", "width": 4.0, "amp": 7.0, "wl": 14.0, "seg": 42.0,
		"hit": {"parts": [{"s": "spark", "n": 5, "d": [34, 58], "col": ["a", "b"], "life": 0.22}]}},
	"tungsten": {"a": Color("727a88"), "b": Color("b8c0cc"), "sprite": "slug", "orient": true, "arc": 0.0, "tail": "dots",
		"hit": {"parts": [{"s": "puff", "n": 5, "d": [26, 44], "col": "b", "life": 0.34, "grav": -60.0}, {"s": "tri", "n": 3, "d": [36, 56], "grav": 220.0}]}},
	"indium": {"a": Color("b48fe6"), "b": Color("eadcff"), "sprite": "wblob", "arc": 0.2, "tail": "none",
		"trail": {"s": "bubble", "every": 0.05, "life": 0.16, "col": ["a"], "drift": 8.0, "px": 2.0},
		"hit": {"parts": [{"s": "bubble", "n": 5, "d": [30, 56], "col": "a", "life": 0.34, "grav": -80.0}]}},
	"germanium": {"a": Color("dfe6f0"), "b": Color("9fd6ff"), "sprite": "needle", "orient": true, "arc": 0.04, "tail": "none",
		"trail": {"s": "twinkle", "every": 0.04, "life": 0.14, "col": ["b", "w"], "drift": 6.0},
		"hit": {"parts": [{"s": "glint", "n": 5, "d": [30, 60], "col": ["b", "w"], "life": 0.26}]}},
	"gold": {"a": Color("ffc93a"), "b": Color("fff0a0"), "sprite": "nugget", "spin": 10.0, "tail": "none",
		"trail": {"s": "twinkle", "every": 0.025, "life": 0.22, "col": ["a", "b", "w"], "drift": 14.0},
		"hit": {"parts": [{"s": "glint", "n": 7, "d": [34, 70], "col": ["a", "b"], "life": 0.32, "grav": 90.0}]}},
	# ── 언커먼 (가공 소재) ──
	"silicon_wafer": {"a": Color("c9b8ff"), "b": Color("8ff0ff"), "sprite": "wafer", "spin": 20.0, "tail": "none",
		"hit": {"parts": [{"s": "fleck", "n": 8, "d": [36, 66], "col": RAINBOW, "grav": 160.0, "life": 0.34}]}},
	"alloy": {"a": Color("a9b3bf"), "b": Color("ff8a3a"), "sprite": "nut", "spin": 16.0,
		"hit": {"parts": [{"s": "spark", "n": 4, "d": [36, 60], "col": "b", "life": 0.2}, {"s": "tri", "n": 3, "d": [28, 48], "col": "a", "grav": 220.0}]}},
	"substrate": {"a": Color("5cc05a"), "b": Color("ffc93a"), "sprite": "chip", "spin": 8.0,
		"hit": {"parts": [{"s": "glint", "n": 5, "d": [30, 56], "col": ["a", "b"]}]}},
	"conductor": {"a": Color("d2773a"), "b": Color("ffe45a"), "sprite": "cslug", "orient": true, "arc": 0.05, "tail": "none",
		"trail": {"s": "twinkle", "every": 0.035, "life": 0.14, "col": ["b", Color("6fe3ff")], "drift": 10.0},
		"hit": {"parts": [{"s": "spark", "n": 5, "d": [32, 58], "col": [Color("6fe3ff"), "b"], "life": 0.22}]}},
	"doping": {"a": Color("6fd65a"), "b": Color("d8f2ff"), "sprite": "flask", "spin": 12.0, "arc": 0.45, "arc_max": 70.0, "tail": "none",
		"hit": {"parts": [{"s": "bubble", "n": 4, "d": [28, 50], "col": "a", "grav": -70.0, "life": 0.36}, {"s": "droplet", "n": 4, "d": [34, 60], "col": "a", "grav": 260.0}]}},
	"etching": {"a": Color("b8ec3a"), "b": Color("eaffb0"), "sprite": "drop", "orient": true, "arc": 0.06, "copies": 3, "lag": 0.03, "tail": "none", "glow": false,
		"hit": {"parts": [{"s": "droplet", "n": 6, "d": [30, 58], "col": "a", "grav": 320.0, "life": 0.34}]}},
	# ── 레어 (전자 부품) ──
	"transistor": {"a": Color("5ab8ff"), "b": Color("3a3a4a"), "sprite": "chevron", "orient": true, "arc": 0.05, "copies": 2, "lag": 0.04, "tail": "none",
		"hit": {"parts": [{"s": "spark", "n": 5, "d": [34, 60], "col": ["a", "w"], "life": 0.22}]}},
	"resistor": {"a": Color("e6d2a6"), "b": Color("9a5a32"), "sprite": "resistor", "spin": 14.0,
		"hit": {"parts": [{"s": "fleck", "n": 8, "d": [34, 64], "col": [Color("9a5a32"), Color("ff5a5a"), Color("ff9a3a"), Color("e8a93a")], "grav": 170.0, "life": 0.34}]}},
	"capacitor": {"a": Color("4aa0ff"), "b": Color("bfe6ff"), "sprite": "orb2", "tail": "dots",
		"hit": {"wide": 60.0, "parts": [{"s": "spark", "n": 6, "d": [44, 78], "col": ["a", "b", "w"], "life": 0.24}, {"s": "zap", "n": 2, "d": [30, 50], "col": "b", "life": 0.2, "px": 3.0}]}},
	"diode": {"a": Color("ff4a4a"), "b": Color("ffe0d8"), "sprite": "diodehead", "orient": true, "arc": 0.0, "tail": "dots",
		"hit": {"parts": [{"s": "glint", "n": 5, "d": [30, 56], "col": ["a", "b"], "life": 0.24}]}},
	"ic": {"a": Color("444858"), "b": Color("d6dde6"), "sprite": "chip", "spin": 12.0,
		"hit": {"parts": [{"s": "bit", "n": 6, "d": [32, 60], "col": [Color("6fe3ff"), Color("d6dde6")], "grav": 120.0, "px": 3.0}]}},
	"pcb": {"a": Color("4cb04a"), "b": Color("ffc93a"), "sprite": "board", "spin": 10.0, "arc": 0.4, "arc_max": 60.0, "tail": "none",
		"hit": {"wide": 64.0, "parts": [{"s": "trace", "n": 7, "d": [44, 80], "col": "b", "spin": 6.0}]}},
	# ── 유니크 (PC 부품) ──
	"cpu": {"motion": "beam", "a": Color("e4f2ff"), "b": Color("5ab8ff"), "width": 4.0, "wave": "square", "amp": 6.0, "wl": 14.0, "edge": Color("5ab8ff"), "seg": 44.0,
		"hit": {"parts": [{"s": "star", "n": 6, "d": [36, 66], "col": "gold"}]}},
	"gpu": {"motion": "beam", "a": Color("ff3a5a"), "b": Color("ffa0b4"), "width": 12.0, "seg": 46.0,
		"hit": {"parts": [{"s": "bit", "n": 8, "d": [34, 66], "col": RGB, "grav": 100.0, "px": 3.0}]}},
	"ram": {"a": Color("4cb04a"), "b": Color("2e3140"), "sprite": "ram", "spin": 14.0,
		"hit": {"wide": 60.0, "parts": [{"s": "bit", "n": 8, "d": [44, 80], "col": ["a", Color("2e3140")], "grav": 140.0, "px": 3.0}]}},
	"ssd": {"a": Color("a26bff"), "b": Color("ffe04a"), "sprite": "byte", "copies": 3, "lag": 0.028, "arc": 0.04, "tail": "none", "glow": false,
		"hit": {"parts": [{"s": "bit", "n": 5, "d": [32, 60], "col": "a", "px": 3.0, "grav": 90.0}, {"s": "zap", "n": 2, "d": [26, 44], "col": "b", "px": 3.0, "life": 0.22}]}},
	"mainboard": {"a": Color("ff9a2a"), "b": Color("6fcf5a"), "sprite": "gear", "spin": 12.0, "arc": 0.4, "arc_max": 60.0, "tail": "none",
		"hit": {"wide": 68.0, "parts": [{"s": "gear", "n": 3, "d": [40, 70], "col": "a", "spin": 10.0, "px": 3.0, "grav": 160.0}, {"s": "puff", "n": 4, "d": [30, 50], "col": "a", "grav": -50.0}]}},
	"psu": {"a": Color("ffd83a"), "b": Color("3a3a4a"), "sprite": "zap", "orient": false, "arc": 0.1,
		"hit": {"parts": [{"s": "spark", "n": 6, "d": [34, 60], "col": ["a", "w"], "life": 0.22}]}},
	# 309: NPU — 보라 물결 신호(추론), 배터리 — 번개 덩이가 떨어져 넓게 방전
	"npu": {"motion": "beam", "a": Color("e8dcff"), "b": Color("b07cff"), "width": 4.0, "wave": "sine", "amp": 5.0, "wl": 18.0, "edge": Color("b07cff"), "seg": 44.0,
		"hit": {"parts": [{"s": "bit", "n": 5, "d": [32, 58], "col": ["b", Color("2ad8c8")], "grav": 100.0, "px": 3.0}, {"s": "star", "n": 3, "d": [36, 60], "col": "gold"}]}},
	"battery": {"a": Color("b8ec3a"), "b": Color("ffe45a"), "sprite": "zap", "orient": false, "arc": 0.3, "arc_max": 50.0, "tail": "none",
		"trail": {"s": "twinkle", "every": 0.03, "life": 0.14, "col": ["b", "w"], "drift": 8.0},
		"hit": {"wide": 70.0, "parts": [{"s": "spark", "n": 6, "d": [44, 78], "col": ["a", "b", "w"], "life": 0.24}, {"s": "zap", "n": 2, "d": [30, 50], "col": "b", "life": 0.2, "px": 3.0}]}},
	# ── 전설 (완성 기기) ──
	"gaming_pc": {"a": Color("ff8a2a"), "b": Color("ff4ad8"), "sprite": "fireball", "orient": true, "arc": 0.1, "tail": "none",
		"trail": {"s": "flame", "every": 0.022, "life": 0.18, "col": ["a", "b"], "drift": 10.0},
		"hit": {"wide": 76.0, "parts": [{"s": "flame", "n": 5, "d": [40, 72], "col": ["a", "b"], "grav": -90.0, "life": 0.32}, {"s": "fleck", "n": 6, "d": [50, 84], "col": RAINBOW, "grav": 160.0}]}},
	"server": {"a": Color("3a8cff"), "b": Color("a0d8ff"), "sprite": "packet", "copies": 3, "lag": 0.035, "arc": 0.1, "tail": "none",
		"hit": {"parts": [{"s": "packet", "n": 3, "d": [36, 60], "col": "a", "px": 3.0, "grav": 150.0}, {"s": "glint", "n": 4, "d": [28, 52], "col": "b"}]}},
	"supercomp": {"a": Color("2ad8c8"), "b": Color("ffc93a"), "sprite": "qdart", "orient": true, "arc": 0.08, "tail": "none",
		"trail": {"s": "twinkle", "every": 0.03, "life": 0.14, "col": ["a", "b"], "drift": 8.0},
		"hit": {"parts": [{"s": "star", "n": 7, "d": [40, 74], "col": ["a", "gold"]}]}},
	"smartphone": {"a": Color("ff7ac8"), "b": Color("ffd0ea"), "sprite": "wave", "orient": true, "arc": 0.0, "copies": 3, "lag": 0.04, "tail": "none", "glow": false,
		"hit": {"wide": 72.0, "parts": [{"s": "heart", "n": 4, "d": [36, 62], "col": "a", "grav": -60.0, "life": 0.34}, {"s": "glint", "n": 3, "d": [30, 52], "col": "b"}]}},
	"drone": {"a": Color("f4f6fa"), "b": Color("ff4a4a"), "sprite": "missile", "orient": true, "arc": 0.0, "tail": "none", "glow": false,
		"trail": {"s": "puff", "every": 0.018, "life": 0.24, "col": [Color("c8ccd4"), Color("e8eaef")], "drift": 8.0},
		"hit": {"parts": [{"s": "puff", "n": 5, "d": [22, 44], "col": [Color("ff9a3a"), Color("ffd84a"), Color("9aa0aa")], "grav": -70.0, "life": 0.34}, {"s": "flame", "n": 3, "d": [30, 50], "col": [Color("ff7a2a")], "grav": -80.0, "life": 0.28}, {"s": "spark", "n": 3, "d": [40, 64], "col": [Color("ff9a3a"), "w"]}]}},
	"cooling_sys": {"a": Color("8fe0ff"), "b": Color("ffffff"), "sprite": "snow", "spin": 8.0, "tail": "none",
		"trail": {"s": "twinkle", "every": 0.03, "life": 0.2, "col": ["a", "w"], "drift": 10.0},
		"hit": {"parts": [{"s": "puff", "n": 5, "d": [24, 46], "col": ["a", "w"], "grav": -40.0, "life": 0.36}, {"s": "snowlet", "n": 4, "d": [36, 60], "col": "a", "spin": 6.0}]}},
	# 309: 게임 콘솔 — 버튼(키캡)을 빠르게 연타해 날림
	"game_console": {"a": Color("4a8cff"), "b": Color("ff5a5a"), "sprite": "keycap", "copies": 2, "lag": 0.03, "spin": 10.0, "arc": 0.1, "tail": "none",
		"hit": {"parts": [{"s": "fleck", "n": 6, "d": [32, 60], "col": RGB, "grav": 140.0, "life": 0.3}, {"s": "star", "n": 3, "d": [30, 54], "col": "gold"}]}},
	# 309: 인공위성 — 높이 솟았다 떨어지는 신호탄 (하늘에서 내리꽂힘), 넓은 고리
	"satellite": {"a": Color("ffd84a"), "b": Color("6fe3ff"), "sprite": "orb2", "arc": 0.7, "arc_max": 130.0, "tail": "none",
		"trail": {"s": "twinkle", "every": 0.02, "life": 0.2, "col": ["a", "b", "w"], "drift": 6.0},
		"hit": {"wide": 76.0, "parts": [{"s": "spark", "n": 6, "d": [44, 80], "col": ["a", "b", "w"], "life": 0.26}, {"s": "glint", "n": 3, "d": [30, 52], "col": "b"}]}},
	# 345: 전기차 — 민트 번개 구슬이 짧은 호로 통통 튐, 넓은 맞음 고리 (범위). 미니카 부딪힘(CAR_HIT)도 이 hit 조각을 쓴다
	"electric_car": {"a": Color("5ee0b0"), "b": Color("ffe45a"), "sprite": "zap", "spin": 6.0, "arc": 0.35, "arc_max": 60.0, "tail": "none",
		"trail": {"s": "spark", "every": 0.025, "life": 0.18, "col": ["a", "b"], "drift": 8.0},
		"hit": {"wide": 70.0, "parts": [{"s": "spark", "n": 5, "d": [36, 64], "col": ["a", "b", "w"], "life": 0.24}, {"s": "star", "n": 3, "d": [28, 50], "col": "b"}]}},
}

static var _cache := {}


static func has_style(id: String) -> bool:
	return STYLES.has(id)


static func ids() -> Array:
	return STYLES.keys()


## 기본값을 채운 줄 (없으면 빈 사전). 조각의 "a"·"b"·"w"·"gold"는 색으로 바꿔 둔다
static func style(id: String) -> Dictionary:
	if not STYLES.has(id):
		return {}
	if _cache.has(id):
		return _cache[id]
	var s := DEFAULT.duplicate(true)
	s.merge(STYLES[id], true)
	var hit := HIT_DEFAULT.duplicate(true)
	hit.merge(s["hit"], true)
	var parts := []
	for p in hit["parts"]:
		var q := PART_DEFAULT.duplicate(true)
		q.merge(p, true)
		q["col"] = _colors(q["col"], s)
		q["d"] = [float(q["d"][0]), float(q["d"][1])]
		parts.append(q)
	hit["parts"] = parts
	s["hit"] = hit
	if not (s["trail"] as Dictionary).is_empty():
		var t := {"s": "twinkle", "every": 0.03, "life": 0.2, "col": "a", "drift": 10.0}
		t.merge(s["trail"], true)
		t["col"] = _colors(t["col"], s)
		s["trail"] = t
	_cache[id] = s
	return s


static func _colors(v: Variant, s: Dictionary) -> Array:
	var arr: Array = v if v is Array else [v]
	var out := []
	for c in arr:
		out.append(_color(c, s))
	return out


static func _color(c: Variant, s: Dictionary) -> Color:
	if c is Color:
		return c
	match String(c):
		"a":
			return s["a"]
		"b":
			return s["b"]
		"gold":
			return Color("ffd84a")
	return Color.WHITE
