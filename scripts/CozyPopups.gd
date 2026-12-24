extends CanvasLayer
class_name CozyPopups

signal victory_next_requested(next_level: int)
signal victory_replay_requested
signal victory_map_requested
signal victory_x2_requested
signal pause_resume_requested
signal pause_replay_requested
signal pause_map_requested
signal pause_home_requested
signal settings_dev_requested
signal daily_claimed(day_idx: int)

const HUB_DIR := "res://assets/ui/hub/"
const SHELF_DIR := "res://assets/ui/shelf/"
const FX_DIR := "res://assets/ui/status_fx/"
const SILHOUETTE_SHADOW_SHADER := preload("res://shaders/cat_silhouette_shadow.gdshader")

var victory_overlay: Control = null
var pause_overlay: Control = null
var settings_overlay: Control = null
var daily_overlay: Control = null

var _vic_lvl_lbl: Label = null
var _vic_stars: Array[TextureRect] = []
var _vic_fish_lbl: Label = null
var _vic_pts_lbl: Label = null
var _vic_x2_btn: Button = null
var _vic_next_btn: Button = null
var _vic_map_btn: Button = null
var _vic_last_level: int = 1
var _vic_last_fish: int = 65
var _vic_x2_claimed: bool = false

var _pause_music_btn: Button = null
var _pause_sound_btn: Button = null
var _pause_zzz_root: Node2D = null

var _bgm_slider: HSlider = null
var _sfx_slider: HSlider = null
var _rays_btn: Button = null
var _lang_vi_btn: Button = null
var _lang_en_btn: Button = null

var _daily_claim_btn: Button = null
var _daily_cards: Array[PanelContainer] = []
var _daily_day: int = 2
var _daily_claimed_today: bool = false

var _time: float = 0.0


func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _make_shadow_mat(alpha: float = 0.25) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SILHOUETTE_SHADOW_SHADER
	m.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
	m.set_shader_parameter("feather_px", 2.4)
	m.set_shader_parameter("shadow_color", Color("#5A426E"))
	m.set_shader_parameter("shadow_alpha", alpha)
	return m


func _make_panel_style(bg: Color, border: Color, rad: int = 24, bw_bot: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.border_width_bottom = bw_bot
	sb.set_corner_radius_all(rad)
	sb.set_content_margin_all(18)
	sb.shadow_color = Color("#4E3961", 0.30)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 8)
	return sb


func _ready() -> void:
	layer = 40
	_build_victory()
	_build_pause()
	_build_settings()
	_build_daily_login()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_relayout_all)
	call_deferred("_relayout_all")


func _make_shell(title_text: String, close_callback: Callable = Callable()) -> Dictionary:
	var ov := ColorRect.new()
	ov.theme = CozyUITheme.get_theme()
	ov.color = Color("#3A2C48", 0.56)
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	ov.visible = false
	add_child(ov)

	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(holder)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_panel_style(Color("#FFF8F0"), Color("#8C624A"), 28, 8))
	holder.add_child(card)

	# Subtle warm paw-print watermark corners inside every popup card (matching mockups)
	var paw_bg := Control.new()
	paw_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(paw_bg)
	var paw_tex := _tex(HUB_DIR + "icons/paw_circle.webp")
	if paw_tex != null:
		for anc in [
			[Control.PRESET_TOP_LEFT, 8, 22, 34, 48],
			[Control.PRESET_TOP_RIGHT, -34, 22, -8, 48],
			[Control.PRESET_BOTTOM_LEFT, 8, -36, 34, -10],
			[Control.PRESET_BOTTOM_RIGHT, -34, -36, -8, -10],
		]:
			var pp := TextureRect.new()
			pp.texture = paw_tex
			pp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pp.set_anchors_preset(anc[0])
			pp.offset_left = anc[1]
			pp.offset_top = anc[2]
			pp.offset_right = anc[3]
			pp.offset_bottom = anc[4]
			pp.modulate = Color("#D5BDA6", 0.34)
			pp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			paw_bg.add_child(pp)

	var plaque_sh := TextureRect.new()
	plaque_sh.texture = _tex(HUB_DIR + "icons/plaque_small.webp")
	plaque_sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plaque_sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plaque_sh.material = _make_shadow_mat(0.28)
	plaque_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(plaque_sh)

	var plaque := TextureRect.new()
	plaque.texture = _tex(HUB_DIR + "icons/plaque_small.webp")
	plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plaque.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(plaque)

	var title_lbl := Label.new()
	title_lbl.text = title_text
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 32)
	title_lbl.add_theme_color_override("font_color", Color("#5C3D34"))
	title_lbl.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	title_lbl.add_theme_constant_override("outline_size", 4)
	plaque.add_child(title_lbl)

	var close_btn: TextureButton = null
	if close_callback.is_valid():
		close_btn = TextureButton.new()
		close_btn.texture_normal = _tex(HUB_DIR + "icons/btn_close.webp")
		close_btn.ignore_texture_size = true
		close_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		close_btn.pressed.connect(func() -> void:
			if has_node("/root/SoundManager"):
				SoundManager.play_ui("ui_click")
			close_callback.call()
		)
		holder.add_child(close_btn)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	card.add_child(body)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 26)
	body.add_child(spacer)

	ov.set_meta("holder", holder)
	ov.set_meta("card", card)
	ov.set_meta("plaque", plaque)
	ov.set_meta("plaque_sh", plaque_sh)
	ov.set_meta("title_lbl", title_lbl)
	if close_btn != null:
		ov.set_meta("close_btn", close_btn)
	return {"overlay": ov, "holder": holder, "card": card, "plaque": plaque, "body": body}


