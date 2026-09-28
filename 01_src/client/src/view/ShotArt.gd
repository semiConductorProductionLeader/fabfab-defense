class_name ShotArt
extends RefCounted
## 유닛별 탄·조각 모양 아틀라스 (구현사항 236 §3-5). 코드로 한 장을 만든다.
## 칸마다 세 층(줄): 0 주 색 층(회색 음영 — 그릴 때 주 색을 곱함), 1 보조 색 층, 2 고정 층(먹색 외곽선·흰 점·정해진 색).
## 무늬 글자: c 주 색 · d 주 색 어둡게 · L 주 색 밝게 · e 보조 색 · f 보조 어둡게 · E 보조 밝게 · W 흰색 ·
## FIXED의 글자 = 정해진 색 · . 빈칸. outline이 true면 무늬 둘레에 먹색 외곽선 1px을 두른다.
## 방향이 있는 그림(탄두·물방울·화살)은 오른쪽(+x)을 본다.

const CELL := 16
const OUTLINE := Color("241f36")
const LAYER_MAIN := 0
const LAYER_ACCENT := 1
const LAYER_FIXED := 2
const DARK := 0.7
const LIGHT_A := 0.55

const FIXED := {
	"R": Color("ff5a5a"), "G": Color("5ad06a"), "B": Color("4a8cff"), "Y": Color("ffe45a"),
	"K": Color("e8a93a"), "P": Color("ff8fd0"), "C": Color("6fe3ff"), "N": Color("9a5a32"),
	"V": Color("b07cff"), "o": Color("ff9a3a"), "s": Color("c8d0da"), "k": Color("3a3a4a"),
	"z": Color("e6d2a6"),
}

