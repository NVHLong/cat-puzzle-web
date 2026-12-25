extends Control
class_name HubOverlay

signal play_pressed
signal settings_pressed
signal daily_login_requested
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
var _home_shortcuts: VBoxContainer = null
var _login_btn: Button = null
var _login_dot: Panel = null
var _ad_btn: Button = null
var _ad_sunburst: Control = null
var _ad_fx: _AdShortcutFX = null
var _ad_burst: CPUParticles2D = null
var _ad_lbl: Label = null
var _ad_play_badge: Panel = null
var _ad_ticket_ic: TextureRect = null
var _ad_gloss: Panel = null
var _ad_pending := false
var _shortcut_time := 0.0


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
	_build_home_shortcuts()
	if has_node("/root/SaveManager"):
		SaveManager.currency_changed.connect(refresh_currencies)
		SaveManager.settings_changed.connect(_refresh_home_shortcuts)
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
	# Only dim & push SunlightOverlay behind content on CATS tab; keep original brightness on SHOP/GACHA/PLAY/RANK
	var is_cats := (page_key == "cats")
	var sun_mat := _light.material as ShaderMaterial
	if sun_mat != null:
		sun_mat.set_shader_parameter("strength", 0.045 if is_cats else 0.14)
	if is_cats:
		move_child(_light, $Room.get_index() + 1)
	else:
		move_child(_light, _data_tabs.get_index() + 1)
	if _dust_motes != null:
		_dust_motes.modulate.a = 0.45 if is_cats else 1.0
	refresh_currencies()


func refresh_currencies() -> void:
	$TopBar/Fish/Count.text = str(SaveManager.get_fish())
	$TopBar/Tickets/Count.text = str(SaveManager.get_tickets())
	$TopBar/Yarn/Count.text = str(SaveManager.get_yarn())
	$BottomNav/Gacha/Face/Dot.visible = SaveManager.get_tickets() > 0
	$Gacha.refresh_currencies()
	_refresh_home_shortcuts()
	_light.visible = SaveManager.is_fx_enabled()
	_sync_motion()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _active_page != "home" or not SaveManager.is_fx_enabled():
		return
	_shortcut_time += delta
	# Periodic gentle bounce on LOGIN button when unclaimed today (~3s cycle)
	if _login_btn != null and not SaveManager.is_daily_login_claimed_today():
		var lc := fmod(_shortcut_time, 3.0)
		if lc < 0.42:
			var p := lc / 0.42
			_login_btn.rotation_degrees = sin(p * TAU * 2.0) * 6.0 * (1.0 - p)
			_login_btn.scale = Vector2.ONE * (1.0 + 0.05 * sin(p * PI))
		else:
			_login_btn.rotation_degrees = 0.0
			_login_btn.scale = Vector2.ONE
	elif _login_btn != null:
		_login_btn.rotation_degrees = 0.0
		_login_btn.scale = Vector2.ONE

	# Vibrant inviting animation on Free Ticket ad shortcut when available
	if _ad_btn != null and SaveManager.ticket_ads_left() > 0 and not _ad_pending:
		if _ad_sunburst != null:
			_ad_sunburst.rotation = _shortcut_time * 0.65
			_ad_sunburst.pivot_offset = _ad_sunburst.size * 0.5
		if _ad_fx != null:
			_ad_fx.t = _shortcut_time
			_ad_fx.queue_redraw()
		var ac := fmod(_shortcut_time + 1.1, 2.4)
		var breath := 1.0 + 0.035 * sin(_shortcut_time * 2.8)
		if ac < 0.45:
			var p2 := ac / 0.45
			_ad_btn.rotation_degrees = sin(p2 * TAU * 2.0) * 7.5 * (1.0 - p2)
		else:
			_ad_btn.rotation_degrees = 0.0
		_ad_btn.scale = Vector2.ONE * breath
	elif _ad_btn != null:
		_ad_btn.rotation_degrees = 0.0
		_ad_btn.scale = Vector2.ONE


