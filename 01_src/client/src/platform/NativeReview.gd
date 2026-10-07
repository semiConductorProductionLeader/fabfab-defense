class_name NativeReview
extends ReviewService
## 진짜 평가 창 (구현사항 313 §4·§5): 싱글톤 FabReview의 requestReview()를 부른다.
## 안드로이드 플러그인은 review_done(ok, code)로 끝을 알린다 (로그용 — 구글도 창을 띄웠는지는 알려 주지 않는다). iOS는 신호가 없다.

var _plugin: Object
## 마지막 review_done (테스트·로그용) {ok, code}
var last_done := {}


func _init(plugin: Object) -> void:
	_plugin = plugin
	if _plugin.has_signal("review_done"):
		_plugin.connect("review_done", _on_done)


func request_review() -> void:
	_plugin.call("requestReview")


func _on_done(ok: bool, code: String) -> void:
	last_done = {"ok": ok, "code": code}
	if not ok:
		print("NativeReview: 평가 창 요청 실패 ", code)