## 이름 → [무늬, 외곽선]. 무늬가 문자열이면 만드는 함수 이름 (_gen_*)
const SHAPES := {
	# ── 탄 ──
	"orb2": [[".LWc.", "LWWcc", "cWccd", "ccccd", ".cdd."], true],
	"shard": [["...LW....", ".LLWWcc..", "LWWWccccd", ".cccccdd.", "...cdd..."], true],
	"slug": [["dLWWWLcc.", "dcLLLcccd", "dccccccdd", "ddcccddd."], true],
	"nugget": [[".LWLc.", "LWLccd", "Lccccd", "cccdd.", ".cdd.."], true],
	"wafer": ["wafer", true],
	"nut": [["..Lcc..", ".Lcccd.", "Lcc.cdd", "Lc...dd", "ccc.ddd", ".cdddd.", "..ddd.."], true],
	"chip": [["eWcccde", ".Lcccd.", "eccccde", ".ccddd.", "eddddde"], true],
	"flask": [[".NNN.", "..E..", ".EEE.", "EEWEE", "cWccc", "cLccd", ".cdd."], true],
	"drop": [["LWcc..", "WLcccd", "cccd.."], true],
	"chevron": [["cc..", ".cc.", "..cW", ".cc.", "cc.."], true],
	"resistor": [["WWzWWzWz", "zNzRozKz", "zNzRozKz", "zNzRozKz"], true],
	"board": [["..Lcc..", ".Lcecc.", "Lccecec", "ceccccd", "cceeccd", ".cccdd.", "..cdd.."], true],
	"ram": [["cLccccccc", "ceeceecee", "ceeceecee", "KKKKKKKKK"], true],
	"gear": ["gear", true],
	"zap": [["..LLc", ".Lcc.", "LWccc", "..cc.", ".cc..", ".c...", "c...."], true],
	"fireball": [[".eeLcc.", "eeLWYcd", "eeWYYcd", ".eeccd."], true],
	"packet": [["WcccW", "cWcWc", "ccWcc", "cccdd"], true],
	"wave": [["cc..", ".cc.", "..cL", "..cL", "..cL", ".cc.", "cc.."], true],
	"missile": [["ee.........", "eeLWWWLccc.", ".ccccccccde", "eecccddddd.", "ee........."], true],
	"snow": [["...c...", ".c.c.c.", "..cWc..", "ccWWWcc", "..cWc..", ".c.c.c.", "...c..."], true],
	"arrow": [["L...", "LWc.", "cccd", "ccd.", "d..."], true],
	"bit": [["LWc", "Lcc", "cdd"], true],
	"byte": [["LWcc", "Lccc", "cccd", "ccdd"], true],
	# ── 관통형 짧은 탄 (236 §12): 선 대신 날아가는 그림 ──
	"wblob": [["..LLc..", ".LWWcc.", "LWWcccd", "ccccccd", "cdccdcd", ".d..d.."], true],
	"needle": [["..LLWW...", "dLWWWcccW", "..ddcc..."], true],
	"cslug": [["........e.", "dLWWWLce.e", "dccLccccEE", "ddcccccde.", "........e."], true],
	"diodehead": [["Lc....e", "LWcc..e", "LWcccce", "ccccccE", "ccccdde", "ccdd..e", "dd....e"], true],
	"qdart": [["ee.......", ".eLLWc...", "eecLWWccW", ".eccccdd.", "ee......."], true],
	# ── 조각 ──
	"star": [["...X...", "..XXX..", "XXXWXXX", ".XXXXX.", "..XXX..", ".XX.XX.", ".X...X."], true],
	"tri": [[".L.", "Lcd"], true],
	"spark": [["..c..", "..c..", "ccWcc", "..c..", "..c.."], true],
	"glint": [["..c..", "..L..", "cLWLc", "..L..", "..c.."], true],
	"twinkle": [[".c.", "cWc", ".c."], false],
	"puff": [[".ccc.", "cWLLc", "cLLLc", "cLLLc", ".ccc."], false],
	"bubble": [[".ccc.", "cW..c", "c...c", "c...c", ".ccc."], true],
	"droplet": [["LWc", "ccd", ".d."], true],
	"fleck": [["cc", "cd"], false],
	"trace": [["c..", "c..", "ccc"], true],
	"flame": [[".c.", "ccc", "cec", "eYe"], true],
	"heart": [["LL.cc", "LWccc", ".ccd.", "..d.."], true],
	"snowlet": [[".c.", "cWc", ".c."], true],
	# ── 11a 스킬 표·떨어지는 그림 (242 §8) ──
	"crystal": [["...L...", "..LWc..", ".LWWcc.", "LWWcccd", ".cccdd.", "..cdd..", "...d..."], true],
	"anvil": [["LLWWWLLccc.", "dcccccccccd", ".dcccccccd.", "...ccccc...", "..ccccccd..", ".ddddddddd."], true],
	"melt": [["..c..", ".cLc.", ".cWc.", "cLWcc", "ccccd", "cccdd", ".ddd."], true],
	"reticle": [["...ccc...", ".cc.c.cc.", ".c..c..c.", "c.......c", "cccc.cccc", "c.......c", ".c..c..c.", ".cc.c.cc.", "...ccc..."], true],
	"crack": [["ccLcccc", "cLW.ccd", "cW.cccd", "cc.ccdd", ".c..cd.", ".cc.cd.", "..c.d..", "...d..."], true],
	"coin": [["..ccc..", ".cLLcc.", "cLWccdc", "cLcKcdc", "cccKcdc", ".ccddd.", "..ddd.."], true],
	"xcut": [["cc.....cc", ".cc...cc.", "..cc.cc..", "...cWc...", "..cc.cc..", ".cc...cc.", "cc.....cc"], true],
	"bigflame": [["...c...", "..cc...", "..ccc.c", ".cceccc", ".ceEecc", "cceEEec", "ceEYEec", "cceYeec", ".ccccc."], true],
	"bubbles": [["....ccc", "....cWc", ".c..ccc", "cWc....", ".c..cc.", "...cWLc", "...cccc"], true],
	"up": [["...c...", "..cLc..", ".cLWLc.", "cccLccc", "..cLc..", "..ccd..", "..cdd.."], true],
	"down": [["..cLc..", "..cLc..", "..ccd..", "cccLccd", ".cLWcd.", "..ccd..", "...d..."], true],
	"clock": [[".ccccc.", "cWWkWWc", "cWWkWWc", "cWWkkWc", "cWWWWWc", "cWWWWWc", ".ccccc."], true],
	"plug": [[".c...c.", ".c...c.", "ccccccc", "cLWcccd", "ccccccd", ".ccccd.", "...c...", "...c..."], true],
	"iceblock": [["LLLLLLLc.", "LWWLLLccd", "LWLLLcccd", "LLLLccccd", "LLLcccccd", "Lccccccdd", "cccccccdd", ".dddddddd"], true],
	"skull": [[".ccccc.", "cLWcccc", "ckkckkc", "ckkckkc", "cccWccc", ".cWcWc.", ".ccccc."], true],
	"alert": [[".ccccc.", "cccWccc", "cccWccc", "cccWccc", "ccccccc", "cccWccc", ".ccccc.", ".cc....", ".c....."], true],
	"cloud": [["...LLc.....", "..LWWLc.cc.", ".LWWLLcccLc", "cLLLcccccWc", "ccccccccccc", ".dddddddddd"], true],
	"bomb": [["....Y..", "....ok.", "...kk..", ".ccccc.", "cLWcccc", "cWccccd", "ccccccd", ".cdddd."], true],
	"vortex": [["..ddddd..", ".dcccccd.", "dccLLLccd", "dcL...Lcd", "dcL.W.Lcd", "dcL...Lcd", "dccLLLccd", ".dcccccd.", "..ddddd.."], true],
	"bsod": [["ccccccccccccc", "cccccWccccccc", "ccWcWcccWWWWc", "ccccWcccccccc", "ccccWcccWWWcc", "ccWcWcccccccc", "cccccWccWWWWc", "ccccccccccccc"], true],
	"digit": [[".c..cc.", "cc.c..c", ".c.c..c", ".c.c..c", "ccc.cc."], true],
	# ── 11g 죽음 부품 (254 §3): 로봇이 분해되며 튀는 작은 부품 ──
	"screw": [["LWccd", ".cLd.", ".Lcd.", ".cLd.", ".Lcd.", "..d.."], true],
	"spring": [["LWccc", "...cd", "LWcc.", "...cd", "LWcc.", "...cd", "Lcccd"], true],
	"hexnut": [[".LWc.", "Lcccd", "cc.cd", "Lcccd", ".cdd."], true],
	"cog": ["cog7", true],
	"plate": [["LWccc", "Lcccd", "ccccd", "cdddd"], true],
	"lens": [[".eee.", "eWcce", "eccde", "ecdde", ".eee."], true],
	"antenna": [[".L.", "LWc", ".c.", ".c.", ".c.", ".d.", "cdd"], true],
	"keycap": [["LLLLc", "LWLcd", "ccccd", "ddddd"], true],
	"medal": [["R...R", ".R.R.", "..R..", ".LWc.", "LWccd", "cccdd", ".cdd."], true],
	"crown": [["L..W..c", "LL.c.cc", "LWcRccd", "ccccccd"], true],
	"led": [[".c.", "cWc", ".c."], true],
	"dot7": ["disc7", false],
	"dot5": ["disc5", false],
	"dot3": ["disc3", false],
	"glow": ["glow13", false],
	"ring9": ["ring9", false],
	"ring13": ["ring13", false],
}

