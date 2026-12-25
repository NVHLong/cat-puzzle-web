extends Control
class_name WorldMapPage

signal back_pressed
signal level_selected(level_id: int)

const HUB_DIR := "res://assets/ui/hub/"
const SHELF_DIR := "res://assets/ui/shelf/"
const BG_FLOOR_DIR := "res://assets/backgrounds/floors/"
const BG_PROP_DIR := "res://assets/backgrounds/corner_props/"
const MAP_THEMES_DIR := "res://assets/ui/map_themes/"
const SILHOUETTE_SHADOW_SHADER := preload("res://shaders/cat_silhouette_shadow.gdshader")

const ROW_STEP := 152.0
const TOP_PAD := 250.0
const BOTTOM_PAD := 190.0
const THEME_CYCLE := ["sunny_cream", "cozy_lavender", "matcha_balcony", "starry_room"]

# Distinct non-repeating prop sets per zone (no duplicated slippers/blankets across adjacent views)
const THEME_VISUALS := {
	"sunny_cream": {
		"name_vi": "Phòng Nắng Sớm",
		"name_en": "Sunny Cream",
		"hand_bg": MAP_THEMES_DIR + "map_sunny_cream.webp",
		"floor": BG_FLOOR_DIR + "floor_sunny_cream.webp",
		"tint": Color("#FFEAD0"),
		"blend": Color("#F5D8B6"),
		"ribbon_bg": Color("#FDE4B0"),
		"ribbon_fold": Color("#D9B273"),
		"divider_style": "wood_wave",
		"props": [
			{"tex": BG_PROP_DIR + "prop_yarn_basket.webp", "rel_idx": 1, "side": -1, "size": 96.0},
			{"tex": BG_PROP_DIR + "prop_pink_slippers.webp", "rel_idx": 3, "side": 1, "size": 88.0},
		],
	},
	"cozy_lavender": {
		"name_vi": "Phòng Oải Hương",
		"name_en": "Cozy Lavender",
		"hand_bg": MAP_THEMES_DIR + "map_cozy_lavender.webp",
		"floor": BG_FLOOR_DIR + "floor_cozy_lavender.webp",
		"tint": Color("#EFE3FA"),
		"blend": Color("#DECBE8"),
		"ribbon_bg": Color("#E6D5FA"),
		"ribbon_fold": Color("#BEA4DE"),
		"divider_style": "rug_scallop",
		"props": [
			{"tex": BG_PROP_DIR + "prop_folded_blanket.webp", "rel_idx": 2, "side": -1, "size": 98.0},
			{"tex": BG_PROP_DIR + "prop_cream_curtain.webp", "rel_idx": 4, "side": 1, "size": 108.0, "no_oval": true},
		],
	},
	"matcha_balcony": {
		"name_vi": "Ban Công Matcha",
		"name_en": "Matcha Balcony",
		"hand_bg": MAP_THEMES_DIR + "map_matcha_balcony.webp",
		"floor": BG_FLOOR_DIR + "floor_matcha_balcony.webp",
		"tint": Color("#E1F2E3"),
		"blend": Color("#C7E3CB"),
		"ribbon_bg": Color("#C9EDD3"),
		"ribbon_fold": Color("#94C7A3"),
		"divider_style": "leaf_sill",
		"props": [
			{"tex": BG_PROP_DIR + "prop_monstera_leaves.webp", "rel_idx": 1, "side": -1, "size": 104.0},
			{"tex": BG_PROP_DIR + "prop_fern_pot.webp", "rel_idx": 3, "side": 1, "size": 96.0},
		],
	},
	"starry_room": {
		"name_vi": "Phòng Đêm Sao",
		"name_en": "Starry Room",
		"hand_bg": MAP_THEMES_DIR + "map_starry_room.webp",
		"floor": BG_FLOOR_DIR + "floor_starry_room.webp",
		"tint": Color("#C7D0F2"),
		"blend": Color("#B0BCE6"),
		"ribbon_bg": Color("#D0D9FF"),
		"ribbon_fold": Color("#9DA9E0"),
		"divider_style": "cloud_puff",
		"props": [
			{"tex": BG_PROP_DIR + "prop_moon_pillow.webp", "rel_idx": 1, "side": -1, "size": 96.0},
			{"tex": BG_PROP_DIR + "prop_star_lamp.webp", "rel_idx": 3, "side": 1, "size": 86.0, "bedside_table": true},
		],
	},
}

var _scroll: ScrollContainer = null
var _canvas: Control = null
var _bg_layer: Control = null
var _props_layer: Control = null
var _path_drawer: _DashedPathDrawer = null
var _nodes_layer: Control = null
var _chests_layer: Control = null
var _tooltip_layer: Control = null

var _top_bar: Control = null
var _fish_lbl: Label = null
var _star_lbl: Label = null
var _plaque_lbl: Label = null

var _pin_node: Control = null
var _node_meta: Array[Dictionary] = []
var _chest_meta: Array[Dictionary] = []
var _zone_banners: Array[Dictionary] = []
var _active_tooltip: Control = null
var _tooltip_tween: Tween = null
var _toast_node: Control = null
var _toast_tween: Tween = null

var _current_id: int = 1
var _time: float = 0.0
var _last_vp_w: float = 0.0
var _needs_auto_scroll: bool = true


func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _make_shadow_mat(alpha: float = 0.24) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SILHOUETTE_SHADOW_SHADER
	m.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
	m.set_shader_parameter("feather_px", 2.4)
	m.set_shader_parameter("shadow_color", Color("#5A426E"))
	m.set_shader_parameter("shadow_alpha", alpha)
	return m


func _ready() -> void:
	theme = CozyUITheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_resized)
	if has_node("/root/SaveManager"):
		SaveManager.currency_changed.connect(_refresh_top_counters)
		SaveManager.settings_changed.connect(_refresh_localized_texts)
	visibility_changed.connect(_on_visibility_changed)
	call_deferred("_rebuild_map_content", true)


func _on_visibility_changed() -> void:
	if visible:
		_hide_tooltip()
		_needs_auto_scroll = true
		refresh_map()


func _on_viewport_resized() -> void:
	if not is_inside_tree() or get_viewport() == null:
		return
	var w := get_viewport().get_visible_rect().size.x
	if absf(w - _last_vp_w) > 2.0:
		_rebuild_map_content(false)


func _build_shell() -> void:
	_scroll = ScrollContainer.new()
	_scroll.name = "MapScroll"
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	_scroll.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			_hide_tooltip()
	)
	add_child(_scroll)

	_canvas = Control.new()
	_canvas.name = "MapCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_canvas)

	_bg_layer = Control.new()
	_bg_layer.name = "ThemeZones"
	_bg_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_bg_layer)

	_props_layer = Control.new()
	_props_layer.name = "DecorProps"
	_props_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_props_layer)

	_path_drawer = _DashedPathDrawer.new()
	_path_drawer.name = "DashedRoad"
	_canvas.add_child(_path_drawer)

	_nodes_layer = Control.new()
	_nodes_layer.name = "MapNodes"
	_nodes_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_nodes_layer)

	_chests_layer = Control.new()
	_chests_layer.name = "MilestoneChests"
	_chests_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_chests_layer)

	_tooltip_layer = Control.new()
	_tooltip_layer.name = "TooltipLayer"
	_tooltip_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_tooltip_layer)

	# Soft warm side vignette overlay for cozy room depth
	var vig := _SideVignetteLayer.new()
	vig.name = "SideVignette"
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)

	_build_top_bar()


