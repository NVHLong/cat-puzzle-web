extends Button

signal rewarded

@onready var _face: Control = $Face
@onready var _shader: ShaderMaterial = $Face.material
var _pulse: Tween
var _request: Tween
var _available := true


func _ready() -> void:
	resized.connect(_sync_bounds)
	visibility_changed.connect(_visibility)
	SaveManager.settings_changed.connect(_animate)
	pressed.connect(_request_reward)
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	button_down.connect(_set_pressed.bind(true))
	button_up.connect(_set_pressed.bind(false))
	_sync_bounds()
	_animate()


func _set_hovered(value: bool) -> void:
	_shader.set_shader_parameter("hovered", value)


func _set_pressed(value: bool) -> void:
	_shader.set_shader_parameter("pressed_state", value)
	$Face/Content.position.y = 1.0 if value else -2.0


func _sync_bounds() -> void:
	_shader.set_shader_parameter("extent", size)
	_face.pivot_offset = size * 0.5


func configure(caption: String, available: bool = true) -> void:
	$Face/Content/Caption.text = caption
	$Face/Content/Video.visible = available
	_available = available
	disabled = not available or pending()
	_shader.set_shader_parameter("inactive", not available)
	_animate()


func pending() -> bool:
	return _request != null and _request.is_valid()


func _request_reward() -> void:
	if disabled or pending() or not is_visible_in_tree():
		return
	disabled = true
	_animate()
	# Mock SDK. Only the confirmed completion callback may grant the reward.
	_request = create_tween()
	_request.tween_interval(0.2)
	_request.tween_callback(_complete)


func _complete() -> void:
	_request = null
	if is_visible_in_tree() and _available:
		rewarded.emit()


func _visibility() -> void:
	if not is_visible_in_tree() and pending():
		_request.kill()
		disabled = not _available
	_animate()


func _sweep(value: float) -> void:
	_shader.set_shader_parameter("sweep", value)


func _animate() -> void:
	if _pulse and _pulse.is_valid():
		_pulse.kill()
	_face.scale = Vector2.ONE
	_sweep(-0.4)
	if disabled or not is_visible_in_tree() or not SaveManager.is_fx_enabled():
		return
	_pulse = create_tween().set_loops()
	_pulse.tween_interval(0.24)
	_pulse.tween_method(_sweep, -0.25, 1.25, 0.76)
	_pulse.parallel().tween_property(_face, "scale", Vector2.ONE * 1.04, 0.40).set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(_face, "scale", Vector2.ONE, 0.44).set_trans(Tween.TRANS_SINE)
	_pulse.tween_interval(1.31)
