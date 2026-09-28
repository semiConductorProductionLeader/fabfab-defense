extends SceneTree
## 유닛별 공격 탄 한 장 보기 (구현사항 236 §7, `--fx-gallery`). 창 모드로 실행한다:
##   Godot --path . --resolution 1080x1920 -s tools/capture_shots.gd -- --out=<폴더>
## 30칸(3열 × 10줄): 칸마다 왼쪽 유닛 그림, 오른쪽 과녁 적(기본 적), 그 사이에 날아가는 탄 한 발과 과녁에서 터지는 중인 한 발, 위에 이름.
## 세 장을 찍는다: shots_gallery_a (진행 55% · 닿고 0.07초), shots_gallery_b (30% · 0.14초), shots_gallery_crit (a와 같은 때, 치명타).
## 칸마다 ShotFx를 따로 둔다 (한 판의 개수 제한 64·240은 30칸을 한꺼번에 담지 못한다).

const COLS := 3
const ROWS := 10
const CELL := Vector2(360, 192)
const UNIT_X := 64.0
const TARGET_X := 300.0
const FEET_Y := 170.0
const FLOOR := Color("dcebd9")
const BELT := Color("9aa1aa")
const LINE := Color("241f36")

var _out := "user://capture"
var _frame := 0
var _fx: Array[ShotFx] = []
var _cells: Array = []  # [from, to, id]
var _phases := [["shots_gallery_a", 0.55, 0.07, false], ["shots_gallery_b", 0.3, 0.14, false], ["shots_gallery_crit", 0.55, 0.07, true]]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	var raw := DataFiles.load_raw()
	var vd := ViewData.new(raw)
	var board := Node2D.new()
	root.add_child(board)
	var bg := ColorRect.new()
	bg.color = Color("f4ecd8")
	bg.size = Vector2(COLS * CELL.x, ROWS * CELL.y)
	board.add_child(bg)
	var enemy := EnemyArt.load_sheet("basic")
	var units: Array = raw["units"]
	for i in units.size():
		var id: String = units[i]["id"]
		var o := Vector2((i % COLS) * CELL.x, (i / COLS) * CELL.y)
		# 바닥(구역) · 벨트(적 길) · 칸 선
		_rect(board, Rect2(o + Vector2(6, 30), Vector2(CELL.x * 0.55, CELL.y - 36)), FLOOR)
		_rect(board, Rect2(o + Vector2(CELL.x * 0.55 + 6, 30), Vector2(CELL.x * 0.45 - 12, CELL.y - 36)), BELT)
		var lb := Label.new()
		lb.text = "%s  %s  (%s)" % [vd.name_of("units", id), id, ["S", "A", "P", "◇"][int(units[i]["attack_type"])]]
		lb.position = o + Vector2(10, 0)
		lb.add_theme_font_size_override("font_size", 20)
		lb.add_theme_color_override("font_color", LINE)
		board.add_child(lb)
		var tex := vd.unit_texture(id)
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var sc := 100.0 / tex.get_width()
		sp.scale = Vector2.ONE * sc
		sp.position = o + Vector2(UNIT_X, FEET_Y - tex.get_height() * sc / 2.0)
		board.add_child(sp)
		var from := o + Vector2(UNIT_X, FEET_Y - 100.0 * 0.45)
		var to := o + Vector2(TARGET_X, FEET_Y - 40.0)
		if enemy != null:
			var fs := EnemyArt.frame_size(enemy)
			var es := Sprite2D.new()
			es.texture = enemy
			es.region_enabled = true
			es.region_rect = Rect2(0, 0, fs, fs)
			es.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			es.scale = Vector2.ONE * EnemyArt.PIXEL_SCALE
			es.position = o + Vector2(TARGET_X, FEET_Y - fs * EnemyArt.PIXEL_SCALE / 2.0)
			board.add_child(es)
		var fx := ShotFx.new()
		board.add_child(fx)
		_fx.append(fx)
		_cells.append([from, to, id])


func _rect(parent: Node, r: Rect2, c: Color) -> void:
	var cr := ColorRect.new()
	cr.position = r.position
	cr.size = r.size
	cr.color = c
	parent.add_child(cr)


## 한 칸: 터지는 한 발을 먼저 쏘고(닿고 after초), 날아가는 한 발(진행 t)을 뒤에
func _setup(t: float, after: float, crit: bool) -> void:
	for i in _fx.size():
		var fx := _fx[i]
		fx.set_process(false)
		fx.clear()
		var c: Array = _cells[i]
		fx.shoot(c[0], c[1], 0, null, 1, 1, c[2])
		if crit:
			fx.mark_crit(1, 1)
		var total := ShotFx.FLIGHT_SEC + after
		var fly := ShotFx.FLIGHT_SEC * t
		_step(fx, total - fly)
		fx.shoot(c[0], c[1], 0, null, 2, 2, c[2])
		if crit:
			fx.mark_crit(2, 2)
		_step(fx, fly)


## 게임처럼 1/60초씩 (흔적 조각이 프레임마다 떨어진다)
func _step(fx: ShotFx, sec: float) -> void:
	var dt := 1.0 / 60.0
	while sec > 0.0001:
		fx.advance(minf(dt, sec))
		sec -= dt


func _process(_delta: float) -> bool:
	_frame += 1
	for k in _phases.size():
		var ph: Array = _phases[k]
		if _frame == 4 + k * 4:
			_setup(ph[1], ph[2], ph[3])
		if _frame == 6 + k * 4:
			var img := root.get_viewport().get_texture().get_image()
			var path := "%s/%s.png" % [_out, ph[0]]
			img.save_png(path)
			print("saved ", path)
	return _frame > 6 + (_phases.size() - 1) * 4
