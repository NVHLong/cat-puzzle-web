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

var _safe_root: Control = null
var _popup_layer: CanvasLayer = null
@onready var _hub_overlay: HubOverlay = $Hub
var _world_map: WorldMapPage = null
var _cozy_popups: CozyPopups = null
@onready var _splash_screen: Control = $Splash
@onready var _gameplay_hud: GameplayHUD = $GameplayHUD
var _placeholder_tab_screen: Control = null
var _banner_reserve: PanelContainer = null

var _pause_popup: Control = null
var _victory_popup: Control = null
var _fail_popup: Control = null

# Dynamic labels / buttons
@onready var _splash_bar: ProgressBar = $Splash/Center/Composition/Loading
@onready var _splash_play_btn: Button = $Splash/Center/Composition/Start

var _vic_title: Label = null
var _vic_stars_view: _CozyStarsView = null
var _vic_fish_lbl: Label = null
var _vic_x2_btn: Button = null
var _vic_next_btn: Button = null
var _vic_last_fish: int = 0
var _vic_x2_claimed: bool = false
var _vic_last_level: int = 1

var _fail_reason_lbl: Label = null
var _placeholder_title: Label = null

var _current_screen: String = "splash"
var _active_tab: String = "map"
var _paused_by_overlay := false


func _ready() -> void:
	theme = CozyUITheme.get_theme()
	_build_all_ui()
	get_viewport().size_changed.connect(_update_safe_column)
	_update_safe_column()
	if has_node("/root/SaveManager"):
		SaveManager.save_changed.connect(_refresh_home_and_hud)
		SaveManager.settings_changed.connect(_refresh_home_and_hud)
	_run_splash_sequence()


func _update_safe_column() -> void:
	if _safe_root == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var col_w := minf(vp.x, vp.y * 0.62)
	col_w = maxf(col_w, minf(vp.x, 540.0))
	var col_x := (vp.x - col_w) * 0.5
	_safe_root.position = Vector2(col_x, 0.0)
	_safe_root.size = Vector2(col_w, vp.y)
	_relayout_popups()


func _make_card_style(bg: Color, border: Color, radius: int = 20, border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.border_width_bottom = border_w + 4
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(12)
	return sb


func _apply_toy_button(
	btn: Button,
	bg_col: Color,
	border_col: Color = Color("#4B3475"),
	font_col: Color = Color.WHITE,
	radius: int = 18
) -> void:
	var lip_col := bg_col.darkened(0.28)
	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = bg_col
	sb_norm.border_color = border_col
	sb_norm.set_border_width_all(2)
	sb_norm.border_width_bottom = 5
	sb_norm.set_corner_radius_all(radius)
	sb_norm.content_margin_left = 12
	sb_norm.content_margin_right = 12
	sb_norm.content_margin_top = 8
	sb_norm.content_margin_bottom = 10

	var sb_hover := sb_norm.duplicate() as StyleBoxFlat
	sb_hover.bg_color = bg_col.lightened(0.08)

	var sb_press := sb_norm.duplicate() as StyleBoxFlat
	sb_press.bg_color = lip_col
	sb_press.border_width_bottom = 2
	sb_press.content_margin_top = 11
	sb_press.content_margin_bottom = 7

	var sb_dis := sb_norm.duplicate() as StyleBoxFlat
	sb_dis.bg_color = Color("#B8B2C8")
	sb_dis.border_color = Color("#7A7390")

	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("pressed", sb_press)
	btn.add_theme_stylebox_override("disabled", sb_dis)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_color_override("font_disabled_color", Color("#EAE6F5"))


func _build_all_ui() -> void:
	_safe_root = Control.new()
	_safe_root.name = "SafePlayColumn"
	_safe_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_root)

	_popup_layer = CanvasLayer.new()
	_popup_layer.name = "PopupLayer"
	_popup_layer.layer = 20
	add_child(_popup_layer)

	_splash_play_btn.pressed.connect(_enter_game_from_splash)
	_splash_play_btn.text = SaveManager.tr_text("CHƠI NGAY", "PLAY")
	$Splash/Center/Composition/Tip.text = SaveManager.tr_text(
		"Chạm để xoay, kéo thả để xếp mèo.", "Tap to rotate, drag to place your cats."
	)
	_build_placeholder_tab()
	_hub_overlay.play_pressed.connect(func() -> void:
		show_world_map()
	)
	_hub_overlay.settings_pressed.connect(open_settings_popup)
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
	_world_map.daily_login_pressed.connect(open_daily_login_popup)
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
	_cozy_popups.victory_x2_requested.connect(func() -> void:
		if has_node("/root/SaveManager"):
			SaveManager.add_fish(_vic_last_fish, "victory_x2_mock")
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("fish_collect")
	)
	_cozy_popups.pause_resume_requested.connect(func() -> void:
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
	)
	_cozy_popups.pause_replay_requested.connect(func() -> void:
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
		restart_level_requested.emit()
	)
	_cozy_popups.pause_map_requested.connect(func() -> void:
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
		return_to_map_requested.emit()
		show_world_map()
	)
	_cozy_popups.pause_home_requested.connect(func() -> void:
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
		return_to_map_requested.emit()
	)
	_cozy_popups.settings_dev_requested.connect(func() -> void:
		if dev_inspector:
			dev_inspector.open_drawer()
	)
	add_child(_cozy_popups)
	_cozy_popups.pause_overlay.visibility_changed.connect(_sync_gameplay_pause)

	_gameplay_hud.pause_requested.connect(open_pause_popup)
	_gameplay_hud.hint_requested.connect(booster_hint_requested.emit)
	_gameplay_hud.wand_requested.connect(booster_wand_requested.emit)
	_gameplay_hud.catnip_requested.connect(booster_catnip_requested.emit)
	_build_banner_reserve()
	_build_pause_popup()
	_build_victory_popup()
	_build_fail_popup()


