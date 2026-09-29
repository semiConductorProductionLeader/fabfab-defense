class_name VolumeRow
extends Control
## 소리 크기 한 줄 (구현사항 15 §5 바뀜 1): [아이콘 + 이름 젤리 버튼] [슬라이더] [n%]
## - 슬라이더를 끄는 동안 버스에 바로 넣고(AudioSettings.preview), 손을 떼면 저장한다 (끄는 틱마다 저장하지 않음).
## - 아이콘 버튼을 누르면 끄기 ↔ 켜기: 켜진 값을 기억해 두었다가 다시 누르면 그 값으로 (AudioSettings.toggle_mute), 바로 저장.
## - 0이면 아이콘이 X 표 아이콘으로 바뀌고 % 글자가 흐려진다.
## 로비 설정 창(SettingsOverlay)과 판 안 메뉴(MatchMenuOverlay)가 같이 쓴다.

## 새 아이콘 (tools/art/make_volume_slider.py, 32×32)
const NEW_ICONS: Array[String] = ["sound_sfx", "sound_sfx_off", "sound_bgm", "sound_bgm_off"]
## 값이 바뀌어 저장했다 (끄기·켜기 누름, 슬라이더에서 손 뗌)
signal saved(key: String, v: int)

const SIZE := Vector2(840, 100)
const BUTTON_W := 270.0
const GAP := 20.0
const PCT_W := 100.0
## 줄 종류: 설정 키 → [이름 글자 키, 아이콘, 끈 아이콘, 채움 색]
const KINDS := {
	"sfx_volume": ["SFX_VOLUME", "sound_sfx", "sound_sfx_off", "green"],
	"bgm_volume": ["BGM_VOLUME", "sound_bgm", "sound_bgm_off", "orange"],
}

var key: String
var ctx: MetaContext
var mute_button: Button
var slider: VolumeSlider
var percent_label: Label


func _init(p_key: String) -> void:
	key = p_key
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kind: Array = KINDS[key]
	mute_button = UiKit.button(self, Vector2.ZERO, Vector2(BUTTON_W, SIZE.y), tr(kind[0]), 32, kind[1])
	mute_button.pressed.connect(_toggle_mute)
	slider = VolumeSlider.new(kind[3])
	slider.position = Vector2(BUTTON_W + GAP, 0)
	slider.size = Vector2(SIZE.x - BUTTON_W - GAP * 2 - PCT_W, SIZE.y)
	add_child(slider)
	slider.value_changed.connect(_on_drag)
	slider.drag_ended.connect(_on_release)
	percent_label = UiKit.label(self, Vector2(SIZE.x - PCT_W, 0), Vector2(PCT_W, SIZE.y), 30, HORIZONTAL_ALIGNMENT_RIGHT)


func setup(p_ctx: MetaContext) -> void:
	ctx = p_ctx
	refresh()


func volume() -> int:
	return AudioSettings.volume(ctx.profile.settings, key) if ctx != null else AudioSettings.DEFAULT_VOLUME


func refresh() -> void:
	if ctx == null:
		return
	_show(volume())


func _show(v: int) -> void:
	var kind: Array = KINDS[key]
	slider.set_value(v)
	percent_label.text = "%d%%" % v
	percent_label.modulate.a = 0.45 if v == 0 else 1.0
	(mute_button as UiButton).icon_tex = UiKit.icon(kind[2] if v == 0 else kind[1])
	mute_button.tooltip_text = tr(kind[0])


func _on_drag(v: int) -> void:
	AudioSettings.preview(ctx.profile.settings, key, v)
	_show(v)


func _on_release(_v: int) -> void:
	AudioSettings.commit(ctx.profile.settings, key)
	ctx.save()
	_show(volume())
	saved.emit(key, volume())


func _toggle_mute() -> void:
	AudioSettings.toggle_mute(ctx.profile.settings, key)
	ctx.save()
	_show(volume())
	saved.emit(key, volume())
