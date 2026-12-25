extends Control
class_name WorldMapPage

signal back_pressed
signal level_selected(level_id: int)
signal daily_login_pressed

const HUB_DIR := "res://assets/ui/hub/"
const SILHOUETTE_SHADOW_SHADER := preload("res://shaders/cat_silhouette_shadow.gdshader")

# Placement slots only. LevelData owns node IDs and progression.
const NODE_NORMS: Array[Vector2] = [
	Vector2(0.50, 0.925), # 1 (Sunny Cream)
	Vector2(0.73, 0.885), # 2
	Vector2(0.65, 0.740), # 3 (Cozy Lavender)
	Vector2(0.38, 0.650), # 4
	Vector2(0.57, 0.530), # 5 (Matcha Balcony)
	Vector2(0.72, 0.420), # 6
	Vector2(0.42, 0.324), # 7 (Starry Room)
	Vector2(0.24, 0.245), # 8 (+ Chest)
	Vector2(0.65, 0.258), # 9
	Vector2(0.50, 0.176), # 10
]

var _bg: TextureRect = null
var _path_drawer: _DashedPathDrawer = null
var _nodes_root: Control = null
var _top_bar: Control = null
var _back_btn: TextureButton = null
var _back_sh: TextureRect = null
var _plaque: TextureRect = null
var _plaque_sh: TextureRect = null
var _plaque_lbl: Label = null
var _fish_lbl: Label = null
var _star_lbl: Label = null
var _daily_btn: TextureButton = null
var _chest_btn: TextureButton = null
var _pin_node: Control = null
var _node_btns: Array[TextureButton] = []
var _node_meta: Array[Dictionary] = []
var _current_id := 0
var _time: float = 0.0


func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _make_shadow_mat(alpha: float = 0.26) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SILHOUETTE_SHADOW_SHADER
	m.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
	m.set_shader_parameter("feather_px", 2.4)
	m.set_shader_parameter("shadow_color", Color("#5A426E"))
	m.set_shader_parameter("shadow_alpha", alpha)
	return m


func _make_pill_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFF9EF")
	sb.border_color = Color("#8C6858")
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 12
	sb.content_margin_right = 14
	sb.content_margin_top = 5
	sb.content_margin_bottom = 6
	sb.shadow_color = Color("#5A426E", 0.24)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 3)
	return sb


func _ready() -> void:
	theme = CozyUITheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_relayout)
	refresh_map()
	call_deferred("_relayout")


