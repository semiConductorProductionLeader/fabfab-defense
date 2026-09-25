class_name Tutorial
extends RefCounted
## 튜토리얼 보상 (구현사항 93 §4): 계정당 한 번. 서버 MetaRules.grantTutorial과 같다.


## 받은 항목들. 이미 받았으면 []
static func grant(p: Profile, meta: MetaDefs, defs: Defs, rng: RandomNumberGenerator) -> Array:
	if p.tutorial_rewarded:
		return []
	p.tutorial_rewarded = true
	var out := []
	for it in meta.raw["tutorial"]["grants"]:
		out.append_array(BoxOpener.grant_item(p, meta, defs, it, rng))
	return out
