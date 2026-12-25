extends CanvasLayer
class_name CozyPopups

signal victory_next_requested(next_level: int)
signal victory_replay_requested
signal victory_map_requested
signal victory_x2_requested(amount: int)
signal pause_resume_requested
signal pause_replay_requested
signal pause_map_requested
signal pause_home_requested
signal settings_dev_requested
signal daily_claimed(day_idx: int)
signal revive_requested

const HUB_DIR := "res://assets/ui/hub/"
const SHELF_DIR := "res://assets/ui/shelf/"

var victory_overlay: Control = preload("res://scenes/ui/VictoryPopup.tscn").instantiate()
var pause_overlay: Control = preload("res://scenes/ui/PausePopup.tscn").instantiate()
var settings_overlay: Control = preload("res://scenes/ui/SettingsPopup.tscn").instantiate()
var fail_overlay: Control = preload("res://scenes/ui/FailPopup.tscn").instantiate()
var daily_overlay: Control = preload("res://scenes/ui/DailyPopup.tscn").instantiate()
var _daily_claimed_today := false
var _vic_last_fish := 0
var _next_level := 0
var _transition: Tween
var _closing := false
var _revived := false


func _ready() -> void:
	layer = 40
	for overlay in [victory_overlay, pause_overlay, settings_overlay, fail_overlay, daily_overlay]:
		overlay.hide()
		add_child(overlay)
	_build_daily_login()
	var settings := settings_overlay.get_node("Card")
	settings.get_node("BGM").value_changed.connect(SoundManager.set_bgm_volume)
	settings.get_node("SFX").value_changed.connect(SoundManager.set_sfx_volume)
	settings.get_node("SFX").drag_ended.connect(func(changed: bool) -> void:
		if changed:
			SoundManager.play_sfx("sfx_ui_click")
	)
	_bind(settings, "BGMToggle", _toggle_bgm)
	_bind(settings, "SFXToggle", _toggle_sfx)
	_bind(settings, "FX", func(): SaveManager.set_setting("fx_enabled", not SaveManager.is_fx_enabled()))
	_bind(settings, "VI", SaveManager.set_setting.bind("locale", "vi"))
	_bind(settings, "EN", SaveManager.set_setting.bind("locale", "en"))
	_bind(settings, "Dev", _dismiss.bind(settings_overlay, settings_dev_requested.emit))
	_bind(settings, "Reset", _reset_audio)
	for key in ["Close", "Done"]:
		_bind(settings, key, _dismiss.bind(settings_overlay, Callable()))

	var pause := pause_overlay.get_node("Card")
	_bind(pause, "BGM", _toggle_bgm)
	_bind(pause, "SFX", _toggle_sfx)
	for key in ["Close", "Resume"]:
		_bind(pause, key, _dismiss.bind(pause_overlay, pause_resume_requested.emit))
	_bind(pause, "Map", _dismiss.bind(pause_overlay, pause_map_requested.emit))
	_bind(pause, "Home", _dismiss.bind(pause_overlay, pause_home_requested.emit))
	_bind(pause, "Retry", _dismiss.bind(pause_overlay, pause_replay_requested.emit))

	var victory := victory_overlay.get_node("Card")
	_bind(victory, "Next", _dismiss.bind(victory_overlay, _next))
	victory.get_node("Double").rewarded.connect(_double_reward)
	for overlay in [victory_overlay, fail_overlay]:
		var card := (overlay as Control).get_node("Card")
		_bind(card, "Retry", _dismiss.bind(overlay, victory_replay_requested.emit))
		_bind(card, "Map", _dismiss.bind(overlay, victory_map_requested.emit))
	fail_overlay.get_node("Card/Revive").rewarded.connect(_revive)
	_bind(daily_overlay.get_node("Card"), "Close", _dismiss.bind(daily_overlay, Callable()))
	SaveManager.settings_changed.connect(_sync_settings)


func _bind(card: Node, key: String, action: Callable) -> void:
	var button := card.get_node(key) as BaseButton
	button.pressed.connect(func() -> void:
		if _closing or victory_overlay.get_node("Card/Double").pending() or fail_overlay.get_node("Card/Revive").pending():
			return
		action.call()
		SoundManager.play_sfx("sfx_ui_click")
	)


