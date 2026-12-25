extends Control
class_name GameplayHUD

signal pause_requested
signal hint_requested
signal wand_requested
signal catnip_requested

@onready var _level: Label = $Header/Level/Number
@onready var _timer: Control = $Header/Timer
@onready var _time: Label = $Header/Timer/Time
@onready var _moves: Label = $Header/Moves
@onready var _tip: Label = $Tools/TargetTip
@onready var _glow: TextureRect = $Tools/Hint/Face/Glow

var _urgent := false
var _elapsed := 0.0
var _timer_rest: Vector2


func _ready() -> void:
	_timer_rest = _timer.scale
	$Header/Pause.pressed.connect(pause_requested.emit)
	for tool in [$Tools/Hint, $Tools/Wand, $Tools/Nip]:
		tool.pressed.connect(func(): SoundManager.play_sfx("sfx_ui_click"))
	$Tools/Hint.pressed.connect(hint_requested.emit)
	$Tools/Wand.pressed.connect(wand_requested.emit)
	$Tools/Nip.pressed.connect(catnip_requested.emit)
	refresh_inventory()


func begin_level(level_id: int) -> void:
	_level.text = "LVL %d" % level_id
	_timer.hide()
	_moves.hide()
	_tip.hide()
	_set_urgent(false)


func update_state(state: Dictionary) -> void:
	var hard := bool(state.get("is_hard", false))
	var seconds := maxi(0, ceili(float(state.get("time_left", 0.0))))
	_timer.visible = hard and seconds > 0
	if _timer.visible:
		_time.text = "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
	_set_urgent(_timer.visible and seconds <= 20)
	_moves.visible = hard and int(state.get("move_limit", 0)) > 0
	if _moves.visible:
		_moves.text = SaveManager.tr_text("%d lượt", "%d moves") % maxi(0, int(state.get("moves_left", 0)))
	_tip.visible = bool(state.get("catnip_targeting", false))


func has_countdown() -> bool:
	return _timer.visible


func refresh_inventory() -> void:
	$Tools/Hint/Face/Badge/Count.text = str(SaveManager.get_booster_count("hint"))
	$Tools/Wand/Face/Badge/Count.text = str(SaveManager.get_booster_count("wand"))
	$Tools/Nip/Face/Badge/Count.text = str(SaveManager.get_booster_count("catnip"))
	_tip.text = SaveManager.tr_text("Chạm một bé mèo trên thảm để rắc cỏ mèo", "Tap a cat on the rug to use catnip")
	_glow.visible = SaveManager.is_fx_enabled()
	set_process(_glow.visible)
	if not _glow.visible:
		_timer.scale = _timer_rest


func _set_urgent(value: bool) -> void:
	if value == _urgent:
		return
	_urgent = value
	$Header/Timer/Clock.urgent = value
	if value:
		_time.add_theme_color_override("font_color", Color("#AB343B"))
	else:
		_time.remove_theme_color_override("font_color")
		_timer.scale = _timer_rest


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_elapsed += delta
	_glow.modulate.a = 0.5 + 0.18 * sin(_elapsed * 2.4)
	if _urgent:
		_timer.scale = _timer_rest * (1.0 + 0.045 * maxf(0.0, sin(_elapsed * TAU)))
