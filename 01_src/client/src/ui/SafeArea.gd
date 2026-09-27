class_name SafeArea
extends RefCounted
## 안전 영역 (구현사항 199 §6): 노치·펀치홀·다이나믹 아일랜드(위), 홈 표시줄(아래)을 비키는 여백.
## 값은 가상 좌표(폭 1080 맞춤, project.godot keep_width) Vector2(위, 아래).

const VIRTUAL_W := 1080.0
const FIXED := Vector2(1080, 1920)

## 테스트·캡처가 넣는 여백 (null이면 기기 값)
static var override_insets = null


## 안드로이드·iOS에서만 기기 안전 영역을 읽는다. 데스크톱의 안전 영역은 메뉴 막대·독을 뺀 화면이라 여백이 아니다
static func insets() -> Vector2:
	if override_insets != null:
		return override_insets
	if not OS.get_name() in ["Android", "iOS"]:
		return Vector2.ZERO
	return insets_from(DisplayServer.get_display_safe_area(), DisplayServer.window_get_position(), DisplayServer.window_get_size())


## 화면 px 안전 영역 + 창 자리·크기 → 창 안 위·아래 여백을 가상 px로 (올림). 값이 없거나 이상하면 0
static func insets_from(safe: Rect2i, win_pos: Vector2i, win_size: Vector2i) -> Vector2:
	if win_size.x <= 0 or win_size.y <= 0 or safe.size.x <= 0 or safe.size.y <= 0:
		return Vector2.ZERO
	# keep_width: 9:16보다 넓은 창(태블릿·폴더블)은 높이에 맞추고 좌우 여백 → 큰 쪽 배율 (최종 리뷰 I1)
	var k := maxf(VIRTUAL_W / float(win_size.x), FIXED.y / float(win_size.y))
	var top := clampi(safe.position.y - win_pos.y, 0, win_size.y / 2)
	var bottom := clampi(win_pos.y + win_size.y - safe.end.y, 0, win_size.y / 2)
	return Vector2(ceilf(top * k), ceilf(bottom * k))


## 폭 1080 × 높이 h(기본 1920) 고정 화면(판)을 안전 영역 안에 놓는다: 남는 높이 가운데, 모자라면 줄여서 가로 가운데 (199 §6-2).
## 판은 먼저 MatchScreen.fit_height로 안전 영역 높이만큼 펴고 그 높이를 h로 준다 → 남는 높이 0, 위 여백에 바로 붙는다 (203 §12)
static func place_fixed(node: Control, screen_h: float, ins: Vector2, h: float = FIXED.y) -> void:
	var avail := screen_h - ins.x - ins.y
	if avail >= h:
		node.scale = Vector2.ONE
		node.position = Vector2(0, ins.x + (avail - h) / 2.0)
	else:
		var s := maxf(0.1, avail / h)
		node.scale = Vector2(s, s)
		node.position = Vector2((FIXED.x - FIXED.x * s) / 2.0, ins.x)
