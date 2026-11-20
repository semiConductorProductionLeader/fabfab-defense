class_name SkillStyles
extends RefCounted
## 스킬마다 발동 연출 (구현사항 242 §3·§7). 보기 전용 — Sim·서버가 읽는 data/에 두지 않는다 (236 §2와 같은 까닭).
## 표에 없는 스킬은 121의 옛 연출(EffectLayer.skill_fx 옛 길)로 떨어진다.
##
## 줄: {u: 유닛 id(색 a·b는 ShotStyles 그 유닛 줄), a?, b?, fx: [조각, ...]}
## 조각 k (242 §3):
##   pulse {s?}                         발동한 유닛: 발밑 고리 + 머리 위 상징
##   ring  {at, r?, line, w, sec, col}  범위 고리 (at "area": 대상 있으면 대상 자리, 없으면 유닛. r 0 = 이벤트 반경 × AREA_K)
##   zone  {s, every, fill, col}        지속 지대 (유닛 둘레, 효과 시간 동안, 다시 발동하면 늘림)
##   link  {to "hits", line, w, rider, col}          유닛 → 닿은 적 선 (아군 선은 차분하게 다듬기에서 없앰 → glow)
##   glow  {to "allies", col}              버프 받은 아군 발밑 은은한 빛 (짧게, 242 §12)
##   chain {mode "line"/"shot"/"drop", line, s, w, hop, hit}  유닛 → 첫 대상 → 다음 … 차례로
##   fan   {s, arc, stagger, hit}       닿은 적마다 날아가는 그림 (부채꼴)
##   drop  {to, s, px, h, hit}          위에서 떨어지는 그림
##   mark  {to "hits"/"target"/"unit", s, px, sec, rot, spin, col}  머리 위 상태 표 (같은 적·같은 표는 하나)
##   panel {to, kind "bsod"/"progress"}
##   parts {at "hits"/"target"/"area"/"unit", parts: [10x 조각 형식]}
##   aura  {to "allies"/"self", s, col}  버프 지속 기운
##   rise  {s, px}                      유닛에서 솟는 그림 (코인)
##   flash {col}                        판 전체 은은한 번쩍 (전체 피해)
##   word  {key, need_hits}             작은 외곽선 글자 (242 §5)
## line: "ray" 곧은·"bolt" 지그재그·"trace" ㄱ자 회로·"dash" 점선·"wave" 물결 / ring line: "solid"·"dash"·"double"·"wave"·"triple"
## col: "a"·"b"·"w"·"gold" 또는 색 또는 그 목록

const KINDS := ["pulse", "ring", "zone", "link", "glow", "chain", "fan", "drop", "mark", "panel", "parts", "aura", "rise", "flash", "word"]
const LINES := ["ray", "bolt", "trace", "dash", "wave"]
const RINGS := ["solid", "dash", "double", "wave", "triple"]
const WORDS := ["SKILL_W_BOOM", "SKILL_W_FREEZE", "SKILL_W_END"]

const DEF := {
	"pulse": {"s": "", "px": 3.0, "sec": 0.6},
	"ring": {"at": "area", "r": 0.0, "line": "solid", "w": 5.0, "sec": 0.45, "col": "a"},
	"zone": {"s": "snowlet", "every": 0.22, "fill": 0.1, "col": "a"},
	"link": {"to": "allies", "line": "ray", "w": 4.0, "rider": "", "col": "a", "sec": 0.55},
	"chain": {"mode": "line", "line": "bolt", "s": "", "px": 3.0, "w": 4.0, "hop": 0.07, "col": "a", "hit": []},
	"fan": {"s": "missile", "px": 3.0, "arc": 40.0, "stagger": 0.04, "col": "a", "hit": []},
	"drop": {"to": "target", "s": "anvil", "px": 3.0, "h": 90.0, "col": "a", "hit": []},
	"mark": {"to": "hits", "s": "star", "px": 3.0, "sec": 0.9, "rot": 0.0, "spin": 0.0, "col": "a"},
	"panel": {"to": "hits", "kind": "bsod", "col": "a"},
	"parts": {"at": "target", "parts": []},
	"glow": {"to": "allies", "col": "a"},
	"aura": {"to": "allies", "s": "twinkle", "col": "a"},
	"rise": {"s": "coin", "px": 3.5, "col": "a"},
	"flash": {"col": "a"},
	"word": {"key": "", "need_hits": false, "col": "a"},
}
const PART := {"s": "star", "n": 6, "d": [40.0, 70.0], "life": 0.3, "col": "a", "grav": 0.0, "spin": 0.0, "px": 3.0}

const RAINBOW := ShotStyles.RAINBOW
const RGB := ShotStyles.RGB
const GOLD := Color("ffd84a")
const FROST := Color("bff0ff")
const RED := Color("ff4a4a")

