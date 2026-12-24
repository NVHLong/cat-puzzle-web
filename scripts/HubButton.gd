extends TextureButton

# Only the artwork depresses. The editable hit rectangle stays fixed.
@onready var _face: Control = $Face
var _press: Tween
var _rest_scale: Vector2
var _rest_y: float
var _lift: Tween


func _ready() -> void:
	_rest_scale = _face.scale
	_rest_y = _face.position.y
	button_down.connect(_depress.bind(true))
	button_up.connect(_depress.bind(false))


func set_selected(active: bool) -> void:
	# Only animate the face relative to its scene origin, leaving the hit area fixed.
	_face.get_node("Rim").visible = active
	_face.self_modulate = Color.WHITE if active else Color(0.85, 0.85, 0.85)
	if _lift and _lift.is_valid():
		_lift.kill()
	var target := _rest_y - (9.0 if active else 0.0)
	_lift = create_tween()
	_lift.tween_property(_face, ^"position:y", target, 0.24 if active else 0.14).set_trans(
		Tween.TRANS_BACK if active else Tween.TRANS_SINE
	).set_ease(Tween.EASE_OUT)
	if not SaveManager.is_fx_enabled() or not is_visible_in_tree():
		_lift.custom_step(0.3)


func _depress(down: bool) -> void:
	if _press and _press.is_valid():
		_press.kill()
	var target := _rest_scale
	if down:
		target *= 1.0 - 3.0 / maxf(1.0, _face.size.y)
	if not SaveManager.is_fx_enabled():
		_face.scale = target
		return
	_press = create_tween()
	_press.tween_property(_face, "scale", target, 0.08 if down else 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
