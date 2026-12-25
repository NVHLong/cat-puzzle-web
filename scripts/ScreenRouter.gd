extends Control
class_name ScreenRouter

signal play_level_requested(level_id: int)
signal restart_level_requested
signal return_to_map_requested
signal revive_hard_requested
signal booster_hint_requested
signal booster_wand_requested
signal booster_catnip_requested

var dev_inspector: DevInspector = null
var victory_particles: CPUParticles2D = null
var bg_controller: BackgroundController = null

@onready var _safe_root: Control = $SafePlayColumn
@onready var _hub_overlay: HubOverlay = $Hub
var _world_map: WorldMapPage = null
var _cozy_popups: CozyPopups = null
@onready var _splash_screen: Control = $Splash
@onready var _gameplay_hud: GameplayHUD = $GameplayHUD
var _placeholder_tab_screen: Control = null
var _banner_reserve: PanelContainer = null

# Dynamic labels / buttons
@onready var _splash_bar: ProgressBar = $Splash/Center/Composition/Loading

var _placeholder_title: Label = null

var _current_screen: String = "splash"
var _active_tab: String = "map"
var _paused_by_overlay := false


func _ready() -> void:
	theme = CozyUITheme.get_theme()
	_build_all_ui()
	if has_node("/root/SaveManager"):
		SaveManager.save_changed.connect(_refresh_home_and_hud)
		SaveManager.settings_changed.connect(_refresh_home_and_hud)
	_run_splash_sequence()