func _build_home_shortcuts() -> void:
	_home_shortcuts = VBoxContainer.new()
	_home_shortcuts.name = "LeftShortcuts"
	_home_shortcuts.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_home_shortcuts.offset_left = 18
	_home_shortcuts.offset_top = 264
	_home_shortcuts.offset_right = 122
	_home_shortcuts.offset_bottom = 486
	_home_shortcuts.add_theme_constant_override("separation", 26)
	_home_shortcuts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HomePage.add_child(_home_shortcuts)

	# 1. 7-Day Daily Login Shortcut
	_login_btn = Button.new()
	_login_btn.name = "DailyLoginBtn"
	_login_btn.focus_mode = Control.FOCUS_NONE
	_login_btn.custom_minimum_size = Vector2(98, 92)
	_login_btn.pivot_offset = Vector2(49, 46)
	_login_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color("#FFF6E2")
	lsb.border_color = Color("#5C403B")
	lsb.border_width_left = 3
	lsb.border_width_top = 3
	lsb.border_width_right = 3
	lsb.border_width_bottom = 6
	lsb.set_corner_radius_all(20)
	lsb.shadow_color = Color("#5C403B", 0.22)
	lsb.shadow_size = 5
	lsb.shadow_offset = Vector2(0, 3)
	var lsbh := lsb.duplicate() as StyleBoxFlat
	lsbh.bg_color = Color("#FFFBF0")
	var lsbp := lsb.duplicate() as StyleBoxFlat
	lsbp.bg_color = Color("#F2E2C6")
	lsbp.border_width_bottom = 3
	lsbp.shadow_size = 2
	lsbp.shadow_offset = Vector2(0, 1)
	_login_btn.add_theme_stylebox_override("normal", lsb)
	_login_btn.add_theme_stylebox_override("hover", lsbh)
	_login_btn.add_theme_stylebox_override("pressed", lsbp)
	_login_btn.pressed.connect(func() -> void:
		SoundManager.play_sfx("sfx_ui_click")
		daily_login_requested.emit()
	)
	_home_shortcuts.add_child(_login_btn)

	var l_gloss := Panel.new()
	var lg_sb := StyleBoxFlat.new()
	lg_sb.bg_color = Color(1.0, 1.0, 1.0, 0.52)
	lg_sb.set_corner_radius_all(5)
	l_gloss.add_theme_stylebox_override("panel", lg_sb)
	l_gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l_gloss.offset_left = 12
	l_gloss.offset_top = 5
	l_gloss.offset_right = -12
	l_gloss.offset_bottom = 11
	l_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_login_btn.add_child(l_gloss)

	var cal_ic := _CalendarGiftIcon.new()
	cal_ic.set_anchors_preset(Control.PRESET_CENTER_TOP)
	cal_ic.offset_left = -26
	cal_ic.offset_top = 8
	cal_ic.offset_right = 26
	cal_ic.offset_bottom = 58
	cal_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_login_btn.add_child(cal_ic)

	var l_lbl := Label.new()
	l_lbl.name = "LoginLbl"
	l_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l_lbl.offset_top = -30
	l_lbl.offset_bottom = -6
	l_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		l_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	l_lbl.add_theme_font_size_override("font_size", 15)
	l_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	l_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_login_btn.add_child(l_lbl)

	_login_dot = Panel.new()
	var d_sb := StyleBoxFlat.new()
	d_sb.bg_color = Color("#EB5757")
	d_sb.border_color = Color.WHITE
	d_sb.set_border_width_all(2)
	d_sb.set_corner_radius_all(10)
	_login_dot.add_theme_stylebox_override("panel", d_sb)
	_login_dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_login_dot.offset_left = -16
	_login_dot.offset_top = -4
	_login_dot.offset_right = 4
	_login_dot.offset_bottom = 16
	_login_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_login_btn.add_child(_login_dot)

	# 2. Rewarded Ad +1 Free Ticket Shortcut (more vibrant than Album CLAIM!)
	_ad_btn = Button.new()
	_ad_btn.name = "FreeTicketShortcut"
	_ad_btn.focus_mode = Control.FOCUS_NONE
	_ad_btn.custom_minimum_size = Vector2(98, 92)
	_ad_btn.pivot_offset = Vector2(49, 46)
	_ad_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_ad_btn.pressed.connect(_on_ad_shortcut_pressed)
	_home_shortcuts.add_child(_ad_btn)

	_ad_sunburst = _HubSunburst.new()
	_ad_sunburst.set_anchors_preset(Control.PRESET_CENTER)
	_ad_sunburst.offset_left = -64
	_ad_sunburst.offset_top = -68
	_ad_sunburst.offset_right = 64
	_ad_sunburst.offset_bottom = 60
	_ad_sunburst.show_behind_parent = true
	_ad_sunburst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_btn.add_child(_ad_sunburst)

	_ad_gloss = Panel.new()
	var ag_sb := StyleBoxFlat.new()
	ag_sb.bg_color = Color(1.0, 0.992, 0.96, 0.54)
	ag_sb.set_corner_radius_all(5)
	_ad_gloss.add_theme_stylebox_override("panel", ag_sb)
	_ad_gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_ad_gloss.offset_left = 12
	_ad_gloss.offset_top = 5
	_ad_gloss.offset_right = -12
	_ad_gloss.offset_bottom = 12
	_ad_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_btn.add_child(_ad_gloss)

	_ad_ticket_ic = TextureRect.new()
	_ad_ticket_ic.texture = load("res://assets/ui/hub/icons/icon_ticket.webp") as Texture2D
	_ad_ticket_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ad_ticket_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ad_ticket_ic.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ad_ticket_ic.offset_left = -30
	_ad_ticket_ic.offset_top = -18
	_ad_ticket_ic.offset_right = 30
	_ad_ticket_ic.offset_bottom = 44
	_ad_ticket_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_btn.add_child(_ad_ticket_ic)

	# Small ▶ badge pinned on the ticket icon
	_ad_play_badge = Panel.new()
	var pb_sb := StyleBoxFlat.new()
	pb_sb.bg_color = Color("#FF6B2B")
	pb_sb.border_color = Color("#5C403B")
	pb_sb.set_border_width_all(2)
	pb_sb.set_corner_radius_all(12)
	_ad_play_badge.add_theme_stylebox_override("panel", pb_sb)
	_ad_play_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_ad_play_badge.offset_left = -28
	_ad_play_badge.offset_top = -12
	_ad_play_badge.offset_right = -2
	_ad_play_badge.offset_bottom = 14
	_ad_play_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_btn.add_child(_ad_play_badge)

	var p_tri := Polygon2D.new()
	p_tri.color = Color.WHITE
	p_tri.polygon = PackedVector2Array([Vector2(9, 6), Vector2(19, 13), Vector2(9, 20)])
	p_tri.antialiased = true
	_ad_play_badge.add_child(p_tri)

	_ad_fx = _AdShortcutFX.new()
	_ad_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ad_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_btn.add_child(_ad_fx)

	_ad_burst = CPUParticles2D.new()
	_ad_burst.position = Vector2(49, 24)
	_ad_burst.one_shot = true
	_ad_burst.emitting = false
	_ad_burst.amount = 18
	_ad_burst.lifetime = 0.70
	_ad_burst.explosiveness = 0.90
	_ad_burst.spread = 180.0
	_ad_burst.initial_velocity_min = 65.0
	_ad_burst.initial_velocity_max = 150.0
	_ad_burst.gravity = Vector2(0, 180)
	_ad_burst.scale_amount_min = 4.0
	_ad_burst.scale_amount_max = 8.0
	_ad_burst.color = Color("#FFD166")
	_ad_btn.add_child(_ad_burst)

	_ad_lbl = Label.new()
	_ad_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_ad_lbl.offset_top = -36
	_ad_lbl.offset_bottom = -6
	_ad_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ad_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		_ad_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	_ad_lbl.add_theme_font_size_override("font_size", 16)
	_ad_lbl.add_theme_color_override("font_color", Color.WHITE)
	_ad_lbl.add_theme_color_override("font_outline_color", Color("#5C403B"))
	_ad_lbl.add_theme_constant_override("outline_size", 5)
	_ad_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_btn.add_child(_ad_lbl)

	_refresh_home_shortcuts()


