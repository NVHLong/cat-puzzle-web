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

var _safe_root: Control = null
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
var _home_fish_lbl: Label = null
var _home_stars_lbl: Label = null
var _home_scroll_vbox: VBoxContainer = null
var _home_play_btn: Button = null

var _hud_lvl_lbl: Label = null
var _hud_hard_lbl: Label = null
var _hud_hint_btn: Button = null
var _hud_wand_btn: Button = null
var _hud_catnip_btn: Button = null
var _hud_catnip_tip: Label = null

var _vic_title: Label = null
var _vic_stars_lbl: Label = null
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
	for h in _chest_halos:
		if is_instance_valid(h) and h.visible:
			h.rotation += delta * 1.4


func _update_safe_column() -> void:
	if _safe_root == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var col_w := minf(vp.x, vp.y * 0.62)
	col_w = maxf(col_w, minf(vp.x, 540.0))
	var col_x := (vp.x - col_w) * 0.5
	_safe_root.position = Vector2(col_x, 0.0)
	_safe_root.size = Vector2(col_w, vp.y)


func _make_card_style(bg: Color, border: Color, radius: int = 18, border_w: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(12)
	return sb


func _build_all_ui() -> void:
	_safe_root = Control.new()
	_safe_root.name = "SafePlayColumn"
	_safe_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_root)

	_build_splash()
	_build_home()
	_build_placeholder_tab()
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

	var tip := Label.new()
	tip.text = "Mẹo: Chạm mèo để xoay 90°, kéo thả để xếp kín thảm!"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 14)
	tip.add_theme_color_override("font_color", Color("#5C4A82"))
	vbox.add_child(tip)