func _build_ui() -> void:
	_bg = TextureRect.new()
	_bg.name = "MapBg4Rooms"
	_bg.texture = _tex(HUB_DIR + "map/map_bg_4rooms.webp")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_path_drawer = _DashedPathDrawer.new()
	_path_drawer.name = "DashedRoad"
	add_child(_path_drawer)

	_nodes_root = Control.new()
	_nodes_root.name = "MapNodes"
	_nodes_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nodes_root)

	# Milestone Chest next to Node 8
	_chest_btn = TextureButton.new()
	_chest_btn.texture_normal = _tex(HUB_DIR + "map/chest_closed.webp")
	_chest_btn.ignore_texture_size = true
	_chest_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_chest_btn.pressed.connect(func() -> void:
		daily_login_pressed.emit()
	)
	_nodes_root.add_child(_chest_btn)

	var ids := LevelData.get_level_ids()
	if ids.size() > NODE_NORMS.size():
		push_warning("World Map has %d slots for %d levels" % [NODE_NORMS.size(), ids.size()])
	for i in mini(ids.size(), NODE_NORMS.size()):
		var lv := ids[i]
		var btn := TextureButton.new()
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.pressed.connect(func() -> void:
			if has_node("/root/SoundManager"):
				SoundManager.play_ui("ui_click")
			if SaveManager.is_level_unlocked(lv):
				level_selected.emit(lv)
		)
		_nodes_root.add_child(btn)

		var num_lbl := Label.new()
		num_lbl.text = str(lv)
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		num_lbl.add_theme_font_size_override("font_size", 28)
		num_lbl.add_theme_color_override("font_color", Color.WHITE)
		num_lbl.add_theme_color_override("font_outline_color", Color("#3E5E48"))
		num_lbl.add_theme_constant_override("outline_size", 5)
		btn.add_child(num_lbl)

		var lock_ic := TextureRect.new()
		lock_ic.texture = _tex(HUB_DIR + "map/icon_lock.webp")
		lock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(lock_ic)

		var stars_row := HBoxContainer.new()
		stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
		stars_row.add_theme_constant_override("separation", -2)
		stars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(stars_row)
		var star_ics: Array[TextureRect] = []
		for _s in range(3):
			var st := TextureRect.new()
			st.texture = _tex(HUB_DIR + "icons/icon_star_gold.webp")
			st.custom_minimum_size = Vector2(22, 22)
			st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			st.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stars_row.add_child(st)
			star_ics.append(st)

		_node_btns.append(btn)
		_node_meta.append({
			"lv": lv,
			"btn": btn,
			"num": num_lbl,
			"lock": lock_ic,
			"stars_row": stars_row,
			"stars": star_ics,
		})

	# Current Cat Pin Marker hovering over unlocked target node
	_pin_node = Control.new()
	_pin_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nodes_root.add_child(_pin_node)
	var pin_bg := TextureRect.new()
	pin_bg.texture = _tex(HUB_DIR + "map/pin_cat_frame.webp")
	pin_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pin_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pin_bg.size = Vector2(74, 80)
	pin_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_node.add_child(pin_bg)
	var pin_cat := TextureRect.new()
	pin_cat.texture = _tex(HUB_DIR + "avatars/av_calico.webp")
	pin_cat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pin_cat.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pin_cat.position = Vector2(7, 8)
	pin_cat.size = Vector2(60, 56)
	pin_cat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_node.add_child(pin_cat)

	# Top HUD Bar
	_top_bar = Control.new()
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_bar)

	_back_sh = TextureRect.new()
	_back_sh.texture = _tex(HUB_DIR + "icons/btn_back.webp")
	_back_sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_back_sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_back_sh.material = _make_shadow_mat(0.26)
	_back_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(_back_sh)

	_back_btn = TextureButton.new()
	_back_btn.texture_normal = _tex(HUB_DIR + "icons/btn_back.webp")
	_back_btn.ignore_texture_size = true
	_back_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_back_btn.pressed.connect(func() -> void:
		if has_node("/root/SoundManager"):
			SoundManager.play_ui("ui_click")
		back_pressed.emit()
	)
	_top_bar.add_child(_back_btn)

	var ptex := _tex(HUB_DIR + "icons/plaque_small.webp")
	_plaque_sh = TextureRect.new()
	_plaque_sh.texture = ptex
	_plaque_sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_plaque_sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_plaque_sh.material = _make_shadow_mat(0.26)
	_plaque_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(_plaque_sh)

	_plaque = TextureRect.new()
	_plaque.texture = ptex
	_plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_plaque.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(_plaque)

	_plaque_lbl = Label.new()
	_plaque_lbl.text = "MAP"
	_plaque_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_plaque_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_plaque_lbl.add_theme_font_size_override("font_size", 32)
	_plaque_lbl.add_theme_color_override("font_color", Color("#5C3D34"))
	_plaque_lbl.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_plaque_lbl.add_theme_constant_override("outline_size", 4)
	_plaque.add_child(_plaque_lbl)

	# Fish pill + Star progress pill (unified with Hub/Shop top bar style)
	var f_pill := _make_hud_pill(HUB_DIR + "polish/fish.webp", "1250", true)
	f_pill.name = "MapFishPill"
	_fish_lbl = f_pill.get_meta("lbl")
	_top_bar.add_child(f_pill)

	var s_pill := _make_hud_pill(HUB_DIR + "icons/icon_star_gold.webp", "", false)
	s_pill.name = "MapStarPill"
	_star_lbl = s_pill.get_meta("lbl")
	_top_bar.add_child(s_pill)

	# Daily Login gift shortcut on Map
	_daily_btn = TextureButton.new()
	_daily_btn.name = "DailyShortcut"
	_daily_btn.texture_normal = _tex(HUB_DIR + "map/chest_open.webp")
	_daily_btn.ignore_texture_size = true
	_daily_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_daily_btn.pressed.connect(func() -> void: daily_login_pressed.emit())
	_top_bar.add_child(_daily_btn)


