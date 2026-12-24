extends TextureButton

# Only the artwork depresses. The editable hit rectangle stays fixed.
@onready var _face: Control = $Face
var _press: Tween
var _rest_scale: Vector2


func _ready() -> void:
	_rest_scale = _face.scale
	button_down.connect(_depress.bind(true))
	button_up.connect(_depress.bind(false))


func set_selected(active: bool) -> void:
	_face.self_modulate = Color(1.14, 1.04, 0.8) if active else Color.WHITE


func _depress(down: bool) -> void:
	if _press and _press.is_valid():
		_press.kill()
	var target := _rest_scale
	if down:
		target.y *= 1.0 - 3.0 / maxf(1.0, _face.size.y)
	if not SaveManager.is_fx_enabled():
		_face.scale = target
		return
	_press = create_tween()
	_press.tween_property(_face, "scale", target, 0.08 if down else 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