func _toggle_bgm() -> void:
	SoundManager.set_bgm_muted(not SoundManager.is_bgm_muted())


func _toggle_sfx() -> void:
	SoundManager.set_sfx_muted(not SoundManager.is_sfx_muted())


func _reset_audio() -> void:
	var defaults := SaveManager._default_data()
	SoundManager.set_bgm_volume(defaults.bgm_volume)
	SoundManager.set_sfx_volume(defaults.sfx_volume)
	SoundManager.set_bgm_muted(false)
	SoundManager.set_sfx_muted(false)


func _text(vi: String, en: String) -> String:
	return SaveManager.tr_text(vi, en)


func _switch(button: Button, enabled: bool, prefix: String = "") -> void:
	button.text = prefix + (_text("Bật", "On") if enabled else _text("Tắt", "Off"))
	button.theme_type_variation = &"Mint" if enabled else &"Muted"


func _sync_settings() -> void:
	var card := settings_overlay.get_node("Card")
	card.get_node("Title").text = _text("CÀI ĐẶT", "SETTINGS")
	card.get_node("BGMText").text = _text("Nhạc nền", "Music")
	card.get_node("SFXText").text = _text("Âm thanh", "Sound FX")
	card.get_node("FXText").text = _text("Hiệu ứng", "Effects")
	card.get_node("LocaleText").text = _text("Ngôn ngữ", "Language")
	card.get_node("Reset").text = _text("Đặt lại", "Reset")
	card.get_node("Reset").tooltip_text = _text("Đặt lại âm lượng", "Reset audio")
	card.get_node("Done").text = _text("Xong", "Done")
	for key in ["BGM", "SFX"]:
		var music: bool = key == "BGM"
		var volume := SoundManager.get_bgm_volume() if music else SoundManager.get_sfx_volume()
		var enabled := not (SoundManager.is_bgm_muted() if music else SoundManager.is_sfx_muted())
		card.get_node(key).set_value_no_signal(volume)
		card.get_node(key + "Value").text = "%d%%" % roundi(volume * 100)
		_switch(card.get_node(key + "Toggle"), enabled)
		_switch(pause_overlay.get_node("Card/" + key), enabled, key + " · ")
	_switch(card.get_node("FX"), SaveManager.is_fx_enabled())
	for lang in ["vi", "en"]:
		card.get_node(lang.to_upper()).theme_type_variation = &"Honey" if SaveManager.get_locale() == lang else &"Cream"


func show_settings(animate: bool = true) -> void:
	_sync_settings()
	_open(settings_overlay, animate)


func _navigation(card: Node) -> void:
	card.get_node("Retry").text = _text("Chơi lại", "Replay")
	card.get_node("Map").text = _text("Bản đồ", "Map")


func show_pause(animate: bool = true) -> void:
	_sync_settings()
	var card := pause_overlay.get_node("Card")
	_navigation(card)
	card.get_node("Title").text = _text("TẠM DỪNG", "PAUSED")
	card.get_node("Resume").text = _text("Tiếp tục", "Resume")
	card.get_node("Home").text = _text("Về nhà", "Home")
	_open(pause_overlay, animate)


func show_fail(reason: String) -> void:
	var card := fail_overlay.get_node("Card")
	_navigation(card)
	card.get_node("Title").text = _text("THỬ LẠI NHÉ", "TRY AGAIN")
	var timed := reason == "time_up"
	card.get_node("Reason").text = _text("Hết giờ rồi!", "Time’s up!") if timed else _text("Hết lượt rồi!", "Out of moves!")
	var revive := card.get_node("Revive")
	revive.visible = not _revived
	revive.configure(_text("Thêm 30 giây", "Add 30 seconds") if timed else _text("Thêm 5 lượt", "Add 5 moves"))
	card.get_node("Used").visible = _revived
	card.get_node("Used").text = _text("Đã dùng lượt cứu", "Revive already used")
	_open(fail_overlay, true)


