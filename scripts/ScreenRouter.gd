extends Control
class_name ScreenRouter

signal play_level_requested(level_id: int)
signal restart_level_requested
signal return_to_map_requested
signal revive_hard_requested
signal booster_hint_requested
signal booster_wand_requested
signal booster_catnip_requested

const SILHOUETTE_SHADOW_SHADER := preload("res://shaders/cat_silhouette_shadow.gdshader")

var dev_inspector: DevInspector = null
var victory_particles: CPUParticles2D = null
var bg_controller: BackgroundController = null

var _safe_root: Control = null
var _popup_layer: CanvasLayer = null
var _hub_overlay: HubOverlay = null
var _world_map: WorldMapPage = null
var _cozy_popups: CozyPopups = null
var _splash_screen: Control = null
var _home_screen: Control = null
var _gameplay_hud: Control = null
var _placeholder_tab_screen: Control = null
var _bottom_tab_bar: PanelContainer = null
var _banner_reserve: PanelContainer = null

var _pause_popup: Control = null
var _victory_popup: Control = null
var _fail_popup: Control = null

# Dynamic labels / buttons
var _splash_bar: ProgressBar = null
var _splash_cat: Label = null
var _splash_keyart_frame: PanelContainer = null
var _splash_play_btn: Button = null
var _splash_time: float = 0.0
var _home_fish_lbl: Label = null
var _home_stars_lbl: Label = null
var _home_scroll_vbox: VBoxContainer = null
var _home_play_btn: Button = null

var _hud_lvl_lbl: Label = null
var _hud_timer_pill: PanelContainer = null
var _hud_clock_icon: _CozyClockIcon = null
var _hud_timer_lbl: Label = null
var _hud_timer_urgent: bool = false
var _hud_moves_pill: PanelContainer = null
var _hud_moves_lbl: Label = null
var _hud_pause_shadow: TextureRect = null
var _hud_pause_btn: TextureButton = null
var _hud_plaque_shadow: TextureRect = null
var _hud_plaque: TextureRect = null
var _hud_sprout_pot: TextureRect = null
var _hud_sprout_shadow: TextureRect = null
var _hud_hint_glow: TextureRect = null
var _hud_hint_btn: Button = null
var _hud_wand_btn: Button = null
var _hud_catnip_btn: Button = null
var _hud_hint_count_lbl: Label = null
var _hud_wand_count_lbl: Label = null
var _hud_catnip_count_lbl: Label = null
var _hud_booster_slots: Array[Dictionary] = []
var _hud_catnip_tip: PanelContainer = null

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
var _chest_halos: Array[Control] = []


func _ready() -> void:
	theme = CozyUITheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_all_ui()
	get_viewport().size_changed.connect(_update_safe_column)
	_update_safe_column()
	if has_node("/root/SaveManager"):
		SaveManager.save_changed.connect(_refresh_home_and_hud)
		SaveManager.settings_changed.connect(_refresh_home_and_hud)
	_run_splash_sequence()


func _process(delta: float) -> void:
	_splash_time += delta
	if _splash_keyart_frame != null and _splash_screen != null and _splash_screen.visible:
		_splash_keyart_frame.pivot_offset = _splash_keyart_frame.size * 0.5
		var s := 1.0 + sin(_splash_time * 1.8) * 0.014
		_splash_keyart_frame.scale = Vector2(s, s)
	for h in _chest_halos:
		if is_instance_valid(h) and h.visible:
			h.rotation += delta * 1.4
	if _hud_hint_glow != null and _gameplay_hud != null and _gameplay_hud.visible:
		var pulse := 0.50 + 0.24 * sin(_splash_time * 2.4)
		_hud_hint_glow.modulate = Color(1.0, 0.90, 0.56, pulse)
	if _hud_timer_pill != null and _hud_timer_pill.visible:
		if _hud_timer_urgent:
			_hud_timer_pill.pivot_offset = _hud_timer_pill.size * 0.5
			var s_urg := 1.0 + 0.06 * maxf(0.0, sin(_splash_time * TAU))
			_hud_timer_pill.scale = Vector2(s_urg, s_urg)
		else:
			_hud_timer_pill.scale = Vector2.ONE


func _update_safe_column() -> void:
	if _safe_root == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var col_w := minf(vp.x, vp.y * 0.62)
	col_w = maxf(col_w, minf(vp.x, 540.0))
	var col_x := (vp.x - col_w) * 0.5
	_safe_root.position = Vector2(col_x, 0.0)
	_safe_root.size = Vector2(col_w, vp.y)
	_layout_gameplay_shelf_hud()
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

	_build_splash()
	_build_home()
	_build_placeholder_tab()
	_hub_overlay = HubOverlay.new()
	_hub_overlay.name = "HubOverlay"
	_hub_overlay.visible = false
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
	add_child(_hub_overlay)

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
	_cozy_popups.victory_next_requested.connect(func(next_lv: int) -> void:
		if next_lv <= 10:
			play_level_requested.emit(next_lv)
		else:
			show_world_map()
	)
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

	_build_gameplay_hud()
	_build_bottom_tab_bar()
	_build_banner_reserve()
	_build_pause_popup()
	_build_victory_popup()
	_build_fail_popup()


