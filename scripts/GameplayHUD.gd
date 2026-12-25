extends Control
class_name GameplayHUD

signal pause_requested
signal hint_requested
signal wand_requested
signal catnip_requested

const HOLD_TOOLTIP_SEC := 0.35

@onready var _level: Label = $Header/Level/Number
@onready var _timer: Control = $Header/Timer
@onready var _time: Label = $Header/Timer/Time
@onready var _moves: Label = $Header/Moves
@onready var _tip: Label = $Tools/TargetTip
@onready var _glow: TextureRect = $Tools/Hint/Face/Glow
@onready var _hint_face: Control = $Tools/Hint/Face
@onready var _tooltip: PanelContainer = $Tools/BoosterTooltip
@onready var _tooltip_lbl: Label = $Tools/BoosterTooltip/Text
@onready var _onboarding_pill: PanelContainer = $Tools/OnboardingPill
@onready var _onboarding_lbl: Label = $Tools/OnboardingPill/Text

var _urgent := false
var _elapsed := 0.0
var _timer_rest: Vector2

# Hold / Hover tooltip state (never consumes booster when viewing tooltip)
var _held_tool: String = ""
var _hold_time: float = 0.0
var _hold_triggered_tooltip: bool = false
var _hovered_tool: String = ""
var _onboarding_tween: Tween = null
var _nudge_tween: Tween = null


func _ready() -> void:
	_timer_rest = _timer.scale
	$Header/Pause.pressed.connect(pause_requested.emit)
	_wire_booster_button($Tools/Hint, "hint")
	_wire_booster_button($Tools/Wand, "wand")
	_wire_booster_button($Tools/Nip, "catnip")
	refresh_inventory()


func _wire_booster_button(btn: BaseButton, key: String) -> void:
	btn.button_down.connect(func() -> void:
		_held_tool = key
		_hold_time = 0.0
		_hold_triggered_tooltip = false
	)
	btn.button_up.connect(func() -> void:
		var was_tooltip := _hold_triggered_tooltip
		_held_tool = ""
		_hold_time = 0.0
		if was_tooltip:
			hide_booster_tooltip()
	)
	btn.pressed.connect(func() -> void:
		if _hold_triggered_tooltip:
			_hold_triggered_tooltip = false
			return
		hide_booster_tooltip()
		SoundManager.play_sfx("sfx_ui_click")
		match key:
			"hint":
				hint_requested.emit()
			"wand":
				wand_requested.emit()
			"catnip":
				catnip_requested.emit()
	)
	btn.mouse_entered.connect(func() -> void:
		_hovered_tool = key
		show_booster_tooltip(key)
	)
	btn.mouse_exited.connect(func() -> void:
		if _hovered_tool == key:
			_hovered_tool = ""
		if _held_tool == key:
			_held_tool = ""
			_hold_time = 0.0
		if _hovered_tool == "" and not _hold_triggered_tooltip:
			hide_booster_tooltip()
	)


func _booster_description(key: String) -> String:
	match key:
		"hint":
			return SaveManager.tr_text(
				"Gợi ý vị trí & hướng đúng của 1 bé mèo",
				"Shows the right spot & angle for 1 cat"
			)
		"wand":
			return SaveManager.tr_text(
				"Tự động đặt 1 bé mèo vào đúng vị trí",
				"Auto-places 1 cat into its exact spot"
			)
		"catnip":
			return SaveManager.tr_text(
				"Rắc cỏ mèo làm 1 bé trên thảm vui ngay",
				"Makes 1 cat on the rug instantly happy"
			)
	return ""


func show_booster_tooltip(key: String) -> void:
	if _tooltip == null or _tooltip_lbl == null:
		return
	var desc := _booster_description(key)
	if desc == "":
		return
	_dismiss_onboarding_pill(true)
	_tooltip_lbl.text = desc
	_tooltip.visible = true
	_tooltip.modulate.a = 1.0


func hide_booster_tooltip() -> void:
	if _tooltip != null:
		_tooltip.visible = false