static var _atlas: ImageTexture
static var _cols := {}
## 칸 번호 → [주 층 있음, 보조 층 있음, 고정 층 있음]
static var _used := []


static func has(name: String) -> bool:
	return SHAPES.has(name)


static func col(name: String) -> int:
	_index()
	return int(_cols.get(name, -1))


static func used(c: int) -> Array:
	_index()
	return _used[c]


static func count() -> int:
	return SHAPES.size()


static func _index() -> void:
	if not _cols.is_empty():
		return
	var i := 0
	for n in SHAPES:
		_cols[n] = i
		i += 1
	make_image()  # _used를 채운다


static func atlas() -> ImageTexture:
	if _atlas == null:
		_atlas = ImageTexture.create_from_image(make_image())
	return _atlas


static func make_image() -> Image:
	var img := Image.create(SHAPES.size() * CELL, 3 * CELL, false, Image.FORMAT_RGBA8)
	var used_all := []
	var i := 0
	for n in SHAPES:
		var spec: Array = SHAPES[n]
		var rows: Array = spec[0] if spec[0] is Array else _gen(String(spec[0]))
		used_all.append(_paint(img, i * CELL, rows, bool(spec[1])))
		i += 1
	_used = used_all
	return img


## 무늬 한 칸을 세 층에 칠한다. 층마다 칠했는지 돌려준다
static func _paint(img: Image, ox: int, rows: Array, outline: bool) -> Array:
	var h := rows.size()
	var w := 0
	for r in rows:
		w = maxi(w, String(r).length())
	var o := Vector2i((CELL - w) / 2, (CELL - h) / 2)
	var on := func(x: int, y: int) -> bool:
		return y >= 0 and y < h and x >= 0 and x < String(rows[y]).length() and String(rows[y])[x] != "."
	var u := [false, false, false]
	for y in range(-1, h + 1):
		for x in range(-1, w + 1):
			var p := Vector2i(ox + o.x + x, o.y + y)
			if on.call(x, y):
				var ch := String(rows[y])[x]
				match ch:
					"c", "X":
						_put(img, p, LAYER_MAIN, Color.WHITE, u)
						if ch == "X":
							_put(img, p, LAYER_FIXED, Color(1, 1, 1, 0.45), u)
					"d":
						_put(img, p, LAYER_MAIN, Color(DARK, DARK, DARK), u)
					"L":
						_put(img, p, LAYER_MAIN, Color.WHITE, u)
						_put(img, p, LAYER_FIXED, Color(1, 1, 1, LIGHT_A), u)
					"e":
						_put(img, p, LAYER_ACCENT, Color.WHITE, u)
					"f":
						_put(img, p, LAYER_ACCENT, Color(DARK, DARK, DARK), u)
					"E":
						_put(img, p, LAYER_ACCENT, Color.WHITE, u)
						_put(img, p, LAYER_FIXED, Color(1, 1, 1, LIGHT_A), u)
					"W":
						_put(img, p, LAYER_FIXED, Color.WHITE, u)
					_:
						if FIXED.has(ch):
							_put(img, p, LAYER_FIXED, FIXED[ch], u)
			elif outline and (on.call(x + 1, y) or on.call(x - 1, y) or on.call(x, y + 1) or on.call(x, y - 1)):
				_put(img, p, LAYER_FIXED, OUTLINE, u)
	return u


