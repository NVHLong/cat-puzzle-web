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

var _active_page := "home"
var _light_time := 0.0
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
	for cat in _cats.get_children():
		var art := cat.get_node("Art") as Sprite2D
		var fps := rng.randf_range(7.0, 9.0)
		var hold := rng.randf_range(1.1, 2.6)
		var idle := create_tween().set_loops()
		idle.tween_interval(hold)
		for i in range(art.hframes * art.vframes):
			idle.tween_callback(art.set_frame.bind(i))
			idle.tween_interval(1.0 / fps)
		idle.tween_callback(art.set_frame.bind(0))
		idle.custom_step(rng.randf_range(0.0, hold * 0.8))
		_ambient.append(idle)
		# Art's authored offset puts its local origin at the paws.
		var rest := art.scale.y
		_sway(art, ^"scale:y", rest, rest * 0.023, rng.randf_range(2.8, 4.1), rng)
	var curtain := $Room/Curtain as TextureRect
	_sway(curtain, ^"rotation", curtain.rotation, deg_to_rad(1.65), 4.0, rng)


func _sway(item: Node, property: NodePath, rest: float, amplitude: float, period: float, rng: RandomNumberGenerator) -> void:
	var tween := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(item, property, rest + amplitude, period * 0.5).from(rest - amplitude)
	tween.tween_property(item, property, rest - amplitude, period * 0.5)
	tween.custom_step(rng.randf_range(0.0, period))
	_ambient.append(tween)


func _sync_motion() -> void:
	var enabled := is_visible_in_tree() and _active_page == "home" and SaveManager.is_fx_enabled()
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


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _light.visible:
		_light_time += delta
		(_light.material as ShaderMaterial).set_shader_parameter("time_sec", _light_time)
