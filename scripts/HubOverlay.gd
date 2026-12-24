extends Control
class_name HubOverlay

signal play_pressed
signal settings_pressed
signal tab_selected(tab_key: String)

const TABS := ["shop", "gacha", "cats", "rank"]

@onready var _data_tabs: HubDataTabs = $DataTabs
@onready var _nav: Control = $BottomNav
@onready var _light: ColorRect = $Room/Light
@onready var _cats: Node2D = $HomePage/RugGroup/Cats
@onready var _curtain: TextureRect = $Room/Curtain
@onready var _curtain_rest: float = _curtain.rotation

var _active_page := "home"
var _ambient: Array[Tween] = []


func _ready() -> void:
	$TopBar/Settings.pressed.connect(settings_pressed.emit)
	$BottomNav/Play.pressed.connect(_play)
	for key in TABS:
		var button := _nav.get_node(key.capitalize()) as TextureButton
		button.pressed.connect(_select_tab.bind(key))
	_data_tabs.currency_updated.connect(refresh_currencies)
	$Gacha.currency_updated.connect(refresh_currencies)
	_setup_ambient_motion()
	visibility_changed.connect(_sync_motion)
	set_active_page("home")


func _setup_ambient_motion() -> void:
	# Local randomness keeps the cosmetic clocks independent of gameplay RNG.
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# The scene crops frame 10 of each to_sleep sheet. Its origin sits at the paws.
	for cat in _cats.get_children():
		var art := cat.get_node("Art") as Sprite2D
		var half_period := rng.randf_range(1.9, 2.4)
		var rest := art.scale.y
		var breath := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		breath.tween_property(art, ^"scale:y", rest * 1.023, half_period).from(rest * 0.977)
		breath.tween_property(art, ^"scale:y", rest * 0.977, half_period)
		var phase := (cat.get_index() + rng.randf_range(0.0, 0.4)) / _cats.get_child_count()
		breath.custom_step(phase * 2.0 * half_period)
		_ambient.append(breath)
		var zzz := cat.get_node_or_null("Zzz") as Label
		if zzz:
			_float_zzz(zzz, cat.get_index() * 0.92)

	# One clock for the fabric, the beams and their brightness.
	var breeze := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	breeze.tween_method(_set_daylight, -1.0, 1.0, 2.8)
	breeze.tween_method(_set_daylight, 1.0, -1.0, 2.8)
	_ambient.append(breeze)


func _set_daylight(phase: float) -> void:
	_curtain.rotation = _curtain_rest + deg_to_rad(1.65) * phase
	(_light.material as ShaderMaterial).set_shader_parameter("phase", phase)


func _float_zzz(zzz: Label, start: float) -> void:
	var origin := zzz.position
	var drift := Vector2(9, -38) / (zzz.get_parent() as Node2D).scale
	var tween := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(zzz, "position", origin + drift, 3.6).from(origin)
	tween.parallel().tween_property(zzz, ^"modulate:a", 0.68, 1.35).from(0.0)
	tween.parallel().tween_property(zzz, ^"modulate:a", 0.0, 1.8).from(0.68).set_delay(1.8)
	tween.tween_interval(1.2)
	tween.custom_step(start)
	_ambient.append(tween)


func _sync_motion() -> void:
	var enabled := is_visible_in_tree() and _active_page == "home" and SaveManager.is_fx_enabled()
	for cat in _cats.get_children():
		var zzz := cat.get_node_or_null("Zzz") as Label
		if zzz:
			zzz.visible = enabled
	for tween in _ambient:
		if enabled:
			tween.play()
		else:
			tween.pause()


func _play() -> void:
	SoundManager.play_ui("ui_click")
	play_pressed.emit()


func _select_tab(key: String) -> void:
	tab_selected.emit("home" if key == _active_page else key)


func set_active_page(page_key: String) -> void:
	_active_page = page_key
	$HomePage.visible = page_key == "home"
	$Gacha.visible = page_key == "gacha"
	$Overlays.visible = $Gacha.visible
	_data_tabs.show_tab(page_key)
	$TopBar/Yarn.visible = page_key != "home"
	$BottomNav/Play.set_selected(page_key == "home")
	for key in TABS:
		_nav.get_node(key.capitalize()).set_selected(key == page_key)
	refresh_currencies()


func refresh_currencies() -> void:
	$TopBar/Fish/Count.text = str(SaveManager.get_fish())
	$TopBar/Tickets/Count.text = str(SaveManager.get_tickets())
	$TopBar/Yarn/Count.text = str(SaveManager.get_yarn())
	$BottomNav/Gacha/Face/Dot.visible = SaveManager.get_tickets() > 0
	$Gacha.refresh_currencies()
	_light.visible = SaveManager.is_fx_enabled() and _active_page in ["home", "gacha"]
	_sync_motion()