func _build_top_bar() -> void:
	_top_bar = Control.new()
	_top_bar.name = "TopBar"
	_top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 128.0
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_bar)

	var back_sh := TextureRect.new()
	back_sh.texture = _tex(HUB_DIR + "icons/btn_back.webp")
	back_sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back_sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	back_sh.material = _make_shadow_mat(0.28)
	back_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back_sh.set_anchors_preset(Control.PRESET_TOP_LEFT)
	back_sh.offset_left = 20.0
	back_sh.offset_top = 26.0
	back_sh.offset_right = 76.0
	back_sh.offset_bottom = 82.0
	_top_bar.add_child(back_sh)

	var back_btn := TextureButton.new()
	back_btn.name = "BackBtn"
	back_btn.texture_normal = _tex(HUB_DIR + "icons/btn_back.webp")
	back_btn.ignore_texture_size = true
	back_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	back_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back_btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
	back_btn.offset_left = 18.0
	back_btn.offset_top = 22.0
	back_btn.offset_right = 74.0
	back_btn.offset_bottom = 78.0
	back_btn.pressed.connect(func() -> void:
		if has_node("/root/SoundManager"):
			SoundManager.play_ui("ui_click")
		_hide_tooltip()
		back_pressed.emit()
	)
	_top_bar.add_child(back_btn)

	var plaque_sh := TextureRect.new()
	plaque_sh.texture = _tex(HUB_DIR + "icons/plaque_big.webp")
	plaque_sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plaque_sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plaque_sh.material = _make_shadow_mat(0.25)
	plaque_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque_sh.set_anchors_preset(Control.PRESET_TOP_LEFT)
	plaque_sh.offset_left = 86.0
	plaque_sh.offset_top = 7.0
	plaque_sh.offset_right = 282.0
	plaque_sh.offset_bottom = 109.0
	_top_bar.add_child(plaque_sh)

	var plaque := TextureRect.new()
	plaque.texture = _tex(HUB_DIR + "icons/plaque_big.webp")
	plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plaque.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.set_anchors_preset(Control.PRESET_TOP_LEFT)
	plaque.offset_left = 84.0
	plaque.offset_top = 2.0
	plaque.offset_right = 280.0
	plaque.offset_bottom = 104.0
	_top_bar.add_child(plaque)

	_plaque_lbl = Label.new()
	_plaque_lbl.text = "MAP"
	_plaque_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plaque_lbl.offset_top = 26.0
	_plaque_lbl.offset_bottom = -14.0
	_plaque_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_plaque_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		_plaque_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	_plaque_lbl.add_theme_font_size_override("font_size", 32)
	_plaque_lbl.add_theme_color_override("font_color", Color("#5C3D34"))
	_plaque_lbl.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_plaque_lbl.add_theme_constant_override("outline_size", 4)
	_plaque_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(_plaque_lbl)

	# Unified Fish pill + Dynamic Star counter pill (clean top-right, NO static chest)
	var f_pill := _make_hud_pill(HUB_DIR + "polish/fish.webp", "0", true)
	f_pill.name = "MapFishPill"
	f_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	f_pill.offset_left = -322.0
	f_pill.offset_top = 22.0
	f_pill.offset_right = -178.0
	f_pill.offset_bottom = 76.0
	_fish_lbl = f_pill.get_meta("lbl")
	_top_bar.add_child(f_pill)

	var s_pill := _make_hud_pill(HUB_DIR + "icons/icon_star_gold.webp", "0/60", false)
	s_pill.name = "MapStarPill"
	s_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	s_pill.offset_left = -154.0
	s_pill.offset_top = 22.0
	s_pill.offset_right = -16.0
	s_pill.offset_bottom = 76.0
	_star_lbl = s_pill.get_meta("lbl")
	_top_bar.add_child(s_pill)


func _make_hud_pill(icon_path: String, text_val: String, tilt_icon: bool = false) -> TextureRect:
	var bar := TextureRect.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.texture = _tex(HUB_DIR + ("polish/fish_bar.webp" if tilt_icon else "polish/ticket_bar.webp"))

	var ic := TextureRect.new()
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture = _tex(icon_path)
	ic.set_anchors_preset(Control.PRESET_TOP_LEFT)
	if tilt_icon:
		ic.offset_left = -24.0
		ic.offset_top = 2.0
		ic.offset_right = 46.0
		ic.offset_bottom = 50.0
		ic.pivot_offset = Vector2(35.0, 24.0)
		ic.rotation = -0.575959
	else:
		ic.offset_left = -20.0
		ic.offset_top = 2.0
		ic.offset_right = 32.0
		ic.offset_bottom = 50.0
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(ic)

	var lbl := Label.new()
	lbl.text = text_val
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 40.0
	lbl.offset_top = -3.0
	lbl.offset_right = -8.0
	lbl.offset_bottom = -3.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", Color(0.46, 0.26, 0.18, 1.0))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(lbl)
	bar.set_meta("lbl", lbl)
	return bar


func _resolve_theme_key(lv_data: Dictionary, idx: int) -> String:
	var t := str(lv_data.get("theme", ""))
	if THEME_VISUALS.has(t):
		return t
	var map_id := int(lv_data.get("map_id", 0))
	if map_id >= 1:
		return THEME_CYCLE[(map_id - 1) % THEME_CYCLE.size()]
	return THEME_CYCLE[(idx / 5) % THEME_CYCLE.size()]


func _node_center_for_index(idx: int, total_h: float, vp_w: float) -> Vector2:
	var y := total_h - BOTTOM_PAD - float(idx) * ROW_STEP
	var x_norm := 0.50 + 0.23 * sin(float(idx) * 0.88 + 0.35)
	return Vector2(x_norm * vp_w, y)