func _build_splash() -> void:
	_splash_screen = ColorRect.new()
	_splash_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_splash_screen.color = Color("#EDE2FF")
	add_child(_splash_screen)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_splash_screen.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	center.add_child(vbox)

	_splash_cat = Label.new()
	_splash_cat.text = "=^.^="
	_splash_cat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_splash_cat.add_theme_font_size_override("font_size", 56)
	_splash_cat.add_theme_color_override("font_color", Color("#4B3475"))

	var keyart_path := "res://assets/ui/keyart_splash.webp"
	if ResourceLoader.exists(keyart_path):
		var ka_tex := load(keyart_path)
		if ka_tex is Texture2D:
			_splash_keyart_frame = PanelContainer.new()
			_splash_keyart_frame.add_theme_stylebox_override("panel", _make_card_style(Color("#FFFDF8"), Color("#6F53A8"), 24, 3))
			var ka_rect := TextureRect.new()
			ka_rect.texture = ka_tex
			ka_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ka_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ka_rect.custom_minimum_size = Vector2(380, 214)
			_splash_keyart_frame.add_child(ka_rect)
			vbox.add_child(_splash_keyart_frame)
			_splash_cat.visible = false
	vbox.add_child(_splash_cat)

	var title := Label.new()
	title.text = "CAT PUZZLE WEB"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#3D2C5E"))
	vbox.add_child(title)

	_splash_bar = ProgressBar.new()
	_splash_bar.custom_minimum_size = Vector2(280, 22)
	_splash_bar.max_value = 100.0
	_splash_bar.value = 0.0
	vbox.add_child(_splash_bar)

	_splash_play_btn = Button.new()
	_splash_play_btn.text = "CHOI NGAY / PLAY"
	_splash_play_btn.custom_minimum_size = Vector2(240, 54)
	_splash_play_btn.add_theme_font_size_override("font_size", 20)
	_apply_toy_button(_splash_play_btn, Color("#FF6B9D"), Color("#7A2346"), Color.WHITE, 22)
	_splash_play_btn.visible = false
	_splash_play_btn.pressed.connect(_enter_game_from_splash)
	vbox.add_child(_splash_play_btn)

	var tip := Label.new()
	tip.text = "Meo: Cham meo de xoay, keo tha de xep kin tham!"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 14)
	tip.add_theme_color_override("font_color", Color("#5C4A82"))
	vbox.add_child(tip)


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
	_home_screen.visible = false
	if _hub_overlay != null:
		_hub_overlay.visible = false
	_gameplay_hud.visible = false
	_placeholder_tab_screen.visible = false
	_bottom_tab_bar.visible = false

	var bar_tw := create_tween()
	bar_tw.tween_property(_splash_bar, "value", 100.0, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	bar_tw.tween_callback(func() -> void:
		if _splash_play_btn:
			_splash_play_btn.visible = true
		# Auto-enter smoothly after short beat if player hasn't clicked yet
		var auto_tw := create_tween()
		auto_tw.tween_interval(0.35)
		auto_tw.tween_callback(_enter_game_from_splash)
	)


func _build_home() -> void:
	_home_screen = VBoxContainer.new()
	_home_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_screen.add_theme_constant_override("separation", 10)
	_safe_root.add_child(_home_screen)

	# Top bar
	var top_pad := MarginContainer.new()
	top_pad.add_theme_constant_override("margin_left", 16)
	top_pad.add_theme_constant_override("margin_right", 16)
	top_pad.add_theme_constant_override("margin_top", 16)
	_home_screen.add_child(top_pad)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	top_pad.add_child(top_bar)

	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _make_card_style(Color("#FFFDF8"), Color("#6F53A8"), 14, 2))
	badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(badge)

	var b_hbox := HBoxContainer.new()
	b_hbox.add_theme_constant_override("separation", 14)
	badge.add_child(b_hbox)

	_home_fish_lbl = Label.new()
	_home_fish_lbl.add_theme_color_override("font_color", Color("#3D2C5E"))
	_home_fish_lbl.add_theme_font_size_override("font_size", 16)
	b_hbox.add_child(_home_fish_lbl)

	_home_stars_lbl = Label.new()
	_home_stars_lbl.add_theme_color_override("font_color", Color("#D97706"))
	_home_stars_lbl.add_theme_font_size_override("font_size", 16)
	b_hbox.add_child(_home_stars_lbl)

	var gear_btn := Button.new()
	gear_btn.text = "SET"
	gear_btn.custom_minimum_size = Vector2(64, 48)
	_apply_toy_button(gear_btn, Color("#7B66C5"), Color("#3D2C5E"), Color.WHITE, 16)
	gear_btn.pressed.connect(open_pause_popup)
	top_bar.add_child(gear_btn)

	# World Map vertical scroll
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_home_screen.add_child(scroll)

	var s_margin := MarginContainer.new()
	s_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_margin.add_theme_constant_override("margin_left", 18)
	s_margin.add_theme_constant_override("margin_right", 18)
	s_margin.add_theme_constant_override("margin_bottom", 120)
	scroll.add_child(s_margin)

	_home_scroll_vbox = VBoxContainer.new()
	_home_scroll_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_home_scroll_vbox.add_theme_constant_override("separation", 14)
	s_margin.add_child(_home_scroll_vbox)

	# Big PLAY button above bottom tabs
	var play_wrap := MarginContainer.new()
	play_wrap.add_theme_constant_override("margin_left", 24)
	play_wrap.add_theme_constant_override("margin_right", 24)
	play_wrap.add_theme_constant_override("margin_bottom", 86)
	_home_screen.add_child(play_wrap)

	_home_play_btn = Button.new()
	_home_play_btn.custom_minimum_size = Vector2(0, 62)
	_home_play_btn.add_theme_font_size_override("font_size", 22)
	_apply_toy_button(_home_play_btn, Color("#FF6B9D"), Color("#7A2346"), Color.WHITE, 22)
	_home_play_btn.pressed.connect(func() -> void:
		if has_node("/root/SoundManager"):
			SoundManager.play_ui("ui_click")
		var next_id := int(SaveManager.data.get("highest_unlocked", 1)) if has_node("/root/SaveManager") else 1
		play_level_requested.emit(clampi(next_id, 1, 10))
	)
	play_wrap.add_child(_home_play_btn)