func _show_level1_onboarding_pill() -> void:
	if _onboarding_pill == null or _onboarding_lbl == null:
		return
	if _onboarding_tween != null and _onboarding_tween.is_valid():
		_onboarding_tween.kill()
	_onboarding_lbl.text = SaveManager.tr_text(
		"▲ Giữ hoặc di chuột vào công cụ để xem gợi ý",
		"▲ Hold or hover a tool to see what it does"
	)
	_onboarding_pill.visible = true
	_onboarding_pill.modulate.a = 0.0
	_onboarding_tween = create_tween()
	_onboarding_tween.tween_property(_onboarding_pill, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_onboarding_tween.tween_interval(4.0)
	_onboarding_tween.tween_property(_onboarding_pill, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_onboarding_tween.tween_callback(func() -> void:
		if _onboarding_pill != null:
			_onboarding_pill.visible = false
	)


func _dismiss_onboarding_pill(instant: bool = false) -> void:
	if _onboarding_pill == null or not _onboarding_pill.visible:
		return
	if _onboarding_tween != null and _onboarding_tween.is_valid():
		_onboarding_tween.kill()
	if instant:
		_onboarding_pill.visible = false
		return
	_onboarding_tween = create_tween()
	_onboarding_tween.tween_property(_onboarding_pill, "modulate:a", 0.0, 0.2).set_trans(Tween.TRANS_SINE)
	_onboarding_tween.tween_callback(func() -> void:
		if _onboarding_pill != null:
			_onboarding_pill.visible = false
	)


func nudge_hint() -> void:
	if not is_visible_in_tree():
		return
	if has_node("/root/SaveManager") and SaveManager.get_booster_count("hint") <= 0:
		return
	if _nudge_tween != null and _nudge_tween.is_valid():
		_nudge_tween.kill()
	_hint_face.rotation_degrees = 0.0
	_hint_face.scale = Vector2.ONE
	_nudge_tween = create_tween()
	_nudge_tween.tween_property(_hint_face, "rotation_degrees", -8.0, 0.08).set_trans(Tween.TRANS_SINE)
	_nudge_tween.tween_property(_hint_face, "rotation_degrees", 8.0, 0.11).set_trans(Tween.TRANS_SINE)
	_nudge_tween.tween_property(_hint_face, "rotation_degrees", -5.0, 0.09).set_trans(Tween.TRANS_SINE)
	_nudge_tween.tween_property(_hint_face, "rotation_degrees", 4.0, 0.08).set_trans(Tween.TRANS_SINE)
	_nudge_tween.tween_property(_hint_face, "rotation_degrees", 0.0, 0.08).set_trans(Tween.TRANS_SINE)
	var glow_tw := create_tween().set_parallel(true)
	glow_tw.tween_property(_hint_face, "scale", Vector2(1.10, 1.10), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	glow_tw.tween_property(_glow, "modulate:a", 0.96, 0.16)
	glow_tw.chain().tween_property(_hint_face, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_SINE)
	glow_tw.parallel().tween_property(_glow, "modulate:a", 0.55, 0.24)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _onboarding_pill != null and _onboarding_pill.visible:
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			_dismiss_onboarding_pill(false)


func begin_level(level_id: int) -> void:
	_level.text = "LVL %d" % level_id
	_timer.hide()
	_moves.hide()
	_tip.hide()
	hide_booster_tooltip()
	_dismiss_onboarding_pill(true)
	_set_urgent(false)
	if level_id == 1 and has_node("/root/SaveManager") and not SaveManager.is_booster_onboarding_seen():
		SaveManager.mark_booster_onboarding_seen()
		_show_level1_onboarding_pill()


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
	if _tip.visible:
		hide_booster_tooltip()
		_dismiss_onboarding_pill(true)


func has_countdown() -> bool:
	return _timer.visible


func refresh_inventory() -> void:
	$Tools/Hint/Face/Badge/Count.text = str(SaveManager.get_booster_count("hint"))
	$Tools/Wand/Face/Badge/Count.text = str(SaveManager.get_booster_count("wand"))
	$Tools/Nip/Face/Badge/Count.text = str(SaveManager.get_booster_count("catnip"))
	_tip.text = SaveManager.tr_text("Chạm một bé mèo trên thảm để rắc cỏ mèo", "Tap a cat on the rug to use catnip")
	_glow.visible = SaveManager.is_fx_enabled()
	set_process(true)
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
	if _held_tool != "" and not _hold_triggered_tooltip:
		_hold_time += delta
		if _hold_time >= HOLD_TOOLTIP_SEC:
			_hold_triggered_tooltip = true
			show_booster_tooltip(_held_tool)
	if _glow.visible and (_nudge_tween == null or not _nudge_tween.is_valid()):
		_glow.modulate.a = 0.5 + 0.18 * sin(_elapsed * 2.4)
	if _urgent:
		_timer.scale = _timer_rest * (1.0 + 0.045 * maxf(0.0, sin(_elapsed * TAU)))