func _make_card_style(bg: Color, border: Color, radius: int = 20, border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.border_width_bottom = border_w + 4
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(12)
	return sb


func _build_all_ui() -> void:
	$Splash/Center/Composition/Tip.text = SaveManager.tr_text(
		"Chạm để xoay, kéo thả để xếp mèo.", "Tap to rotate, drag to place your cats."
	)
	_build_placeholder_tab()
	_hub_overlay.play_pressed.connect(func() -> void:
		show_world_map()
	)
	_hub_overlay.settings_pressed.connect(open_settings_popup)
	_hub_overlay.daily_login_requested.connect(open_daily_login_popup)
	_hub_overlay.tab_selected.connect(func(key: String) -> void:
		if key == "gacha":
			_on_tab_pressed("gacha", "GACHA")
		elif key == "home":
			_on_tab_pressed("map", "MAP")
		else:
			_on_tab_pressed(key, key.to_upper())
	)

	_world_map = WorldMapPage.new()
	_world_map.name = "WorldMapPage"
	_world_map.visible = false
	_world_map.back_pressed.connect(show_home)
	_world_map.level_selected.connect(func(lv: int) -> void:
		play_level_requested.emit(lv)
	)
	add_child(_world_map)

	_cozy_popups = CozyPopups.new()
	_cozy_popups.name = "CozyPopups"
	_cozy_popups.process_mode = Node.PROCESS_MODE_ALWAYS
	_cozy_popups.victory_next_requested.connect(play_level_requested.emit)
	_cozy_popups.victory_replay_requested.connect(func() -> void:
		restart_level_requested.emit()
	)
	_cozy_popups.victory_map_requested.connect(func() -> void:
		return_to_map_requested.emit()
		show_world_map()
	)
	_cozy_popups.victory_x2_requested.connect(func(amount: int) -> void:
		if has_node("/root/SaveManager"):
			SaveManager.add_fish(amount, "victory_x2_mock")
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("sfx_coin_collect")
	)
	_cozy_popups.pause_replay_requested.connect(func() -> void:
		restart_level_requested.emit()
	)
	_cozy_popups.pause_map_requested.connect(func() -> void:
		return_to_map_requested.emit()
		show_world_map()
	)
	_cozy_popups.pause_home_requested.connect(func() -> void:
		return_to_map_requested.emit()
	)
	_cozy_popups.settings_dev_requested.connect(func() -> void:
		if dev_inspector:
			dev_inspector.open_drawer()
	)
	_cozy_popups.revive_requested.connect(revive_hard_requested.emit)
	add_child(_cozy_popups)
	_cozy_popups.pause_overlay.visibility_changed.connect(_sync_gameplay_pause)

	_gameplay_hud.pause_requested.connect(open_pause_popup)
	_gameplay_hud.hint_requested.connect(booster_hint_requested.emit)
	_gameplay_hud.wand_requested.connect(booster_wand_requested.emit)
	_gameplay_hud.catnip_requested.connect(booster_catnip_requested.emit)
	_build_banner_reserve()


func _click() -> void:
	SoundManager.play_sfx("sfx_ui_click")


func _transition_splash_to_hub() -> void:
	if not _splash_screen.visible:
		return
	show_home()
	# Keep Splash visible above Hub and fade out smoothly over 0.35s
	_splash_screen.visible = true
	_splash_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade_tw := create_tween()
	fade_tw.tween_property(_splash_screen, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_tw.tween_callback(func() -> void:
		_splash_screen.visible = false
		_splash_screen.modulate.a = 1.0
		_splash_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	)


func _run_splash_sequence() -> void:
	_current_screen = "splash"
	_splash_screen.visible = true
	_splash_screen.modulate.a = 1.0
	_splash_bar.value = 0.0
	_splash_bar.show()
	if _hub_overlay != null:
		_hub_overlay.visible = false
	_gameplay_hud.visible = false
	_placeholder_tab_screen.visible = false

	var bar_tw := create_tween()
	bar_tw.tween_property(_splash_bar, "value", 100.0, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	bar_tw.tween_interval(0.35)
	bar_tw.tween_callback(_transition_splash_to_hub)


func _build_placeholder_tab() -> void:
	_placeholder_tab_screen = CenterContainer.new()
	_placeholder_tab_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_placeholder_tab_screen.visible = false
	_safe_root.add_child(_placeholder_tab_screen)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(360, 210)
	card.add_theme_stylebox_override("panel", _make_card_style(Color("#FFFDF8"), Color("#6F53A8"), 22, 3))
	_placeholder_tab_screen.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	_placeholder_title = Label.new()
	_placeholder_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placeholder_title.add_theme_font_size_override("font_size", 24)
	_placeholder_title.add_theme_color_override("font_color", Color("#3D2C5E"))
	vbox.add_child(_placeholder_title)

	var sub := Label.new()
	sub.text = "Sắp hoàn thiện ở Đợt 2"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color("#7B66A8"))
	vbox.add_child(sub)


func _build_banner_reserve() -> void:
	_banner_reserve = PanelContainer.new()
	_banner_reserve.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_banner_reserve.offset_top = -50
	_banner_reserve.offset_bottom = 0
	_banner_reserve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_reserve.add_theme_stylebox_override("panel", _make_card_style(Color(0.12, 0.08, 0.22, 0.42), Color(1, 1, 1, 0.25), 0, 1))
	_banner_reserve.visible = false
	_safe_root.add_child(_banner_reserve)

	var lbl := Label.new()
	lbl.text = "BANNER RESERVE (50px)"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	_banner_reserve.add_child(lbl)


func show_home() -> void:
	_current_screen = "home"
	SoundManager.set_hard_urgency(false)
	SoundManager.play_bgm("hub")
	_active_tab = "home"
	_splash_screen.visible = false
	if _world_map != null:
		_world_map.visible = false
	if _hub_overlay != null:
		_hub_overlay.visible = true
		_hub_overlay.set_active_page("home")
	_gameplay_hud.visible = false
	if bg_controller != null:
		bg_controller.set_shelf_visible(false)
	_placeholder_tab_screen.visible = false
	if _cozy_popups != null:
		_cozy_popups.hide_all()
	_refresh_home_and_hud()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "home"})