func _rebuild_world_map_nodes() -> void:
	if _home_scroll_vbox == null or not has_node("/root/LevelData"):
		return
	for ch in _home_scroll_vbox.get_children():
		ch.queue_free()
	_chest_halos.clear()

	# Hero Key Art banner at top of World Map scroll (never covers PLAY button)
	var ka_path := "res://assets/ui/keyart_splash.webp"
	if ResourceLoader.exists(ka_path):
		var ka_tex := load(ka_path)
		if ka_tex is Texture2D:
			var hero_card := PanelContainer.new()
			hero_card.add_theme_stylebox_override("panel", _make_card_style(Color("#FFFDF8"), Color("#6F53A8"), 20, 3))
			var hero_rect := TextureRect.new()
			hero_rect.texture = ka_tex
			hero_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			hero_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			hero_rect.custom_minimum_size = Vector2(0, 176)
			hero_card.add_child(hero_rect)
			_home_scroll_vbox.add_child(hero_card)

	for biome in LevelData.get_all_biomes():
		var map_id := int(biome.get("id", 1))
		var card := PanelContainer.new()
		var bg := Color(str(biome.get("mat_fill", "#FFFDF8")))
		var border := Color(str(biome.get("mat_border", "#6F53A8")))
		card.add_theme_stylebox_override("panel", _make_card_style(bg, border, 18, 3))
		_home_scroll_vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 10)
		card.add_child(cv)

		var hdr := HBoxContainer.new()
		cv.add_child(hdr)

		var mtitle := Label.new()
		var bname := SaveManager.tr_text(str(biome.get("name_vi", "")), str(biome.get("name_en", ""))) if has_node("/root/SaveManager") else str(biome.get("name_vi", ""))
		mtitle.text = "Map %d • %s" % [map_id, bname]
		mtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mtitle.add_theme_font_size_override("font_size", 16)
		var is_dark := map_id >= 4
		mtitle.add_theme_color_override("font_color", Color.WHITE if is_dark else Color("#3D2C5E"))
		hdr.add_child(mtitle)

		# Milestone chest with rotating halo
		var chest_holder := Control.new()
		chest_holder.custom_minimum_size = Vector2(36, 36)
		hdr.add_child(chest_holder)

		var halo := ColorRect.new()
		halo.size = Vector2(28, 28)
		halo.position = Vector2(4, 4)
		halo.pivot_offset = Vector2(14, 14)
		halo.color = Color(1.0, 0.85, 0.30, 0.55)
		chest_holder.add_child(halo)
		_chest_halos.append(halo)

		var chest_lbl := Label.new()
		chest_lbl.text = "GIFT"
		chest_lbl.add_theme_font_size_override("font_size", 10)
		chest_lbl.add_theme_color_override("font_color", Color("#5A3418"))
		chest_lbl.position = Vector2(4, 10)
		chest_holder.add_child(chest_lbl)

		# Level nodes for this map (2 levels per map)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		cv.add_child(row)

		for lv in LevelData.get_all_levels():
			if int(lv.get("map_id", 0)) != map_id:
				continue
			var lv_id := int(lv.get("id", 1))
			var unlocked := SaveManager.is_level_unlocked(lv_id) if has_node("/root/SaveManager") else (lv_id == 1)
			var stars := SaveManager.get_stars(lv_id) if has_node("/root/SaveManager") else 0
			var hard_tag := " [HARD]" if str(lv.get("difficulty", "normal")) == "hard" else ""
			var star_str := "*".repeat(stars) + "-".repeat(3 - stars)

			var btn := Button.new()
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 62)
			btn.disabled = not unlocked
			btn.text = "LVL %d%s\n%s" % [lv_id, hard_tag, star_str if unlocked else "LOCK"]
			_apply_toy_button(btn, Color("#56B887") if unlocked else Color("#9E98B3"), Color("#2E5E48"), Color.WHITE, 18)
			btn.pressed.connect(func() -> void:
				if has_node("/root/SoundManager"):
					SoundManager.play_ui("ui_click")
				play_level_requested.emit(lv_id)
			)
			row.add_child(btn)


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


func _make_oval_shadow_tex(sz: int = 64) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.45),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = sz
	gtex.height = sz
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.5, 0.0)
	return gtex


func _make_transparent_btn_style() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()


func _make_silhouette_shadow_mat(alpha: float = 0.28) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SILHOUETTE_SHADOW_SHADER
	mat.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
	mat.set_shader_parameter("feather_px", 2.4)
	mat.set_shader_parameter("shadow_color", Color("#5A426E"))
	mat.set_shader_parameter("shadow_alpha", alpha)
	return mat


func _make_badge_circle_style() -> StyleBoxFlat:
	return CozyUITheme.make_badge_25d_style()


func _bounce_control(ctrl: Control) -> void:
	if ctrl == null:
		return
	ctrl.pivot_offset = ctrl.size * 0.5
	var tw := create_tween()
	tw.tween_property(ctrl, "scale", Vector2(0.90, 0.90), 0.06)
	tw.tween_property(ctrl, "scale", Vector2(1.06, 1.06), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "scale", Vector2.ONE, 0.08)