func _refresh_home_shortcuts() -> void:
	if _login_btn == null or _ad_btn == null:
		return
	var l_lbl := _login_btn.get_node_or_null("LoginLbl") as Label
	if l_lbl != null:
		l_lbl.text = SaveManager.tr_text("7 NGÀY", "LOGIN")
	if _login_dot != null:
		_login_dot.visible = not SaveManager.is_daily_login_claimed_today()

	var left := SaveManager.ticket_ads_left()
	var avail := left > 0 and not _ad_pending
	_ad_btn.disabled = _ad_pending
	_ad_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if avail else Control.CURSOR_ARROW
	_ad_sunburst.visible = avail
	_ad_fx.visible = avail
	_ad_play_badge.visible = avail
	_ad_gloss.modulate.a = 1.0 if avail else 0.55
	_ad_ticket_ic.modulate = Color.WHITE if avail else Color(0.88, 0.85, 0.82, 0.72)
	_ad_lbl.text = "+1 (%d/2)" % left if left > 0 else "0/2"
	_ad_lbl.add_theme_color_override("font_color", Color.WHITE if avail else Color("#8A7A72"))
	_ad_lbl.add_theme_color_override("font_outline_color", Color("#5C403B") if avail else Color("#FFF8EE"))

	var asb := StyleBoxFlat.new()
	asb.bg_color = Color("#FF9D22") if avail else Color("#E4DCD5")
	asb.border_color = Color("#5C403B")
	asb.border_width_left = 3
	asb.border_width_top = 3
	asb.border_width_right = 3
	asb.border_width_bottom = 6
	asb.set_corner_radius_all(20)
	asb.shadow_color = Color("#5C403B", 0.24)
	asb.shadow_size = 6
	asb.shadow_offset = Vector2(0, 3)
	var asbh := asb.duplicate() as StyleBoxFlat
	asbh.bg_color = Color("#FFAE3A") if avail else Color("#E4DCD5")
	var asbp := asb.duplicate() as StyleBoxFlat
	asbp.bg_color = Color("#E68012") if avail else Color("#DDD3CA")
	asbp.border_width_bottom = 3 if avail else 5
	asbp.shadow_size = 2 if avail else 4
	asbp.shadow_offset = Vector2(0, 1) if avail else Vector2(0, 2)
	_ad_btn.add_theme_stylebox_override("normal", asb)
	_ad_btn.add_theme_stylebox_override("hover", asbh)
	_ad_btn.add_theme_stylebox_override("pressed", asbp)
	_ad_btn.add_theme_stylebox_override("disabled", asb)