func _rebuild_map_content(auto_scroll: bool = true) -> void:
	if not is_inside_tree() or get_viewport() == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	_last_vp_w = vp.x

	for layer in [_bg_layer, _props_layer, _nodes_layer, _chests_layer, _tooltip_layer]:
		for ch in layer.get_children():
			ch.queue_free()
	_node_meta.clear()
	_chest_meta.clear()
	_zone_banners.clear()
	_active_tooltip = null

	var ids := LevelData.get_level_ids()
	var n := maxi(1, ids.size())
	var total_h := maxf(vp.y, TOP_PAD + BOTTOM_PAD + float(n - 1) * ROW_STEP)
	_canvas.custom_minimum_size = Vector2(vp.x, total_h)
	_canvas.size = Vector2(vp.x, total_h)
	for layer in [_bg_layer, _props_layer, _nodes_layer, _chests_layer, _tooltip_layer]:
		layer.size = Vector2(vp.x, total_h)

	var zones: Array[Dictionary] = []
	for i in range(ids.size()):
		var lv_id := ids[i]
		var ldata := LevelData.get_level(lv_id)
		var tkey := _resolve_theme_key(ldata, i)
		if zones.is_empty() or zones[-1]["theme"] != tkey:
			zones.append({"theme": tkey, "start_i": i, "end_i": i})
		else:
			zones[-1]["end_i"] = i

	var pts: Array[Vector2] = []
	for i in range(ids.size()):
		pts.append(_node_center_for_index(i, total_h, vp.x))

	var font_black: Font = load("res://assets/fonts/NunitoBlack.tres") if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres") else ThemeDB.fallback_font

	# 1. Zone floor bands (use hand-painted map_themes if present, else upgraded seamless floor)
	for zi in range(zones.size()):
		var z := zones[zi]
		var tkey: String = z["theme"]
		var vis: Dictionary = THEME_VISUALS[tkey]
		var si: int = z["start_i"]
		var ei: int = z["end_i"]

		var y_bot: float = total_h if zi == 0 else (pts[si].y + ROW_STEP * 0.50)
		var y_top: float = 0.0 if zi == zones.size() - 1 else (pts[ei].y - ROW_STEP * 0.50)
		var band_h := maxf(20.0, y_bot - y_top + 4.0)

		var hand_tex := _tex(str(vis.get("hand_bg", "")))
		var floor_tr := TextureRect.new()
		if hand_tex != null:
			floor_tr.texture = hand_tex
			floor_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		else:
			floor_tr.texture = _tex(str(vis["floor"]))
			floor_tr.stretch_mode = TextureRect.STRETCH_TILE
			floor_tr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			floor_tr.modulate = vis["tint"]
		floor_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		floor_tr.position = Vector2(0.0, y_top)
		floor_tr.size = Vector2(vp.x, band_h)
		floor_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg_layer.add_child(floor_tr)

		# Starry Room hanging fairy-light garland at top of zone
		if tkey == "starry_room":
			var garland := _StarryGarland.new()
			garland.position = Vector2(0.0, y_top + 104.0)
			garland.size = Vector2(vp.x, 90.0)
			garland.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_props_layer.add_child(garland)

		# Distinct non-repeating props per zone with soft oval contact shadows
		var prop_defs: Array = vis["props"]
		for pd in prop_defs:
			var ptex := _tex(str(pd["tex"]))
			if ptex == null:
				continue
			var target_i := clampi(si + int(pd["rel_idx"]), si, ei)
			var node_p := pts[target_i]
			var side := int(pd["side"])
			var psz := float(pd.get("size", 94.0))
			var px := (vp.x * 0.14) if side < 0 else (vp.x * 0.86)
			# Push slightly away if node happens to be on same side
			if (side < 0 and node_p.x < vp.x * 0.42) or (side > 0 and node_p.x > vp.x * 0.58):
				px = (vp.x * 0.86) if side < 0 else (vp.x * 0.14)
			var py := node_p.y + 8.0

			if bool(pd.get("bedside_table", false)):
				# Ground the bedside lamp on a cute 2.5D wooden bedside table (never floating!)
				var tbl := _BedsideTable25D.new()
				tbl.size = Vector2(104.0, 96.0)
				tbl.position = Vector2(px - 52.0, py - 8.0)
				tbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_props_layer.add_child(tbl)
				py -= 42.0
			elif not bool(pd.get("no_oval", false)):
				var oval := _ContactOvalShadow.new()
				oval.size = Vector2(psz * 0.92, psz * 0.30)
				oval.position = Vector2(px - oval.size.x * 0.5 + 2.0, py + psz * 0.28)
				oval.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_props_layer.add_child(oval)

			var pr := TextureRect.new()
			pr.texture = ptex
			pr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pr.size = Vector2(psz, psz)
			pr.position = Vector2(px - psz * 0.5, py - psz * 0.5)
			pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_props_layer.add_child(pr)

	# 2. Tall soft 200px gradient transitions + curved decorative dividers + 2.5D swallowtail zone ribbons
	for zi in range(zones.size()):
		var z := zones[zi]
		var tkey: String = z["theme"]
		var vis: Dictionary = THEME_VISUALS[tkey]
		var si: int = z["start_i"]
		var y_bot: float = total_h if zi == 0 else (pts[si].y + ROW_STEP * 0.50)

		if zi > 0:
			var lower_vis: Dictionary = THEME_VISUALS[zones[zi - 1]["theme"]]
			var grad := Gradient.new()
			grad.offsets = PackedFloat32Array([0.0, 0.32, 0.50, 0.68, 1.0])
			var ct: Color = vis["blend"]
			var cb: Color = lower_vis["blend"]
			var cm := Color((ct.r + cb.r) * 0.5, (ct.g + cb.g) * 0.5, (ct.b + cb.b) * 0.5, 0.92)
			grad.colors = PackedColorArray([
				Color(ct.r, ct.g, ct.b, 0.0),
				Color(ct.r, ct.g, ct.b, 0.68),
				cm,
				Color(cb.r, cb.g, cb.b, 0.68),
				Color(cb.r, cb.g, cb.b, 0.0),
			])
			var gtex := GradientTexture2D.new()
			gtex.gradient = grad
			gtex.width = 16
			gtex.height = 200
			gtex.fill = GradientTexture2D.FILL_LINEAR
			gtex.fill_from = Vector2(0.5, 0.0)
			gtex.fill_to = Vector2(0.5, 1.0)
			var blend_rect := TextureRect.new()
			blend_rect.texture = gtex
			blend_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			blend_rect.stretch_mode = TextureRect.STRETCH_SCALE
			blend_rect.position = Vector2(0.0, y_bot - 100.0)
			blend_rect.size = Vector2(vp.x, 200.0)
			blend_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bg_layer.add_child(blend_rect)

			var divider := _ZoneTransitionDecor.new()
			divider.style = str(vis["divider_style"])
			divider.top_color = ct
			divider.bot_color = cb
			divider.position = Vector2(0.0, y_bot - 28.0)
			divider.size = Vector2(vp.x, 56.0)
			divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bg_layer.add_child(divider)

		# 2.5D Swallowtail Ribbon Zone Banner (never overlaps nodes; sits cleanly at boundary)
		var rib := _ZoneRibbonBanner.new()
		rib.fill_color = vis["ribbon_bg"]
		rib.fold_color = vis["ribbon_fold"]
		rib.size = Vector2(246.0, 42.0)
		var rib_y := (y_bot - 24.0) if zi > 0 else (total_h - 68.0)
		rib.position = Vector2(vp.x * 0.5 - rib.size.x * 0.5, rib_y)
		rib.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_props_layer.add_child(rib)

		var blbl := Label.new()
		blbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		blbl.offset_bottom = -4.0
		blbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		blbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		blbl.add_theme_font_override("font", font_black)
		blbl.add_theme_font_size_override("font_size", 18)
		blbl.add_theme_color_override("font_color", Color("#5C403B"))
		blbl.add_theme_color_override("font_outline_color", Color("#FFFDF7"))
		blbl.add_theme_constant_override("outline_size", 3)
		blbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rib.add_child(blbl)
		_zone_banners.append({"lbl": blbl, "theme": tkey})

	# 3. Winding path + chest spurs + level nodes + 3★ milestone chests
	var chest_spurs: Array[Array] = []
	var crown_tex := _tex(HUB_DIR + "icons/icon_crown.webp")
	var lock_tex := _tex(HUB_DIR + "map/icon_lock.webp")
	var star_off := _tex(HUB_DIR + "icons/icon_star_empty.webp")

	for i in range(ids.size()):
		var lv := ids[i]
		var ldata := LevelData.get_level(lv)
		var is_special := bool(ldata.get("is_special", false))
		var center := pts[i]

		# Soft oval contact shadow under every level node
		var n_oval := _ContactOvalShadow.new()
		n_oval.size = Vector2(98.0, 32.0)
		n_oval.alpha = 0.24
		n_oval.position = Vector2(center.x - 49.0, center.y + 22.0)
		n_oval.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_nodes_layer.add_child(n_oval)

		# Subtle pulse halo ONLY shown when this node is the current unlocked node!
		var cur_halo := Panel.new()
		var hsb := StyleBoxFlat.new()
		hsb.bg_color = Color("#FFE082", 0.26)
		hsb.border_color = Color("#F5B041", 0.78)
		hsb.set_border_width_all(3)
		hsb.set_corner_radius_all(999)
		hsb.shadow_color = Color("#FFD15C", 0.36)
		hsb.shadow_size = 10
		cur_halo.add_theme_stylebox_override("panel", hsb)
		cur_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cur_halo.size = Vector2(126.0, 106.0)
		cur_halo.position = center - cur_halo.size * 0.5
		cur_halo.pivot_offset = cur_halo.size * 0.5
		cur_halo.visible = false
		_nodes_layer.add_child(cur_halo)

		var btn := TextureButton.new()
		btn.name = "LevelNode_%d" % lv
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(func() -> void:
			_hide_tooltip()
			if has_node("/root/SoundManager"):
				SoundManager.play_ui("ui_click")
			if SaveManager.is_level_unlocked(lv):
				level_selected.emit(lv)
		)
		_nodes_layer.add_child(btn)

		var num_lbl := Label.new()
		num_lbl.text = str(lv)
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num_lbl.add_theme_font_override("font", font_black)
		num_lbl.add_theme_font_size_override("font_size", 32)
		num_lbl.add_theme_color_override("font_color", Color.WHITE)
		num_lbl.add_theme_constant_override("outline_size", 7)
		btn.add_child(num_lbl)

		var crown_ic: TextureRect = null
		if is_special and crown_tex != null:
			crown_ic = TextureRect.new()
			crown_ic.texture = crown_tex
			crown_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			crown_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			crown_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			crown_ic.size = Vector2(30.0, 24.0)
			btn.add_child(crown_ic)

		var lock_ic := TextureRect.new()
		lock_ic.texture = lock_tex
		lock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(lock_ic)

		var stars_row := HBoxContainer.new()
		stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
		stars_row.add_theme_constant_override("separation", 2)
		stars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var star_nodes: Array[TextureRect] = []
		for _s in range(3):
			var st := TextureRect.new()
			st.texture = star_off
			st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			st.custom_minimum_size = Vector2(24, 24)
			st.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stars_row.add_child(st)
			star_nodes.append(st)
		btn.add_child(stars_row)

		_node_meta.append({
			"lv": lv,
			"center": center,
			"is_special": is_special,
			"halo": cur_halo,
			"crown": crown_ic,
			"btn": btn,
			"num": num_lbl,
			"lock": lock_ic,
			"stars_row": stars_row,
			"stars": star_nodes,
		})

		# Spawn 3★ Milestone Chest ONLY when declared in levels.json
		var chest_cfg: Variant = ldata.get("milestone_chest", null)
		if chest_cfg is Dictionary and not (chest_cfg as Dictionary).is_empty():
			var side_dir := -1.0 if center.x > vp.x * 0.5 else 1.0
			var chest_pos := Vector2(clampf(center.x + side_dir * 124.0, 82.0, vp.x - 82.0), center.y - 4.0)
			chest_spurs.append([center, chest_pos])
			_spawn_milestone_chest(lv, chest_cfg as Dictionary, chest_pos, side_dir)

	_path_drawer.set_points(pts, chest_spurs)

	# Current level bouncing cat pin
	_pin_node = Control.new()
	_pin_node.name = "CurrentPin"
	_pin_node.size = Vector2(74, 74)
	_pin_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pin_bg := TextureRect.new()
	pin_bg.texture = _tex(HUB_DIR + "map/pin_cat_frame.webp")
	pin_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pin_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pin_bg.size = Vector2(74, 74)
	pin_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_node.add_child(pin_bg)

	var pin_cat := TextureRect.new()
	pin_cat.texture = _tex(HUB_DIR + "avatars/av_calico.webp")
	pin_cat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pin_cat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pin_cat.position = Vector2(15, 11)
	pin_cat.size = Vector2(44, 44)
	pin_cat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_node.add_child(pin_cat)
	_nodes_layer.add_child(_pin_node)

	_needs_auto_scroll = auto_scroll
	refresh_map()