func _build_gameplay_hud() -> void:
	_gameplay_hud = Control.new()
	_gameplay_hud.name = "GameplayShelfHUD"
	_gameplay_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameplay_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.visible = false
	add_child(_gameplay_hud)

	var shadow_tex := _make_oval_shadow_tex(64)
	var tag_tex: Texture2D = load("res://assets/ui/shelf/tag_shelf_blank.webp") as Texture2D if ResourceLoader.exists("res://assets/ui/shelf/tag_shelf_blank.webp") else null

	# 1. Pause round wooden/plum button (top-left) + 2.5D silhouette shadow & press sink
	var pause_tex: Texture2D = load("res://assets/ui/shelf/btn_pause_round.webp") as Texture2D if ResourceLoader.exists("res://assets/ui/shelf/btn_pause_round.webp") else null
	_hud_pause_shadow = TextureRect.new()
	_hud_pause_shadow.name = "BtnPauseShadow"
	_hud_pause_shadow.texture = pause_tex
	_hud_pause_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_pause_shadow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hud_pause_shadow.material = _make_silhouette_shadow_mat(0.26)
	_hud_pause_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.add_child(_hud_pause_shadow)

	_hud_pause_btn = TextureButton.new()
	_hud_pause_btn.name = "BtnPauseRound"
	_hud_pause_btn.ignore_texture_size = true
	_hud_pause_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_hud_pause_btn.texture_normal = pause_tex
	_hud_pause_btn.button_down.connect(func() -> void:
		_hud_pause_btn.pivot_offset = _hud_pause_btn.size * 0.5
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_hud_pause_btn, "scale", Vector2(0.92, 0.92), 0.06)
		tw.tween_property(_hud_pause_btn, "position:y", _hud_pause_btn.get_meta("base_y", 16.0) + 2.0, 0.06)
	)
	_hud_pause_btn.button_up.connect(func() -> void:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_hud_pause_btn, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_hud_pause_btn, "position:y", _hud_pause_btn.get_meta("base_y", 16.0), 0.09)
	)
	_hud_pause_btn.pressed.connect(open_pause_popup)
	_gameplay_hud.add_child(_hud_pause_btn)

	# 2. Cat-ear wooden Level Plaque (top-center) + 2.5D plum silhouette shadow
	var plaque_tex: Texture2D = load("res://assets/ui/shelf/plaque_lvl_cat_ear.webp") as Texture2D if ResourceLoader.exists("res://assets/ui/shelf/plaque_lvl_cat_ear.webp") else null
	_hud_plaque_shadow = TextureRect.new()
	_hud_plaque_shadow.name = "PlaqueLvlShadow"
	_hud_plaque_shadow.texture = plaque_tex
	_hud_plaque_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_plaque_shadow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hud_plaque_shadow.material = _make_silhouette_shadow_mat(0.28)
	_hud_plaque_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.add_child(_hud_plaque_shadow)

	_hud_plaque = TextureRect.new()
	_hud_plaque.name = "PlaqueLvlCatEar"
	_hud_plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_plaque.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hud_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_plaque.texture = plaque_tex
	_gameplay_hud.add_child(_hud_plaque)

	_hud_lvl_lbl = Label.new()
	_hud_lvl_lbl.text = "LVL 1"
	_hud_lvl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_lvl_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_lvl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_lvl_lbl.add_theme_font_size_override("font_size", 26)
	_hud_lvl_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	_hud_lvl_lbl.add_theme_color_override("font_outline_color", Color("#FFF6E6"))
	_hud_lvl_lbl.add_theme_constant_override("outline_size", 3)
	_hud_plaque.add_child(_hud_lvl_lbl)

	# 2b. 2.5D TimerPill (top row, completely clear of WAND & lamp_pendant!)
	_hud_timer_pill = PanelContainer.new()
	_hud_timer_pill.name = "TimerPill"
	_hud_timer_pill.z_index = 10
	_hud_timer_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_timer_pill.add_theme_stylebox_override("panel", CozyUITheme.make_timer_pill_style(false))
	_hud_timer_pill.visible = false
	_gameplay_hud.add_child(_hud_timer_pill)

	var t_hbox := HBoxContainer.new()
	t_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	t_hbox.add_theme_constant_override("separation", 7)
	t_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_timer_pill.add_child(t_hbox)

	_hud_clock_icon = _CozyClockIcon.new()
	_hud_clock_icon.custom_minimum_size = Vector2(22, 22)
	_hud_clock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_hbox.add_child(_hud_clock_icon)

	_hud_timer_lbl = Label.new()
	_hud_timer_lbl.text = "02:00"
	_hud_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_timer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_timer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_timer_lbl.add_theme_font_size_override("font_size", 22)
	_hud_timer_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	t_hbox.add_child(_hud_timer_lbl)

	# 2c. Separate mini 2.5D MovesPill (only shown on Hard levels with move_limit > 0)
	_hud_moves_pill = PanelContainer.new()
	_hud_moves_pill.name = "MovesPill"
	_hud_moves_pill.z_index = 10
	_hud_moves_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_moves_pill.add_theme_stylebox_override("panel", CozyUITheme.make_timer_pill_style(false))
	_hud_moves_pill.visible = false
	_gameplay_hud.add_child(_hud_moves_pill)

	_hud_moves_lbl = Label.new()
	_hud_moves_lbl.text = "10 lượt"
	_hud_moves_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_moves_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_moves_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_moves_lbl.add_theme_font_size_override("font_size", 14)
	_hud_moves_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	_hud_moves_pill.add_child(_hud_moves_lbl)

	# 3. Three Booster Tools standing directly ON the wooden shelf (HINT, WAND, NIP)
	_hud_booster_slots.clear()
	var tool_defs: Array[Dictionary] = [
		{
			"key": "hint",
			"label": "HINT",
			"tex": "res://assets/ui/shelf/tool_hint_bulb.webp",
			"has_glow": true,
		},
		{
			"key": "wand",
			"label": "WAND",
			"tex": "res://assets/ui/shelf/tool_wand_cup.webp",
			"has_glow": false,
		},
		{
			"key": "catnip",
			"label": "NIP",
			"tex": "res://assets/ui/shelf/tool_nip_jar.webp",
			"has_glow": false,
		},
	]

	for td in tool_defs:
		var key: String = str(td["key"])
		var btn := Button.new()
		btn.name = "ShelfTool_" + key.capitalize()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		var empty_sb := _make_transparent_btn_style()
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", empty_sb)
		btn.add_theme_stylebox_override("pressed", empty_sb)
		btn.add_theme_stylebox_override("focus", empty_sb)
		_gameplay_hud.add_child(btn)

		var sh := TextureRect.new()
		sh.texture = shadow_tex
		sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sh.stretch_mode = TextureRect.STRETCH_SCALE
		sh.modulate = Color("#5C446B", 0.32)
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(sh)

		var glow: TextureRect = null
		if bool(td["has_glow"]):
			glow = TextureRect.new()
			glow.texture = shadow_tex
			glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			glow.stretch_mode = TextureRect.STRETCH_SCALE
			var gmat := CanvasItemMaterial.new()
			gmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			glow.material = gmat
			glow.modulate = Color(1.0, 0.90, 0.56, 0.62)
			glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(glow)
			_hud_hint_glow = glow

		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tpath: String = str(td["tex"])
		if ResourceLoader.exists(tpath):
			icon.texture = load(tpath) as Texture2D
		btn.add_child(icon)

		var badge_panel := PanelContainer.new()
		badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_panel.add_theme_stylebox_override("panel", _make_badge_circle_style())
		btn.add_child(badge_panel)

		var count_lbl := Label.new()
		count_lbl.text = "0"
		count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count_lbl.add_theme_font_size_override("font_size", 14)
		count_lbl.add_theme_color_override("font_color", Color("#5C403B"))
		badge_panel.add_child(count_lbl)

		var tag_sh := TextureRect.new()
		tag_sh.texture = tag_tex
		tag_sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tag_sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tag_sh.material = _make_silhouette_shadow_mat(0.28)
		tag_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tag_sh)

		var tag_rect := TextureRect.new()
		tag_rect.texture = tag_tex
		tag_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tag_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tag_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tag_rect)

		var tag_lbl := Label.new()
		tag_lbl.text = str(td["label"])
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_lbl.add_theme_font_size_override("font_size", 13)
		tag_lbl.add_theme_color_override("font_color", Color("#5C403B"))
		tag_rect.add_child(tag_lbl)

		btn.mouse_entered.connect(func() -> void:
			icon.modulate = Color(1.07, 1.07, 1.07, 1.0)
		)
		btn.mouse_exited.connect(func() -> void:
			icon.modulate = Color.WHITE
		)

		if key == "hint":
			_hud_hint_btn = btn
			_hud_hint_count_lbl = count_lbl
			btn.pressed.connect(func() -> void:
				_bounce_control(icon)
				booster_hint_requested.emit()
			)
		elif key == "wand":
			_hud_wand_btn = btn
			_hud_wand_count_lbl = count_lbl
			btn.pressed.connect(func() -> void:
				_bounce_control(icon)
				booster_wand_requested.emit()
			)
		else:
			_hud_catnip_btn = btn
			_hud_catnip_count_lbl = count_lbl
			btn.pressed.connect(func() -> void:
				_bounce_control(icon)
				booster_catnip_requested.emit()
			)

		_hud_booster_slots.append({
			"key": key,
			"btn": btn,
			"shadow": sh,
			"glow": glow,
			"icon": icon,
			"badge": badge_panel,
			"count_lbl": count_lbl,
			"tag_shadow": tag_sh,
			"tag": tag_rect,
			"tag_lbl": tag_lbl,
		})

	# 4. Sprout pot decor anchored INDEPENDENTLY to far-right shelf edge (non-interactive)
	_hud_sprout_shadow = TextureRect.new()
	_hud_sprout_shadow.texture = shadow_tex
	_hud_sprout_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_sprout_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_hud_sprout_shadow.modulate = Color("#5C446B", 0.32)
	_hud_sprout_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.add_child(_hud_sprout_shadow)

	_hud_sprout_pot = TextureRect.new()
	_hud_sprout_pot.name = "DecorSproutPot"
	_hud_sprout_pot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hud_sprout_pot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hud_sprout_pot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/ui/shelf/decor_sprout_pot.webp"):
		_hud_sprout_pot.texture = load("res://assets/ui/shelf/decor_sprout_pot.webp") as Texture2D
	_gameplay_hud.add_child(_hud_sprout_pot)

	# 5. Catnip targeting prompt pill (floating below shelf only when active)
	_hud_catnip_tip = PanelContainer.new()
	_hud_catnip_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_catnip_tip.add_theme_stylebox_override("panel", _make_card_style(Color("#FFFDF8"), Color("#28A76B"), 14, 2))
	_hud_catnip_tip.visible = false
	_gameplay_hud.add_child(_hud_catnip_tip)

	var tip_lbl := Label.new()
	tip_lbl.text = "Chạm 1 chú mèo trên thảm để rắc Catnip!"
	tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_lbl.add_theme_font_size_override("font_size", 13)
	tip_lbl.add_theme_color_override("font_color", Color("#167A4D"))
	_hud_catnip_tip.add_child(tip_lbl)

	call_deferred("_layout_gameplay_shelf_hud")