func _enter_game_from_splash() -> void:
	if not _splash_screen.visible:
		return
	_splash_screen.visible = false
	if has_node("/root/SaveManager") and not SaveManager.is_ftue_completed():
		play_level_requested.emit(1)
	else:
		show_home()


func _run_splash_sequence() -> void:
	_current_screen = "splash"
	_splash_screen.visible = true
	if _hub_overlay != null:
		_hub_overlay.visible = false
	_gameplay_hud.visible = false
	_placeholder_tab_screen.visible = false

	var bar_tw := create_tween()
	bar_tw.tween_property(_splash_bar, "value", 100.0, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	bar_tw.tween_callback(func() -> void:
		if _splash_play_btn:
			_splash_bar.hide()
			_splash_play_btn.show()
		# Auto-enter smoothly after short beat if player hasn't clicked yet
		var auto_tw := create_tween()
		auto_tw.tween_interval(0.35)
		auto_tw.tween_callback(_enter_game_from_splash)
	)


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


func _build_pause_popup() -> void:
	_pause_popup = _create_modal_shell("TẠM DỪNG & CÀI ĐẶT", Color("#FBE0AF"))
	var vbox: VBoxContainer = _pause_popup.get_meta("content_vbox")

	var resume_btn := Button.new()
	resume_btn.text = "Tiếp tục"
	CozyUITheme.apply_25d_button(resume_btn, "primary", 48.0)
	resume_btn.pressed.connect(func() -> void:
		_pause_popup.visible = false
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
			SoundManager.play_ui("ui_click")
	)
	vbox.add_child(resume_btn)

	var restart_btn := Button.new()
	restart_btn.text = "Chơi lại"
	CozyUITheme.apply_25d_button(restart_btn, "secondary", 46.0)
	restart_btn.pressed.connect(func() -> void:
		_pause_popup.visible = false
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
		restart_level_requested.emit()
	)
	vbox.add_child(restart_btn)

	var map_btn := Button.new()
	map_btn.text = "Bản đồ"
	CozyUITheme.apply_25d_button(map_btn, "secondary", 46.0)
	map_btn.pressed.connect(func() -> void:
		_pause_popup.visible = false
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
		return_to_map_requested.emit()
	)
	vbox.add_child(map_btn)

	var toggles := [
		["bgm_enabled", "Nhạc nền (BGM)"],
		["sfx_enabled", "Âm thanh (SFX)"],
		["fx_enabled", "Hiệu ứng (FX)"],
		["telemetry_remote_enabled", "Telemetry Remote"],
	]
	for t in toggles:
		var cb := CheckButton.new()
		cb.text = t[1]
		var key: String = t[0]
		cb.button_pressed = bool(SaveManager.data.get(key, true)) if has_node("/root/SaveManager") else true
		cb.toggled.connect(func(on: bool) -> void:
			if has_node("/root/SaveManager"):
				SaveManager.set_setting(key, on)
		)
		vbox.add_child(cb)

	var lang_btn := Button.new()
	lang_btn.text = "Ngôn ngữ: VI / EN"
	CozyUITheme.apply_25d_button(lang_btn, "secondary", 42.0)
	lang_btn.pressed.connect(func() -> void:
		if has_node("/root/SaveManager"):
			var next_loc := "en" if SaveManager.get_locale() == "vi" else "vi"
			SaveManager.set_setting("locale", next_loc)
			lang_btn.text = "Ngôn ngữ: " + next_loc.to_upper()
	)
	vbox.add_child(lang_btn)

	var dev_btn := Button.new()
	dev_btn.text = "DEV / AI INFO"
	CozyUITheme.apply_25d_button(dev_btn, "secondary", 42.0)
	dev_btn.pressed.connect(func() -> void:
		_pause_popup.visible = false
		if dev_inspector:
			dev_inspector.open_drawer()
	)
	vbox.add_child(dev_btn)


func _build_victory_popup() -> void:
	_victory_popup = _create_modal_shell("CHIẾN THẮNG!", Color("#FBE0AF"))
	var vbox: VBoxContainer = _victory_popup.get_meta("content_vbox")

	_vic_title = Label.new()
	_vic_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vic_title.add_theme_font_size_override("font_size", 21)
	_vic_title.add_theme_color_override("font_color", Color("#5C403B"))
	vbox.add_child(_vic_title)

	_vic_stars_view = _CozyStarsView.new()
	_vic_stars_view.custom_minimum_size = Vector2(240, 82)
	vbox.add_child(_vic_stars_view)

	var reward_pill := PanelContainer.new()
	reward_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color("#FFF0D4")
	rsb.border_color = Color("#D69E4E")
	rsb.set_border_width_all(2)
	rsb.border_width_bottom = 4
	rsb.set_corner_radius_all(16)
	rsb.content_margin_left = 18
	rsb.content_margin_right = 18
	rsb.content_margin_top = 6
	rsb.content_margin_bottom = 7
	reward_pill.add_theme_stylebox_override("panel", rsb)
	vbox.add_child(reward_pill)

	_vic_fish_lbl = Label.new()
	_vic_fish_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vic_fish_lbl.add_theme_font_size_override("font_size", 18)
	_vic_fish_lbl.add_theme_color_override("font_color", Color("#8C5319"))
	reward_pill.add_child(_vic_fish_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	vbox.add_child(spacer)

	_vic_x2_btn = Button.new()
	_vic_x2_btn.text = "x2 Cá"
	CozyUITheme.apply_25d_button(_vic_x2_btn, "reward", 50.0)
	_vic_x2_btn.pressed.connect(_on_victory_x2_pressed)
	vbox.add_child(_vic_x2_btn)

	_vic_next_btn = Button.new()
	_vic_next_btn.text = "Màn tiếp theo"
	CozyUITheme.apply_25d_button(_vic_next_btn, "primary", 52.0)
	_vic_next_btn.pressed.connect(func() -> void:
		_victory_popup.visible = false
		var next_id := LevelData.get_next_level_id(_vic_last_level)
		if next_id > 0:
			play_level_requested.emit(next_id)
		else:
			return_to_map_requested.emit()
			show_world_map()
	)
	vbox.add_child(_vic_next_btn)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	vbox.add_child(sub_row)

	var replay_btn := Button.new()
	replay_btn.text = "Chơi lại"
	replay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.apply_25d_button(replay_btn, "secondary", 46.0)
	replay_btn.pressed.connect(func() -> void:
		_victory_popup.visible = false
		restart_level_requested.emit()
	)
	sub_row.add_child(replay_btn)

	var home_btn := Button.new()
	home_btn.text = "Bản đồ"
	home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.apply_25d_button(home_btn, "secondary", 46.0)
	home_btn.pressed.connect(func() -> void:
		_victory_popup.visible = false
		return_to_map_requested.emit()
	)
	sub_row.add_child(home_btn)


func _build_fail_popup() -> void:
	_fail_popup = _create_modal_shell("THỬ LẠI NHÉ!", Color("#FAD4D8"))
	var vbox: VBoxContainer = _fail_popup.get_meta("content_vbox")

	_fail_reason_lbl = Label.new()
	_fail_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fail_reason_lbl.add_theme_font_size_override("font_size", 16)
	_fail_reason_lbl.add_theme_color_override("font_color", Color("#A63244"))
	vbox.add_child(_fail_reason_lbl)

	var revive_btn := Button.new()
	revive_btn.text = "Hồi sinh (+30s / +5 Lượt)"
	CozyUITheme.apply_25d_button(revive_btn, "reward", 50.0)
	revive_btn.pressed.connect(func() -> void:
		_fail_popup.visible = false
		revive_hard_requested.emit()
	)
	vbox.add_child(revive_btn)

	var retry_btn := Button.new()
	retry_btn.text = "Chơi lại"
	CozyUITheme.apply_25d_button(retry_btn, "primary", 48.0)
	retry_btn.pressed.connect(func() -> void:
		_fail_popup.visible = false
		restart_level_requested.emit()
	)
	vbox.add_child(retry_btn)

	var map_btn := Button.new()
	map_btn.text = "Bản đồ"
	CozyUITheme.apply_25d_button(map_btn, "secondary", 46.0)
	map_btn.pressed.connect(func() -> void:
		_fail_popup.visible = false
		return_to_map_requested.emit()
	)
	vbox.add_child(map_btn)


func _create_modal_shell(header_text: String, ribbon_col: Color = Color("#FBE0AF")) -> Control:
	var overlay := ColorRect.new()
	overlay.name = "ModalOverlay"
	overlay.theme = CozyUITheme.get_theme()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color("#3C2C4A", 0.42)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_popup_layer.add_child(overlay)

	var card := PanelContainer.new()
	card.name = "ModalCard"
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.custom_minimum_size = Vector2(360, 0)
	card.add_theme_stylebox_override("panel", CozyUITheme.make_popup_card_style())
	overlay.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var header_ribbon := PanelContainer.new()
	header_ribbon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_ribbon.add_theme_stylebox_override("panel", CozyUITheme.make_header_ribbon_style(ribbon_col))
	vbox.add_child(header_ribbon)

	var title := Label.new()
	title.text = header_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("#5C403B"))
	title.add_theme_color_override("font_outline_color", Color("#FFF8F0"))
	title.add_theme_constant_override("outline_size", 3)
	header_ribbon.add_child(title)

	overlay.set_meta("card", card)
	overlay.set_meta("content_vbox", vbox)
	return overlay


func _relayout_popups() -> void:
	if get_viewport() == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var card_w := clampf(vp.x * 0.82, 320.0, 420.0)
	for ov in [_pause_popup, _victory_popup, _fail_popup]:
		if ov == null:
			continue
		var card: PanelContainer = ov.get_meta("card", null)
		if card != null:
			card.custom_minimum_size.x = card_w
			card.reset_size()
			card.position = (vp - card.size) * 0.5
			card.pivot_offset = card.size * 0.5


func _open_modal(overlay: Control, animate: bool = true) -> void:
	if overlay == null:
		return
	overlay.visible = true
	_relayout_popups()
	var card: PanelContainer = overlay.get_meta("card", null)
	if card != null:
		if animate:
			card.scale = Vector2(0.85, 0.85)
			card.modulate = Color(1, 1, 1, 0.0)
			var tw := create_tween().set_parallel(true)
			tw.tween_property(card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "modulate:a", 1.0, 0.16)
		else:
			card.scale = Vector2.ONE
			card.modulate = Color.WHITE


# --- Screen transitions & updates ---

func show_home() -> void:
	_current_screen = "home"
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
	_pause_popup.visible = false
	_victory_popup.visible = false
	_fail_popup.visible = false
	if _cozy_popups != null:
		_cozy_popups.hide_all()
	_refresh_home_and_hud()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "home"})