const STYLES := {
	# ── 커먼 (해금 스킬만) ──
	"silicon_refine": {"u": "silicon", "fx": [
		{"k": "mark", "to": "target", "s": "crystal", "px": 4.0, "sec": 0.6},
		{"k": "parts", "parts": [{"s": "tri", "n": 5, "d": [36, 60], "grav": 160.0, "spin": 8.0}, {"s": "glint", "n": 3, "d": [20, 40], "col": "w"}]}]},
	"copper_spark": {"u": "copper", "fx": [
		{"k": "chain", "line": "bolt", "w": 4.0, "col": "a", "hit": [{"s": "spark", "n": 3, "d": [20, 40], "col": ["a", "b"], "life": 0.22}]}]},
	"tungsten_slam": {"u": "tungsten", "fx": [
		{"k": "drop", "s": "anvil", "px": 3.5, "hit": [{"s": "puff", "n": 5, "d": [26, 50], "col": "b", "grav": -40.0, "life": 0.36}, {"s": "tri", "n": 3, "d": [30, 50], "grav": 220.0}]}]},
	"indium_melt": {"u": "indium", "fx": [
		{"k": "mark", "s": "melt", "px": 3.5},
		{"k": "parts", "parts": [{"s": "droplet", "n": 4, "d": [24, 44], "grav": 240.0, "life": 0.36}]}]},
	"germanium_infrared": {"u": "germanium", "fx": [
		{"k": "mark", "to": "target", "s": "reticle", "px": 3.5, "sec": 0.6, "col": RED},
		{"k": "mark", "s": "crack", "px": 2.5, "sec": 0.9, "col": Color("b07cff")}]},
	"gold_flake": {"u": "gold", "fx": [
		{"k": "rise", "s": "coin", "px": 3.0},
		{"k": "parts", "at": "unit", "parts": [{"s": "twinkle", "n": 5, "d": [20, 40], "col": ["a", "b", "w"], "grav": -30.0}]}]},
	# ── 언커먼 ──
	"silicon_wafer_byproduct": {"u": "silicon_wafer", "fx": [
		{"k": "rise", "s": "wafer", "px": 3.5},
		{"k": "parts", "at": "unit", "parts": [{"s": "fleck", "n": 6, "d": [24, 48], "col": RAINBOW, "grav": 120.0}]}]},
	"wafer_dicing": {"u": "silicon_wafer", "fx": [
		{"k": "mark", "to": "target", "s": "xcut", "px": 4.0, "sec": 0.45, "col": "w", "y": 0.0},
		{"k": "parts", "parts": [{"s": "fleck", "n": 8, "d": [34, 62], "col": RAINBOW, "grav": 160.0}]}]},
	"alloy_fracture": {"u": "alloy", "fx": [
		{"k": "mark", "s": "crack", "px": 3.0, "col": Color("b07cff")},
		{"k": "parts", "parts": [{"s": "tri", "n": 5, "d": [30, 56], "col": ["a", "b"], "grav": 220.0, "spin": 8.0}]}]},
	"alloy_smash": {"u": "alloy", "fx": [
		{"k": "drop", "s": "nut", "px": 4.0, "hit": [{"s": "spark", "n": 5, "d": [34, 60], "col": "b", "life": 0.22}, {"s": "puff", "n": 3, "d": [20, 36], "col": "a", "grav": -40.0}]}]},
	"substrate_assist": {"u": "substrate", "fx": [
		{"k": "pulse", "s": "chip"},
		{"k": "glow", "to": "allies", "col": "a"},
		{"k": "aura", "to": "allies", "s": "chip"}]},
	"substrate_barrier": {"u": "substrate", "fx": [
		{"k": "pulse"},
		{"k": "ring", "line": "dash", "w": 5.0, "sec": 0.6},
		{"k": "mark", "s": "chip", "px": 2.5, "sec": 0.8}]},
	"conductor_arc": {"u": "conductor", "fx": [
		{"k": "chain", "line": "ray", "w": 6.0, "col": "a", "rider": "twinkle", "hit": [{"s": "spark", "n": 3, "d": [20, 40], "col": [Color("6fe3ff"), "b"], "life": 0.22}]}]},
	"conductor_overcurrent": {"u": "conductor", "fx": [
		{"k": "mark", "s": "zap", "px": 3.5, "sec": 0.6, "col": "b"},
		{"k": "parts", "parts": [{"s": "spark", "n": 4, "d": [26, 46], "col": ["b", "w"], "life": 0.2}]}]},
	"doping_surge": {"u": "doping", "fx": [
		{"k": "parts", "parts": [{"s": "bubble", "n": 5, "d": [30, 56], "grav": -80.0, "life": 0.4}, {"s": "droplet", "n": 4, "d": [34, 60], "grav": 240.0}]}]},
	"doping_impurity": {"u": "doping", "fx": [
		{"k": "drop", "s": "droplet", "px": 4.0, "h": 70.0, "hit": [{"s": "droplet", "n": 4, "d": [20, 40], "grav": 260.0}]},
		{"k": "mark", "s": "crack", "px": 2.5, "col": Color("b07cff")}]},
	"etching_acid": {"u": "etching", "fx": [
		{"k": "mark", "s": "bubbles", "px": 3.0},
		{"k": "parts", "parts": [{"s": "droplet", "n": 6, "d": [26, 50], "grav": 300.0, "life": 0.34}]}]},
	"etching_spread": {"u": "etching", "fx": [
		{"k": "ring", "line": "wave", "w": 5.0},
		{"k": "mark", "s": "bubbles", "px": 2.5}]},
	# ── 레어 ──
	"transistor_turbo": {"u": "transistor", "fx": [
		{"k": "parts", "at": "unit", "parts": [{"s": "chevron", "n": 5, "d": [30, 56], "col": ["a", "w"], "px": 3.0, "grav": -80.0, "life": 0.3}]},
		{"k": "aura", "to": "self", "s": "chevron", "col": "a"}]},
	"transistor_switching": {"u": "transistor", "fx": [
		{"k": "aura", "to": "self", "s": "up"}]},
	"resistor_strike": {"u": "resistor", "fx": [
		{"k": "mark", "s": "resistor", "px": 3.0, "sec": 0.9},
		{"k": "parts", "parts": [{"s": "fleck", "n": 6, "d": [30, 56], "col": [Color("9a5a32"), Color("ff5a5a"), Color("ff9a3a"), Color("e8a93a")], "grav": 160.0}]}]},
	"resistor_overload": {"u": "resistor", "fx": [
		{"k": "mark", "to": "target", "s": "bigflame", "px": 3.0, "sec": 0.5, "col": Color("ff7a2a"), "b": Color("ffd84a"), "y": -20.0},
		{"k": "parts", "parts": [{"s": "puff", "n": 5, "d": [24, 44], "col": [Color("9aa0aa"), Color("c8ccd4")], "grav": -60.0, "life": 0.4}]}]},
	"capacitor_discharge": {"u": "capacitor", "fx": [
		{"k": "ring", "line": "solid", "w": 5.0, "col": "a"},
		{"k": "link", "to": "hits", "line": "bolt", "w": 5.0, "col": "a", "sec": 0.4},
		{"k": "parts", "at": "area", "parts": [{"s": "spark", "n": 6, "d": [34, 60], "col": ["a", "b", "w"], "life": 0.24}]}]},
	"capacitor_leak": {"u": "capacitor", "fx": [
		{"k": "ring", "line": "double", "w": 4.0},
		{"k": "parts", "at": "area", "parts": [{"s": "zap", "n": 4, "d": [40, 70], "col": "b", "life": 0.24}]}]},
	"diode_pulse": {"u": "diode", "fx": [
		{"k": "link", "to": "hits", "line": "ray", "w": 6.0, "rider": "arrow", "col": "a", "sec": 0.4},
		{"k": "mark", "s": "star", "px": 3.0, "sec": 0.7, "col": "a"}]},
	"diode_reverse": {"u": "diode", "fx": [
		{"k": "mark", "s": "arrow", "px": 4.0, "rot": PI, "sec": 0.9},
		{"k": "parts", "parts": [{"s": "glint", "n": 4, "d": [26, 48], "col": ["a", "b"]}]}]},
	"ic_precision": {"u": "ic", "fx": [
		{"k": "mark", "to": "target", "s": "reticle", "px": 3.0, "sec": 0.4, "col": Color("6fe3ff")},
		{"k": "parts", "parts": [{"s": "bit", "n": 6, "d": [30, 60], "col": [Color("6fe3ff"), Color("d6dde6")], "grav": 120.0, "px": 3.0}, {"s": "star", "n": 3, "d": [36, 60], "col": "gold"}]}]},
	"ic_parallel": {"u": "ic", "fx": [
		{"k": "mark", "to": "target", "s": "chip", "px": 3.5, "sec": 0.45, "x": -10.0, "y": -40.0},
		{"k": "mark", "to": "target", "s": "chip", "px": 3.5, "sec": 0.45, "x": 10.0, "y": -48.0, "key": "chip2"},
		{"k": "parts", "parts": [{"s": "bit", "n": 5, "d": [30, 56], "col": [Color("6fe3ff")], "px": 3.0, "grav": 100.0}]}]},
	"pcb_circuit": {"u": "pcb", "fx": [
		{"k": "pulse", "s": "board"},
		{"k": "glow", "to": "allies", "col": "b"},
		{"k": "aura", "to": "allies", "s": "trace", "col": "b"}]},
	"pcb_solder": {"u": "pcb", "fx": [
		{"k": "ring", "col": Color("ff9a3a")},
		{"k": "mark", "s": "flame", "px": 3.5, "col": Color("ff9a3a"), "b": Color("ffe45a")},
		{"k": "parts", "at": "area", "parts": [{"s": "puff", "n": 4, "d": [20, 40], "col": [Color("c8ccd4")], "grav": -60.0, "life": 0.4}]}]},
	# ── 유니크 ──
	"cpu_burst": {"u": "cpu", "fx": [
		{"k": "pulse", "s": "clock"},
		{"k": "aura", "to": "self", "s": "up", "col": "b"}]},
	"cpu_turbo_boost": {"u": "cpu", "fx": [
		{"k": "parts", "at": "unit", "parts": [{"s": "byte", "n": 4, "d": [30, 54], "col": ["w", "b"], "px": 3.0, "grav": -80.0}]},
		{"k": "aura", "to": "self", "s": "chevron", "col": "a"}]},
	"cpu_cache": {"u": "cpu", "fx": [
		{"k": "drop", "s": "byte", "px": 4.0, "h": 80.0, "col": "b", "hit": [{"s": "bit", "n": 4, "d": [20, 40], "col": "b", "grav": 120.0}]},
		{"k": "mark", "s": "crack", "px": 2.5, "col": Color("b07cff")}]},
	"gpu_parallel_render": {"u": "gpu", "fx": [
		{"k": "ring", "line": "triple", "w": 4.0},
		{"k": "parts", "at": "area", "parts": [{"s": "bit", "n": 8, "d": [40, 76], "col": RGB, "grav": 100.0}]}]},
	"gpu_pipeline_split": {"u": "gpu", "fx": [
		{"k": "chain", "line": "trace", "w": 4.0, "col": "a", "hit": [{"s": "bit", "n": 4, "d": [24, 44], "col": RGB, "grav": 100.0}]}]},
	"gpu_raytrace": {"u": "gpu", "fx": [
		{"k": "chain", "line": "ray", "w": 4.0, "col": "a", "hit": [{"s": "glint", "n": 3, "d": [20, 40], "col": ["w", "b"]}]}]},
	"ram_cache_hit": {"u": "ram", "fx": [
		{"k": "drop", "s": "ram", "px": 3.5, "hit": [{"s": "bit", "n": 6, "d": [30, 56], "col": ["a", Color("2e3140")], "grav": 140.0}]}]},
	"ram_memory_free": {"u": "ram", "fx": [
		{"k": "pulse", "s": "ram"},
		{"k": "ring", "line": "dash", "w": 5.0, "col": "a"},
		{"k": "parts", "at": "hits", "parts": [{"s": "bit", "n": 3, "d": [20, 40], "col": ["a", Color("2e3140")], "grav": 140.0}]}]},
	"ram_dump": {"u": "ram", "fx": [
		{"k": "ring", "line": "double", "w": 5.0, "col": "a"},
		{"k": "drop", "to": "hits", "s": "ram", "px": 3.0, "h": 80.0, "hit": [{"s": "bit", "n": 3, "d": [20, 40], "col": ["a"], "grav": 140.0}]}]},
	"ssd_io_burst": {"u": "ssd", "fx": [
		{"k": "parts", "parts": [{"s": "byte", "n": 6, "d": [34, 64], "col": "a", "px": 3.0, "grav": 90.0}, {"s": "zap", "n": 3, "d": [26, 46], "col": "b", "life": 0.22}]}]},
	"ssd_force_format": {"u": "ssd", "fx": [
		{"k": "panel", "to": "hits", "kind": "progress"}]},
	"ssd_rebate": {"u": "ssd", "fx": [
		{"k": "rise", "s": "coin", "col": Color("ffc93a")},
		{"k": "parts", "at": "unit", "parts": [{"s": "bit", "n": 4, "d": [20, 40], "col": "a", "grav": -40.0}]}]},
	"ssd_trim": {"u": "ssd", "fx": [
		{"k": "mark", "s": "byte", "px": 3.0},
		{"k": "parts", "parts": [{"s": "bit", "n": 4, "d": [30, 50], "col": "a", "grav": 120.0}]}]},
	"mainboard_reset": {"u": "mainboard", "fx": [
		{"k": "pulse", "s": "gear"},
		{"k": "ring", "line": "dash", "w": 5.0},
		{"k": "mark", "s": "gear", "px": 3.0, "sec": 0.6, "spin": 4.0}]},
	"mainboard_power_cut": {"u": "mainboard", "fx": [
		{"k": "mark", "to": "target", "s": "plug", "px": 3.5, "sec": 0.5, "col": "b"},
		{"k": "parts", "parts": [{"s": "spark", "n": 4, "d": [24, 44], "col": ["b", "w"], "life": 0.2}]}]},
	"mainboard_power": {"u": "mainboard", "fx": [
		{"k": "pulse", "s": "plug"},
		{"k": "ring", "line": "double", "w": 5.0},
		{"k": "mark", "s": "plug", "px": 3.0, "sec": 0.7}]},
	"psu_voltage_boost": {"u": "psu", "fx": [
		{"k": "pulse", "s": "zap"},
		{"k": "glow", "to": "allies", "col": "a"},
		{"k": "aura", "to": "allies", "s": "zap"}]},
	"psu_brownout": {"u": "psu", "fx": [
		{"k": "pulse", "s": "zap"},
		{"k": "ring", "line": "wave", "w": 5.0, "col": Color("8a8fa0")},
		{"k": "mark", "s": "down", "px": 3.0, "sec": 0.8, "col": Color("8a8fa0")}]},
	"psu_stable": {"u": "psu", "fx": [
		{"k": "pulse", "s": "zap"},
		{"k": "ring", "line": "wave", "w": 5.0},
		{"k": "mark", "s": "crack", "px": 2.5, "col": Color("b07cff")}]},
	# 309: NPU·배터리
	"npu_inference": {"u": "npu", "fx": [
		{"k": "mark", "to": "target", "s": "reticle", "px": 3.0, "sec": 0.4},
		{"k": "parts", "parts": [{"s": "star", "n": 5, "d": [36, 64], "col": "gold"}]}]},
	"npu_weakpoint": {"u": "npu", "fx": [
		{"k": "mark", "s": "crack", "px": 2.5, "col": Color("b07cff")}]},
	"npu_deep_learning": {"u": "npu", "fx": [
		{"k": "pulse", "s": "chip"},
		{"k": "parts", "parts": [{"s": "bit", "n": 6, "d": [32, 60], "col": ["a", "b"], "grav": 90.0, "px": 3.0}, {"s": "star", "n": 4, "d": [40, 70], "col": "gold"}]}]},
	"battery_discharge": {"u": "battery", "fx": [
		{"k": "ring", "line": "wave", "w": 5.0, "col": "b"},
		{"k": "parts", "at": "area", "parts": [{"s": "zap", "n": 5, "d": [40, 76], "col": ["a", "b"], "life": 0.24}]}]},
	"battery_overcharge": {"u": "battery", "fx": [
		{"k": "ring", "line": "solid", "w": 5.0, "col": Color("ff9a3a")},
		{"k": "mark", "s": "flame", "px": 3.0, "col": Color("ff9a3a"), "b": Color("ffe45a")},
		{"k": "parts", "at": "area", "parts": [{"s": "zap", "n": 4, "d": [30, 56], "col": ["a", "b"], "life": 0.24}]}]},
	"battery_thermal_runaway": {"u": "battery", "fx": [
		{"k": "mark", "s": "flame", "px": 3.5, "col": Color("ff9a3a"), "b": Color("ffe45a")},
		{"k": "parts", "parts": [{"s": "puff", "n": 4, "d": [20, 40], "col": [Color("c8ccd4")], "grav": -60.0, "life": 0.4}]}]},
	# ── 전설 ──
	"gaming_pc_overheat": {"u": "gaming_pc", "fx": [
		{"k": "ring", "line": "solid", "w": 6.0},
		{"k": "mark", "s": "flame", "px": 3.5, "col": "a", "b": "b"}]},
	"gaming_pc_gpu_flare": {"u": "gaming_pc", "fx": [
		{"k": "ring", "line": "triple", "w": 5.0, "col": RAINBOW},
		{"k": "parts", "at": "area", "parts": [{"s": "fleck", "n": 10, "d": [40, 80], "col": RAINBOW, "grav": 150.0}, {"s": "star", "n": 3, "d": [40, 70], "col": "gold"}]}]},
	"gaming_pc_fan_failure": {"u": "gaming_pc", "fx": [
		{"k": "pulse"},
		{"k": "ring", "line": "wave", "w": 6.0, "col": Color("ff7a2a")},
		{"k": "mark", "s": "flame", "px": 3.0, "col": "a", "b": "b"},
		{"k": "parts", "at": "unit", "parts": [{"s": "puff", "n": 5, "d": [24, 44], "col": [Color("9aa0aa"), Color("c8ccd4")], "grav": -70.0, "life": 0.45}]}]},
	"gaming_pc_rgb": {"u": "gaming_pc", "fx": [
		{"k": "aura", "to": "self", "s": "fleck", "col": RAINBOW}]},
	"gaming_pc_meltdown": {"u": "gaming_pc", "fx": [
		{"k": "ring", "line": "double", "w": 7.0},
		{"k": "parts", "at": "area", "parts": [{"s": "bigflame", "n": 5, "d": [40, 72], "col": ["a"], "grav": -90.0, "life": 0.4}]},
		{"k": "mark", "s": "flame", "px": 3.5, "col": "a", "b": "b"}]},
	"server_dataflood": {"u": "server", "fx": [
		{"k": "ring", "line": "wave", "w": 5.0},
		{"k": "parts", "at": "area", "parts": [{"s": "packet", "n": 5, "d": [40, 72], "col": "a", "grav": 140.0}]}]},
	"server_traffic_block": {"u": "server", "fx": [
		{"k": "ring", "line": "dash", "w": 5.0},
		{"k": "mark", "s": "xcut", "px": 3.0, "sec": 0.5, "col": Color("ff5a5a")},
		{"k": "parts", "at": "area", "parts": [{"s": "packet", "n": 4, "d": [20, 40], "col": "a", "grav": 120.0}]}]},
	"server_hosting": {"u": "server", "fx": [
		{"k": "rise", "s": "coin", "px": 3.0, "col": Color("ffc93a")},
		{"k": "parts", "at": "unit", "parts": [{"s": "packet", "n": 3, "d": [20, 40], "col": "a", "grav": -60.0}]}]},
	"server_balance": {"u": "server", "fx": [
		{"k": "pulse", "s": "packet"},
		{"k": "ring", "line": "dash", "w": 5.0},
		{"k": "mark", "s": "crack", "px": 2.5, "col": Color("b07cff")}]},
	"server_cloud": {"u": "server", "fx": [
		{"k": "mark", "to": "target", "s": "cloud", "px": 3.5, "sec": 0.7, "col": Color("e6f2ff"), "y": -80.0},
		{"k": "ring", "line": "solid", "w": 5.0},
		{"k": "parts", "at": "area", "parts": [{"s": "bit", "n": 8, "d": [30, 70], "col": "a", "grav": 320.0}]}]},
	"supercomp_overflow": {"u": "supercomp", "fx": [
		{"k": "parts", "parts": [{"s": "digit", "n": 5, "d": [34, 66], "col": ["a", "gold"], "px": 3.0, "grav": 60.0, "life": 0.4}]}]},
	"supercomp_analysis": {"u": "supercomp", "fx": [
		{"k": "mark", "to": "target", "s": "reticle", "px": 3.5, "sec": 0.7},
		{"k": "ring", "line": "dash", "w": 4.0},
		{"k": "mark", "s": "crack", "px": 2.5, "col": Color("b07cff")}]},
	"supercomp_final_calc": {"u": "supercomp", "fx": [
		{"k": "mark", "to": "hits", "s": "skull", "px": 3.5, "sec": 0.8, "col": "b"},
		{"k": "parts", "at": "hits", "parts": [{"s": "star", "n": 5, "d": [40, 70], "col": "gold"}]},
		{"k": "word", "key": "SKILL_W_END", "need_hits": true, "col": "b"}]},
	"supercomp_quantum": {"u": "supercomp", "fx": [
		{"k": "chain", "line": "dash", "w": 4.0, "col": "a", "hit": [{"s": "glint", "n": 4, "d": [20, 40], "col": ["a", "gold"]}]}]},
	"supercomp_singularity": {"u": "supercomp", "fx": [
		{"k": "pulse"},
		{"k": "ring", "line": "triple", "w": 6.0, "col": Color("8a5aff")},
		{"k": "mark", "to": "hits", "s": "vortex", "px": 3.0, "sec": 0.8, "spin": 5.0, "col": Color("8a5aff"), "y": -30.0},
		{"k": "word", "key": "SKILL_W_BOOM", "col": "a"}]},
	"smartphone_burst_alert": {"u": "smartphone", "fx": [
		{"k": "mark", "to": "target", "s": "alert", "px": 3.0, "sec": 0.6},
		{"k": "parts", "parts": [{"s": "heart", "n": 3, "d": [26, 48], "grav": -50.0, "life": 0.4}]}]},
	"smartphone_iot_sync": {"u": "smartphone", "fx": [
		{"k": "pulse", "s": "wave"},
		{"k": "glow", "to": "allies", "col": "a"},
		{"k": "aura", "to": "allies", "s": "heart"}]},
	"smartphone_emergency_stop": {"u": "smartphone", "fx": [
		{"k": "ring", "line": "double", "w": 5.0},
		{"k": "mark", "to": "hits", "s": "alert", "px": 3.0, "sec": 0.8}]},
	"smartphone_5g": {"u": "smartphone", "fx": [
		{"k": "ring", "line": "triple", "w": 4.0},
		{"k": "parts", "at": "area", "parts": [{"s": "wave", "n": 4, "d": [30, 60], "col": "a", "life": 0.3}]}]},
	"smartphone_update": {"u": "smartphone", "fx": [
		{"k": "pulse", "s": "down"},
		{"k": "glow", "to": "allies", "col": Color("5ad06a")},
		{"k": "aura", "to": "allies", "s": "down", "col": Color("5ad06a")}]},
	"drone_precision_strike": {"u": "drone", "fx": [
		{"k": "mark", "to": "target", "s": "reticle", "px": 3.5, "sec": 0.5, "col": "b", "y": 0.0}]},
	"drone_homing_missile": {"u": "drone", "fx": [
		{"k": "chain", "mode": "shot", "s": "missile", "px": 3.0, "hop": 0.09, "col": "a", "hit": [{"s": "puff", "n": 3, "d": [16, 32], "col": [Color("ff9a3a"), Color("ffd84a")], "grav": -60.0}]}]},
	"drone_chain_missile": {"u": "drone", "fx": [
		{"k": "fan", "s": "missile", "px": 3.0, "arc": 46.0, "stagger": 0.05, "hit": [{"s": "puff", "n": 3, "d": [16, 32], "col": [Color("ff9a3a"), Color("ffd84a")], "grav": -60.0}, {"s": "spark", "n": 2, "d": [24, 40], "col": [Color("ff9a3a")]}]}]},
	"drone_bombard": {"u": "drone", "fx": [
		{"k": "drop", "s": "bomb", "px": 3.5, "h": 110.0, "col": Color("3a3a4a"), "hit": [{"s": "flame", "n": 4, "d": [30, 56], "col": [Color("ff7a2a")], "grav": -80.0}]},
		{"k": "ring", "line": "solid", "w": 5.0, "col": Color("ff9a3a"), "delay": 0.18}]},
	"drone_formation": {"u": "drone", "fx": [
		{"k": "chain", "mode": "shot", "s": "chevron", "px": 3.0, "hop": 0.08, "col": "a", "hit": [{"s": "glint", "n": 3, "d": [20, 36], "col": ["w", "b"]}]}]},
	"cooling_cryofield": {"u": "cooling_sys", "fx": [
		{"k": "zone", "s": "snowlet", "col": "a"},
		{"k": "mark", "s": "snowlet", "px": 3.0, "sec": 1.2, "col": FROST}]},
	"cooling_flashfreeze": {"u": "cooling_sys", "fx": [
		{"k": "pulse", "s": "snow"},
		{"k": "ring", "line": "double", "w": 5.0},
		{"k": "mark", "s": "iceblock", "px": 3.0, "sec": 0.9}]},
	"cooling_thermal_crack": {"u": "cooling_sys", "fx": [
		{"k": "pulse", "s": "snow"},
		{"k": "ring", "line": "wave", "w": 5.0, "col": FROST},
		{"k": "parts", "at": "hits", "parts": [{"s": "tri", "n": 4, "d": [30, 56], "col": ["a", "w"], "grav": 200.0, "spin": 8.0}]},
		{"k": "mark", "s": "crack", "px": 2.5, "col": Color("b07cff")},
		{"k": "word", "key": "SKILL_W_BOOM", "col": "a"}]},
	"cooling_coolant": {"u": "cooling_sys", "fx": [
		{"k": "pulse", "s": "snow"},
		{"k": "glow", "to": "allies", "col": FROST},
		{"k": "aura", "to": "allies", "s": "snowlet", "col": FROST}]},
	"cooling_absolute_zero": {"u": "cooling_sys", "fx": [
		{"k": "pulse", "s": "snow"},
		{"k": "ring", "line": "double", "w": 8.0, "col": FROST},
		{"k": "mark", "s": "iceblock", "px": 3.0, "sec": 1.0},
		{"k": "word", "key": "SKILL_W_FREEZE", "col": "a"}]},
	# 309: 게임 콘솔
	"game_console_hot_streak": {"u": "game_console", "fx": [
		{"k": "parts", "at": "unit", "parts": [{"s": "keycap", "n": 3, "d": [26, 50], "col": RGB, "grav": -60.0, "px": 3.0}]},
		{"k": "aura", "to": "self", "s": "keycap", "col": RGB}]},
	"game_console_button_mash": {"u": "game_console", "fx": [
		{"k": "pulse", "s": "keycap"},
		{"k": "aura", "to": "self", "s": "up", "col": "a"}]},
	"game_console_game_over": {"u": "game_console", "fx": [
		{"k": "mark", "to": "target", "s": "skull", "px": 3.0, "sec": 0.6}]},
	"game_console_multiplayer": {"u": "game_console", "fx": [
		{"k": "pulse", "s": "keycap"},
		{"k": "glow", "to": "allies", "col": "a"},
		{"k": "aura", "to": "allies", "s": "keycap", "col": "a"}]},
	"game_console_finisher": {"u": "game_console", "fx": [
		{"k": "pulse", "s": "keycap"},
		{"k": "drop", "s": "star", "px": 4.0, "h": 90.0, "col": "gold", "hit": [{"s": "fleck", "n": 8, "d": [36, 70], "col": RGB, "grav": 140.0}]}]},
	# 309: 인공위성 — 하늘에서 떨어지는 신호·레이저
	"satellite_orbital_strike": {"u": "satellite", "fx": [
		{"k": "ring", "line": "double", "w": 6.0, "col": "b"},
		{"k": "drop", "to": "hits", "s": "zap", "px": 3.0, "h": 90.0, "col": "b", "hit": [{"s": "spark", "n": 3, "d": [20, 40], "col": ["a", "b"]}]}]},
	"satellite_signal_jam": {"u": "satellite", "fx": [
		{"k": "ring", "line": "wave", "w": 4.0, "col": Color("6fe3ff")},
		{"k": "mark", "to": "hits", "s": "antenna", "px": 3.0, "sec": 0.5}]},
	"satellite_solar_flare": {"u": "satellite", "fx": [
		{"k": "pulse", "s": "star"},
		{"k": "ring", "line": "triple", "w": 5.0, "col": GOLD},
		{"k": "parts", "at": "hits", "parts": [{"s": "glint", "n": 3, "d": [20, 40], "col": ["gold", "w"]}]}]},
	"satellite_gps_lock": {"u": "satellite", "fx": [
		{"k": "ring", "line": "dash", "w": 4.0},
		{"k": "mark", "to": "target", "s": "reticle", "px": 3.5, "sec": 0.7},
		{"k": "mark", "s": "crack", "px": 2.5, "col": Color("b07cff")}]},
	"satellite_orbital_laser": {"u": "satellite", "fx": [
		{"k": "pulse", "s": "antenna"},
		{"k": "ring", "line": "triple", "w": 6.0, "col": "b"},
		{"k": "drop", "to": "hits", "s": "zap", "px": 3.5, "h": 110.0, "col": "a", "hit": [{"s": "glint", "n": 4, "d": [24, 46], "col": ["a", "w"]}]}]},
	# 345: 전기차 — 미니카는 CarLayer가 그린다. 여기는 발동한 유닛의 번개 고동 + 차가 나가는 자리 반짝
	"electric_car_minicar": {"u": "electric_car", "fx": [
		{"k": "pulse", "s": "zap"},
		{"k": "parts", "at": "target", "parts": [{"s": "spark", "n": 4, "d": [24, 44], "col": ["a", "b"], "life": 0.22}]}]},
	"electric_car_regen_brake": {"u": "electric_car", "fx": [
		{"k": "mark", "to": "target", "s": "down", "px": 3.0, "sec": 0.7, "col": "a"}]},
	"electric_car_quick_start": {"u": "electric_car", "fx": [
		{"k": "pulse", "s": "zap", "px": 2.5},
		{"k": "parts", "at": "target", "parts": [{"s": "puff", "n": 3, "d": [20, 36], "col": "w", "grav": -40.0, "life": 0.26}]}]},
	"electric_car_autopilot": {"u": "electric_car", "fx": [
		{"k": "pulse", "s": "zap"},
		{"k": "parts", "at": "target", "parts": [{"s": "glint", "n": 3, "d": [20, 40], "col": ["a", "w"]}]}]},
	"electric_car_convoy": {"u": "electric_car", "fx": [
		{"k": "pulse", "s": "zap", "px": 4.0},
		{"k": "parts", "at": "target", "parts": [{"s": "spark", "n": 6, "d": [30, 60], "col": ["a", "b", "w"]}, {"s": "star", "n": 3, "d": [24, 46], "col": "gold"}]}]},
}