func _layout_gameplay_shelf_hud() -> void:
	if _gameplay_hud == null or get_viewport() == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return

	var sm := BackgroundController.compute_shelf_metrics(vp)
	var is_portrait: bool = bool(sm["is_portrait"])
	var ledge_top_y: float = float(sm["ledge_top_y"])
	var ledge_h: float = float(sm["ledge_h"])
	var ledge_stand_y: float = float(sm["ledge_stand_y"])
	var ledge_bottom_y: float = float(sm["ledge_bottom_y"])
	var hud_col_x: float = float(sm["hud_col_x"])
	var hud_col_w: float = float(sm["hud_col_w"])
	var center_x := vp.x * 0.5

	if is_portrait:
		# Pause top-left + 2.5D silhouette shadow
		if _hud_pause_btn != null:
			_hud_pause_btn.position = Vector2(20.0, 16.0)
			_hud_pause_btn.size = Vector2(58.0, 58.0)
			_hud_pause_btn.set_meta("base_y", 16.0)
			if _hud_pause_shadow != null:
				_hud_pause_shadow.position = _hud_pause_btn.position + Vector2(2.0, 4.0)
				_hud_pause_shadow.size = _hud_pause_btn.size

		# Level cat-ear plaque DEAD-CENTERED on upper wall (x = 50%) + silhouette shadow
		var plaque_w := clampf(vp.x * 0.30, 184.0, 224.0)
		var plaque_h := plaque_w * (184.0 / 300.0)
		if _hud_plaque != null:
			_hud_plaque.position = Vector2(center_x - plaque_w * 0.5, 6.0)
			_hud_plaque.size = Vector2(plaque_w, plaque_h)
			if _hud_plaque_shadow != null:
				_hud_plaque_shadow.position = _hud_plaque.position + Vector2(2.0, 5.0)
				_hud_plaque_shadow.size = _hud_plaque.size
		if _hud_lvl_lbl != null:
			_hud_lvl_lbl.position = Vector2(0.0, plaque_h * 0.28)
			_hud_lvl_lbl.size = Vector2(plaque_w, plaque_h * 0.56)
			_hud_lvl_lbl.add_theme_font_size_override("font_size", 26)
		if _hud_timer_pill != null:
			# Top-right slot (replaces pendant lamp on timed levels!)
			var pill_w := clampf((vp.x - (center_x + plaque_w * 0.5)) - 32.0, 124.0, 148.0)
			var pill_x := vp.x - pill_w - 20.0
			_hud_timer_pill.size = Vector2(pill_w, 46.0)
			_hud_timer_pill.position = Vector2(pill_x, 22.0)
			if _hud_timer_lbl != null:
				_hud_timer_lbl.add_theme_font_size_override("font_size", 22)
		if _hud_moves_pill != null and _hud_timer_pill != null:
			_hud_moves_pill.size = Vector2(96.0, 30.0)
			_hud_moves_pill.position = Vector2(_hud_timer_pill.position.x + (_hud_timer_pill.size.x - 96.0) * 0.5, 74.0)

		# 3 Booster Tools DEAD-CENTERED under LVL plaque: WAND at 50%, HINT/NIP symmetrical +-22%
		var tool_spacing := clampf(vp.x * 0.22, 130.0, 168.0)
		var xs := [center_x - tool_spacing, center_x, center_x + tool_spacing]
		var tool_h := clampf(float(sm["shelf_total_h"]) * 0.36, 86.0, 108.0)
		var tool_w := tool_h * 0.90
		var tag_w := clampf(vp.x * 0.145, 86.0, 108.0)
		var tag_h := tag_w * (72.0 / 180.0)
		var btn_w := maxf(tool_w + 18.0, tag_w + 8.0)
		var tag_y_world := ledge_top_y + ledge_h * 0.40
		var btn_top := ledge_stand_y - tool_h - 6.0
		var btn_bottom := maxf(ledge_bottom_y + 4.0, tag_y_world + tag_h + 4.0)
		var btn_h := maxf(48.0, btn_bottom - btn_top)

		for i in range(mini(_hud_booster_slots.size(), 3)):
			var s: Dictionary = _hud_booster_slots[i]
			var cx: float = float(xs[i])
			var btn: Button = s["btn"]
			btn.position = Vector2(cx - btn_w * 0.5, btn_top)
			btn.size = Vector2(btn_w, btn_h)

			var stand_local_y := ledge_stand_y - btn_top
			var sh: TextureRect = s["shadow"]
			sh.size = Vector2(tool_w * 0.88, 17.0)
			sh.position = Vector2((btn_w - sh.size.x) * 0.5 + 2.0, stand_local_y - 7.0)

			if s["glow"] != null:
				var gl: TextureRect = s["glow"]
				gl.size = Vector2(tool_w * 1.24, tool_w * 1.24)
				gl.position = Vector2((btn_w - gl.size.x) * 0.5, stand_local_y - tool_h * 1.08)

			var icon: TextureRect = s["icon"]
			icon.size = Vector2(tool_w, tool_h)
			icon.position = Vector2((btn_w - tool_w) * 0.5, stand_local_y - tool_h)

			var badge: PanelContainer = s["badge"]
			badge.size = Vector2(30.0, 30.0)
			badge.position = Vector2(icon.position.x + tool_w - 22.0, stand_local_y - 26.0)

			var tag: TextureRect = s["tag"]
			tag.size = Vector2(tag_w, tag_h)
			tag.position = Vector2((btn_w - tag_w) * 0.5, tag_y_world - btn_top)
			if s.has("tag_shadow") and s["tag_shadow"] != null:
				var tsh: TextureRect = s["tag_shadow"]
				tsh.size = tag.size
				tsh.position = tag.position + Vector2(1.0, 3.0)
			(s["tag_lbl"] as Label).add_theme_font_size_override("font_size", 13)

		# Sprout pot INDEPENDENTLY anchored to far-right shelf corner (auto-scales on narrow screens)
		var nip_right := (center_x + tool_spacing) + tool_w * 0.5 + 14.0
		var pot_scale_narrow := 0.84 if (vp.x - nip_right) < 84.0 else 0.96
		var pot_h := tool_h * 0.78 * pot_scale_narrow
		var pot_w := pot_h * (83.0 / 140.0)
		var pot_right_x := vp.x - 12.0
		var pot_cx := pot_right_x - pot_w * 0.5
		if _hud_sprout_shadow != null:
			_hud_sprout_shadow.size = Vector2(pot_w * 1.12, 14.0)
			_hud_sprout_shadow.position = Vector2(pot_cx - _hud_sprout_shadow.size.x * 0.5 + 2.0, ledge_stand_y - 6.0)
		if _hud_sprout_pot != null:
			_hud_sprout_pot.size = Vector2(pot_w, pot_h)
			_hud_sprout_pot.position = Vector2(pot_right_x - pot_w, ledge_stand_y - pot_h)
	else:
		# Landscape 16:9: 3 tools dead-centered at x = 50%, sprout pot anchored at far-right edge
		if _hud_pause_btn != null:
			_hud_pause_btn.size = Vector2(50.0, 50.0)
			var py := (ledge_stand_y - 50.0) * 0.52
			_hud_pause_btn.position = Vector2(hud_col_x + 12.0, py)
			_hud_pause_btn.set_meta("base_y", py)
			if _hud_pause_shadow != null:
				_hud_pause_shadow.position = _hud_pause_btn.position + Vector2(2.0, 4.0)
				_hud_pause_shadow.size = _hud_pause_btn.size

		var plaque_h := clampf(ledge_stand_y * 0.78, 72.0, 92.0)
		var plaque_w := plaque_h * (300.0 / 184.0)
		if _hud_plaque != null:
			_hud_plaque.size = Vector2(plaque_w, plaque_h)
			_hud_plaque.position = Vector2(hud_col_x + hud_col_w * 0.19 - plaque_w * 0.5, ledge_stand_y - plaque_h - 4.0)
			if _hud_plaque_shadow != null:
				_hud_plaque_shadow.position = _hud_plaque.position + Vector2(2.0, 5.0)
				_hud_plaque_shadow.size = _hud_plaque.size
		if _hud_lvl_lbl != null:
			_hud_lvl_lbl.position = Vector2(0.0, plaque_h * 0.28)
			_hud_lvl_lbl.size = Vector2(plaque_w, plaque_h * 0.56)
			_hud_lvl_lbl.add_theme_font_size_override("font_size", 21)
		if _hud_timer_pill != null:
			# Landscape 16:9: replaces pendant lamp cleanly at top-right of HUD column
			var pill_w := 126.0
			var lamp_cx := hud_col_x + hud_col_w * 0.94
			var pill_x := minf(lamp_cx - pill_w * 0.5, vp.x - pill_w - 86.0)
			_hud_timer_pill.size = Vector2(pill_w, 42.0)
			_hud_timer_pill.position = Vector2(pill_x, 22.0)
			if _hud_timer_lbl != null:
				_hud_timer_lbl.add_theme_font_size_override("font_size", 20)
		if _hud_moves_pill != null and _hud_timer_pill != null:
			_hud_moves_pill.size = Vector2(96.0, 28.0)
			_hud_moves_pill.position = Vector2(_hud_timer_pill.position.x + 15.0, 68.0)

		var tool_spacing := clampf(hud_col_w * 0.15, 118.0, 148.0)
		var xs := [center_x - tool_spacing, center_x, center_x + tool_spacing]
		var tool_h := clampf(ledge_stand_y * 0.78, 74.0, 92.0)
		var tool_w := tool_h * 0.88
		var tag_w := 80.0
		var tag_h := tag_w * (72.0 / 180.0)
		var btn_w := maxf(tool_w + 14.0, tag_w + 6.0)
		var tag_y_world := ledge_top_y + ledge_h * 0.36
		var btn_top := ledge_stand_y - tool_h - 4.0
		var btn_bottom := maxf(ledge_bottom_y + 2.0, tag_y_world + tag_h + 2.0)
		var btn_h := maxf(48.0, btn_bottom - btn_top)

		for i in range(mini(_hud_booster_slots.size(), 3)):
			var s: Dictionary = _hud_booster_slots[i]
			var cx: float = float(xs[i])
			var btn: Button = s["btn"]
			btn.position = Vector2(cx - btn_w * 0.5, btn_top)
			btn.size = Vector2(btn_w, btn_h)

			var stand_local_y := ledge_stand_y - btn_top
			var sh: TextureRect = s["shadow"]
			sh.size = Vector2(tool_w * 0.86, 14.0)
			sh.position = Vector2((btn_w - sh.size.x) * 0.5 + 2.0, stand_local_y - 6.0)

			if s["glow"] != null:
				var gl: TextureRect = s["glow"]
				gl.size = Vector2(tool_w * 1.18, tool_w * 1.18)
				gl.position = Vector2((btn_w - gl.size.x) * 0.5, stand_local_y - tool_h * 1.06)

			var icon: TextureRect = s["icon"]
			icon.size = Vector2(tool_w, tool_h)
			icon.position = Vector2((btn_w - tool_w) * 0.5, stand_local_y - tool_h)

			var badge: PanelContainer = s["badge"]
			badge.size = Vector2(26.0, 26.0)
			badge.position = Vector2(icon.position.x + tool_w - 19.0, stand_local_y - 23.0)

			var tag: TextureRect = s["tag"]
			tag.size = Vector2(tag_w, tag_h)
			tag.position = Vector2((btn_w - tag_w) * 0.5, tag_y_world - btn_top)
			if s.has("tag_shadow") and s["tag_shadow"] != null:
				var tsh: TextureRect = s["tag_shadow"]
				tsh.size = tag.size
				tsh.position = tag.position + Vector2(1.0, 3.0)
			(s["tag_lbl"] as Label).add_theme_font_size_override("font_size", 11)

		var pot_h := tool_h * 0.78
		var pot_w := pot_h * (83.0 / 140.0)
		var pot_right_x := vp.x - 14.0
		var pot_cx := pot_right_x - pot_w * 0.5
		if _hud_sprout_shadow != null:
			_hud_sprout_shadow.size = Vector2(pot_w * 1.12, 12.0)
			_hud_sprout_shadow.position = Vector2(pot_cx - _hud_sprout_shadow.size.x * 0.5 + 2.0, ledge_stand_y - 5.0)
		if _hud_sprout_pot != null:
			_hud_sprout_pot.size = Vector2(pot_w, pot_h)
			_hud_sprout_pot.position = Vector2(pot_right_x - pot_w, ledge_stand_y - pot_h)

	if _hud_catnip_tip != null:
		var tip_w := minf(vp.x - 40.0, 340.0)
		_hud_catnip_tip.position = Vector2((vp.x - tip_w) * 0.5, ledge_bottom_y + 30.0)
		_hud_catnip_tip.size = Vector2(tip_w, 34.0)


