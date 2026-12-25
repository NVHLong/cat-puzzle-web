extends TextureButton

# Only the artwork depresses. The editable hit rectangle stays fixed.
@onready var _face: Control = $Face
var _motion: Tween
var _selected := false
var _rest_scale: Vector2
var _rest_y: float


func _ready() -> void:
	_rest_scale = _face.scale
	_rest_y = _face.position.y
	button_down.connect(_depress.bind(true))
	button_up.connect(_depress.bind(false))


func set_selected(active: bool) -> void:
	_selected = active
	_face.get_node("Rim").visible = active
	_animate_face(is_pressed(), true)


func _depress(down: bool) -> void:
	_animate_face(down, false)


func _animate_face(down: bool, switching: bool) -> void:
	# Animate only the child relative to the authored rest pose. A new tab
	# selection supersedes the release tween from the same tap.
	if _motion and _motion.is_valid():
		_motion.kill()
	var target_y := _rest_y - (7.0 if _selected else 0.0) + (2.5 if down else 0.0)
	var zoom := 1.05 if _selected else 1.0
	var target_scale := _rest_scale * zoom * (0.96 if down else 1.0)
	var duration := 0.08 if down else (0.22 if switching else 0.12)
	_motion = create_tween().set_parallel().set_ease(Tween.EASE_OUT)
	_motion.set_trans(Tween.TRANS_BACK if switching and _selected else Tween.TRANS_SINE)
	_motion.tween_property(_face, ^"position:y", target_y, duration)
	_motion.tween_property(_face, ^"scale", target_scale, duration)
	if not SaveManager.is_fx_enabled() or not is_visible_in_tree():
		_motion.custom_step(duration + 0.01)
