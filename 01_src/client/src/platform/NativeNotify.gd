class_name NativeNotify
extends NotifyService
## 진짜 로컬 알림 (구현사항 343 §5-1·§5-2): 싱글톤 FabNotify를 감싼다.
## 플러그인 API (두 플랫폼 같음): requestPermission() → 신호 permission_result(granted), schedule(id, at_unix, title, body), cancelAll()

var _plugin: Object


func _init(plugin: Object) -> void:
	_plugin = plugin
	if _plugin.has_signal("permission_result"):
		_plugin.connect("permission_result", _on_permission)


func available() -> bool:
	return true


func request_permission() -> void:
	_plugin.call("requestPermission")


func schedule(id: int, at_unix: int, title: String, body: String) -> void:
	_plugin.call("schedule", id, at_unix, title, body)


func cancel_all() -> void:
	_plugin.call("cancelAll")


func _on_permission(granted: bool) -> void:
	permission_result.emit(granted)