func _build_bottom_tab_bar() -> void:
	_bottom_tab_bar = PanelContainer.new()
	_bottom_tab_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom_tab_bar.offset_top = -72
	_bottom_tab_bar.offset_bottom = -8
	_bottom_tab_bar.offset_left = 14
	_bottom_tab_bar.offset_right = -14
	_bottom_tab_bar.add_theme_stylebox_override("panel", _make_card_style(Color("#FFFDF8"), Color("#6F53A8"), 20, 3))
	_safe_root.add_child(_bottom_tab_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	_bottom_tab_bar.add_child(hbox)

	for tab_def in [["map", "Map"], ["gacha", "Gacha"], ["album", "Album"], ["shop", "Shop"]]:
		var btn := Button.new()
		btn.text = tab_def[1]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tkey: String = tab_def[0]
		var tlabel: String = tab_def[1]
		btn.pressed.connect(func() -> void:
			_on_tab_pressed(tkey, tlabel)
		)
		hbox.add_child(btn)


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
		if _vic_last_level < 10:
			play_level_requested.emit(_vic_last_level + 1)
		else:
			return_to_map_requested.emit()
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
	_home_screen.visible = false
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
	_bottom_tab_bar.visible = false
	_refresh_home_and_hud()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "home"})


func show_world_map() -> void:
	_current_screen = "map"
	_splash_screen.visible = false
	_home_screen.visible = false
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
	_bottom_tab_bar.visible = false
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "world_map"})