func _build_victory() -> void:
	var s := _make_shell("VICTORY!")
	victory_overlay = s["overlay"]
	var v_title: Label = victory_overlay.get_meta("title_lbl")
	v_title.add_theme_color_override("font_color", Color("#FFF3BA"))
	v_title.add_theme_color_override("font_outline_color", Color("#6E4234"))
	v_title.add_theme_constant_override("outline_size", 7)
	v_title.add_theme_font_size_override("font_size", 36)
	var holder: Control = s["holder"]
	var body: VBoxContainer = s["body"]

	# 2 celebratory peeking cats behind the top plaque + crown on grey cat!
	var cat_l := TextureRect.new()
	cat_l.texture = _tex(HUB_DIR + "cats/cat_peek_calico.webp")
	cat_l.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cat_l.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cat_l.position = Vector2(20, -148)
	cat_l.size = Vector2(180, 148)
	cat_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(cat_l)
	holder.move_child(cat_l, 0)

	var cat_r := TextureRect.new()
	cat_r.texture = _tex(HUB_DIR + "cats/cat_peek_grey.webp")
	cat_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cat_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cat_r.position = Vector2(218, -146)
	cat_r.size = Vector2(182, 146)
	cat_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(cat_r)
	holder.move_child(cat_r, 0)

	var crown := TextureRect.new()
	crown.texture = _tex(HUB_DIR + "icons/icon_crown.webp")
	crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crown.position = Vector2(78, -6)
	crown.size = Vector2(46, 38)
	crown.rotation_degrees = 10.0
	crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cat_r.add_child(crown)

	# Confetti & sparkles around peeking cats
	for fd in [
		["sparkle_gold", Vector2(8, -126), Vector2(36, 36), Color.WHITE],
		["sparkle_gold", Vector2(380, -118), Vector2(38, 38), Color.WHITE],
		["confetti_pink", Vector2(190, -162), Vector2(26, 26), Color("#FF8FA3")],
		["confetti_pink", Vector2(246, -158), Vector2(24, 24), Color("#7EE0A6")],
		["confetti_pink", Vector2(342, -142), Vector2(22, 22), Color("#BFA2F5")],
	]:
		var fx := TextureRect.new()
		fx.texture = _tex(HUB_DIR + "fx/%s.webp" % fd[0])
		fx.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fx.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fx.position = fd[1]
		fx.size = fd[2]
		fx.modulate = fd[3]
		fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(fx)

	_vic_lvl_lbl = Label.new()
	_vic_lvl_lbl.text = "LVL 3"
	_vic_lvl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vic_lvl_lbl.add_theme_font_size_override("font_size", 26)
	_vic_lvl_lbl.add_theme_color_override("font_color", Color("#5C3D34"))
	body.add_child(_vic_lvl_lbl)

	# 3 Big 2.5D Stars (center raised & 1.18x bigger)
	var stars_box := Control.new()
	stars_box.custom_minimum_size = Vector2(320, 108)
	body.add_child(stars_box)
	_vic_stars.clear()
	for i in range(3):
		var st := TextureRect.new()
		st.texture = _tex(HUB_DIR + "icons/icon_star_gold.webp")
		st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sz := Vector2(102, 102) if i == 1 else Vector2(84, 84)
		var x := 129.0 if i == 1 else (36.0 if i == 0 else 240.0)
		var y := -2.0 if i == 1 else 18.0
		st.size = sz
		st.position = Vector2(x, y)
		stars_box.add_child(st)
		_vic_stars.append(st)

	# Reward box
	var rew_panel := PanelContainer.new()
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color("#FFF0DC")
	rsb.border_color = Color("#E0C4A8")
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(20)
	rsb.set_content_margin_all(12)
	rew_panel.add_theme_stylebox_override("panel", rsb)
	body.add_child(rew_panel)

	var rvbox := VBoxContainer.new()
	rvbox.add_theme_constant_override("separation", 8)
	rew_panel.add_child(rvbox)

	var rrow := HBoxContainer.new()
	rrow.alignment = BoxContainer.ALIGNMENT_CENTER
	rrow.add_theme_constant_override("separation", 12)
	rvbox.add_child(rrow)

	var fish_ic := TextureRect.new()
	fish_ic.texture = _tex(HUB_DIR + "icons/icon_fish.webp")
	fish_ic.custom_minimum_size = Vector2(44, 38)
	fish_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fish_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rrow.add_child(fish_ic)

	_vic_fish_lbl = Label.new()
	_vic_fish_lbl.text = "+65"
	_vic_fish_lbl.add_theme_font_size_override("font_size", 30)
	_vic_fish_lbl.add_theme_color_override("font_color", Color("#5C3D34"))
	rrow.add_child(_vic_fish_lbl)

	_vic_x2_btn = Button.new()
	_vic_x2_btn.text = " x2"
	_vic_x2_btn.custom_minimum_size = Vector2(128, 48)
	_vic_x2_btn.icon = _tex(HUB_DIR + "icons/icon_ad_clap.webp")
	_vic_x2_btn.expand_icon = true
	CozyUITheme.apply_25d_button(_vic_x2_btn, "reward", 48.0)
	_vic_x2_btn.add_theme_font_size_override("font_size", 22)
	_vic_x2_btn.pressed.connect(func() -> void:
		if _vic_x2_claimed: return
		_vic_x2_claimed = true
		_vic_x2_btn.disabled = true
		victory_x2_requested.emit()
		_vic_fish_lbl.text = "+%d" % (_vic_last_fish * 2)
	)
	rrow.add_child(_vic_x2_btn)

	var pts_pill := PanelContainer.new()
	pts_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#CBEFD9")
	psb.border_color = Color("#74C295")
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(14)
	psb.content_margin_left = 18
	psb.content_margin_right = 18
	psb.content_margin_top = 4
	psb.content_margin_bottom = 4
	pts_pill.add_theme_stylebox_override("panel", psb)
	rvbox.add_child(pts_pill)

	_vic_pts_lbl = Label.new()
	_vic_pts_lbl.text = "+280 PTS"
	_vic_pts_lbl.add_theme_font_size_override("font_size", 18)
	_vic_pts_lbl.add_theme_color_override("font_color", Color("#3E7052"))
	pts_pill.add_child(_vic_pts_lbl)

	_vic_next_btn = Button.new()
	_vic_next_btn.text = "NEXT LVL"
	CozyUITheme.apply_25d_button(_vic_next_btn, "primary", 56.0)
	_vic_next_btn.add_theme_font_size_override("font_size", 24)
	_vic_next_btn.pressed.connect(func() -> void:
		victory_overlay.visible = false
		var next_id := LevelData.get_next_level_id(_vic_last_level)
		if next_id > 0:
			victory_next_requested.emit(next_id)
		else:
			victory_map_requested.emit()
	)
	body.add_child(_vic_next_btn)

	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", 12)
	body.add_child(sub)

	var rep_btn := Button.new()
	rep_btn.text = "REPLAY"
	rep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.apply_25d_button(rep_btn, "secondary", 48.0)
	rep_btn.pressed.connect(func() -> void:
		victory_overlay.visible = false
		victory_replay_requested.emit()
	)
	sub.add_child(rep_btn)

	_vic_map_btn = Button.new()
	_vic_map_btn.text = "MAP"
	_vic_map_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.apply_25d_button(_vic_map_btn, "secondary", 48.0)
	_vic_map_btn.pressed.connect(func() -> void:
		victory_overlay.visible = false
		victory_map_requested.emit()
	)
	sub.add_child(_vic_map_btn)


