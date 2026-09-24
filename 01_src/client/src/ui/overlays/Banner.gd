class_name Banner
extends Toast
## 보스 경고 띠 (구현사항 09 §8): 화면 가운데 가로 띠 2초.


func _init() -> void:
	super(Vector2(0, 820), Vector2(1080, 180), Color(0.65, 0.08, 0.1, 0.85), 72)