func show_gameplay(level_id: int) -> void:
	_current_screen = "gameplay"
	_splash_screen.visible = false
	_home_screen.visible = false
	if _hub_overlay != null:
		_hub_overlay.visible = false
	if _world_map != null:
		_world_map.visible = false
	_placeholder_tab_screen.visible = false
	_gameplay_hud.visible = true
	if bg_controller != null:
		bg_controller.set_shelf_visible(true)
	_bottom_tab_bar.visible = false # Hidden during gameplay
	_pause_popup.visible = false
	_victory_popup.visible = false
	_fail_popup.visible = false
	if _cozy_popups != null:
		_cozy_popups.hide_all()
	if _hud_lvl_lbl:
		_hud_lvl_lbl.text = "LVL %d" % level_id
	_layout_gameplay_shelf_hud()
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
		_home_screen.visible = false
		_placeholder_tab_screen.visible = false
	elif tab_key == "gacha" or tab_key == "shop" or tab_key == "cats" or tab_key == "rank":
		if _hub_overlay != null:
			_hub_overlay.visible = true
			_hub_overlay.set_active_page(tab_key)
		_home_screen.visible = false
		_placeholder_tab_screen.visible = false
	else:
		if _hub_overlay != null:
			_hub_overlay.visible = true
			_hub_overlay.set_active_page(tab_key)
		_home_screen.visible = false
		_placeholder_tab_screen.visible = true
		_placeholder_title.text = tab_label
		move_child(_safe_root, get_child_count() - 1)
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": tab_key})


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
	if _hud_lvl_lbl:
		_hud_lvl_lbl.text = "LVL %d" % int(state.get("level_id", 1))
	var is_hard := bool(state.get("is_hard", false))
	var tl := maxi(0, int(ceilf(float(state.get("time_left", 0.0)))))
	var mlim := int(state.get("move_limit", 0))
	var show_timer := is_hard and tl > 0
	if bg_controller != null:
		bg_controller.set_lamp_visible(not show_timer)
	if _hud_timer_pill != null:
		_hud_timer_pill.visible = show_timer
		if _hud_timer_pill.visible:
			var mins := int(floorf(float(tl) / 60.0))
			var secs := tl % 60
			if _hud_timer_lbl != null:
				_hud_timer_lbl.text = "%02d:%02d" % [mins, secs]
			var urgent := tl <= 20
			if urgent != _hud_timer_urgent:
				_hud_timer_urgent = urgent
				_hud_timer_pill.add_theme_stylebox_override("panel", CozyUITheme.make_timer_pill_style(urgent))
				if _hud_timer_lbl != null:
					_hud_timer_lbl.add_theme_color_override("font_color", Color("#D9534F") if urgent else Color("#5C403B"))
				if _hud_clock_icon != null:
					_hud_clock_icon.set_urgent(urgent)
	if _hud_moves_pill != null:
		# Only show moves pill on Hard levels that actually enforce move_limit > 0 (hide internal R:0)
		_hud_moves_pill.visible = is_hard and mlim > 0
		if _hud_moves_pill.visible and _hud_moves_lbl != null:
			var ml := maxi(0, int(state.get("moves_left", 0)))
			_hud_moves_lbl.text = "%d lượt" % ml
	if _hud_catnip_tip:
		_hud_catnip_tip.visible = bool(state.get("catnip_targeting", false))
	_refresh_booster_badges()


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
	_vic_next_btn.text = "Màn tiếp theo (LVL %d)" % (_vic_last_level + 1) if _vic_last_level < 10 else "Hoàn tất! Về bản đồ"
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
	if has_node("/root/SaveManager"):
		if _home_fish_lbl:
			_home_fish_lbl.text = "FISH %d  |  TKT %d" % [SaveManager.get_fish(), SaveManager.get_tickets()]
		if _home_stars_lbl:
			_home_stars_lbl.text = "STARS %d/30" % SaveManager.get_total_stars()
		if _home_play_btn:
			var next_lv := int(SaveManager.data.get("highest_unlocked", 1))
			_home_play_btn.text = SaveManager.tr_text("CHƠI LVL %d" % next_lv, "PLAY LVL %d" % next_lv)
		if _current_screen == "home":
			_bottom_tab_bar.visible = false
	if _hub_overlay != null:
		_hub_overlay.refresh_currencies()
	_rebuild_world_map_nodes()
	_refresh_booster_badges()