func _revive() -> void:
	if _revived or _closing:
		return
	_revived = true
	_dismiss(fail_overlay, revive_requested.emit)


func _next() -> void:
	if _next_level > 0:
		victory_next_requested.emit(_next_level)
	else:
		victory_map_requested.emit()


func _double_reward() -> void:
	victory_overlay.get_node("Card/Double").configure(_text("Đã nhận", "Claimed"), false)
	victory_overlay.get_node("Card/Count").text = "+%d" % (_vic_last_fish * 2)
	victory_x2_requested.emit(_vic_last_fish)


func show_victory(result: Dictionary, animate: bool = true) -> void:
	var card := victory_overlay.get_node("Card")
	var level := int(result.get("level_id", 1))
	var stars := int(result.get("stars", 3))
	_vic_last_fish = int(result.get("fish_reward", 65))
	_next_level = LevelData.get_next_level_id(level)
	_navigation(card)
	card.get_node("Title").text = _text("CHIẾN THẮNG", "VICTORY!")
	card.get_node("Level").text = "LVL %d" % level
	card.get_node("Points").text = "+%d PTS" % (level * 80 + stars * 40)
	var default_vi := "Xuất sắc!" if stars >= 3 else ("Hoàn thành tốt!" if stars == 2 else "Hoàn thành màn chơi!")
	var default_en := "Awesome!" if stars >= 3 else ("Nice clear!" if stars == 2 else "Level cleared!")
	card.get_node("StarReason").text = _text(
		str(result.get("star_reason_vi", default_vi)),
		str(result.get("star_reason_en", default_en))
	)
	card.get_node("Count").text = "+%d" % _vic_last_fish
	card.get_node("Double").configure("×2")
	card.get_node("Map").visible = _next_level > 0
	card.get_node("Next").text = _text("Màn tiếp theo", "Next level") if _next_level > 0 else _text("Bản đồ", "Map")
	for i in 3:
		card.get_node("Star%d" % i).texture = _tex(HUB_DIR + "icons/icon_star_" + ("gold" if i < stars else "empty") + ".webp")
	_open(victory_overlay, animate)
	if animate:
		SoundManager.play_sfx("sfx_coin_collect")


func show_daily_login(animate: bool = true) -> void:
	_rebuild_daily_login_body()
	_open(daily_overlay, animate)


func hide_all() -> void:
	# The router clears overlays on level entry, replay and return to the map.
	_revived = false
	_hide_overlays()


func _hide_overlays() -> void:
	_closing = false
	if _transition and _transition.is_valid():
		_transition.kill()
	for overlay in get_children():
		overlay.hide()


func _open(overlay: Control, animate: bool) -> void:
	_hide_overlays()
	var card := overlay.get_node("Card") as Control
	overlay.show()
	card.scale = Vector2.ONE
	if animate and SaveManager.is_fx_enabled():
		_transition = create_tween()
		_transition.tween_property(card, "scale", Vector2.ONE, 0.2).from(Vector2.ONE * 0.94).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _dismiss(overlay: Control, action: Callable) -> void:
	_closing = true
	if _transition and _transition.is_valid():
		_transition.kill()
	_transition = create_tween()
	if SaveManager.is_fx_enabled():
		_transition.tween_property(overlay.get_node("Card"), "scale", Vector2.ONE * 0.94, 0.14)
	_transition.tween_callback(func() -> void:
		overlay.hide()
		_closing = false
	)
	if action.is_valid():
		_transition.tween_callback(action)


func _tex(path: String) -> Texture2D:
	return load(path)


func _build_daily_login() -> void:
	var card := daily_overlay.get_node("Card")
	if card.get_node_or_null("PawCorners") == null:
		var paws := _DailyPawCorners.new()
		paws.name = "PawCorners"
		paws.set_anchors_preset(Control.PRESET_FULL_RECT)
		paws.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(paws)
		card.move_child(paws, 0)
	_rebuild_daily_login_body()