func show_world_map() -> void:
	_current_screen = "map"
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
	_pause_popup.visible = false
	_victory_popup.visible = false
	_fail_popup.visible = false
	if _cozy_popups != null:
		_cozy_popups.hide_all()
	_gameplay_hud.begin_level(level_id)
	_refresh_home_and_hud()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "gameplay", "level_id": level_id})


func _on_tab_pressed(tab_key: String, tab_label: String) -> void:
	if has_node("/root/SoundManager"):
		SoundManager.play_ui("ui_tab")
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
	# Resume on every exit (including replay and map), but never undo another pause.
	if _cozy_popups.pause_overlay.is_visible_in_tree():
		if _current_screen == "gameplay" and not get_tree().paused:
			_paused_by_overlay = true
			get_tree().paused = true
	elif _paused_by_overlay:
		get_tree().paused = false
		_paused_by_overlay = false


func open_pause_popup() -> void:
	if _cozy_popups != null:
		_cozy_popups.show_pause(true)
	else:
		_open_modal(_pause_popup, true)
	if has_node("/root/SoundManager"):
		SoundManager.set_ducked(true)
		SoundManager.play_ui("ui_popup_open")


func open_settings_popup() -> void:
	if _cozy_popups != null:
		_cozy_popups.show_settings(true)
	if has_node("/root/SoundManager"):
		SoundManager.play_ui("ui_popup_open")