static func _put(img: Image, p: Vector2i, layer: int, c: Color, u: Array) -> void:
	img.set_pixel(p.x, p.y + layer * CELL, c)
	u[layer] = true


# ── 만드는 모양 (무늬 글자 줄을 돌려준다) ─────────────────

static func _gen(kind: String) -> Array:
	match kind:
		"wafer":
			return _gen_wafer()
		"gear":
			return _gen_gear()
		"cog7":
			return _gen_cog()
		"disc7":
			return _gen_disc(7, "c")
		"disc5":
			return _gen_disc(5, "c")
		"disc3":
			return _gen_disc(3, "L")
		"glow13":
			return _gen_disc(13, "c")
		"ring9":
			return _gen_ring(9)
		"ring13":
			return _gen_ring(13)
	return ["c"]


static func _inside(n: int, x: int, y: int) -> bool:
	var h := (n - 1) / 2.0
	return Vector2(x - h, y - h).length() <= n / 2.0 - 0.2


static func _gen_disc(n: int, ch: String) -> Array:
	var out := []
	for y in n:
		var s := ""
		for x in n:
			s += ch if _inside(n, x, y) else "."
		out.append(s)
	return out


static func _gen_ring(n: int) -> Array:
	var out := []
	for y in n:
		var s := ""
		for x in n:
			var on := _inside(n, x, y)
			var edge := on and not (_inside(n, x + 1, y) and _inside(n, x - 1, y) and _inside(n, x, y + 1) and _inside(n, x, y - 1))
			s += "c" if edge else "."
		out.append(s)
	return out