func _rebuild_daily_login_body() -> void:
	var card_root := daily_overlay.get_node("Card")
	card_root.get_node("Title").text = _text("ĐĂNG NHẬP 7 NGÀY", "DAILY LOGIN")
	var body := card_root.get_node("Body")
	for ch in body.get_children():
		ch.queue_free()

	var claimed_today := SaveManager.is_daily_login_claimed_today() if has_node("/root/SaveManager") else _daily_claimed_today
	_daily_claimed_today = claimed_today
	var today_idx := SaveManager.get_daily_login_day() if has_node("/root/SaveManager") else 1

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 14)
	body.add_child(grid)

	var days_def := [
		["DAY 1", "NGÀY 1", HUB_DIR + "icons/icon_fish.webp", "80"],
		["DAY 2", "NGÀY 2", SHELF_DIR + "tool_hint_bulb.webp", "×1"],
		["DAY 3", "NGÀY 3", HUB_DIR + "icons/icon_fish.webp", "120"],
		["DAY 4", "NGÀY 4", SHELF_DIR + "tool_wand_cup.webp", "×1"],
		["DAY 5", "NGÀY 5", HUB_DIR + "icons/icon_fish.webp", "150"],
		["DAY 6", "NGÀY 6", SHELF_DIR + "tool_nip_jar.webp", "×1"],
	]
	var font_black: Font = load("res://assets/fonts/NunitoBlack.tres") if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres") else ThemeDB.fallback_font
	var font_bold: Font = load("res://assets/fonts/NunitoExtraBold.tres") if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres") else ThemeDB.fallback_font

	for i in range(days_def.size()):
		var dd: Array = days_def[i]
		var is_claimed := (i < today_idx) or (i == today_idx and claimed_today)
		var is_today := (i == today_idx and not claimed_today)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 128)
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("#E4F5E8") if is_claimed else (Color("#FFEBA8") if is_today else Color("#FFFBF4"))
		csb.border_color = Color("#62B07A") if is_claimed else (Color("#E59B22") if is_today else Color("#CBB49E"))
		csb.border_width_left = 3
		csb.border_width_top = 3
		csb.border_width_right = 3
		csb.border_width_bottom = 6
		csb.set_corner_radius_all(20)
		csb.content_margin_left = 8
		csb.content_margin_right = 8
		csb.content_margin_top = 8
		csb.content_margin_bottom = 8
		csb.shadow_color = Color("#5C403B", 0.14)
		csb.shadow_size = 4
		csb.shadow_offset = Vector2(0, 2)
		card.add_theme_stylebox_override("panel", csb)
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 3)
		card.add_child(cv)

		var dl := Label.new()
		dl.text = _text(dd[1], dd[0])
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.add_theme_font_override("font", font_bold)
		dl.add_theme_font_size_override("font_size", 15)
		dl.add_theme_color_override("font_color", Color("#9B5E12") if is_today else Color("#7A6256"))
		cv.add_child(dl)

		var ic := TextureRect.new()
		ic.texture = _tex(dd[2])
		ic.custom_minimum_size = Vector2(58, 54)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cv.add_child(ic)

		var ql := Label.new()
		ql.text = dd[3]
		ql.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ql.add_theme_font_override("font", font_black)
		ql.add_theme_font_size_override("font_size", 19)
		ql.add_theme_color_override("font_color", Color("#5C403B"))
		cv.add_child(ql)

		if is_today:
			var sp_fx := _DailySparkles.new()
			sp_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
			sp_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(sp_fx)

			var t_wrap := Control.new()
			t_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(t_wrap)
			var t_pill := PanelContainer.new()
			var tsb := StyleBoxFlat.new()
			tsb.bg_color = Color("#EB655B")
			tsb.border_color = Color("#5C403B")
			tsb.border_width_left = 2
			tsb.border_width_top = 2
			tsb.border_width_right = 2
			tsb.border_width_bottom = 3
			tsb.set_corner_radius_all(12)
			tsb.content_margin_left = 10
			tsb.content_margin_right = 10
			tsb.content_margin_top = 1
			tsb.content_margin_bottom = 2
			t_pill.add_theme_stylebox_override("panel", tsb)
			t_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
			t_pill.offset_left = -44
			t_pill.offset_right = 44
			t_pill.offset_top = -22
			t_pill.offset_bottom = 2
			t_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			t_wrap.add_child(t_pill)
			var tl := Label.new()
			tl.text = _text("HÔM NAY", "TODAY")
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tl.add_theme_font_override("font", font_black)
			tl.add_theme_font_size_override("font_size", 12)
			tl.add_theme_color_override("font_color", Color.WHITE)
			t_pill.add_child(tl)

		if is_claimed:
			cv.modulate = Color(1.0, 1.0, 1.0, 0.78)
			var chk_wrap := Control.new()
			chk_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(chk_wrap)
			var chk_p := PanelContainer.new()
			var chsb := StyleBoxFlat.new()
			chsb.bg_color = Color("#4BB574")
			chsb.border_color = Color.WHITE
			chsb.set_border_width_all(2)
			chsb.set_corner_radius_all(16)
			chsb.content_margin_left = 7
			chsb.content_margin_right = 7
			chsb.content_margin_top = 1
			chsb.content_margin_bottom = 1
			chk_p.add_theme_stylebox_override("panel", chsb)
			chk_p.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			chk_p.offset_left = -28
			chk_p.offset_top = -28
			chk_p.offset_right = 6
			chk_p.offset_bottom = 6
			chk_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chk_wrap.add_child(chk_p)
			var ch_l := Label.new()
			ch_l.text = "✓"
			ch_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ch_l.add_theme_font_override("font", font_black)
			ch_l.add_theme_font_size_override("font_size", 16)
			ch_l.add_theme_color_override("font_color", Color.WHITE)
			chk_p.add_child(ch_l)

	# Day 7 grand banner (taller, decorative double border + radial glow + sparkles + crown)
	var d7 := PanelContainer.new()
	d7.custom_minimum_size = Vector2(0, 96)
	var d7sb := StyleBoxFlat.new()
	d7sb.bg_color = Color("#FFE394")
	d7sb.border_color = Color("#5C403B")
	d7sb.border_width_left = 3
	d7sb.border_width_top = 3
	d7sb.border_width_right = 3
	d7sb.border_width_bottom = 6
	d7sb.set_corner_radius_all(22)
	d7sb.content_margin_left = 14
	d7sb.content_margin_right = 14
	d7sb.content_margin_top = 10
	d7sb.content_margin_bottom = 12
	d7sb.shadow_color = Color("#5C403B", 0.16)
	d7sb.shadow_size = 5
	d7sb.shadow_offset = Vector2(0, 3)
	d7.add_theme_stylebox_override("panel", d7sb)
	body.add_child(d7)

	var d7_deco := _Day7Decor.new()
	d7_deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	d7_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d7.add_child(d7_deco)

	var d7h := HBoxContainer.new()
	d7h.alignment = BoxContainer.ALIGNMENT_CENTER
	d7h.add_theme_constant_override("separation", 14)
	d7.add_child(d7h)

	var d7_pill := PanelContainer.new()
	var dp_sb := StyleBoxFlat.new()
	dp_sb.bg_color = Color("#F5A623")
	dp_sb.border_color = Color("#5C403B")
	dp_sb.border_width_left = 2
	dp_sb.border_width_top = 2
	dp_sb.border_width_right = 2
	dp_sb.border_width_bottom = 4
	dp_sb.set_corner_radius_all(14)
	dp_sb.content_margin_left = 12
	dp_sb.content_margin_right = 12
	dp_sb.content_margin_top = 4
	dp_sb.content_margin_bottom = 4
	d7_pill.add_theme_stylebox_override("panel", dp_sb)
	d7_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d7h.add_child(d7_pill)

	var d7l := Label.new()
	d7l.text = _text("NGÀY 7", "DAY 7")
	d7l.add_theme_font_override("font", font_black)
	d7l.add_theme_font_size_override("font_size", 18)
	d7l.add_theme_color_override("font_color", Color.WHITE)
	d7l.add_theme_color_override("font_outline_color", Color("#5C403B"))
	d7l.add_theme_constant_override("outline_size", 4)
	d7_pill.add_child(d7l)

	for pair in [
		[HUB_DIR + "icons/icon_ticket.webp", "×1"],
		[HUB_DIR + "icons/icon_fish.webp", "200"],
		[HUB_DIR + "icons/icon_crown.webp", ""],
	]:
		var ic := TextureRect.new()
		ic.texture = _tex(pair[0])
		ic.custom_minimum_size = Vector2(52, 48)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d7h.add_child(ic)
		if str(pair[1]) != "":
			var tl := Label.new()
			tl.text = pair[1]
			tl.add_theme_font_override("font", font_black)
			tl.add_theme_font_size_override("font_size", 22)
			tl.add_theme_color_override("font_color", Color("#5C403B"))
			d7h.add_child(tl)

	# Centered thick 2.5D emerald CLAIM button (~68% popup width)
	var btn_row := CenterContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(btn_row)

	var claim := Button.new()
	claim.focus_mode = Control.FOCUS_NONE
	claim.custom_minimum_size = Vector2(348, 66)
	claim.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	claim.add_theme_font_override("font", font_black)
	claim.add_theme_font_size_override("font_size", 26)
	claim.add_theme_color_override("font_color", Color.WHITE)
	claim.add_theme_color_override("font_hover_color", Color.WHITE)
	claim.add_theme_color_override("font_pressed_color", Color.WHITE)
	claim.add_theme_color_override("font_disabled_color", Color("#7C6E66"))
	claim.add_theme_color_override("font_outline_color", Color("#5C403B") if not claimed_today else Color("#FFF8EE"))
	claim.add_theme_constant_override("outline_size", 6 if not claimed_today else 2)

	var cl_sb := StyleBoxFlat.new()
	cl_sb.bg_color = Color("#4DC47E") if not claimed_today else Color("#E4DCD5")
	cl_sb.border_color = Color("#5C403B")
	cl_sb.border_width_left = 3
	cl_sb.border_width_top = 3
	cl_sb.border_width_right = 3
	cl_sb.border_width_bottom = 7
	cl_sb.set_corner_radius_all(22)
	cl_sb.shadow_color = Color("#5C403B", 0.24)
	cl_sb.shadow_size = 6
	cl_sb.shadow_offset = Vector2(0, 3)
	var cl_h := cl_sb.duplicate() as StyleBoxFlat
	cl_h.bg_color = Color("#5DD48E")
	var cl_p := cl_sb.duplicate() as StyleBoxFlat
	cl_p.bg_color = Color("#3DAA69")
	cl_p.border_width_bottom = 3
	cl_p.shadow_size = 2
	cl_p.shadow_offset = Vector2(0, 1)
	claim.add_theme_stylebox_override("normal", cl_sb)
	claim.add_theme_stylebox_override("hover", cl_h)
	claim.add_theme_stylebox_override("pressed", cl_p)
	claim.add_theme_stylebox_override("disabled", cl_sb)
	claim.text = _text("✓ ĐÃ NHẬN", "✓ CLAIMED") if claimed_today else _text("NHẬN QUÀ", "CLAIM")
	claim.disabled = claimed_today
	btn_row.add_child(claim)

	var c_gloss := Panel.new()
	var cg_sb := StyleBoxFlat.new()
	cg_sb.bg_color = Color(1.0, 0.992, 0.972, 0.48 if not claimed_today else 0.28)
	cg_sb.set_corner_radius_all(6)
	c_gloss.add_theme_stylebox_override("panel", cg_sb)
	c_gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	c_gloss.offset_left = 18
	c_gloss.offset_top = 6
	c_gloss.offset_right = -18
	c_gloss.offset_bottom = 14
	c_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	claim.add_child(c_gloss)

	var c_burst := CPUParticles2D.new()
	c_burst.position = Vector2(174, 30)
	c_burst.one_shot = true
	c_burst.emitting = false
	c_burst.amount = 24
	c_burst.lifetime = 0.75
	c_burst.explosiveness = 0.92
	c_burst.spread = 180.0
	c_burst.initial_velocity_min = 80.0
	c_burst.initial_velocity_max = 180.0
	c_burst.gravity = Vector2(0, 210)
	c_burst.scale_amount_min = 4.5
	c_burst.scale_amount_max = 9.0
	c_burst.color = Color("#FFD166")
	claim.add_child(c_burst)

	claim.pressed.connect(func() -> void:
		if _daily_claimed_today:
			return
		_daily_claimed_today = true
		if has_node("/root/SaveManager"):
			SaveManager.add_booster("hint", 1)
			SaveManager.mark_daily_login_claimed()
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("sfx_coin_collect")
		c_burst.restart()
		c_burst.emitting = true
		daily_claimed.emit(today_idx + 1)
		var tw := create_tween()
		tw.tween_interval(0.35)
		tw.tween_callback(_rebuild_daily_login_body)
	)