func _run_splash_sequence() -> void:
	_current_screen = "splash"
	_splash_screen.visible = true
	_home_screen.visible = false
	_gameplay_hud.visible = false
	_placeholder_tab_screen.visible = false
	_bottom_tab_bar.visible = false

	# Cat bounce tween
	var bounce := create_tween().set_loops(3)
	bounce.tween_property(_splash_cat, "position:y", _splash_cat.position.y - 12.0, 0.22)
	bounce.tween_property(_splash_cat, "position:y", _splash_cat.position.y, 0.22)

	var bar_tw := create_tween()
	bar_tw.tween_property(_splash_bar, "value", 100.0, 1.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	bar_tw.tween_callback(func() -> void:
		_splash_screen.visible = false
		if has_node("/root/SaveManager") and not SaveManager.is_ftue_completed():
			# Smart FTUE: first open goes straight to LVL 1
			play_level_requested.emit(1)
		else:
			show_home()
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
	gear_btn.text = "⚙"
	gear_btn.custom_minimum_size = Vector2(52, 48)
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
		chest_lbl.text = "🎁"
		chest_lbl.position = Vector2(7, 5)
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
			var star_str := "★".repeat(stars) + "☆".repeat(3 - stars)

			var btn := Button.new()
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 62)
			btn.disabled = not unlocked
			btn.text = "LVL %d%s\n%s" % [lv_id, hard_tag, star_str if unlocked else "🔒"]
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


func _build_gameplay_hud() -> void:
	_gameplay_hud = Control.new()
	_gameplay_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameplay_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.visible = false
	_safe_root.add_child(_gameplay_hud)

	var top_vbox := VBoxContainer.new()
	top_vbox.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_vbox.offset_left = 14
	top_vbox.offset_right = -14
	top_vbox.offset_top = 14
	top_vbox.add_theme_constant_override("separation", 8)
	top_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.add_child(top_vbox)

	# Row 1: Pause, LVL X, Hard indicator
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	top_vbox.add_child(row1)

	var pause_btn := Button.new()
	pause_btn.text = "⏸"
	pause_btn.custom_minimum_size = Vector2(52, 46)
	pause_btn.pressed.connect(open_pause_popup)
	row1.add_child(pause_btn)

	_hud_lvl_lbl = Label.new()
	_hud_lvl_lbl.text = "LVL 1"
	_hud_lvl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_lvl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_lvl_lbl.add_theme_font_size_override("font_size", 22)
	_hud_lvl_lbl.add_theme_color_override("font_color", Color("#3D2C5E"))
	row1.add_child(_hud_lvl_lbl)

	_hud_hard_lbl = Label.new()
	_hud_hard_lbl.text = ""
	_hud_hard_lbl.add_theme_font_size_override("font_size", 16)
	_hud_hard_lbl.add_theme_color_override("font_color", Color("#D9385A"))
	row1.add_child(_hud_hard_lbl)

	# Row 2: 3 Booster buttons with badges
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 10)
	top_vbox.add_child(row2)

	_hud_hint_btn = Button.new()
	_hud_hint_btn.custom_minimum_size = Vector2(118, 42)
	_hud_hint_btn.pressed.connect(func() -> void: booster_hint_requested.emit())
	row2.add_child(_hud_hint_btn)

	_hud_wand_btn = Button.new()
	_hud_wand_btn.custom_minimum_size = Vector2(118, 42)
	_hud_wand_btn.pressed.connect(func() -> void: booster_wand_requested.emit())
	row2.add_child(_hud_wand_btn)

	_hud_catnip_btn = Button.new()
	_hud_catnip_btn.custom_minimum_size = Vector2(118, 42)
	_hud_catnip_btn.pressed.connect(func() -> void: booster_catnip_requested.emit())
	row2.add_child(_hud_catnip_btn)

	_hud_catnip_tip = Label.new()
	_hud_catnip_tip.text = "Chạm 1 chú mèo trên thảm để rắc Catnip!"
	_hud_catnip_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_catnip_tip.add_theme_font_size_override("font_size", 13)
	_hud_catnip_tip.add_theme_color_override("font_color", Color("#10B981"))
	_hud_catnip_tip.visible = false
	top_vbox.add_child(_hud_catnip_tip)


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
	_pause_popup = _create_modal_shell("PAUSE & SETTINGS")
	var vbox: VBoxContainer = _pause_popup.get_meta("content_vbox")

	var resume_btn := Button.new()
	resume_btn.text = "Tiếp tục / Resume"
	resume_btn.pressed.connect(func() -> void:
		_pause_popup.visible = false
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
			SoundManager.play_ui("ui_click")
	)
	vbox.add_child(resume_btn)

	var restart_btn := Button.new()
	restart_btn.text = "Chơi lại / Restart"
	restart_btn.pressed.connect(func() -> void:
		_pause_popup.visible = false
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
		restart_level_requested.emit()
	)
	vbox.add_child(restart_btn)

	var map_btn := Button.new()
	map_btn.text = "Về bản đồ / World Map"
	map_btn.pressed.connect(func() -> void:
		_pause_popup.visible = false
		if has_node("/root/SoundManager"):
			SoundManager.set_ducked(false)
		return_to_map_requested.emit()
	)
	vbox.add_child(map_btn)

	var toggles := [
		["bgm_enabled", "BGM"],
		["sfx_enabled", "SFX"],
		["fx_enabled", "Hiệu ứng FX"],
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
	lang_btn.pressed.connect(func() -> void:
		if has_node("/root/SaveManager"):
			var next_loc := "en" if SaveManager.get_locale() == "vi" else "vi"
			SaveManager.set_setting("locale", next_loc)
			lang_btn.text = "Ngôn ngữ / Language: " + next_loc.to_upper()
	)
	vbox.add_child(lang_btn)

	var dev_btn := Button.new()
	dev_btn.text = "DEV / AI INFO"
	dev_btn.pressed.connect(func() -> void:
		_pause_popup.visible = false
		if dev_inspector:
			dev_inspector.open_drawer()
	)
	vbox.add_child(dev_btn)


func _build_victory_popup() -> void:
	_victory_popup = _create_modal_shell("CHIẾN THẮNG!")
	var vbox: VBoxContainer = _victory_popup.get_meta("content_vbox")

	_vic_title = Label.new()
	_vic_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vic_title.add_theme_font_size_override("font_size", 20)
	_vic_title.add_theme_color_override("font_color", Color("#3D2C5E"))
	vbox.add_child(_vic_title)

	_vic_stars_lbl = Label.new()
	_vic_stars_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vic_stars_lbl.add_theme_font_size_override("font_size", 40)
	_vic_stars_lbl.add_theme_color_override("font_color", Color("#F59E0B"))
	vbox.add_child(_vic_stars_lbl)

	_vic_fish_lbl = Label.new()
	_vic_fish_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vic_fish_lbl.add_theme_font_size_override("font_size", 18)
	_vic_fish_lbl.add_theme_color_override("font_color", Color("#0D9488"))
	vbox.add_child(_vic_fish_lbl)

	_vic_x2_btn = Button.new()
	_vic_x2_btn.text = "x2 Cá (Mock Ad 2s)"
	_vic_x2_btn.pressed.connect(_on_victory_x2_pressed)
	vbox.add_child(_vic_x2_btn)

	_vic_next_btn = Button.new()
	_vic_next_btn.text = "Màn tiếp theo / Next Level"
	_vic_next_btn.pressed.connect(func() -> void:
		_victory_popup.visible = false
		if _vic_last_level < 10:
			play_level_requested.emit(_vic_last_level + 1)
		else:
			return_to_map_requested.emit()
	)
	vbox.add_child(_vic_next_btn)

	var replay_btn := Button.new()
	replay_btn.text = "Chơi lại / Replay"
	replay_btn.pressed.connect(func() -> void:
		_victory_popup.visible = false
		restart_level_requested.emit()
	)
	vbox.add_child(replay_btn)

	var home_btn := Button.new()
	home_btn.text = "Bản đồ / World Map"
	home_btn.pressed.connect(func() -> void:
		_victory_popup.visible = false
		return_to_map_requested.emit()
	)
	vbox.add_child(home_btn)


func _build_fail_popup() -> void:
	_fail_popup = _create_modal_shell("THỬ LẠI NHÉ!")
	var vbox: VBoxContainer = _fail_popup.get_meta("content_vbox")

	_fail_reason_lbl = Label.new()
	_fail_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fail_reason_lbl.add_theme_font_size_override("font_size", 16)
	_fail_reason_lbl.add_theme_color_override("font_color", Color("#B91C1C"))
	vbox.add_child(_fail_reason_lbl)

	var revive_btn := Button.new()
	revive_btn.text = "Hồi sinh Mock (+30s / +5 Lượt)"
	revive_btn.pressed.connect(func() -> void:
		_fail_popup.visible = false
		revive_hard_requested.emit()
	)
	vbox.add_child(revive_btn)

	var retry_btn := Button.new()
	retry_btn.text = "Chơi lại / Retry"
	retry_btn.pressed.connect(func() -> void:
		_fail_popup.visible = false
		restart_level_requested.emit()
	)
	vbox.add_child(retry_btn)

	var map_btn := Button.new()
	map_btn.text = "Về bản đồ / Map"
	map_btn.pressed.connect(func() -> void:
		_fail_popup.visible = false
		return_to_map_requested.emit()
	)
	vbox.add_child(map_btn)


func _create_modal_shell(header_text: String) -> Control:
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.08, 0.05, 0.18, 0.62)
	overlay.visible = false
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(360, 0)
	card.add_theme_stylebox_override("panel", _make_card_style(Color("#FFFDF8"), Color("#6F53A8"), 22, 3))
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var title := Label.new()
	title.text = header_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#3D2C5E"))
	vbox.add_child(title)

	overlay.set_meta("content_vbox", vbox)
	return overlay


