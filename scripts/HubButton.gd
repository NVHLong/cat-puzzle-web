extends TextureButton

# Only the artwork depresses. The editable hit rectangle stays fixed.
@onready var _face: Control = $Face
var _normal: StyleBoxFlat
var _selected: StyleBoxFlat
var _press: Tween
var _rest_scale: Vector2
var _bottom_width: int


func _ready() -> void:
	_rest_scale = _face.scale
	if _face is Panel:
		_normal = _face.get_theme_stylebox("panel").duplicate()
		_bottom_width = _normal.border_width_bottom
		_selected = _normal.duplicate()
		_selected.bg_color = Color("#FFDB8E")
		_face.add_theme_stylebox_override("panel", _normal)
	button_down.connect(_depress.bind(true))
	button_up.connect(_depress.bind(false))


func set_selected(active: bool) -> void:
	_face.add_theme_stylebox_override("panel", _selected if active else _normal)


func _depress(down: bool) -> void:
	if _press and _press.is_valid():
		_press.kill()
	var target := _rest_scale
	if down:
		target.y *= 1.0 - 3.0 / maxf(1.0, _face.size.y)
	if _normal:
		var style := _face.get_theme_stylebox("panel") as StyleBoxFlat
		style.border_width_bottom = 3 if down else _bottom_width
	if not SaveManager.is_fx_enabled():
		_face.scale = target
		return
	_press = create_tween()
	_press.tween_property(_face, "scale", target, 0.08 if down else 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