func open_daily_login_popup() -> void:
	if _cozy_popups != null:
		_cozy_popups.show_daily_login(true)
	if has_node("/root/SoundManager"):
		SoundManager.play_ui("ui_popup_open")


func update_gameplay_hud(state: Dictionary) -> void:
	_gameplay_hud.update_state(state)
	if bg_controller != null:
		bg_controller.set_lamp_visible(not _gameplay_hud.has_countdown())


func set_banner_reserve_visible(enabled: bool) -> void:
	if _banner_reserve:
		_banner_reserve.visible = enabled


func show_victory(result: Dictionary, instant: bool = false) -> void:
	_vic_last_level = int(result.get("level_id", 1))
	var stars := int(result.get("stars", 3))
	_vic_last_fish = int(result.get("fish_reward", 65))
	_vic_x2_claimed = false
	if _cozy_popups != null:
		_cozy_popups.show_victory(result, not instant)
		if victory_particles and not instant:
			victory_particles.position = get_viewport().get_visible_rect().size * Vector2(0.5, 0.35)
			victory_particles.restart()
			victory_particles.emitting = true
		return

	_vic_title.text = "Hoàn thành LVL %d!" % _vic_last_level
	_vic_fish_lbl.text = "+%d Cá" % _vic_last_fish
	_vic_x2_btn.disabled = false
	_vic_x2_btn.text = "x2 Cá"
	var next_id := LevelData.get_next_level_id(_vic_last_level)
	_vic_next_btn.text = "Màn tiếp theo (LVL %d)" % next_id if next_id > 0 else "Hoàn tất! Về bản đồ"
	if _vic_stars_view != null:
		_vic_stars_view.set_stars(stars if instant else 0)
	_open_modal(_victory_popup, not instant)

	if victory_particles and not instant:
		victory_particles.position = get_viewport().get_visible_rect().size * Vector2(0.5, 0.35)
		victory_particles.restart()
		victory_particles.emitting = true

	if instant:
		return

	# Star pop sequence with rising pitch 1.0 / 1.12 / 1.25
	var pitches := [1.0, 1.12, 1.25]
	var tw := create_tween()
	for i in range(stars):
		var star_count := i + 1
		var p: float = pitches[mini(i, 2)]
		tw.tween_interval(0.24)
		tw.tween_callback(func() -> void:
			if _vic_stars_view != null:
				_vic_stars_view.set_stars(star_count)
			if has_node("/root/SoundManager"):
				SoundManager.play_sfx("star_pop", p)
		)