# --- Screen transitions & updates ---

func show_home() -> void:
	_current_screen = "home"
	_active_tab = "map"
	_splash_screen.visible = false
	_home_screen.visible = true
	_gameplay_hud.visible = false
	_placeholder_tab_screen.visible = false
	_pause_popup.visible = false
	_victory_popup.visible = false
	_fail_popup.visible = false
	_bottom_tab_bar.visible = SaveManager.is_ftue_completed() if has_node("/root/SaveManager") else false
	_refresh_home_and_hud()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "home"})


func show_gameplay(level_id: int) -> void:
	_current_screen = "gameplay"
	_splash_screen.visible = false
	_home_screen.visible = false
	_placeholder_tab_screen.visible = false
	_gameplay_hud.visible = true
	_bottom_tab_bar.visible = false # Hidden during gameplay
	_pause_popup.visible = false
	_victory_popup.visible = false
	_fail_popup.visible = false
	if _hud_lvl_lbl:
		_hud_lvl_lbl.text = "LVL %d" % level_id
	_refresh_home_and_hud()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": "gameplay", "level_id": level_id})


func _on_tab_pressed(tab_key: String, tab_label: String) -> void:
	if has_node("/root/SoundManager"):
		SoundManager.play_ui("ui_tab")
	_active_tab = tab_key
	if tab_key == "map":
		_home_screen.visible = true
		_placeholder_tab_screen.visible = false
	else:
		_home_screen.visible = false
		_placeholder_tab_screen.visible = true
		_placeholder_title.text = tab_label
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("screen_view", {"screen": tab_key})


func open_pause_popup() -> void:
	_pause_popup.visible = true
	if has_node("/root/SoundManager"):
		SoundManager.set_ducked(true)
		SoundManager.play_ui("ui_popup_open")