func _spawn_milestone_chest(lv: int, chest_cfg: Dictionary, center: Vector2, side_dir: float) -> void:
	var holder := Control.new()
	holder.name = "MilestoneChest_%d" % lv
	holder.size = Vector2(88.0, 88.0)
	holder.position = center - holder.size * 0.5
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chests_layer.add_child(holder)

	var sunburst := _ChestSunburst.new()
	sunburst.size = Vector2(128.0, 128.0)
	sunburst.position = Vector2(-20.0, -20.0)
	sunburst.pivot_offset = sunburst.size * 0.5
	sunburst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sunburst.visible = false
	holder.add_child(sunburst)

	# Soft oval contact shadow under the chest
	var oval := _ContactOvalShadow.new()
	oval.size = Vector2(74.0, 24.0)
	oval.alpha = 0.25
	oval.position = Vector2(7.0, 62.0)
	oval.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(oval)

	var btn := TextureButton.new()
	btn.name = "ChestBtn_%d" % lv
	btn.texture_normal = _tex(HUB_DIR + "map/chest_closed.webp")
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.size = Vector2(78.0, 72.0)
	btn.position = Vector2(5.0, 8.0)
	btn.pivot_offset = btn.size * 0.5
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	holder.add_child(btn)

	var sparkles := _ChestSparkles.new()
	sparkles.size = Vector2(104.0, 96.0)
	sparkles.position = Vector2(-8.0, -4.0)
	sparkles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sparkles.visible = false
	holder.add_child(sparkles)

	var check_badge := Panel.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("#48B872")
	csb.border_color = Color.WHITE
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(999)
	check_badge.add_theme_stylebox_override("panel", csb)
	check_badge.size = Vector2(26.0, 26.0)
	check_badge.position = Vector2(58.0, 52.0)
	check_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check_badge.visible = false
	var ck_ic := TextureRect.new()
	ck_ic.texture = _tex(HUB_DIR + "icons/icon_check.webp")
	ck_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ck_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ck_ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ck_ic.offset_left = 4
	ck_ic.offset_top = 4
	ck_ic.offset_right = -4
	ck_ic.offset_bottom = -4
	ck_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check_badge.add_child(ck_ic)
	holder.add_child(check_badge)

	var burst := CPUParticles2D.new()
	burst.position = Vector2(44.0, 40.0)
	burst.one_shot = true
	burst.emitting = false
	burst.amount = 22
	burst.lifetime = 0.75
	burst.explosiveness = 0.92
	burst.spread = 180.0
	burst.initial_velocity_min = 70.0
	burst.initial_velocity_max = 170.0
	burst.gravity = Vector2(0, 200)
	burst.scale_amount_min = 4.0
	burst.scale_amount_max = 8.0
	burst.color = Color("#FFD166")
	holder.add_child(burst)

	var meta := {
		"lv": lv,
		"chest_id": str(chest_cfg.get("id", "chest_lv%d" % lv)),
		"cfg": chest_cfg,
		"center": center,
		"side_dir": side_dir,
		"holder": holder,
		"sunburst": sunburst,
		"btn": btn,
		"sparkles": sparkles,
		"check": check_badge,
		"burst": burst,
		"state": "locked",
	}
	btn.pressed.connect(_on_chest_pressed.bind(meta))
	_chest_meta.append(meta)


