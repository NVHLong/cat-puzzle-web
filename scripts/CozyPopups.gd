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
	var body := daily_overlay.get_node("Card/Body")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	body.add_child(grid)

	var days_def := [
		["DAY 1", HUB_DIR + "icons/coin_fish.webp", "80", true, false],
		["DAY 2", SHELF_DIR + "tool_hint_bulb.webp", "x1", false, true],
		["DAY 3", HUB_DIR + "icons/coin_stack.webp", "120", false, false],
		["DAY 4", SHELF_DIR + "tool_wand_cup.webp", "x1", false, false],
		["DAY 5", HUB_DIR + "icons/coin_stack.webp", "150", false, false],
		["DAY 6", SHELF_DIR + "tool_nip_jar.webp", "x1", false, false],
	]
	for dd in days_def:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var csb := StyleBoxFlat.new()
		var claimed: bool = dd[3]
		var today: bool = dd[4]
		csb.bg_color = Color("#E7F3E6") if claimed else (Color("#FFF0B8") if today else Color("#FFF3E6"))
		csb.border_color = Color("#74B889") if claimed else (Color("#EBA938") if today else Color("#DCC6B0"))
		csb.set_border_width_all(3 if today else 2)
		csb.set_corner_radius_all(18)
		csb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", csb)
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var dl := Label.new()
		dl.text = dd[0]
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.add_theme_font_size_override("font_size", 14)
		dl.add_theme_color_override("font_color", Color("#9B6216") if today else Color("#7A6860"))
		cv.add_child(dl)

		var ic := TextureRect.new()
		ic.texture = _tex(dd[1])
		ic.custom_minimum_size = Vector2(56, 56)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cv.add_child(ic)

		var ql := Label.new()
		ql.text = dd[2]
		ql.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ql.add_theme_font_size_override("font_size", 17)
		ql.add_theme_color_override("font_color", Color("#5C3D34"))
		cv.add_child(ql)

		if today:
			var t_wrap := Control.new()
			t_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(t_wrap)
			var t_pill := PanelContainer.new()
			var tsb := StyleBoxFlat.new()
			tsb.bg_color = Color("#E87461")
			tsb.border_color = Color("#9B3F30")
			tsb.set_border_width_all(2)
			tsb.set_corner_radius_all(10)
			tsb.content_margin_left = 8
			tsb.content_margin_right = 8
			tsb.content_margin_top = 0
			tsb.content_margin_bottom = 1
			t_pill.add_theme_stylebox_override("panel", tsb)
			t_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
			t_pill.offset_left = -36
			t_pill.offset_right = 36
			t_pill.offset_top = -20
			t_pill.offset_bottom = 2
			t_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			t_wrap.add_child(t_pill)
			var tl := Label.new()
			tl.text = "TODAY"
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tl.add_theme_font_size_override("font_size", 12)
			tl.add_theme_color_override("font_color", Color.WHITE)
			t_pill.add_child(tl)
		if claimed:
			cv.modulate = Color(1.0, 1.0, 1.0, 0.72)
			var chk_wrap := Control.new()
			chk_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(chk_wrap)
			var chk := TextureRect.new()
			chk.texture = _tex(HUB_DIR + "icons/icon_check.webp")
			chk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			chk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			chk.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			chk.offset_left = -28
			chk.offset_top = -26
			chk.offset_right = 10
			chk.offset_bottom = 12
			chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chk_wrap.add_child(chk)

	# Day 7 grand banner
	var d7 := PanelContainer.new()
	var d7sb := StyleBoxFlat.new()
	d7sb.bg_color = Color("#FFE49E")
	d7sb.border_color = Color("#D89E36")
	d7sb.set_border_width_all(3)
	d7sb.border_width_bottom = 5
	d7sb.set_corner_radius_all(20)
	d7sb.set_content_margin_all(12)
	d7.add_theme_stylebox_override("panel", d7sb)
	body.add_child(d7)

	var d7h := HBoxContainer.new()
	d7h.alignment = BoxContainer.ALIGNMENT_CENTER
	d7h.add_theme_constant_override("separation", 14)
	d7.add_child(d7h)

	var d7l := Label.new()
	d7l.text = "DAY 7"
	d7l.add_theme_font_size_override("font_size", 19)
	d7l.add_theme_color_override("font_color", Color("#8F5E1A"))
	d7h.add_child(d7l)

	for pair in [
		[HUB_DIR + "icons/icon_ticket.webp", "x1"],
		[HUB_DIR + "icons/coin_stack.webp", "200"],
		[HUB_DIR + "icons/icon_crown.webp", ""],
	]:
		var ic := TextureRect.new()
		ic.texture = _tex(pair[0])
		ic.custom_minimum_size = Vector2(46, 44)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d7h.add_child(ic)
		if str(pair[1]) != "":
			var tl := Label.new()
			tl.text = pair[1]
			tl.add_theme_font_size_override("font_size", 18)
			tl.add_theme_color_override("font_color", Color("#6B4214"))
			d7h.add_child(tl)

	var claim := Button.new()
	claim.text = "CLAIM"
	CozyUITheme.apply_25d_button(claim, "primary", 56.0)
	claim.add_theme_font_size_override("font_size", 24)
	claim.pressed.connect(func() -> void:
		if _daily_claimed_today:
			daily_overlay.visible = false
			return
		_daily_claimed_today = true
		claim.text = "CLAIMED!"
		claim.disabled = true
		if has_node("/root/SaveManager"):
			SaveManager.add_booster("hint", 1)
		SoundManager.play_sfx("sfx_coin_collect")
		daily_claimed.emit(2)
		daily_overlay.visible = false
	)
	body.add_child(claim)