func update_gameplay_hud(state: Dictionary) -> void:
	if _hud_lvl_lbl:
		_hud_lvl_lbl.text = "LVL %d" % int(state.get("level_id", 1))
	if _hud_hard_lbl:
		if bool(state.get("is_hard", false)):
			var tl := int(ceilf(float(state.get("time_left", 0.0))))
			var mlim := int(state.get("move_limit", 0))
			if mlim > 0:
				var ml := int(state.get("moves_left", 0))
				_hud_hard_lbl.text = "⏱%ds  ↻%d" % [tl, ml]
			else:
				var rots := int(state.get("rotations_used", 0))
				_hud_hard_lbl.text = "⏱%ds  ★↻%d" % [tl, rots]
		else:
			_hud_hard_lbl.text = ""
	if _hud_catnip_tip:
		_hud_catnip_tip.visible = bool(state.get("catnip_targeting", false))
	_refresh_booster_badges()


func set_banner_reserve_visible(enabled: bool) -> void:
	if _banner_reserve:
		_banner_reserve.visible = enabled


func show_victory(result: Dictionary) -> void:
	_vic_last_level = int(result.get("level_id", 1))
	var stars := int(result.get("stars", 3))
	_vic_last_fish = int(result.get("fish_reward", 30))
	_vic_x2_claimed = false

	_vic_title.text = "Hoàn thành LVL %d!" % _vic_last_level
	_vic_stars_lbl.text = ""
	_vic_fish_lbl.text = "+%d 🐟" % _vic_last_fish
	_vic_x2_btn.disabled = false
	_vic_x2_btn.text = "x2 Cá (Mock Ad 2s)"
	_vic_next_btn.text = "Màn tiếp theo (LVL %d)" % (_vic_last_level + 1) if _vic_last_level < 10 else "Hoàn tất! Về bản đồ"
	_victory_popup.visible = true

	if victory_particles:
		victory_particles.position = get_viewport().get_visible_rect().size * Vector2(0.5, 0.35)
		victory_particles.restart()
		victory_particles.emitting = true

	# Star pop sequence with rising pitch 1.0 / 1.12 / 1.25
	var pitches := [1.0, 1.12, 1.25]
	var tw := create_tween()
	for i in range(stars):
		var star_count := i + 1
		var p: float = pitches[mini(i, 2)]
		tw.tween_interval(0.28)
		tw.tween_callback(func() -> void:
			_vic_stars_lbl.text = "★".repeat(star_count) + "☆".repeat(3 - star_count)
			if has_node("/root/SoundManager"):
				SoundManager.play_sfx("star_pop", p)
		)


func _on_victory_x2_pressed() -> void:
	if _vic_x2_claimed:
		return
	_vic_x2_claimed = true
	_vic_x2_btn.disabled = true
	_vic_x2_btn.text = "Đang xem Mock Ad (2s)..."
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(func() -> void:
		if has_node("/root/SaveManager"):
			SaveManager.add_fish(_vic_last_fish, "victory_x2_mock")
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("fish_collect")
		_vic_fish_lbl.text = "+%d 🐟 (x2!)" % (_vic_last_fish * 2)
		_vic_x2_btn.text = "Đã nhận x2 Cá!"
	)


func show_fail(reason: String) -> void:
	if reason == "time_up":
		_fail_reason_lbl.text = "Hết giờ rồi! (Time Up)"
	else:
		_fail_reason_lbl.text = "Hết lượt xoay/đặt rồi! (Out of Moves)"
	_fail_popup.visible = true


func _refresh_home_and_hud() -> void:
	if has_node("/root/SaveManager"):
		if _home_fish_lbl:
			_home_fish_lbl.text = "🐟 %d   🎟 %d" % [SaveManager.get_fish(), SaveManager.get_tickets()]
		if _home_stars_lbl:
			_home_stars_lbl.text = "★ %d/30" % SaveManager.get_total_stars()
		if _home_play_btn:
			var next_lv := int(SaveManager.data.get("highest_unlocked", 1))
			_home_play_btn.text = SaveManager.tr_text("CHƠI LVL %d" % next_lv, "PLAY LVL %d" % next_lv)
		if _current_screen == "home":
			_bottom_tab_bar.visible = SaveManager.is_ftue_completed()
	_rebuild_world_map_nodes()
	_refresh_booster_badges()


func _refresh_booster_badges() -> void:
	if not has_node("/root/SaveManager"):
		return
	if _hud_hint_btn:
		_hud_hint_btn.text = "💡 Hint (%d)" % SaveManager.get_booster_count("hint")
	if _hud_wand_btn:
		_hud_wand_btn.text = "🪄 Wand (%d)" % SaveManager.get_booster_count("wand")
	if _hud_catnip_btn:
		_hud_catnip_btn.text = "🌿 Nip (%d)" % SaveManager.get_booster_count("catnip")