class _DailyPawCorners extends Control:
	func _draw_paw(c: Vector2, s: float, col: Color) -> void:
		draw_circle(c + Vector2(0, s * 0.25), s * 0.42, col)
		draw_circle(c + Vector2(-s * 0.44, -s * 0.16), s * 0.18, col)
		draw_circle(c + Vector2(-s * 0.16, -s * 0.40), s * 0.19, col)
		draw_circle(c + Vector2(s * 0.16, -s * 0.40), s * 0.19, col)
		draw_circle(c + Vector2(s * 0.44, -s * 0.16), s * 0.18, col)

	func _draw() -> void:
		var col := Color("#D8C2AC", 0.42)
		_draw_paw(Vector2(28, 30), 15.0, col)
		_draw_paw(Vector2(size.x - 28, 30), 15.0, col)
		_draw_paw(Vector2(28, size.y - 28), 15.0, col)
		_draw_paw(Vector2(size.x - 28, size.y - 28), 15.0, col)


class _DailySparkles extends Control:
	func _draw_star4(c: Vector2, r: float, col: Color) -> void:
		var ir := r * 0.28
		var pts := PackedVector2Array([
			c + Vector2(0, -r), c + Vector2(ir, -ir),
			c + Vector2(r, 0), c + Vector2(ir, ir),
			c + Vector2(0, r), c + Vector2(-ir, ir),
			c + Vector2(-r, 0), c + Vector2(-ir, -ir),
		])
		draw_colored_polygon(pts, col)

	func _draw() -> void:
		_draw_star4(Vector2(16, 20), 7.0, Color("#FFF7CC"))
		_draw_star4(Vector2(size.x - 16, 24), 6.0, Color("#FFD154"))
		_draw_star4(Vector2(20, size.y - 20), 5.5, Color("#FFD154"))
		_draw_star4(Vector2(size.x - 18, size.y - 18), 6.5, Color("#FFF7CC"))