func _build_pause() -> void:
	var s := _make_shell("PAUSED", func() -> void:
		pause_overlay.visible = false
		pause_resume_requested.emit()
	)
	pause_overlay = s["overlay"]
	var holder: Control = s["holder"]
	var body: VBoxContainer = s["body"]

	# Sleeping cream beret cat perched cleanly right ON TOP of the PAUSED plaque!
	var sleep_cat := TextureRect.new()
	sleep_cat.texture = _tex(HUB_DIR + "cats/cat_sleep_cream_beret.webp")
	sleep_cat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sleep_cat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sleep_cat.position = Vector2(126, -172)
	sleep_cat.size = Vector2(174, 128)
	sleep_cat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(sleep_cat)

	_pause_zzz_root = Node2D.new()
	_pause_zzz_root.position = Vector2(138, -162)
	holder.add_child(_pause_zzz_root)
	var z_sp := Sprite2D.new()
	z_sp.texture = _tex(FX_DIR + "fx_zzz_cluster.webp")
	z_sp.scale = Vector2(0.56, 0.56)
	_pause_zzz_root.add_child(z_sp)

	# 2 True Round 2.5D Toggle Buttons (Music purple, Sound green)
	var t_row := HBoxContainer.new()
	t_row.alignment = BoxContainer.ALIGNMENT_CENTER
	t_row.add_theme_constant_override("separation", 28)
	body.add_child(t_row)

	var make_round_btn := func(bg_col: Color, border_col: Color, icon_p: String) -> Button:
		var b := Button.new()
		b.custom_minimum_size = Vector2(76, 76)
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg_col
		sb.border_color = border_col
		sb.border_width_left = 3
		sb.border_width_top = 3
		sb.border_width_right = 3
		sb.border_width_bottom = 6
		sb.set_corner_radius_all(38)
		sb.shadow_color = Color("#4E3961", 0.24)
		sb.shadow_size = 5
		sb.shadow_offset = Vector2(0, 3)
		b.add_theme_stylebox_override("normal", sb)
		var sbh := sb.duplicate() as StyleBoxFlat
		sbh.bg_color = bg_col.lightened(0.08)
		b.add_theme_stylebox_override("hover", sbh)
		var sbp := sb.duplicate() as StyleBoxFlat
		sbp.border_width_bottom = 2
		b.add_theme_stylebox_override("pressed", sbp)
		var ic := TextureRect.new()
		ic.texture = _tex(icon_p)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.position = Vector2(16, 14)
		ic.size = Vector2(44, 44)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		return b

	_pause_music_btn = make_round_btn.call(Color("#A98AE0"), Color("#5E4686"), HUB_DIR + "icons/icon_music.webp")
	_pause_music_btn.pressed.connect(func() -> void:
		if has_node("/root/SaveManager"):
			SaveManager.set_setting("bgm_enabled", not SaveManager.is_bgm_enabled())
		_refresh_audio_btns()
	)
	t_row.add_child(_pause_music_btn)

	_pause_sound_btn = make_round_btn.call(Color("#6EC48F"), Color("#427252"), HUB_DIR + "icons/icon_sound.webp")
	_pause_sound_btn.pressed.connect(func() -> void:
		if has_node("/root/SaveManager"):
			SaveManager.set_setting("sfx_enabled", not SaveManager.is_sfx_enabled())
		_refresh_audio_btns()
	)
	t_row.add_child(_pause_sound_btn)

	for pair in [
		["RESUME", "primary", func() -> void: pause_overlay.visible = false; pause_resume_requested.emit()],
		["REPLAY", "secondary", func() -> void: pause_overlay.visible = false; pause_replay_requested.emit()],
		["MAP", "reward", func() -> void: pause_overlay.visible = false; pause_map_requested.emit()],
		["HOME", "gold", func() -> void: pause_overlay.visible = false; pause_home_requested.emit()],
	]:
		var btn := Button.new()
		btn.text = pair[0]
		CozyUITheme.apply_25d_button(btn, pair[1], 56.0)
		btn.add_theme_font_size_override("font_size", 22)
		btn.pressed.connect(pair[2])
		body.add_child(btn)


