class_name NativeAnalytics
extends Analytics
## 진짜 분석 (구현사항 337 §3): 싱글톤 FabAnalytics(안드로이드 플러그인 337 §2, iOS 확장 341 §3)의 logEvent(name, params)를 부른다.
## Firebase가 초기화되지 않았으면 플러그인이 조용히 버린다.

var _plugin: Object


func _init(plugin: Object) -> void:
	_plugin = plugin
	print("NativeAnalytics: Firebase ", "켬" if bool(_plugin.call("isReady")) else "꺼짐 (설정 없음)")


func _send(event: String, params: Dictionary) -> void:
	_plugin.call("logEvent", event, params)