func _on_ad_shortcut_pressed() -> void:
	if _ad_pending:
		return
	SoundManager.play_sfx("sfx_ui_click")
	if SaveManager.ticket_ads_left() <= 0:
		_show_home_toast(SaveManager.tr_text("Đã nhận hết 2/2 vé miễn phí hôm nay!", "Claimed all 2/2 free tickets today!"))
		return
	_ad_pending = true
	_refresh_home_shortcuts()
	var hint := SaveManager.tr_text("Phần thưởng: +1 Vé Gacha", "Reward: +1 Gacha Ticket")
	var opened := MockAdPopup.show_ad(self, hint, func() -> void:
		_ad_pending = false
		if SaveManager.claim_ad_ticket():
			SoundManager.play_sfx("sfx_coin_collect")
			if _ad_burst != null:
				_ad_burst.restart()
				_ad_burst.emitting = true
			_show_home_toast(SaveManager.tr_text("+1 Vé Gacha!", "+1 Gacha Ticket!"))
		refresh_currencies()
	)
	if not opened:
		_ad_pending = false
		_refresh_home_shortcuts()


func _show_home_toast(msg: String) -> void:
	var old := $HomePage.get_node_or_null("HomeToast")
	if old != null:
		old.queue_free()
	var toast := PanelContainer.new()
	toast.name = "HomeToast"
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#FFF9EE")
	tsb.border_color = Color("#5C403B")
	tsb.set_border_width_all(2)
	tsb.border_width_bottom = 4
	tsb.set_corner_radius_all(18)
	tsb.content_margin_left = 18
	tsb.content_margin_right = 18
	tsb.content_margin_top = 8
	tsb.content_margin_bottom = 8
	toast.add_theme_stylebox_override("panel", tsb)
	var lbl := Label.new()
	lbl.text = msg
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color("#5C403B"))
	toast.add_child(lbl)
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.offset_left = -210
	toast.offset_top = 132
	toast.offset_right = 210
	toast.offset_bottom = 176
	$HomePage.add_child(toast)
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(toast, "modulate:a", 0.0, 0.3)
	tw.tween_callback(toast.queue_free)