func _build_settings() -> void:
	var s := _make_shell("SETTINGS", func() -> void:
		settings_overlay.visible = false
	)
	settings_overlay = s["overlay"]
	var holder: Control = s["holder"]
	var body: VBoxContainer = s["body"]

	# Black curious cat peeking over left shoulder of SETTINGS plaque
	var peek_cat := TextureRect.new()
	peek_cat.texture = _tex(HUB_DIR + "cats/cat_peek_black.webp")
	peek_cat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	peek_cat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	peek_cat.position = Vector2(2, -108)
	peek_cat.size = Vector2(138, 128)
	peek_cat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(peek_cat)

	# Helper to build cozy cream rows
	var make_row := func(icon_path: String, label_txt: String) -> HBoxContainer:
		var pc := PanelContainer.new()
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color("#FFF0DC")
		rsb.border_color = Color("#E0C8B0")
		rsb.set_border_width_all(2)
		rsb.set_corner_radius_all(18)
		rsb.content_margin_left = 14
		rsb.content_margin_right = 14
		rsb.content_margin_top = 10
		rsb.content_margin_bottom = 10
		pc.add_theme_stylebox_override("panel", rsb)
		body.add_child(pc)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		pc.add_child(hb)
		var ic := TextureRect.new()
		ic.texture = _tex(icon_path)
		ic.custom_minimum_size = Vector2(36, 36)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var lbl := Label.new()
		lbl.text = label_txt
		lbl.custom_minimum_size = Vector2(78, 0)
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.add_theme_color_override("font_color", Color("#5C3D34"))
		hb.add_child(lbl)
		return hb

	var r_bgm: HBoxContainer = make_row.call(HUB_DIR + "icons/icon_music.webp", "BGM")
	_bgm_slider = _make_paw_slider(Color("#B69AE8"))
	r_bgm.add_child(_bgm_slider)

	var r_sfx: HBoxContainer = make_row.call(HUB_DIR + "icons/icon_sound.webp", "SFX")
	_sfx_slider = _make_paw_slider(Color("#6EC48F"))
	r_sfx.add_child(_sfx_slider)

	var r_rays: HBoxContainer = make_row.call(HUB_DIR + "icons/icon_sun.webp", "RAYS")
	var rays_sp := Control.new()
	rays_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_rays.add_child(rays_sp)
	_rays_btn = Button.new()
	_rays_btn.text = "ON"
	_rays_btn.custom_minimum_size = Vector2(104, 40)
	CozyUITheme.apply_25d_button(_rays_btn, "primary", 40.0)
	_rays_btn.pressed.connect(func() -> void:
		if has_node("/root/SaveManager"):
			var on := not SaveManager.is_fx_enabled()
			SaveManager.set_setting("fx_enabled", on)
			_rays_btn.text = "ON" if on else "OFF"
			CozyUITheme.apply_25d_button(_rays_btn, "primary" if on else "secondary", 40.0)
	)
	r_rays.add_child(_rays_btn)

	var r_lang: HBoxContainer = make_row.call(HUB_DIR + "icons/icon_globe.webp", "LANG")
	var lang_sp := Control.new()
	lang_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_lang.add_child(lang_sp)
	_lang_vi_btn = Button.new()
	_lang_vi_btn.text = "VI"
	_lang_vi_btn.custom_minimum_size = Vector2(64, 40)
	CozyUITheme.apply_25d_button(_lang_vi_btn, "gold", 40.0)
	_lang_vi_btn.pressed.connect(func() -> void:
		if has_node("/root/SaveManager"):
			SaveManager.set_setting("locale", "vi")
		_refresh_lang_btns()
	)
	r_lang.add_child(_lang_vi_btn)
	_lang_en_btn = Button.new()
	_lang_en_btn.text = "EN"
	_lang_en_btn.custom_minimum_size = Vector2(64, 40)
	CozyUITheme.apply_25d_button(_lang_en_btn, "secondary", 40.0)
	_lang_en_btn.pressed.connect(func() -> void:
		if has_node("/root/SaveManager"):
			SaveManager.set_setting("locale", "en")
		_refresh_lang_btns()
	)
	r_lang.add_child(_lang_en_btn)

	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 14)
	body.add_child(bot)

	var reset_btn := Button.new()
	reset_btn.text = "RESET"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.apply_25d_button(reset_btn, "secondary", 48.0)
	var rs_sb := reset_btn.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	rs_sb.bg_color = Color("#F0947C")
	rs_sb.border_color = Color("#9B4B39")
	reset_btn.add_theme_stylebox_override("normal", rs_sb)
	reset_btn.add_theme_color_override("font_color", Color.WHITE)
	reset_btn.add_theme_color_override("font_outline_color", Color("#7D3A2A"))
	reset_btn.add_theme_constant_override("outline_size", 3)
	reset_btn.pressed.connect(func() -> void:
		settings_overlay.visible = false
	)
	bot.add_child(reset_btn)

	var cred_btn := Button.new()
	cred_btn.text = "CREDITS"
	cred_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.apply_25d_button(cred_btn, "secondary", 48.0)
	cred_btn.pressed.connect(func() -> void:
		settings_overlay.visible = false
		settings_dev_requested.emit()
	)
	bot.add_child(cred_btn)