func _make_hud_pill(icon_path: String, text_val: String, tilt_icon: bool = false) -> TextureRect:
	var bar := TextureRect.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.texture = _tex(HUB_DIR + ("polish/fish_bar.webp" if tilt_icon else "polish/ticket_bar.webp"))
	bar.size = Vector2(142.0, 54.0)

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
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", Color(0.46, 0.26, 0.18, 1.0))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(lbl)
	bar.set_meta("lbl", lbl)
	return bar


func refresh_map() -> void:
	var highest := SaveManager.get_highest_unlocked_id()
	_current_id = highest if highest > 0 and SaveManager.get_stars(highest) == 0 else 0
	_pin_node.visible = _current_id > 0
	_fish_lbl.text = str(SaveManager.get_fish())
	_star_lbl.text = "%d/%d" % [SaveManager.get_total_stars(), LevelData.levels_by_id.size() * 3]

	var tex_green := _tex(HUB_DIR + "map/node_green.webp")
	var tex_gold := _tex(HUB_DIR + "map/node_gold.webp")
	var tex_purple := _tex(HUB_DIR + "map/node_purple.webp")
	var star_on := _tex(HUB_DIR + "icons/icon_star_gold.webp")
	var star_off := _tex(HUB_DIR + "icons/icon_star_empty.webp")

	for meta in _node_meta:
		var lv: int = int(meta["lv"])
		var btn: TextureButton = meta["btn"]
		var num_lbl: Label = meta["num"]
		var lock_ic: TextureRect = meta["lock"]
		var stars_row: HBoxContainer = meta["stars_row"]
		var stars_arr: Array = meta["stars"]

		var earned := SaveManager.get_stars(lv)
		var is_current := lv == _current_id
		var unlocked := SaveManager.is_level_unlocked(lv)

		btn.disabled = not unlocked
		if is_current:
			btn.texture_normal = tex_gold
			num_lbl.add_theme_color_override("font_outline_color", Color("#A8651C"))
			lock_ic.visible = false
			stars_row.visible = false
		elif unlocked:
			btn.texture_normal = tex_green
			num_lbl.add_theme_color_override("font_outline_color", Color("#3A664C"))
			lock_ic.visible = false
			stars_row.visible = true
			for s_idx in range(3):
				(stars_arr[s_idx] as TextureRect).texture = star_on if (s_idx < earned) else star_off
		else:
			btn.texture_normal = tex_purple
			num_lbl.add_theme_color_override("font_outline_color", Color("#4D446B"))
			lock_ic.visible = true
			stars_row.visible = false

	_relayout()


