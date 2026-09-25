class_name OverlayCheck
extends RefCounted
## 69 §2 공통 팝업 확인: 화면 트리 아래 모든 오버레이의 리본·X 자리. 문제를 글로 돌려준다 (없으면 빈 배열).

const X_OUT := 16.0


static func all(root: Node) -> Array[Overlay]:
	var out: Array[Overlay] = []
	if root is Overlay:
		out.append(root)
	for c in root.get_children():
		out.append_array(all(c))
	return out


static func problems(o: Overlay) -> Array[String]:
	var bad: Array[String] = []
	var name: String = o.get_script().get_global_name()
	var pw := o.panel.size.x
	var rib: Rect2 = o.ribbon.get_rect()
	var x := o.close_button.get_rect()
	if rib.position.x < 0 or rib.end.x > pw:
		bad.append("%s: 리본이 패널 가로 밖 %s" % [name, rib])
	if x.end.x > pw + X_OUT:
		bad.append("%s: X가 패널 밖으로 %s" % [name, x.end.x - pw])
	if o.panel.position.y + minf(rib.position.y, x.position.y) < 0:
		bad.append("%s: 리본·X가 화면 위 밖" % name)
	if rib.intersects(x):
		bad.append("%s: 리본과 X가 겹침" % name)
	for c in o.panel.get_children():
		if c == o.ribbon or c == o.close_button or not (c is Control) or not c.visible:
			continue
		var r: Rect2 = (c as Control).get_rect()
		if r.intersects(rib):
			bad.append("%s: %s가 리본과 겹침 %s" % [name, c.name, r])
		if o.close_button.visible and r.intersects(x):
			bad.append("%s: %s가 X와 겹침 %s" % [name, c.name, r])
	return bad