func _make_paw_slider(fill_col: Color) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.value = 78.0
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#E5D4C2")
	bg.set_corner_radius_all(10)
	bg.content_margin_top = 8
	bg.content_margin_bottom = 8
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(10)
	sl.add_theme_stylebox_override("slider", bg)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
	var paw := _tex(HUB_DIR + "icons/paw_circle.webp")
	if paw != null:
		var paw_img := paw.get_image()
		if paw_img != null and not paw_img.is_empty():
			var small_img := paw_img.duplicate() as Image
			if small_img.is_compressed():
				small_img.decompress()
			small_img.resize(44, 44, Image.INTERPOLATE_LANCZOS)
			var small_paw := ImageTexture.create_from_image(small_img)
			sl.add_theme_icon_override("grabber", small_paw)
			sl.add_theme_icon_override("grabber_highlight", small_paw)
		else:
			sl.add_theme_icon_override("grabber", paw)
			sl.add_theme_icon_override("grabber_highlight", paw)
	return sl


func _build_daily_login() -> void:
	var s := _make_shell("DAILY LOGIN", func() -> void:
		daily_overlay.visible = false
	)
	daily_overlay = s["overlay"]
	var holder: Control = s["holder"]
	var body: VBoxContainer = s["body"]

	# Happy orange tabby peeking right above plaque
	var org_cat := TextureRect.new()
	org_cat.texture = _tex(HUB_DIR + "cats/cat_peek_orange.webp")
	org_cat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	org_cat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	org_cat.position = Vector2(124, -158)
	org_cat.size = Vector2(174, 150)
	org_cat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(org_cat)
	holder.move_child(org_cat, 0)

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
	_daily_cards.clear()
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
		_daily_cards.append(card)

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

	_daily_claim_btn = Button.new()
	_daily_claim_btn.text = "CLAIM"
	CozyUITheme.apply_25d_button(_daily_claim_btn, "primary", 56.0)
	_daily_claim_btn.add_theme_font_size_override("font_size", 24)
	_daily_claim_btn.pressed.connect(func() -> void:
		if _daily_claimed_today:
			daily_overlay.visible = false
			return
		_daily_claimed_today = true
		_daily_claim_btn.text = "CLAIMED!"
		_daily_claim_btn.disabled = true
		if has_node("/root/SaveManager"):
			SaveManager.add_booster("hint", 1)
		daily_claimed.emit(_daily_day)
		daily_overlay.visible = false
	)
	body.add_child(_daily_claim_btn)