func show_world_map() -> void:
	_current_screen = "map"
	SoundManager.set_hard_urgency(false)
	SoundManager.play_bgm("hub")
	_splash_screen.visible = false
	if _hub_overlay != null:
		_hub_overlay.visible = false
	if _world_map != null:
		_world_map.visible = true
		_world_map.refresh_map()
	_gameplay_hud.visible = false
	if bg_controller != null:
		bg_controller.set_shelf_visible(false)
	_placeholder_tab_screen.visible = false
	if _cozy_popups != null:
		_cozy_popups.hide_all()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "world_map"})


func show_gameplay(level_id: int) -> void:
	_current_screen = "gameplay"
	_splash_screen.visible = false
	if _hub_overlay != null:
		_hub_overlay.visible = false
	if _world_map != null:
		_world_map.visible = false
	_placeholder_tab_screen.visible = false
	_gameplay_hud.visible = true
	if bg_controller != null:
		bg_controller.set_shelf_visible(true)
	if _cozy_popups != null:
		_cozy_popups.hide_all()
	_gameplay_hud.begin_level(level_id)
	_refresh_home_and_hud()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "gameplay", "level_id": level_id})


func _on_tab_pressed(tab_key: String, tab_label: String) -> void:
	if has_node("/root/SoundManager"):
		SoundManager.play_ui("ui_tab")
	SoundManager.play_bgm("gacha" if tab_key == "gacha" else "hub")
	_active_tab = tab_key
	if tab_key == "map":
		if _hub_overlay != null:
			_hub_overlay.visible = true
			_hub_overlay.set_active_page("home")
		_placeholder_tab_screen.visible = false
	elif tab_key == "gacha" or tab_key == "shop" or tab_key == "cats" or tab_key == "rank":
		if _hub_overlay != null:
			_hub_overlay.visible = true
			_hub_overlay.set_active_page(tab_key)
		_placeholder_tab_screen.visible = false
	else:
		if _hub_overlay != null:
			_hub_overlay.visible = true
			_hub_overlay.set_active_page(tab_key)
		_placeholder_tab_screen.visible = true
		_placeholder_title.text = tab_label
		move_child(_safe_root, get_child_count() - 1)
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": tab_key})


func _sync_gameplay_pause() -> void:
	SoundManager.set_ducked(_cozy_popups.pause_overlay.is_visible_in_tree())
	# Resume on every exit (including replay and map), but never undo another pause.
	if _cozy_popups.pause_overlay.is_visible_in_tree():
		if _current_screen == "gameplay" and not get_tree().paused:
			_paused_by_overlay = true
			get_tree().paused = true
	elif _paused_by_overlay:
		get_tree().paused = false
		_paused_by_overlay = false


func open_pause_popup() -> void:
	_click()
	_cozy_popups.show_pause()


func open_settings_popup() -> void:
	_click()
	_cozy_popups.show_settings()


func open_daily_login_popup() -> void:
	_click()
	_cozy_popups.show_daily_login()


func update_gameplay_hud(state: Dictionary) -> void:
	_gameplay_hud.update_state(state)
	if bg_controller != null:
		bg_controller.set_lamp_visible(not _gameplay_hud.has_countdown())


func nudge_hint_booster() -> void:
	if _gameplay_hud != null:
		_gameplay_hud.nudge_hint()


func set_banner_reserve_visible(enabled: bool) -> void:
	if _banner_reserve:
		_banner_reserve.visible = enabled


func show_victory(result: Dictionary, instant: bool = false) -> void:
	_cozy_popups.show_victory(result, not instant)
	if victory_particles and not instant and SaveManager.is_fx_enabled():
		victory_particles.position = get_viewport().get_visible_rect().size * Vector2(0.5, 0.35)
		victory_particles.restart()
		victory_particles.emitting = true


func show_fail(reason: String) -> void:
	_cozy_popups.show_fail(reason)


func _refresh_home_and_hud() -> void:
	if _hub_overlay != null:
		_hub_overlay.refresh_currencies()
	_gameplay_hud.refresh_inventory()