class _SunDustMotes extends Control:
	var _t := 0.0
	var _seeds := [
		Vector4(0.10, 0.08, 0.016, 2.2),
		Vector4(0.22, 0.14, 0.013, 2.6),
		Vector4(0.06, 0.20, 0.018, 2.0),
		Vector4(0.32, 0.12, 0.014, 2.4),
		Vector4(0.18, 0.26, 0.015, 2.1),
		Vector4(0.38, 0.22, 0.012, 2.3),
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
			var p := fmod(_t * s.z + float(i) * 0.21, 1.0)
			# Drift gently down-right near top-left window
			var nx := s.x + p * 0.20 + sin(_t * 0.8 + float(i)) * 0.010
			var ny := s.y + p * 0.22
			var a := sin(p * PI) * 0.26
			var pt := Vector2(nx * sz.x, ny * sz.y)
			draw_circle(pt, s.w + 1.5, Color(1.0, 0.94, 0.74, a * 0.35))
			draw_circle(pt, s.w, Color(1.0, 0.98, 0.88, a))


class _CalendarGiftIcon extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var box := Rect2(Vector2(4, 8), Vector2(w - 8, h - 12))
		# Soft cream calendar body
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#FFFDF8")
		sb.border_color = Color("#5C403B")
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 4
		sb.set_corner_radius_all(9)
		draw_style_box(sb, box)
		# Coral red top header strip
		var hdr_sb := StyleBoxFlat.new()
		hdr_sb.bg_color = Color("#EB6A5B")
		hdr_sb.border_color = Color("#5C403B")
		hdr_sb.border_width_left = 2
		hdr_sb.border_width_top = 2
		hdr_sb.border_width_right = 2
		hdr_sb.border_width_bottom = 2
		hdr_sb.corner_radius_top_left = 9
		hdr_sb.corner_radius_top_right = 9
		draw_style_box(hdr_sb, Rect2(box.position, Vector2(box.size.x, 15)))
		# Two little calendar rings
		for rx in [box.position.x + 11.0, box.end.x - 11.0]:
			draw_line(Vector2(rx, 4), Vector2(rx, 13), Color("#5C403B"), 4.0, true)
			draw_line(Vector2(rx, 5), Vector2(rx, 12), Color("#FFE2A8"), 2.0, true)
		# Cute "7" number in center
		var font: Font = load("res://assets/fonts/NunitoBlack.tres") if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres") else ThemeDB.fallback_font
		draw_string(font, Vector2(box.position.x, box.end.y - 7.0), "7", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 22, Color("#5C403B"))


class _HubSunburst extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r_out := minf(size.x, size.y) * 0.49
		var r_in := r_out * 0.22
		draw_circle(c, r_out * 0.78, Color(1.0, 0.84, 0.30, 0.28))
		draw_circle(c, r_out * 0.52, Color(1.0, 0.94, 0.58, 0.34))
		var rays := 12
		var half_a := TAU / float(rays) * 0.25
		for i in range(rays):
			var a := TAU * float(i) / float(rays)
			var pts := PackedVector2Array([
				c + Vector2(cos(a - half_a * 0.5), sin(a - half_a * 0.5)) * r_in,
				c + Vector2(cos(a - half_a), sin(a - half_a)) * r_out,
				c + Vector2(cos(a + half_a), sin(a + half_a)) * r_out,
				c + Vector2(cos(a + half_a * 0.5), sin(a + half_a * 0.5)) * r_in,
			])
			draw_colored_polygon(pts, Color(1.0, 0.88, 0.38, 0.36))


class _AdShortcutFX extends Control:
	var t := 0.0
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
		var w := size.x
		var h := size.y
		# Diagonal shine sweep across button face
		var sweep := fmod(t * 0.62, 1.65)
		if sweep < 1.0:
			var sx := lerpf(-22.0, w + 22.0, sweep)
			var pts := PackedVector2Array([
				Vector2(sx - 10.0, 5.0),
				Vector2(sx + 10.0, 5.0),
				Vector2(sx - 8.0, h - 8.0),
				Vector2(sx - 28.0, h - 8.0),
			])
			draw_colored_polygon(pts, Color(1.0, 0.99, 0.92, 0.34 * sin(sweep * PI)))
		# 4 bright twinkling 4-pt stars around the shortcut
		var spots := [
			Vector2(4.0, -8.0),
			Vector2(w - 4.0, -10.0),
			Vector2(-4.0, h * 0.55),
			Vector2(w + 4.0, h * 0.62),
		]
		for i in range(spots.size()):
			var tw := 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 5.2 + float(i) * 1.7))
			_draw_star4(spots[i], 5.0 + tw * 5.0, Color(1.0, 0.95, 0.58, tw))