func _refresh_audio_btns() -> void:
	if not has_node("/root/SaveManager"):
		return
	_pause_music_btn.modulate = Color.WHITE if SaveManager.is_bgm_enabled() else Color(0.7, 0.7, 0.75, 0.85)
	_pause_sound_btn.modulate = Color.WHITE if SaveManager.is_sfx_enabled() else Color(0.7, 0.7, 0.75, 0.85)


func _refresh_lang_btns() -> void:
	var is_vi := (SaveManager.get_locale() == "vi") if has_node("/root/SaveManager") else true
	CozyUITheme.apply_25d_button(_lang_vi_btn, "gold" if is_vi else "secondary", 40.0)
	CozyUITheme.apply_25d_button(_lang_en_btn, "secondary" if is_vi else "gold", 40.0)


func show_victory(result: Dictionary, animate: bool = true) -> void:
	_vic_last_level = int(result.get("level_id", 1))
	var has_next := LevelData.get_next_level_id(_vic_last_level) > 0
	_vic_next_btn.text = "NEXT LVL" if has_next else "MAP"
	_vic_map_btn.visible = has_next
	var stars := int(result.get("stars", 3))
	_vic_last_fish = int(result.get("fish_reward", 65))
	_vic_x2_claimed = false
	_vic_lvl_lbl.text = "LVL %d" % _vic_last_level
	_vic_fish_lbl.text = "+%d" % _vic_last_fish
	_vic_pts_lbl.text = "+%d PTS" % (_vic_last_level * 80 + stars * 40)
	_vic_x2_btn.disabled = false
	var on_t := _tex(HUB_DIR + "icons/icon_star_gold.webp")
	var off_t := _tex(HUB_DIR + "icons/icon_star_empty.webp")
	for i in range(3):
		_vic_stars[i].texture = on_t if i < stars else off_t
	_open(victory_overlay, animate)