func _build_reward_icons_row(cfg: Dictionary, icon_sz: float = 22.0, font_sz: int = 16) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font_black: Font = load("res://assets/fonts/NunitoBlack.tres") if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres") else ThemeDB.fallback_font

	var entries: Array[Array] = []
	var fish := int(cfg.get("fish", 0))
	if fish > 0:
		entries.append([HUB_DIR + "icons/icon_fish.webp", "+%d" % fish])
	var tickets := int(cfg.get("tickets", 0))
	if tickets > 0:
		entries.append([HUB_DIR + "icons/icon_ticket.webp", "+%d" % tickets])
	var boosters: Dictionary = cfg.get("boosters", {})
	for bk in boosters.keys():
		var amt := int(boosters[bk])
		if amt <= 0:
			continue
		var k := str(bk).to_lower()
		var btex := SHELF_DIR + "tool_hint_bulb.webp"
		if k == "wand":
			btex = SHELF_DIR + "tool_wand_cup.webp"
		elif k == "nip" or k == "catnip":
			btex = SHELF_DIR + "tool_nip_jar.webp"
		entries.append([btex, "+%d" % amt])

	for e in entries:
		var item := HBoxContainer.new()
		item.alignment = BoxContainer.ALIGNMENT_CENTER
		item.add_theme_constant_override("separation", 4)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.texture = _tex(str(e[0]))
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(icon_sz, icon_sz)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(ic)
		var lbl := Label.new()
		lbl.text = str(e[1])
		lbl.add_theme_font_override("font", font_black)
		lbl.add_theme_font_size_override("font_size", font_sz)
		lbl.add_theme_color_override("font_color", Color("#7A4A2B"))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(lbl)
		row.add_child(item)
	return row


func _on_chest_pressed(meta: Dictionary) -> void:
	var lv: int = int(meta["lv"])
	var chest_id: String = str(meta["chest_id"])
	var cfg: Dictionary = meta["cfg"]
	var state: String = str(meta["state"])
	var center: Vector2 = meta["center"]
	var side_dir: float = float(meta["side_dir"])

	if state == "ready":
		if SaveManager.claim_map_chest(chest_id, cfg):
			if has_node("/root/SoundManager"):
				SoundManager.play_sfx("sfx_coin_collect")
			var burst: CPUParticles2D = meta["burst"]
			if burst != null:
				burst.restart()
				burst.emitting = true
			_hide_tooltip()
			_show_reward_toast(lv, cfg)
			refresh_map()
		return

	if has_node("/root/SoundManager"):
		SoundManager.play_ui("ui_click")

	var header := ""
	var show_rewards := true
	if state == "claimed":
		header = SaveManager.tr_text("Đã nhận thưởng!", "Reward claimed!")
		show_rewards = false
	elif state == "locked":
		header = SaveManager.tr_text("Đạt 3★ Màn %d để mở rương", "Get 3★ on Lv.%d to unlock") % lv
	else:
		var cur_stars := SaveManager.get_stars(lv)
		header = SaveManager.tr_text("Đạt 3★ Màn %d (%d/3★) để mở", "Get 3★ on Lv.%d (%d/3★)") % [lv, cur_stars]
	_show_tooltip(center, side_dir, header, cfg if show_rewards else {})


func _show_tooltip(anchor_pos: Vector2, side_dir: float, header_text: String, reward_cfg: Dictionary) -> void:
	_hide_tooltip()
	if _tooltip_layer == null:
		return

	var wrap := Control.new()
	wrap.name = "ChestTooltipWrap"
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.z_index = 25

	var panel := PanelContainer.new()
	panel.name = "ChestTooltip"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFF8EC")
	sb.border_color = Color("#5C403B")
	sb.set_border_width_all(3)
	sb.border_width_bottom = 6
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color("#5A426E", 0.28)
	sb.shadow_size = 7
	sb.shadow_offset = Vector2(0, 4)
	panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var lbl := Label.new()
	lbl.text = header_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", Color("#5C403B"))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(lbl)

	if not reward_cfg.is_empty():
		vbox.add_child(_build_reward_icons_row(reward_cfg, 22.0, 16))

	wrap.add_child(panel)
	_tooltip_layer.add_child(wrap)

	# Smart placement away from road & neighboring nodes (shifts left when chest is left of node, right when right)
	var vp_w := maxf(360.0, _canvas.size.x)
	var card_w := 268.0 if not reward_cfg.is_empty() else 196.0
	var card_h := 76.0 if not reward_cfg.is_empty() else 48.0
	panel.custom_minimum_size = Vector2(card_w, card_h)

	var tx := anchor_pos.x - card_w * 0.5 + (side_dir * 52.0)
	tx = clampf(tx, 16.0, vp_w - card_w - 16.0)
	var ty := anchor_pos.y + 46.0
	wrap.position = Vector2(tx, ty)
	wrap.pivot_offset = Vector2(clampf(anchor_pos.x - tx, 24.0, card_w - 24.0), 0.0)

	# Directional pointer arrow on top edge pointing directly to the chest
	var arrow := _TooltipPointer.new()
	arrow.tip_x = clampf(anchor_pos.x - tx, 26.0, card_w - 26.0)
	arrow.position = Vector2(0.0, -11.0)
	arrow.size = Vector2(card_w, 14.0)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(arrow)

	_active_tooltip = wrap
	_tooltip_tween = create_tween()
	_tooltip_tween.tween_property(wrap, "scale", Vector2.ONE, 0.14).from(Vector2.ONE * 0.88).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tooltip_tween.tween_interval(2.6)
	_tooltip_tween.tween_property(wrap, "modulate:a", 0.0, 0.22)
	_tooltip_tween.tween_callback(_hide_tooltip)


func _hide_tooltip() -> void:
	if _tooltip_tween != null and _tooltip_tween.is_valid():
		_tooltip_tween.kill()
	if _active_tooltip != null and is_instance_valid(_active_tooltip):
		_active_tooltip.queue_free()
	_active_tooltip = null