func _refresh_booster_badges() -> void:
	if not has_node("/root/SaveManager"):
		return
	if _hud_hint_count_lbl:
		_hud_hint_count_lbl.text = str(SaveManager.get_booster_count("hint"))
	if _hud_wand_count_lbl:
		_hud_wand_count_lbl.text = str(SaveManager.get_booster_count("wand"))
	if _hud_catnip_count_lbl:
		_hud_catnip_count_lbl.text = str(SaveManager.get_booster_count("catnip"))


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


class _CozyClockIcon extends Control:
	var urgent: bool = false

	func set_urgent(u: bool) -> void:
		urgent = u
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		var rim_col := Color("#D9534F") if urgent else Color("#785247")
		var face_col := Color("#FFF3F0") if urgent else Color("#FFFDF7")
		# Cute top alarm ears
		draw_circle(c + Vector2(-r * 0.72, -r * 0.72), r * 0.30, rim_col)
		draw_circle(c + Vector2(r * 0.72, -r * 0.72), r * 0.30, rim_col)
		# Clock rim & face
		draw_circle(c, r + 1.8, rim_col)
		draw_circle(c, r, face_col)
		# Clock hands
		draw_line(c, c + Vector2(0.0, -r * 0.58), rim_col, 2.2)
		draw_line(c, c + Vector2(r * 0.46, r * 0.12), rim_col, 2.0)
		draw_circle(c, 1.8, rim_col)
