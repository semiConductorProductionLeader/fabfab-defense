class_name TouchScroll
extends ScrollContainer
## 터치로 끄는 스크롤 (구현사항 17 §5). ScrollContainer는 끌기 입력이 자기까지 올라와야 움직이는데,
## 카드(Panel)·버튼의 기본 MOUSE_FILTER_STOP이 입력을 막아 폰에서 카드 위를 끌면 안 움직인다 (PC 휠은 따로 통과).
## 안의 STOP을 모두 PASS로 바꾼다. 버튼은 스크롤이 시작되면(NOTIFICATION_SCROLL_BEGIN) 누름을 취소하므로 탭은 그대로 된다.


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)
	_pass_all.call_deferred(self)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(n: Node) -> void:
	# 붙인 다음 같은 프레임에 mouse_filter를 정하는 코드도 있어 한 박자 늦게 본다
	if n is Control and is_ancestor_of(n):
		_pass_all.call_deferred(n)


func _pass_all(n: Node) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree():
		return
	if n != self and n is Control and n.mouse_filter == Control.MOUSE_FILTER_STOP:
		n.mouse_filter = Control.MOUSE_FILTER_PASS
	for c in n.get_children():
		_pass_all(c)