func _show_reward_toast(lv: int, cfg: Dictionary) -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if _toast_node != null and is_instance_valid(_toast_node):
		_toast_node.queue_free()
	var panel := PanelContainer.new()
	panel.name = "MapToast"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFF8EC")
	sb.border_color = Color("#5C403B")
	sb.set_border_width_all(3)
	sb.border_width_bottom = 6
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color("#5A426E", 0.28)
	sb.shadow_size = 7
	sb.shadow_offset = Vector2(0, 4)
	panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 12)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hbox)

	var lbl := Label.new()
	lbl.text = SaveManager.tr_text("Rương Màn %d:", "Lv.%d Chest:") % lv
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.add_theme_color_override("font_color", Color("#5C403B"))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)

	hbox.add_child(_build_reward_icons_row(cfg, 24.0, 17))

	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -210.0
	panel.offset_top = 108.0
	panel.offset_right = 210.0
	panel.offset_bottom = 158.0
	add_child(panel)
	_toast_node = panel

	_toast_tween = create_tween()
	_toast_tween.tween_property(panel, "modulate:a", 1.0, 0.14).from(0.0)
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(panel, "modulate:a", 0.0, 0.25)
	_toast_tween.tween_callback(func() -> void:
		if is_instance_valid(panel):
			panel.queue_free()
	)


func _refresh_top_counters() -> void:
	if _fish_lbl != null:
		_fish_lbl.text = str(SaveManager.get_fish())
	if _star_lbl != null:
		var total_possible := maxi(1, LevelData.get_level_ids().size()) * 3
		_star_lbl.text = "%d/%d" % [SaveManager.get_total_stars(), total_possible]


func _refresh_localized_texts() -> void:
	if _plaque_lbl != null:
		_plaque_lbl.text = SaveManager.tr_text("BẢN ĐỒ", "MAP")
	for zb in _zone_banners:
		var lbl: Label = zb["lbl"]
		if not is_instance_valid(lbl):
			continue
		var vis: Dictionary = THEME_VISUALS[zb["theme"]]
		lbl.text = SaveManager.tr_text(str(vis["name_vi"]), str(vis["name_en"]))


func refresh_map() -> void:
	if _node_meta.is_empty():
		_rebuild_map_content(true)
		return
	_refresh_top_counters()
	_refresh_localized_texts()

	var highest := SaveManager.get_highest_unlocked_id()
	var ids := LevelData.get_level_ids()
	if not ids.has(highest) and not ids.is_empty():
		highest = ids[-1]
	_current_id = highest if highest > 0 else (ids[0] if not ids.is_empty() else 1)

	var tex_green := _tex(HUB_DIR + "map/node_green.webp")
	var tex_gold := _tex(HUB_DIR + "map/node_gold.webp")
	var tex_purple := _tex(HUB_DIR + "map/node_purple.webp")
	var star_on := _tex(HUB_DIR + "icons/icon_star_gold.webp")
	var star_off := _tex(HUB_DIR + "icons/icon_star_empty.webp")

	var pin_target := Vector2.ZERO
	var scroll_target_y := _canvas.size.y * 0.5

	for meta in _node_meta:
		var lv: int = int(meta["lv"])
		var center: Vector2 = meta["center"]
		var is_special: bool = bool(meta["is_special"])
		var halo: Panel = meta["halo"]
		var btn: TextureButton = meta["btn"]
		var num_lbl: Label = meta["num"]
		var lock_ic: TextureRect = meta["lock"]
		var stars_row: HBoxContainer = meta["stars_row"]
		var stars_arr: Array = meta["stars"]
		var crown_ic: TextureRect = meta["crown"]

		var earned := SaveManager.get_stars(lv)
		var is_current := (lv == _current_id)
		var unlocked := SaveManager.is_level_unlocked(lv)

		var sz := Vector2(114.0, 96.0) if is_current else Vector2(96.0, 78.0)
		btn.size = sz
		btn.position = center - sz * 0.5
		btn.pivot_offset = sz * 0.5
		btn.disabled = not unlocked
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW

		# Pulse halo ONLY on the current unlocked node (NEVER on locked nodes!)
		halo.visible = is_current

		num_lbl.position = Vector2(0.0, 10.0 if is_current else 4.0)
		num_lbl.size = Vector2(sz.x, sz.y * 0.62)
		lock_ic.size = Vector2(26.0, 34.0)
		lock_ic.position = Vector2(sz.x - 22.0, sz.y - 38.0)
		stars_row.size = Vector2(sz.x, 26.0)
		stars_row.position = Vector2(0.0, sz.y - 18.0)
		if crown_ic != null:
			crown_ic.position = Vector2(sz.x * 0.5 - 15.0, -18.0 if not is_current else -14.0)
			crown_ic.modulate = Color.WHITE if unlocked else Color(0.74, 0.70, 0.80, 0.78)

		if is_current:
			btn.texture_normal = tex_gold
			num_lbl.add_theme_color_override("font_outline_color", Color("#5C403B"))
			lock_ic.visible = false
			stars_row.visible = earned > 0
			pin_target = center + Vector2(-37.0, -sz.y * 0.5 - (76.0 if is_special else 66.0))
			scroll_target_y = center.y
		elif unlocked:
			btn.texture_normal = tex_gold if is_special else tex_green
			num_lbl.add_theme_color_override("font_outline_color", Color("#5C403B"))
			lock_ic.visible = false
			stars_row.visible = true
		else:
			btn.texture_normal = tex_purple
			num_lbl.add_theme_color_override("font_outline_color", Color("#4D446B"))
			lock_ic.visible = true
			stars_row.visible = false

		for s_idx in range(3):
			(stars_arr[s_idx] as TextureRect).texture = star_on if (s_idx < earned) else star_off

	if _pin_node != null:
		_pin_node.visible = _current_id > 0
		_pin_node.position = pin_target
		_pin_node.set_meta("base_y", pin_target.y)

	# 4-state 3★ Milestone Chests
	var tex_closed := _tex(HUB_DIR + "map/chest_closed.webp")
	var tex_open := _tex(HUB_DIR + "map/chest_open.webp")
	for cmeta in _chest_meta:
		var lv: int = int(cmeta["lv"])
		var cid: String = str(cmeta["chest_id"])
		var req_stars: int = int((cmeta["cfg"] as Dictionary).get("req_stars", 3))
		var unlocked := SaveManager.is_level_unlocked(lv)
		var stars := SaveManager.get_stars(lv)
		var claimed := SaveManager.is_map_chest_claimed(cid)

		var btn: TextureButton = cmeta["btn"]
		var sunburst: Control = cmeta["sunburst"]
		var sparkles: Control = cmeta["sparkles"]
		var check_badge: Control = cmeta["check"]

		if claimed:
			cmeta["state"] = "claimed"
			btn.texture_normal = tex_open
			btn.modulate = Color(0.84, 0.82, 0.80, 0.92)
			btn.rotation_degrees = 0.0
			btn.scale = Vector2.ONE
			sunburst.visible = false
			sparkles.visible = false
			check_badge.visible = true
		elif stars >= req_stars:
			cmeta["state"] = "ready"
			btn.texture_normal = tex_closed
			btn.modulate = Color.WHITE
			sunburst.visible = true
			sparkles.visible = true
			check_badge.visible = false
		elif unlocked:
			cmeta["state"] = "unlit"
			btn.texture_normal = tex_closed
			btn.modulate = Color(0.84, 0.80, 0.78, 0.94)
			btn.rotation_degrees = 0.0
			btn.scale = Vector2.ONE
			sunburst.visible = false
			sparkles.visible = false
			check_badge.visible = false
		else:
			cmeta["state"] = "locked"
			btn.texture_normal = tex_closed
			btn.modulate = Color(0.66, 0.62, 0.68, 0.86)
			btn.rotation_degrees = 0.0
			btn.scale = Vector2.ONE
			sunburst.visible = false
			sparkles.visible = false
			check_badge.visible = false

	if _needs_auto_scroll:
		_needs_auto_scroll = false
		call_deferred("_scroll_to_y", scroll_target_y)