func _relayout() -> void:
	if get_viewport() == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return

	_bg.position = Vector2.ZERO
	_bg.size = vp
	_nodes_root.position = Vector2.ZERO
	_nodes_root.size = vp
	_top_bar.position = Vector2.ZERO
	_top_bar.size = Vector2(vp.x, 140.0)

	# Top bar matching Mockup 2
	_back_btn.size = Vector2(56, 56)
	_back_btn.position = Vector2(18, 22)
	_back_sh.size = _back_btn.size
	_back_sh.position = _back_btn.position + Vector2(2, 4)

	var pw := 196.0
	var ph := 102.0
	_plaque.size = Vector2(pw, ph)
	_plaque.position = Vector2(84, 2)
	_plaque_sh.size = _plaque.size
	_plaque_sh.position = _plaque.position + Vector2(2, 5)
	_plaque_lbl.position = Vector2(0, ph * 0.28)
	_plaque_lbl.size = Vector2(pw, ph * 0.54)

	var f_pill: Control = _top_bar.get_node("MapFishPill")
	var s_pill: Control = _top_bar.get_node("MapStarPill")
	f_pill.size = Vector2(144.0, 54.0)
	s_pill.size = Vector2(138.0, 54.0)
	f_pill.position = Vector2(vp.x - 322.0, 22.0)
	s_pill.position = Vector2(vp.x - 154.0, 22.0)

	_daily_btn.size = Vector2(58, 54)
	_daily_btn.position = Vector2(vp.x - 74.0, 82.0)

	# Nodes + Winding Dashed Road points
	var pts: Array[Vector2] = []
	var pin_target := Vector2.ZERO

	for i in _node_meta.size():
		var p := Vector2(NODE_NORMS[i].x * vp.x, NODE_NORMS[i].y * vp.y)
		pts.append(p)
		var meta := _node_meta[i]
		var lv: int = int(meta["lv"])
		var btn: TextureButton = meta["btn"]
		var is_cur := (lv == _current_id)
		var sz := Vector2(114, 98) if is_cur else Vector2(96, 76)
		btn.size = sz
		btn.position = p - sz * 0.5
		if is_cur:
			pin_target = p + Vector2(-37.0, -sz.y * 0.5 - 70.0)

		var num_lbl: Label = meta["num"]
		num_lbl.position = Vector2(0.0, 12.0 if is_cur else 4.0)
		num_lbl.size = Vector2(sz.x, sz.y * 0.62)

		var lock_ic: TextureRect = meta["lock"]
		lock_ic.size = Vector2(30, 38)
		lock_ic.position = Vector2(sz.x - 26, sz.y - 42)

		var stars_row: HBoxContainer = meta["stars_row"]
		stars_row.size = Vector2(sz.x, 26)
		stars_row.position = Vector2(0.0, sz.y - 20.0)

	_path_drawer.set_points(pts)
	_chest_btn.visible = pts.size() >= 8
	if _chest_btn.visible:
		_chest_btn.size = Vector2(72, 66)
		_chest_btn.position = pts[7] - Vector2(_chest_btn.size.x + 66, -6)
	_pin_node.position = pin_target
	_pin_node.set_meta("base_y", pin_target.y)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _pin_node != null and _pin_node.has_meta("base_y"):
		var by := float(_pin_node.get_meta("base_y"))
		_pin_node.position.y = by + sin(_time * 4.2) * 5.0


class _DashedPathDrawer extends Node2D:
	var _curve_pts: PackedVector2Array = PackedVector2Array()

	func set_points(nodes: Array[Vector2]) -> void:
		if nodes.size() < 2:
			_curve_pts.clear()
			queue_redraw()
			return
		var c := Curve2D.new()
		for i in range(nodes.size()):
			var p := nodes[i]
			var in_h := Vector2.ZERO
			var out_h := Vector2.ZERO
			if i > 0 and i < nodes.size() - 1:
				var tan_v := (nodes[i + 1] - nodes[i - 1]) * 0.16
				in_h = -tan_v
				out_h = tan_v
			c.add_point(p, in_h, out_h)
		_curve_pts = c.tessellate(4, 6.0)
		queue_redraw()

	func _draw() -> void:
		if _curve_pts.size() < 2:
			return
		# Wide soft cream road border + cream ribbon fill + brown dashes
		draw_polyline(_curve_pts, Color("#B9A294", 0.72), 34.0, true)
		draw_polyline(_curve_pts, Color("#FFF7EA", 0.94), 26.0, true)
		var acc := 0.0
		var drawing := true
		for i in range(_curve_pts.size() - 1):
			var a := _curve_pts[i]
			var b := _curve_pts[i + 1]
			var seg := a.distance_to(b)
			if drawing:
				draw_line(a, b, Color("#C6A68E", 0.85), 4.0)
			acc += seg
			if acc >= (16.0 if drawing else 12.0):
				acc = 0.0
				drawing = not drawing
