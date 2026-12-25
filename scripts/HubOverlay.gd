extends Control
class_name HubOverlay

signal play_pressed
signal settings_pressed
signal tab_selected(tab_key: String)

const TABS := ["shop", "gacha", "cats", "rank"]

@onready var _data_tabs: HubDataTabs = $DataTabs
@onready var _nav: Control = $BottomNav
@onready var _light: ColorRect = $SunlightOverlay
@onready var _cats: Node2D = $HomePage/RugGroup/Cats
@onready var _curtain: TextureRect = $Room/Curtain
@onready var _curtain_rest: float = _curtain.rotation

var _active_page := "home"
var _ambient: Array[Tween] = []
var _sun_breeze: Tween = null
var _dust_motes: _SunDustMotes = null


func _ready() -> void:
	$TopBar/Settings.pressed.connect(settings_pressed.emit)
	$BottomNav/Play.pressed.connect(_play)
	for key in TABS:
		var button := _nav.get_node(key.capitalize()) as TextureButton
		button.pressed.connect(_select_tab.bind(key))
	_data_tabs.currency_updated.connect(refresh_currencies)
	$Gacha.currency_updated.connect(refresh_currencies)
	_dust_motes = _SunDustMotes.new()
	_dust_motes.name = "DustMotes"
	_dust_motes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dust_motes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_light.add_child(_dust_motes)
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

	# One gentle 5.6s breathing clock for curtain & sunlight across ALL Hub tabs.
	_sun_breeze = create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_sun_breeze.tween_method(_set_daylight, -1.0, 1.0, 2.8)
	_sun_breeze.tween_method(_set_daylight, 1.0, -1.0, 2.8)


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
	var fx_on := is_visible_in_tree() and SaveManager.is_fx_enabled()
	var home_on := fx_on and _active_page == "home"
	for cat in _cats.get_children():
		var zzz := cat.get_node_or_null("Zzz") as Label
		if zzz:
			zzz.visible = home_on
	for tween in _ambient:
		if home_on:
			tween.play()
		else:
			tween.pause()
	if _sun_breeze != null and _sun_breeze.is_valid():
		if fx_on:
			_sun_breeze.play()
		else:
			_sun_breeze.pause()
	if _dust_motes != null:
		_dust_motes.visible = fx_on
		_dust_motes.set_process(fx_on)


func _play() -> void:
	SoundManager.play_ui("ui_click")
	play_pressed.emit()


func _select_tab(key: String) -> void:
	tab_selected.emit("home" if key == _active_page else key)


func set_active_page(page_key: String) -> void:
	_active_page = page_key
	$HomePage.visible = page_key == "home"
	$Gacha.visible = page_key == "gacha"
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
	_light.visible = SaveManager.is_fx_enabled()
	_sync_motion()


class _SunDustMotes extends Control:
	var _t := 0.0
	var _seeds := [
		Vector4(0.14, 0.10, 0.018, 2.6),
		Vector4(0.28, 0.16, 0.014, 3.2),
		Vector4(0.08, 0.22, 0.020, 2.2),
		Vector4(0.40, 0.14, 0.015, 2.8),
		Vector4(0.22, 0.30, 0.017, 2.4),
		Vector4(0.48, 0.26, 0.013, 3.0),
		Vector4(0.32, 0.38, 0.016, 2.3),
		Vector4(0.56, 0.34, 0.014, 2.5),
	]

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return
		for i in range(_seeds.size()):
			var s: Vector4 = _seeds[i]
			var p := fmod(_t * s.z + float(i) * 0.19, 1.0)
			# Drift gently down-right along sunbeam diagonal
			var nx := s.x + p * 0.28 + sin(_t * 0.9 + float(i)) * 0.012
			var ny := s.y + p * 0.32
			var a := sin(p * PI) * 0.52
			var pt := Vector2(nx * sz.x, ny * sz.y)
			draw_circle(pt, s.w + 2.0, Color(1.0, 0.92, 0.64, a * 0.38))
			draw_circle(pt, s.w, Color(1.0, 0.98, 0.84, a))