func _scroll_to_y(target_y: float) -> void:
	if _scroll == null or get_viewport() == null:
		return
	var vp_h := get_viewport().get_visible_rect().size.y
	var max_scroll := maxf(0.0, _canvas.size.y - vp_h)
	# Keep generous >= 250px headroom above target node so CurrentPin stays well clear of top bar
	var desired := clampf(target_y - maxf(vp_h * 0.56, 265.0), 0.0, max_scroll)
	_scroll.scroll_vertical = int(desired)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _pin_node != null and _pin_node.has_meta("base_y"):
		var by := float(_pin_node.get_meta("base_y"))
		_pin_node.position.y = by + sin(_time * 4.2) * 5.0

	var fx_on := not has_node("/root/SaveManager") or SaveManager.is_fx_enabled()
	if not fx_on:
		return

	# Gentle pulse ONLY on current unlocked node + its soft halo
	for meta in _node_meta:
		if int(meta["lv"]) == _current_id:
			var btn: TextureButton = meta["btn"]
			var halo: Panel = meta["halo"]
			var p := sin(_time * 3.0)
			if is_instance_valid(btn):
				btn.scale = Vector2.ONE * (1.0 + 0.028 * p)
			if is_instance_valid(halo):
				halo.scale = Vector2.ONE * (1.0 + 0.055 * p)
				halo.modulate.a = 0.72 + 0.28 * p

	# Radiant glow + sparkles + periodic wiggle ONLY on ready (3★) chests
	for cmeta in _chest_meta:
		if str(cmeta["state"]) != "ready":
			continue
		var sb: Control = cmeta["sunburst"]
		var sp: _ChestSparkles = cmeta["sparkles"]
		var btn: TextureButton = cmeta["btn"]
		if is_instance_valid(sb):
			sb.rotation = _time * 0.55
		if is_instance_valid(sp):
			sp.t = _time
			sp.queue_redraw()
		if is_instance_valid(btn):
			var cyc := fmod(_time, 2.2)
			if cyc < 0.44:
				var p := cyc / 0.44
				btn.rotation_degrees = sin(p * TAU * 2.0) * 6.5 * (1.0 - p)
				btn.scale = Vector2.ONE * (1.0 + 0.06 * sin(p * PI))
			else:
				btn.rotation_degrees = 0.0
				btn.scale = Vector2.ONE


