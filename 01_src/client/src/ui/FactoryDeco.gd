class_name FactoryDeco
extends RefCounted
## 공장 장식 조각 (구현사항 45 §2·§4-1): 움직이는 배경·조작판에 쓰는 작은 픽셀 그림.

const ROOT := "res://assets/sprites/fx_bg/"
## 조각 그림 배율 (배경 그림과 같은 3)
const PIXEL := 3.0
const HAZARD_H := 18.0


## 조각 텍스처. name이 res://로 시작하면 그 경로 그대로 (47 §3). 없으면 null
static func texture(name: String) -> Texture2D:
	var path := name if name.begins_with("res://") else ROOT + name + ".png"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## 노랑·남색 경고 줄무늬를 가로로 이어 붙여 parent에 단다. 텍스처가 없으면 null
static func hazard_strip(parent: Node, pos: Vector2, width: float, tex: Texture2D = texture("hazard")) -> TextureRect:
	if tex == null:
		return null
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.position = pos
	r.scale = Vector2(PIXEL, PIXEL)
	r.size = Vector2(width, HAZARD_H) / PIXEL
	parent.add_child(r)
	return r


## 판 화면 받침(아래 보관함·버튼 뒤, 위 HUD 띠)을 회로기판 무늬로 덮는다 (43 §4 뒤 바뀜). 판 크기가 바뀌면 따라간다. 텍스처가 없으면 null
static func pcb_fill(panel: Control, tex: Texture2D = texture("res://assets/sprites/bg/match_pcb.png")) -> TextureRect:
	if tex == null:
		return null
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # 그림보다 작은 판(HUD 띠)도 그 크기로
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.scale = Vector2(PIXEL, PIXEL)
	r.size = panel.size / PIXEL
	panel.add_child(r)
	panel.resized.connect(func() -> void: r.size = panel.size / PIXEL)
	return r