static var _cache := {}


static func has(id: String) -> bool:
	return STYLES.has(id)


static func ids() -> Array:
	return STYLES.keys()


## 기본값을 채운 줄 (없으면 빈 사전). 색 이름은 색 목록으로 바꿔 둔다 (조각의 col·b, parts의 col)
static func style(id: String) -> Dictionary:
	if not STYLES.has(id):
		return {}
	if _cache.has(id):
		return _cache[id]
	var src: Dictionary = STYLES[id]
	var unit := ShotStyles.style(String(src.get("u", "")))
	var s := {"u": src.get("u", ""), "a": src.get("a", unit.get("a", Color.WHITE)), "b": src.get("b", unit.get("b", Color.WHITE))}
	var fx := []
	for e: Dictionary in src["fx"]:
		var k := String(e["k"])
		var q: Dictionary = DEF.get(k, {}).duplicate(true)
		q.merge(e, true)
		q["col"] = _colors(q.get("col", "a"), s)
		q["cb"] = _colors(q.get("b", "b"), s)
		for key in ["hit", "parts"]:
			if q.has(key):
				q[key] = parts(q[key], s)
		fx.append(q)
	s["fx"] = fx
	_cache[id] = s
	return s


## 조각 목록에 기본값·색 채우기 (10x 형식)
static func parts(list: Array, s: Dictionary) -> Array:
	var out := []
	for p: Dictionary in list:
		var q := PART.duplicate(true)
		q.merge(p, true)
		q["col"] = _colors(q["col"], s)
		q["d"] = [float(q["d"][0]), float(q["d"][1])]
		out.append(q)
	return out


static func _colors(v: Variant, s: Dictionary) -> Array:
	var arr: Array = v if v is Array else [v]
	var out := []
	for c in arr:
		if c is Color:
			out.append(c)
		else:
			match String(c):
				"a":
					out.append(s["a"])
				"b":
					out.append(s["b"])
				"gold":
					out.append(GOLD)
				_:
					out.append(Color.WHITE)
	return out


## 조각 종류 목록 (테스트·연출 확인)
static func kinds_of(id: String) -> Array:
	return (style(id).get("fx", []) as Array).map(func(e: Dictionary) -> String: return e["k"])