func _on_victory_x2_pressed() -> void:
	if _vic_x2_claimed:
		return
	_vic_x2_claimed = true
	_vic_x2_btn.disabled = true
	_vic_x2_btn.text = "Đang nhận thưởng..."
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(func() -> void:
		if has_node("/root/SaveManager"):
			SaveManager.add_fish(_vic_last_fish, "victory_x2_mock")
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("fish_collect")
		_vic_fish_lbl.text = "+%d Cá (x2!)" % (_vic_last_fish * 2)
		_vic_x2_btn.text = "Đã nhận x2 Cá!"
	)


func show_fail(reason: String) -> void:
	if reason == "time_up":
		_fail_reason_lbl.text = "Hết giờ rồi!"
	else:
		_fail_reason_lbl.text = "Hết lượt xoay/đặt rồi!"
	_open_modal(_fail_popup, true)


func _refresh_home_and_hud() -> void:
	if _hub_overlay != null:
		_hub_overlay.refresh_currencies()
	_gameplay_hud.refresh_inventory()


class _CozyStarsView extends Control:
	var earned_stars: int = 3

	func set_stars(n: int) -> void:
		earned_stars = clampi(n, 0, 3)
		queue_redraw()

	func _star_poly(center: Vector2, outer_r: float, inner_r: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in range(10):
			var a := -PI * 0.5 + float(i) * PI / 5.0
			var r := outer_r if (i % 2 == 0) else inner_r
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		return pts

	func _draw_25d_star(center: Vector2, r: float, filled: bool) -> void:
		var inner := r * 0.48
		# Soft plum drop shadow
		var sh_pts := _star_poly(center + Vector2(0.0, 5.0), r + 3.0, inner + 1.5)
		draw_colored_polygon(sh_pts, Color("#4E3961", 0.28))
		# Thick warm brown-plum 2.5D border
		var rim_pts := _star_poly(center + Vector2(0.0, 2.0), r + 3.6, inner + 2.0)
		draw_colored_polygon(rim_pts, Color("#7A564D"))
		var out_pts := _star_poly(center, r + 3.2, inner + 1.8)
		draw_colored_polygon(out_pts, Color("#7A564D"))
		# Main star fill
		var fill_col := Color("#FFC845") if filled else Color("#E3D7C8")
		var main_pts := _star_poly(center, r, inner)
		draw_colored_polygon(main_pts, fill_col)
		if filled:
			# Upper warm highlight facet for juicy 2.5D toy-pop sheen
			var hi_pts := _star_poly(center + Vector2(-1.2, -2.0), r * 0.64, inner * 0.58)
			draw_colored_polygon(hi_pts, Color("#FFE89E", 0.65))
			draw_circle(center + Vector2(-r * 0.22, -r * 0.28), r * 0.12, Color(1.0, 0.99, 0.92, 0.85))

	func _draw() -> void:
		var cx := size.x * 0.5
		var cy := size.y * 0.56
		var spread := 70.0
		_draw_25d_star(Vector2(cx - spread, cy + 4.0), 27.0, earned_stars >= 1)
		_draw_25d_star(Vector2(cx + spread, cy + 4.0), 27.0, earned_stars >= 3)
		# Center star elevated and 1.16x larger
		_draw_25d_star(Vector2(cx, cy - 8.0), 31.5, earned_stars >= 2)
