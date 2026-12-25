extends Button

signal rewarded

@onready var _shine: ColorRect = $Shine
@onready var _shader: ShaderMaterial = $Shine.material
@onready var _gloss: Panel = $Gloss
@onready var _content: HBoxContainer = $Content
@onready var _caption: Label = $Content/Caption
@onready var _video: Control = $Content/Video

var _pulse: Tween
var _ad_open := false
var _available := true


func _ready() -> void:
	resized.connect(_sync_bounds)
	visibility_changed.connect(_visibility)
	SaveManager.settings_changed.connect(_animate)
	pressed.connect(_request_reward)
	button_down.connect(_set_pressed.bind(true))
	button_up.connect(_set_pressed.bind(false))
	_sync_bounds()
	_animate()


func _set_pressed(value: bool) -> void:
	if disabled:
		return
	_content.offset_top = 0.0 if value else -3.0
	_content.offset_bottom = -3.0 if value else -6.0


func _sync_bounds() -> void:
	pivot_offset = size * 0.5
	var inner := Vector2(maxf(1.0, size.x - 6.0), maxf(1.0, size.y - 11.0))
	_shader.set_shader_parameter("extent", inner)


func configure(caption: String, available: bool = true) -> void:
	_caption.text = caption
	_video.visible = available
	_available = available
	disabled = not available or pending()
	_shine.visible = available and not disabled
	_gloss.modulate.a = 1.0 if not disabled else 0.58
	_caption.add_theme_color_override(
		"font_color",
		Color(0.26, 0.13, 0.11, 1.0) if not disabled else Color(0.54, 0.46, 0.42, 1.0)
	)
	_animate()


func pending() -> bool:
	return _ad_open


func _request_reward() -> void:
	if disabled or pending() or not is_visible_in_tree():
		return
	disabled = true
	_ad_open = true
	_shine.visible = false
	_gloss.modulate.a = 0.58
	_animate()
	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("sfx_ui_click")
	var opened := MockAdPopup.show_ad(self, _caption.text, _complete)
	if not opened:
		_ad_open = false
		disabled = not _available
		_shine.visible = _available and not disabled
		_gloss.modulate.a = 1.0 if not disabled else 0.58
		_animate()


func _complete() -> void:
	_ad_open = false
	if is_visible_in_tree() and _available:
		rewarded.emit()
	else:
		disabled = not _available
		_shine.visible = _available and not disabled
		_gloss.modulate.a = 1.0 if not disabled else 0.58
		_animate()


func _visibility() -> void:
	if not is_visible_in_tree() and _ad_open:
		_ad_open = false
		disabled = not _available
		_shine.visible = _available and not disabled
		_gloss.modulate.a = 1.0 if not disabled else 0.58
	_animate()


func _sweep(value: float) -> void:
	_shader.set_shader_parameter("sweep", value)


func _animate() -> void:
	if _pulse and _pulse.is_valid():
		_pulse.kill()
	scale = Vector2.ONE
	_sweep(-0.4)
	if disabled or not is_visible_in_tree() or not SaveManager.is_fx_enabled():
		return
	_pulse = create_tween().set_loops()
	_pulse.tween_interval(0.24)
	_pulse.tween_method(_sweep, -0.25, 1.25, 0.76)
	_pulse.parallel().tween_property(self, "scale", Vector2.ONE * 1.035, 0.40).set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(self, "scale", Vector2.ONE, 0.44).set_trans(Tween.TRANS_SINE)
	_pulse.tween_interval(1.31)