## 무지개 웨이퍼 9px: 비스듬한 띠 (분홍·보라·파랑·하늘·초록·노랑) + 흰 반짝
static func _gen_wafer() -> Array:
	var bands := ["P", "V", "B", "C", "G", "Y"]
	var out := []
	for y in 9:
		var s := ""
		for x in 9:
			if not _inside(9, x, y):
				s += "."
			elif (x == 2 and y == 2) or (x == 3 and y == 2) or (x == 2 and y == 3):
				s += "W"
			else:
				s += bands[int((x + y) / 2.5) % bands.size()]
		out.append(s)
	return out


## 톱니 9px: 몸통 반지름 2.6, 이 8개(반지름 4까지), 가운데 구멍
static func _gen_gear() -> Array:
	var out := []
	for y in 9:
		var s := ""
		for x in 9:
			var v := Vector2(x - 4, y - 4)
			var r := v.length()
			var tooth := fposmod(v.angle() + PI / 8.0, PI / 4.0) < PI / 8.0
			if r <= 0.9:
				s += "."
			elif r <= 2.7 or (r <= 4.2 and tooth):
				s += "L" if (x + y < 6 and r > 1.5) else ("d" if x + y > 10 else "c")
			else:
				s += "."
		out.append(s)
	return out


## 작은 톱니 7px (254 §3 부품): 몸통 반지름 1.9, 이 6개(반지름 3.3까지), 가운데 구멍
static func _gen_cog() -> Array:
	var out := []
	for y in 7:
		var s := ""
		for x in 7:
			var v := Vector2(x - 3, y - 3)
			var r := v.length()
			var tooth := fposmod(v.angle() + PI / 6.0, PI / 3.0) < PI / 6.0
			if r <= 0.6:
				s += "."
			elif r <= 2.0 or (r <= 3.3 and tooth):
				s += "L" if (x + y < 4 and r > 1.0) else ("d" if x + y > 7 else "c")
			else:
				s += "."
		out.append(s)
	return out


## 칸 하나를 ci에 그린다 (236 §3-5, 242 §8): 주 색 층 × ca, 보조 층 × cb, 고정 층 그대로. 회전이 없으면 px 칸에 맞춘다.
## ShotFx·SkillFxView가 같이 쓴다
static func draw_shape(ci: CanvasItem, c: int, at: Vector2, px: float, rot: float, ca: Color, cb: Color, alpha: float) -> void:
	if c < 0:
		return
	var art := atlas()
	var size := Vector2.ONE * CELL * px
	var u := used(c)
	var pos := (at / px).round() * px if rot == 0.0 else at
	ci.draw_set_transform(pos, rot, Vector2.ONE)
	var dst := Rect2(-size * 0.5, size)
	var src_x := c * CELL
	if u[LAYER_MAIN]:
		ci.draw_texture_rect_region(art, dst, Rect2(src_x, 0, CELL, CELL), Color(ca, alpha))
	if u[LAYER_ACCENT]:
		ci.draw_texture_rect_region(art, dst, Rect2(src_x, CELL, CELL, CELL), Color(cb, alpha))
	if u[LAYER_FIXED]:
		ci.draw_texture_rect_region(art, dst, Rect2(src_x, CELL * 2, CELL, CELL), Color(1, 1, 1, alpha))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
