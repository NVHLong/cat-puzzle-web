extends Control
class_name HubOverlay

signal play_pressed
signal settings_pressed
signal tab_selected(tab_key: String)

const TABS := ["shop", "gacha", "cats", "rank"]
const IDLE_FPS := 10.0

@onready var _data_tabs: HubDataTabs = $DataTabs
@onready var _nav: Control = $BottomNav
@onready var _light: ColorRect = $Light
@onready var _cats: Node2D = $HomePage/RugGroup/Cats

var _active_page := "home"
var _light_time := 0.0
var _frame_time := 0.0


func _ready() -> void:
	$TopBar/Settings.pressed.connect(settings_pressed.emit)
	$BottomNav/Play.pressed.connect(_play)
	for key in TABS:
		var button := _nav.get_node(key.capitalize()) as TextureButton
		button.pressed.connect(_select_tab.bind(key))
	_data_tabs.currency_updated.connect(refresh_currencies)
	$Gacha.currency_updated.connect(refresh_currencies)
	set_active_page("home")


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


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _light.visible:
		_light_time += delta
		(_light.material as ShaderMaterial).set_shader_parameter("time_sec", _light_time)
	if not $HomePage.visible:
		return
	_frame_time += delta * IDLE_FPS
	var steps := floori(_frame_time)
	if steps < 1:
		return
	_frame_time -= steps
	for cat in _cats.get_children():
		var art := cat.get_node("Art") as Sprite2D
		art.frame = (art.frame + steps) % (art.hframes * art.vframes)