func show_pause(animate: bool = true) -> void:
	_refresh_audio_btns()
	_open(pause_overlay, animate)


func show_settings(animate: bool = true) -> void:
	_refresh_lang_btns()
	if has_node("/root/SaveManager") and _rays_btn != null:
		var on := SaveManager.is_fx_enabled()
		_rays_btn.text = "ON" if on else "OFF"
		CozyUITheme.apply_25d_button(_rays_btn, "primary" if on else "secondary", 40.0)
	_open(settings_overlay, animate)


func show_daily_login(animate: bool = true) -> void:
	_open(daily_overlay, animate)


func hide_all() -> void:
	for ov in [victory_overlay, pause_overlay, settings_overlay, daily_overlay]:
		if ov != null:
			ov.visible = false


func _open(ov: Control, animate: bool) -> void:
	if ov == null: return
	ov.visible = true
	_relayout_all()
	var holder: Control = ov.get_meta("holder")
	if animate:
		holder.pivot_offset = holder.size * 0.5
		holder.scale = Vector2(0.84, 0.84)
		var tw := create_tween()
		tw.tween_property(holder, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		holder.scale = Vector2.ONE


func _relayout_all() -> void:
	if get_viewport() == null: return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0: return
	var card_w := clampf(vp.x * 0.82, 360.0, 424.0)
	for ov in [victory_overlay, pause_overlay, settings_overlay, daily_overlay]:
		if ov == null: continue
		ov.position = Vector2.ZERO
		ov.size = vp
		var holder: Control = ov.get_meta("holder")
		var card: PanelContainer = ov.get_meta("card")
		var plaque: TextureRect = ov.get_meta("plaque")
		var plaque_sh: TextureRect = ov.get_meta("plaque_sh")
		var title_lbl: Label = ov.get_meta("title_lbl")
		var close_btn: TextureButton = ov.get_meta("close_btn", null) if ov.has_meta("close_btn") else null
		card.custom_minimum_size.x = card_w
		card.reset_size()
		holder.size = card.size
		holder.position = Vector2((vp.x - card.size.x) * 0.5, (vp.y - card.size.y) * 0.5 + 32.0)
		var pw := card_w * 0.78
		var ph := pw * 0.44
		plaque.size = Vector2(pw, ph)
		plaque.position = Vector2((card_w - pw) * 0.5, -ph * 0.62)
		plaque_sh.size = plaque.size
		plaque_sh.position = plaque.position + Vector2(3, 6)
		title_lbl.position = Vector2(0, ph * 0.26)
		title_lbl.size = Vector2(pw, ph * 0.54)
		if close_btn != null:
			close_btn.size = Vector2(56, 56)
			close_btn.position = Vector2(card_w - 36, -20)


func _process(delta: float) -> void:
	_time += delta
	if _pause_zzz_root != null and pause_overlay != null and pause_overlay.visible:
		_pause_zzz_root.position.y = -162.0 + sin(_time * 2.4) * 5.0