class _DashedPathDrawer extends Node2D:
	var _curve_pts: PackedVector2Array = PackedVector2Array()
	var _spurs: Array[Array] = []

	func set_points(nodes: Array[Vector2], spurs: Array[Array] = []) -> void:
		_spurs = spurs
		if nodes.size() < 2:
			_curve_pts.clear()
			queue_redraw()
			return
		var pts := PackedVector2Array()
		for i in range(nodes.size() - 1):
			var p0 := nodes[maxi(0, i - 1)]
			var p1 := nodes[i]
			var p2 := nodes[i + 1]
			var p3 := nodes[mini(nodes.size() - 1, i + 2)]
			for s in range(16):
				pts.append(_catmull_rom(p0, p1, p2, p3, float(s) / 16.0))
		pts.append(nodes[-1])
		_curve_pts = pts
		queue_redraw()

	func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
		var t2 := t * t
		var t3 := t2 * t
		return 0.5 * (
			(2.0 * p1) +
			(-p0 + p2) * t +
			(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
			(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
		)

	func _draw() -> void:
		# Soft dotted gold spur to milestone chests
		for spur in _spurs:
			var a: Vector2 = spur[0]
			var b: Vector2 = spur[1]
			for k in range(1, 7):
				var pt := a.lerp(b, float(k) / 7.0)
				draw_circle(pt + Vector2(0, 2), 4.8, Color("#5A426E", 0.22))
				draw_circle(pt, 4.4, Color("#96705B", 0.72))
				draw_circle(pt, 2.7, Color("#FFE89E", 0.95))

		if _curve_pts.size() < 2:
			return
		# Soft cozy ribbon road: warm drop shadow -> soft brown rim -> thick warm cream body -> gentle stepping dots
		var sh_pts := PackedVector2Array()
		for p in _curve_pts:
			sh_pts.append(p + Vector2(0.0, 5.0))
		draw_polyline(sh_pts, Color("#5A426E", 0.16), 36.0, true)
		draw_polyline(_curve_pts, Color("#9E7A65", 0.72), 30.0, true)
		draw_polyline(_curve_pts, Color("#FFF9ED", 0.96), 22.0, true)

		var accum := 0.0
		for i in range(_curve_pts.size() - 1):
			var a := _curve_pts[i]
			var b := _curve_pts[i + 1]
			accum += a.distance_to(b)
			if accum >= 24.0:
				accum = 0.0
				draw_circle(b, 3.0, Color("#D8C2AB", 0.78))


class _ContactOvalShadow extends Control:
	var alpha: float = 0.22

	func _draw() -> void:
		var rx := size.x * 0.5
		var ry := size.y * 0.5
		var c := Vector2(rx, ry)
		var pts := PackedVector2Array()
		for i in range(24):
			var ang := (float(i) / 24.0) * TAU
			pts.append(c + Vector2(cos(ang) * rx, sin(ang) * ry))
		draw_colored_polygon(pts, Color("#5C403B", alpha))


class _SideVignetteLayer extends Control:
	func _draw() -> void:
		var edge_w := minf(84.0, size.x * 0.12)
		var steps := 10
		for i in range(steps):
			var t := float(i) / float(steps)
			var a := pow(1.0 - t, 2.0) * 0.12
			var col := Color("#5A426E", a)
			var sw := edge_w / float(steps)
			draw_rect(Rect2(float(i) * sw, 0.0, sw + 1.0, size.y), col)
			draw_rect(Rect2(size.x - float(i + 1) * sw, 0.0, sw + 1.0, size.y), col)


class _ZoneTransitionDecor extends Control:
	var style: String = "wood_wave"
	var top_color: Color = Color("#DECBE8")
	var bot_color: Color = Color("#F5D8B6")

	func _draw() -> void:
		var mid_y := size.y * 0.5
		if style == "cloud_puff":
			var count := 12
			for i in range(count + 1):
				var cx := (float(i) / float(count)) * size.x
				var r := 24.0 + 7.0 * sin(float(i) * 1.9)
				draw_circle(Vector2(cx, mid_y + 2.0), r + 3.0, Color("#8A92C8", 0.22))
				draw_circle(Vector2(cx, mid_y), r, Color("#E5EBFF", 0.55))
		elif style == "leaf_sill":
			var pts := PackedVector2Array()
			for i in range(32):
				var x := (float(i) / 31.0) * size.x
				var y := mid_y + sin(float(i) * 0.42) * 7.0
				pts.append(Vector2(x, y))
			draw_polyline(pts, Color("#7CB48B", 0.34), 10.0, true)
			draw_polyline(pts, Color("#EBF9EE", 0.58), 4.0, true)
		else:
			var pts := PackedVector2Array()
			for i in range(32):
				var x := (float(i) / 31.0) * size.x
				var y := mid_y + sin(float(i) * 0.38) * 6.0
				pts.append(Vector2(x, y))
			draw_polyline(pts, Color("#9E7A65", 0.26), 10.0, true)
			draw_polyline(pts, Color("#FFF7E8", 0.54), 4.0, true)


class _ZoneRibbonBanner extends Control:
	var fill_color: Color = Color("#FDE4B0")
	var fold_color: Color = Color("#D9B273")

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var notch := 14.0
		var b := Color("#5C403B")
		# Soft drop shadow
		var sh := PackedVector2Array([
			Vector2(0, 4), Vector2(w, 4), Vector2(w - notch, h * 0.5 + 3),
			Vector2(w, h + 2), Vector2(0, h + 2), Vector2(notch, h * 0.5 + 3),
		])
		draw_colored_polygon(sh, Color("#5A426E", 0.22))
		# Thick 2.5D bottom lip
		var lip := PackedVector2Array([
			Vector2(0, 3), Vector2(w, 3), Vector2(w - notch, h * 0.5 + 2),
			Vector2(w, h), Vector2(0, h), Vector2(notch, h * 0.5 + 2),
		])
		draw_colored_polygon(lip, b)
		# Main swallowtail body
		var body := PackedVector2Array([
			Vector2(3, 2), Vector2(w - 3, 2), Vector2(w - notch - 2, h * 0.5 - 1),
			Vector2(w - 3, h - 5), Vector2(3, h - 5), Vector2(notch + 2, h * 0.5 - 1),
		])
		draw_colored_polygon(body, fill_color)
		# Subtle top gloss strip
		draw_rect(Rect2(24.0, 5.0, w - 48.0, 5.0), Color(1.0, 1.0, 1.0, 0.42))
		# Crisp outline around main face
		var ol := body
		ol.append(body[0])
		draw_polyline(ol, b, 2.6, true)


class _BedsideTable25D extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var b := Color("#5C403B")
		# Soft floor contact shadow
		var pts := PackedVector2Array()
		for i in range(20):
			var ang := (float(i) / 20.0) * TAU
			pts.append(Vector2(w * 0.5 + cos(ang) * 44.0, h - 10.0 + sin(ang) * 11.0))
		draw_colored_polygon(pts, Color("#3B3358", 0.26))
		# Legs
		draw_rect(Rect2(16, h - 26, 10, 18), b)
		draw_rect(Rect2(18, h - 24, 6, 14), Color("#B88968"))
		draw_rect(Rect2(w - 26, h - 26, 10, 18), b)
		draw_rect(Rect2(w - 24, h - 24, 6, 14), Color("#B88968"))
		# Cabinet body
		draw_rect(Rect2(12, 22, w - 24, h - 44), b)
		draw_rect(Rect2(15, 25, w - 30, h - 50), Color("#D4A582"))
		# Drawer front + gold knob
		draw_rect(Rect2(21, 33, w - 42, h - 66), Color("#E3BA99"))
		draw_rect(Rect2(21, 33, w - 42, h - 66), b, false, 2.0)
		draw_circle(Vector2(w * 0.5, 49.0), 4.5, b)
		draw_circle(Vector2(w * 0.5, 48.0), 3.0, Color("#FFD670"))
		# Table top surface (2.5D lip)
		draw_rect(Rect2(6, 12, w - 12, 16), b)
		draw_rect(Rect2(9, 15, w - 18, 9), Color("#F2CFA8"))
		# Warm lamp pool glow on table top
		draw_circle(Vector2(w * 0.5, 18.0), 22.0, Color("#FFE89E", 0.26))


class _StarryGarland extends Control:
	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in range(28):
			var t := float(i) / 27.0
			var x := t * size.x
			var y := 12.0 + sin(t * PI) * 42.0
			pts.append(Vector2(x, y))
		draw_polyline(pts, Color("#7A84BD", 0.45), 2.2, true)
		for k in range(1, 7):
			var t := float(k) / 7.0
			var pt := Vector2(t * size.x, 12.0 + sin(t * PI) * 42.0)
			draw_circle(pt, 9.0, Color("#FFE89E", 0.22))
			draw_circle(pt, 4.2, Color("#FFF4BD", 0.92))


class _TooltipPointer extends Control:
	var tip_x: float = 120.0

	func _draw() -> void:
		var b := Color("#5C403B")
		var outer := PackedVector2Array([
			Vector2(tip_x - 11.0, 14.0),
			Vector2(tip_x, 0.0),
			Vector2(tip_x + 11.0, 14.0),
		])
		draw_colored_polygon(outer, b)
		var inner := PackedVector2Array([
			Vector2(tip_x - 8.0, 14.0),
			Vector2(tip_x, 4.0),
			Vector2(tip_x + 8.0, 14.0),
		])
		draw_colored_polygon(inner, Color("#FFF8EC"))


class _ChestSunburst extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.50
		draw_circle(c, r * 0.64, Color("#FFF2A8", 0.68))
		var rays := 10
		for i in range(rays):
			var a0 := (float(i) / float(rays)) * TAU
			var a1 := a0 + (TAU / float(rays)) * 0.40
			var pts := PackedVector2Array([
				c,
				c + Vector2(cos(a0), sin(a0)) * r,
				c + Vector2(cos(a1), sin(a1)) * r,
			])
			draw_colored_polygon(pts, Color("#FFCA3A", 0.56))


class _ChestSparkles extends Control:
	var t: float = 0.0
	const STARS := [
		Vector3(0.14, 0.22, 0.0),
		Vector3(0.88, 0.18, 2.1),
		Vector3(0.84, 0.78, 4.0),
	]

	func _draw() -> void:
		for s in STARS:
			var tw := 0.45 + 0.55 * absf(sin(t * 3.4 + s.z))
			var pt := Vector2(s.x * size.x, s.y * size.y)
			var r := 8.5 * tw
			var r2 := r * 0.34
			var poly := PackedVector2Array([
				pt + Vector2(0, -r), pt + Vector2(r2, -r2),
				pt + Vector2(r, 0), pt + Vector2(r2, r2),
				pt + Vector2(0, r), pt + Vector2(-r2, r2),
				pt + Vector2(-r, 0), pt + Vector2(-r2, -r2),
			])
			draw_colored_polygon(poly, Color(1.0, 0.96, 0.74, 0.95 * tw))