class _Day7Decor extends Control:
	func _draw_star4(c: Vector2, r: float, col: Color) -> void:
		var ir := r * 0.28
		var pts := PackedVector2Array([
			c + Vector2(0, -r), c + Vector2(ir, -ir),
			c + Vector2(r, 0), c + Vector2(ir, ir),
			c + Vector2(0, r), c + Vector2(-ir, ir),
			c + Vector2(-r, 0), c + Vector2(-ir, -ir),
		])
		draw_colored_polygon(pts, col)

	func _draw() -> void:
		draw_circle(Vector2(size.x * 0.65, size.y * 0.5), size.y * 0.62, Color(1.0, 0.96, 0.72, 0.34))
		var ir := Rect2(Vector2(6, 6), size - Vector2(12, 16))
		var isb := StyleBoxFlat.new()
		isb.draw_center = false
		isb.border_color = Color("#E5A93A", 0.55)
		isb.set_border_width_all(2)
		isb.set_corner_radius_all(16)
		draw_style_box(isb, ir)
		_draw_star4(Vector2(size.x - 22, 18), 7.5, Color("#FFF9D6"))
		_draw_star4(Vector2(size.x - 18, size.y - 22), 5.5, Color("#FFF9D6"))
		_draw_star4(Vector2(size.x * 0.44, 16), 5.5, Color("#FFF9D6"))
