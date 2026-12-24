extends Node2D
class_name BackgroundController

signal theme_changed(theme_id: String, shadow_color: Color, cat_shadow_alpha: float)

const THEMES_PATH := "res://data/stage_themes.json"
const L3_SHADER := preload("res://shaders/l3_light_rays.gdshader")
const SILHOUETTE_SHADOW_SHADER := preload("res://shaders/cat_silhouette_shadow.gdshader")

const WALL_STRIPE_PATH := "res://assets/ui/shelf/wall_stripe_base.webp"
const SHELF_LEDGE_PATH := "res://assets/ui/shelf/shelf_ledge.webp"
const LAMP_PENDANT_PATH := "res://assets/ui/shelf/lamp_pendant.webp"
const CURTAIN_PATH := "res://assets/backgrounds/corner_props/prop_cream_curtain.webp"
const SLIPPERS_PATH := "res://assets/backgrounds/corner_props/prop_pink_slippers.webp"
const MOON_PILLOW_PATH := "res://assets/backgrounds/corner_props/prop_moon_pillow.webp"

var _themes_data: Dictionary = {}
var _theme_order: Array[String] = ["sunny_cream", "cozy_lavender", "matcha_balcony", "starry_room"]
var current_theme_id: String = "sunny_cream"
var _cur_theme: Dictionary = {}
var _mat_rect: Rect2 = Rect2(120, 220, 480, 480)
var _time: float = 0.0
var _l3_time_override: float = -1.0
var _shelf_visible: bool = true

# Tier-1 Wall + Cozy Shelf Nodes
var _t1_root: Node2D = null
var _t1_wall: TextureRect = null
var _t1_curtain: Sprite2D = null
var _t1_lamp_glow: Sprite2D = null
var _t1_lamp_cone: Sprite2D = null
var _t1_lamp: Sprite2D = null
var _t1_shelf_shadow: TextureRect = null
var _t1_shelf_ledge: TextureRect = null
var _t1_shelf_top_hl: ColorRect = null

# L0..L3 Background Layers
var _l0_floor: TextureRect = null
var _l1_rug_shadow: Sprite2D = null
var _l1_rug: Sprite2D = null
var _l1_rug_shadow_mat: ShaderMaterial = null
var _l2_shadows_root: Node2D = null
var _l2_props_root: Node2D = null
var _l3_rays: ColorRect = null
var _l3_mat: ShaderMaterial = null
var _l3_particles: CPUParticles2D = null
var _fade_veil: ColorRect = null
var _fade_tween: Tween = null

var _prop_entries: Array[Dictionary] = []


static func compute_shelf_metrics(vp: Vector2) -> Dictionary:
	var is_portrait := vp.y > vp.x
	var shelf_total_h := clampf(vp.y * 0.225, 240.0, 310.0) if is_portrait else clampf(vp.y * 0.188, 124.0, 152.0)
	var ledge_h := clampf(shelf_total_h * 0.215, 50.0, 66.0) if is_portrait else clampf(shelf_total_h * 0.28, 36.0, 46.0)
	var ledge_top_y := shelf_total_h - ledge_h
	var ledge_stand_y := ledge_top_y + ledge_h * 0.32
	var wall_h := ledge_top_y + ledge_h * 0.35
	var hud_col_w := vp.x if is_portrait else clampf(vp.x * 0.78, 720.0, 1020.0)
	var hud_col_x := (vp.x - hud_col_w) * 0.5
	return {
		"is_portrait": is_portrait,
		"shelf_total_h": shelf_total_h,
		"ledge_h": ledge_h,
		"ledge_top_y": ledge_top_y,
		"ledge_stand_y": ledge_stand_y,
		"ledge_bottom_y": shelf_total_h,
		"wall_h": wall_h,
		"hud_col_x": hud_col_x,
		"hud_col_w": hud_col_w,
	}


func _ready() -> void:
	_load_themes_json()
	_build_layers()
	set_theme("sunny_cream")
	if get_viewport() != null:
		get_viewport().size_changed.connect(_relayout)
	call_deferred("_relayout")


func _load_themes_json() -> void:
	if not FileAccess.file_exists(THEMES_PATH):
		return
	var f := FileAccess.open(THEMES_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_themes_data = parsed.get("themes", {})
		var ord: Variant = parsed.get("theme_order", [])
		if ord is Array and not (ord as Array).is_empty():
			_theme_order.clear()
			for item in (ord as Array):
				_theme_order.append(str(item))


func _make_radial_glow_tex(sz: int = 128) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.98, 0.88, 0.90),
		Color(1.0, 0.92, 0.72, 0.45),
		Color(1.0, 0.86, 0.60, 0.12),
		Color(1.0, 0.84, 0.55, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = sz
	gtex.height = sz
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.5, 0.0)
	return gtex


func _make_shelf_shadow_tex() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.68, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.68),
		Color(1.0, 1.0, 1.0, 0.22),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 16
	gtex.height = 64
	gtex.fill = GradientTexture2D.FILL_LINEAR
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	return gtex


func _make_lamp_cone_tex() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.80, 0.72),
		Color(1.0, 0.92, 0.70, 0.32),
		Color(1.0, 0.88, 0.62, 0.08),
		Color(1.0, 0.85, 0.55, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 128
	gtex.height = 128
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.16)
	gtex.fill_to = Vector2(0.5, 1.0)
	return gtex


func _build_layers() -> void:
	# L0 Floor (seamless tiled TextureRect across full viewport)
	_l0_floor = TextureRect.new()
	_l0_floor.name = "L0_Floor"
	_l0_floor.z_index = 0
	_l0_floor.stretch_mode = TextureRect.STRETCH_TILE
	_l0_floor.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_l0_floor.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_l0_floor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_l0_floor)

	# L1 RugShadow (flat plum-lavender silhouette)
	_l1_rug_shadow_mat = ShaderMaterial.new()
	_l1_rug_shadow_mat.shader = SILHOUETTE_SHADOW_SHADER
	_l1_rug_shadow_mat.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
	_l1_rug_shadow_mat.set_shader_parameter("feather_px", 4.0)
	_l1_rug_shadow_mat.set_shader_parameter("shadow_color", Color("#6B567D"))
	_l1_rug_shadow_mat.set_shader_parameter("shadow_alpha", 0.15)

	_l1_rug_shadow = Sprite2D.new()
	_l1_rug_shadow.name = "L1_RugShadow"
	_l1_rug_shadow.z_index = 1
	_l1_rug_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_l1_rug_shadow.material = _l1_rug_shadow_mat
	add_child(_l1_rug_shadow)

	# L1 Rug (pre-shaded 2.5D Flow asset, NO cat_25d_shading shader)
	_l1_rug = Sprite2D.new()
	_l1_rug.name = "L1_Rug"
	_l1_rug.z_index = 2
	_l1_rug.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_l1_rug.material = null
	add_child(_l1_rug)

	# L2 Bottom Floor Props & Shadows (Tier-3 outer edges only)
	_l2_shadows_root = Node2D.new()
	_l2_shadows_root.name = "L2_PropShadows"
	_l2_shadows_root.z_index = 3
	add_child(_l2_shadows_root)

	_l2_props_root = Node2D.new()
	_l2_props_root.name = "L2_CornerProps"
	_l2_props_root.z_index = 4
	add_child(_l2_props_root)

	# Tier-1 Cozy Wall + Scalloped Wooden Shelf (above L0 floor, behind L3 light rays & HUD buttons)
	_t1_root = Node2D.new()
	_t1_root.name = "Tier1_CozyShelf"
	_t1_root.z_index = 5
	add_child(_t1_root)

	_t1_shelf_shadow = TextureRect.new()
	_t1_shelf_shadow.name = "ShelfShadow"
	_t1_shelf_shadow.texture = _make_shelf_shadow_tex()
	_t1_shelf_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_t1_shelf_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_t1_shelf_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_t1_root.add_child(_t1_shelf_shadow)

	_t1_wall = TextureRect.new()
	_t1_wall.name = "Wall"
	_t1_wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_t1_wall.stretch_mode = TextureRect.STRETCH_TILE
	_t1_wall.clip_contents = true
	_t1_wall.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_t1_wall.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_t1_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(WALL_STRIPE_PATH):
		_t1_wall.texture = load(WALL_STRIPE_PATH) as Texture2D
	_t1_root.add_child(_t1_wall)

	_t1_curtain = Sprite2D.new()
	_t1_curtain.name = "WallCurtain"
	_t1_curtain.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if ResourceLoader.exists(CURTAIN_PATH):
		_t1_curtain.texture = load(CURTAIN_PATH) as Texture2D
	_t1_root.add_child(_t1_curtain)

	var glow_mat := CanvasItemMaterial.new()
	glow_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_t1_lamp_cone = Sprite2D.new()
	_t1_lamp_cone.name = "LampCone"
	_t1_lamp_cone.texture = _make_lamp_cone_tex()
	_t1_lamp_cone.material = glow_mat
	_t1_root.add_child(_t1_lamp_cone)

	_t1_lamp_glow = Sprite2D.new()
	_t1_lamp_glow.name = "LampGlow"
	_t1_lamp_glow.texture = _make_radial_glow_tex(128)
	_t1_lamp_glow.material = glow_mat
	_t1_root.add_child(_t1_lamp_glow)

	_t1_lamp = Sprite2D.new()
	_t1_lamp.name = "WallLamp"
	_t1_lamp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_t1_lamp.centered = false
	if ResourceLoader.exists(LAMP_PENDANT_PATH):
		_t1_lamp.texture = load(LAMP_PENDANT_PATH) as Texture2D
	_t1_root.add_child(_t1_lamp)

	_t1_shelf_ledge = TextureRect.new()
	_t1_shelf_ledge.name = "ShelfLedge"
	_t1_shelf_ledge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_t1_shelf_ledge.stretch_mode = TextureRect.STRETCH_TILE
	_t1_shelf_ledge.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_t1_shelf_ledge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_t1_shelf_ledge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SHELF_LEDGE_PATH):
		_t1_shelf_ledge.texture = load(SHELF_LEDGE_PATH) as Texture2D
	_t1_root.add_child(_t1_shelf_ledge)

	# Thin warm cream top-lip highlight to clearly separate horizontal shelf top from striped wall
	_t1_shelf_top_hl = ColorRect.new()
	_t1_shelf_top_hl.name = "ShelfTopHighlight"
	_t1_shelf_top_hl.color = Color("#FFF9EE", 0.32)
	_t1_shelf_top_hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_t1_root.add_child(_t1_shelf_top_hl)

	# L3 LightRays (1 draw pass, blend_add, unshaded, 2-asset continuous transition)
	_l3_mat = ShaderMaterial.new()
	_l3_mat.shader = L3_SHADER

	_l3_rays = ColorRect.new()
	_l3_rays.name = "L3_LightRays"
	_l3_rays.z_index = 6
	_l3_rays.color = Color.WHITE
	_l3_rays.material = _l3_mat
	_l3_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_l3_rays)

	# L3 Ambient CPUParticles2D (lightweight WebGL2)
	_l3_particles = CPUParticles2D.new()
	_l3_particles.name = "L3_Particles"
	_l3_particles.z_index = 7
	_l3_particles.amount = 16
	_l3_particles.lifetime = 5.5
	_l3_particles.preprocess = 2.0
	_l3_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_l3_particles.direction = Vector2(0.45, 0.75)
	_l3_particles.spread = 28.0
	_l3_particles.gravity = Vector2(0, 4.0)
	_l3_particles.initial_velocity_min = 10.0
	_l3_particles.initial_velocity_max = 26.0
	_l3_particles.scale_amount_min = 2.0
	_l3_particles.scale_amount_max = 4.5
	add_child(_l3_particles)

	# Smooth crossfade veil for theme transitions (~0.35s)
	_fade_veil = ColorRect.new()
	_fade_veil.name = "ThemeCrossfadeVeil"
	_fade_veil.z_index = 9
	_fade_veil.color = Color(1.0, 0.98, 0.95, 0.0)
	_fade_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_veil.visible = false
	add_child(_fade_veil)


func set_shelf_visible(vis: bool) -> void:
	_shelf_visible = vis
	if _t1_root != null:
		_t1_root.visible = vis


func set_lamp_visible(vis: bool) -> void:
	if _t1_lamp != null:
		_t1_lamp.visible = vis
	if _t1_lamp_glow != null:
		_t1_lamp_glow.visible = vis
	if _t1_lamp_cone != null:
		_t1_lamp_cone.visible = vis


func get_theme_order() -> Array[String]:
	return _theme_order


func get_current_theme_dict() -> Dictionary:
	return _cur_theme


func get_current_shadow_params() -> Dictionary:
	var sh_col := Color(str(_cur_theme.get("shadow_color", "#6B567D")))
	var cat_alpha := float(_cur_theme.get("cat_shadow_alpha", 0.26))
	return {"shadow_color": sh_col, "cat_shadow_alpha": cat_alpha}


func set_theme_for_map(map_id: int, level_id: int = 1) -> void:
	match map_id:
		1: apply_theme("sunny_cream", false)
		2: apply_theme("cozy_lavender", false)
		3: apply_theme("matcha_balcony", false)
		4, 5: apply_theme("starry_room", false)
		_:
			push_warning("Unknown map_id %d for level %d, using level range" % [map_id, level_id])
			set_theme_for_level(level_id, false)


func set_theme_for_level(level_id: int, animate: bool = true) -> void:
	var target := "sunny_cream"
	if level_id >= 31:
		target = "starry_room"
	elif level_id >= 21:
		target = "matcha_balcony"
	elif level_id >= 11:
		target = "cozy_lavender"
	else:
		target = "sunny_cream"
	apply_theme(target, animate and target != current_theme_id)


func cycle_next_theme() -> String:
	var idx := _theme_order.find(current_theme_id)
	var next_id := _theme_order[(idx + 1) % maxi(1, _theme_order.size())]
	apply_theme(next_id, true)
	return next_id


func apply_theme(theme_id: String, animate: bool = false) -> void:
	if not _themes_data.has(theme_id):
		return
	# An immediate level load must also cancel a pending debug B callback.
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
		_fade_veil.visible = false
	if not animate or _fade_veil == null or not is_inside_tree():
		set_theme(theme_id)
		return
	_fade_veil.visible = true
	_fade_veil.color = Color(1.0, 0.98, 0.95, 0.0)
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade_veil, "color:a", 0.42, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade_tween.tween_callback(func() -> void: set_theme(theme_id))
	_fade_tween.tween_property(_fade_veil, "color:a", 0.0, 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_fade_tween.tween_callback(func() -> void:
		if _fade_veil != null:
			_fade_veil.visible = false
	)


func set_mat_rect(rect: Rect2) -> void:
	_mat_rect = rect
	_relayout()


func set_l3_time_override(sec: float) -> void:
	_l3_time_override = sec
	_update_l3_uniforms(sec if sec >= 0.0 else _time)


func set_theme(theme_id: String) -> void:
	if not _themes_data.has(theme_id):
		return
	current_theme_id = theme_id
	_cur_theme = _themes_data[theme_id]

	# L0 Floor
	var floor_path := str(_cur_theme.get("floor", ""))
	if floor_path != "" and ResourceLoader.exists(floor_path):
		_l0_floor.texture = load(floor_path) as Texture2D
	_l0_floor.modulate = Color(str(_cur_theme.get("floor_tint", "#FFFFFF")))

	# Tier-1 Wall & Shelf tints synced to theme
	var sh_col := Color(str(_cur_theme.get("shadow_color", "#6B567D")))
	if _t1_wall != null:
		_t1_wall.modulate = Color(str(_cur_theme.get("wall_tint", "#FFFFFF")))
	if _t1_shelf_ledge != null:
		_t1_shelf_ledge.modulate = Color(str(_cur_theme.get("shelf_tint", "#FFFFFF")))
	if _t1_shelf_shadow != null:
		# Deep warm plum-lavender drop shadow (#5A426E, alpha ~0.30-0.34) so shelf pops cleanly off L0 floor
		var base_a := float(_cur_theme.get("shelf_shadow_alpha", 0.20))
		var deep_a := clampf(base_a + 0.13, 0.30, 0.35)
		_t1_shelf_shadow.modulate = Color("#5A426E", deep_a)
	if _t1_curtain != null:
		_t1_curtain.modulate = Color(str(_cur_theme.get("wall_tint", "#FFFFFF"))).lerp(Color.WHITE, 0.45)
	if _t1_lamp_glow != null:
		var gcol := Color(str(_cur_theme.get("lamp_glow_color", "#FFE59E")))
		_t1_lamp_glow.modulate = Color(gcol.r, gcol.g, gcol.b, 0.36)
	if _t1_lamp_cone != null:
		var gcol2 := Color(str(_cur_theme.get("lamp_glow_color", "#FFE59E")))
		_t1_lamp_cone.modulate = Color(gcol2.r, gcol2.g, gcol2.b, 0.22)

	# L1 Rug & Shadow
	var rug_path := str(_cur_theme.get("rug", ""))
	if rug_path != "" and ResourceLoader.exists(rug_path):
		var rtex := load(rug_path) as Texture2D
		_l1_rug.texture = rtex
		_l1_rug_shadow.texture = rtex
		_l1_rug.visible = rtex != null
		_l1_rug_shadow.visible = rtex != null
	else:
		_l1_rug.visible = false
		_l1_rug_shadow.visible = false
	var rsh: Dictionary = _cur_theme.get("rug_shadow", {"offset": [4.0, 5.0], "alpha": 0.15})
	_l1_rug_shadow_mat.set_shader_parameter("shadow_color", sh_col)
	_l1_rug_shadow_mat.set_shader_parameter("shadow_alpha", float(rsh.get("alpha", 0.15)))

	# L2 Bottom Outer Floor Props (Tier-3: pink slippers BL + moon pillow BR, clean open floor)
	_rebuild_tier3_floor_props(sh_col)

	# L3 Light Rays & Particles
	var l3: Dictionary = _cur_theme.get("l3_light", {})
	var path_a := str(l3.get("tex_a", ""))
	var path_b := str(l3.get("tex_b", ""))
	if path_a != "" and ResourceLoader.exists(path_a):
		_l3_mat.set_shader_parameter("tex_a", load(path_a) as Texture2D)
	if path_b != "" and ResourceLoader.exists(path_b):
		_l3_mat.set_shader_parameter("tex_b", load(path_b) as Texture2D)
	_l3_mat.set_shader_parameter("tint_a", Color(str(l3.get("tint_a", "#FFF4D6"))))
	_l3_mat.set_shader_parameter("tint_b", Color(str(l3.get("tint_b", "#FFE8B8"))))
	_l3_mat.set_shader_parameter("scale_breath", float(l3.get("scale_breath", 0.03)))
	_l3_mat.set_shader_parameter("edge_zoom", float(l3.get("edge_zoom", 1.05)))
	var drv: Array = l3.get("drift_uv", [0.012, 0.008])
	_l3_mat.set_shader_parameter("drift_uv", Vector2(float(drv[0]), float(drv[1])))
	_configure_particles(str(l3.get("particle_type", "dust")))
	_update_l3_uniforms(_l3_time_override if _l3_time_override >= 0.0 else _time)

	_relayout()
	var cat_alpha := float(_cur_theme.get("cat_shadow_alpha", 0.26))
	theme_changed.emit(theme_id, sh_col, cat_alpha)


func _rebuild_tier3_floor_props(sh_col: Color) -> void:
	for ch in _l2_props_root.get_children():
		ch.queue_free()
	for ch in _l2_shadows_root.get_children():
		ch.queue_free()
	_prop_entries.clear()

	# Per-theme L2 bottom outer corner props (clean open floor, mouse_filter ignored)
	var floor_props: Array[Dictionary] = []
	match current_theme_id:
		"cozy_lavender":
			floor_props = [
				{
					"id": "prop_folded_blanket",
					"texture": "res://assets/backgrounds/corner_props/prop_folded_blanket.webp",
					"anchor_corner": "BL",
					"scale": 0.58,
					"rot_deg": -5.0,
					"flip_h": true,
					"modulate_tint": "#FFF8FD",
					"shadow_offset": [6.0, 8.0],
					"shadow_alpha": 0.19,
				},
				{
					"id": "prop_moon_pillow",
					"texture": MOON_PILLOW_PATH,
					"anchor_corner": "BR",
					"scale": 0.58,
					"rot_deg": -8.0,
					"flip_h": false,
					"modulate_tint": "#FFF6FA",
					"shadow_offset": [6.0, 8.0],
					"shadow_alpha": 0.19,
				},
			]
		"matcha_balcony":
			floor_props = [
				{
					"id": "prop_fern_pot",
					"texture": "res://assets/backgrounds/corner_props/prop_fern_pot.webp",
					"anchor_corner": "BL",
					"scale": 0.56,
					"rot_deg": 4.0,
					"flip_h": false,
					"modulate_tint": "#FFFFFF",
					"shadow_offset": [6.0, 8.0],
					"shadow_alpha": 0.18,
				},
				{
					"id": "prop_yarn_basket",
					"texture": "res://assets/backgrounds/corner_props/prop_yarn_basket.webp",
					"anchor_corner": "BR",
					"scale": 0.56,
					"rot_deg": -4.0,
					"flip_h": false,
					"modulate_tint": "#F8FFF4",
					"shadow_offset": [6.0, 8.0],
					"shadow_alpha": 0.18,
				},
			]
		"starry_room":
			floor_props = [
				{
					"id": "prop_star_lamp",
					"texture": "res://assets/backgrounds/corner_props/prop_star_lamp.webp",
					"anchor_corner": "BL",
					"scale": 0.56,
					"rot_deg": 0.0,
					"flip_h": false,
					"modulate_tint": "#FFFFFF",
					"shadow_offset": [6.0, 8.0],
					"shadow_alpha": 0.19,
				},
				{
					"id": "prop_moon_pillow",
					"texture": MOON_PILLOW_PATH,
					"anchor_corner": "BR",
					"scale": 0.58,
					"rot_deg": -7.0,
					"flip_h": false,
					"modulate_tint": "#FFF9E0",
					"shadow_offset": [6.0, 8.0],
					"shadow_alpha": 0.19,
				},
			]
		_:
			floor_props = [
				{
					"id": "prop_pink_slippers",
					"texture": SLIPPERS_PATH,
					"anchor_corner": "BL",
					"scale": 0.56,
					"rot_deg": 7.0,
					"flip_h": true,
					"modulate_tint": "#FFFFFF",
					"shadow_offset": [5.0, 7.0],
					"shadow_alpha": 0.18,
				},
				{
					"id": "prop_moon_pillow",
					"texture": MOON_PILLOW_PATH,
					"anchor_corner": "BR",
					"scale": 0.58,
					"rot_deg": -8.0,
					"flip_h": false,
					"modulate_tint": "#FFFDF8",
					"shadow_offset": [6.0, 8.0],
					"shadow_alpha": 0.19,
				},
			]

	for idx in range(floor_props.size()):
		var pd: Dictionary = floor_props[idx]
		var tex_path := str(pd.get("texture", ""))
		if tex_path == "" or not ResourceLoader.exists(tex_path):
			continue
		var tex := load(tex_path) as Texture2D
		if tex == null:
			continue

		var sh_mat := ShaderMaterial.new()
		sh_mat.shader = SILHOUETTE_SHADOW_SHADER
		sh_mat.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
		sh_mat.set_shader_parameter("feather_px", 3.2)
		sh_mat.set_shader_parameter("shadow_color", sh_col)
		sh_mat.set_shader_parameter("shadow_alpha", float(pd.get("shadow_alpha", 0.18)))

		var sh_sp := Sprite2D.new()
		sh_sp.texture = tex
		sh_sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sh_sp.material = sh_mat
		sh_sp.flip_h = bool(pd.get("flip_h", false))
		_l2_shadows_root.add_child(sh_sp)

		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.material = null
		sp.flip_h = bool(pd.get("flip_h", false))
		sp.modulate = Color(str(pd.get("modulate_tint", "#FFFFFF")))
		_l2_props_root.add_child(sp)

		_prop_entries.append({
			"def": pd,
			"sprite": sp,
			"shadow": sh_sp,
			"shadow_mat": sh_mat,
			"base_rot_deg": float(pd.get("rot_deg", 0.0)),
			"sway_amp": 0.0,
			"phase": float(idx) * 1.47,
		})


func _configure_particles(ptype: String) -> void:
	if _l3_particles == null:
		return
	var fx_on := true
	if has_node("/root/SaveManager"):
		fx_on = SaveManager.is_fx_enabled()
	_l3_particles.emitting = fx_on
	match ptype:
		"leaf_mote":
			_l3_particles.amount = 14
			_l3_particles.color = Color(0.84, 0.96, 0.72, 0.45)
			_l3_particles.scale_amount_min = 2.5
			_l3_particles.scale_amount_max = 5.0
		"tiny_star":
			_l3_particles.amount = 18
			_l3_particles.color = Color(0.95, 0.94, 1.0, 0.55)
			_l3_particles.scale_amount_min = 1.8
			_l3_particles.scale_amount_max = 3.8
		_:
			_l3_particles.amount = 14
			_l3_particles.color = Color(1.0, 0.96, 0.80, 0.42)
			_l3_particles.scale_amount_min = 2.0
			_l3_particles.scale_amount_max = 4.2


func _relayout() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return

	var sm := compute_shelf_metrics(vp)
	var is_portrait: bool = bool(sm["is_portrait"])
	var wall_h: float = float(sm["wall_h"])
	var ledge_h: float = float(sm["ledge_h"])
	var ledge_top_y: float = float(sm["ledge_top_y"])
	var ledge_bottom_y: float = float(sm["ledge_bottom_y"])
	var hud_col_x: float = float(sm["hud_col_x"])
	var hud_col_w: float = float(sm["hud_col_w"])

	# L0 Floor fills full viewport seamlessly
	if _l0_floor != null:
		_l0_floor.position = Vector2.ZERO
		_l0_floor.size = vp

	# Tier-1 Wall & Scalloped Wooden Shelf spanning full width without distortion
	if _t1_wall != null:
		_t1_wall.position = Vector2.ZERO
		_t1_wall.size = Vector2(vp.x, wall_h)

	if _t1_curtain != null and _t1_curtain.texture != null:
		var csz := _t1_curtain.texture.get_size()
		var cscale := clampf((wall_h * 0.95) / maxf(1.0, csz.y), 0.36, 0.82)
		_t1_curtain.scale = Vector2(cscale, cscale)
		_t1_curtain.position = Vector2(csz.x * cscale * 0.24, csz.y * cscale * 0.46)

	if _t1_lamp != null and _t1_lamp.texture != null:
		var lsz := _t1_lamp.texture.get_size()
		var target_lamp_h := (wall_h * 0.44) if is_portrait else (wall_h * 0.70)
		var lscale := clampf(target_lamp_h / maxf(1.0, lsz.y), 0.36, 0.82)
		var lamp_cx := (vp.x - 74.0) if is_portrait else (hud_col_x + hud_col_w * 0.94)
		_t1_lamp.scale = Vector2(lscale, lscale)
		_t1_lamp.position = Vector2(lamp_cx - lsz.x * lscale * 0.5, -2.0)
		if _t1_lamp_glow != null:
			var bulb_pos := Vector2(lamp_cx, lsz.y * lscale * 0.92)
			_t1_lamp_glow.position = bulb_pos
			var gscale := (1.28 if is_portrait else 0.95) * (lscale / 0.65)
			_t1_lamp_glow.scale = Vector2(gscale, gscale * 0.85)
		if _t1_lamp_cone != null:
			var cone_y := lsz.y * lscale * 1.18
			_t1_lamp_cone.position = Vector2(lamp_cx, cone_y)
			var cscale := (1.55 if is_portrait else 1.05) * (lscale / 0.65)
			_t1_lamp_cone.scale = Vector2(cscale, cscale * 1.25)

	if _t1_shelf_ledge != null and _t1_shelf_ledge.texture != null:
		var tsz := _t1_shelf_ledge.texture.get_size()
		if tsz.y > 0.0:
			var s := ledge_h / tsz.y
			_t1_shelf_ledge.position = Vector2(0.0, ledge_top_y)
			_t1_shelf_ledge.scale = Vector2(s, s)
			_t1_shelf_ledge.size = Vector2(ceilf(vp.x / s) + 2.0, tsz.y)

	if _t1_shelf_top_hl != null:
		_t1_shelf_top_hl.position = Vector2(0.0, ledge_top_y + 2.0)
		_t1_shelf_top_hl.size = Vector2(vp.x, 4.0 if is_portrait else 3.0)

	if _t1_shelf_shadow != null:
		_t1_shelf_shadow.position = Vector2(0.0, ledge_bottom_y - 5.0)
		_t1_shelf_shadow.size = Vector2(vp.x, 44.0 if is_portrait else 32.0)

	# L1 Rug centered around mat_rect with generous proportional padding so ALL grid cells & corner props stay 100% inside the flat inner rug!
	if _l1_rug != null and _l1_rug.texture != null:
		var pad_x := maxf(_mat_rect.size.x * 0.24, 64.0)
		var pad_y := maxf(_mat_rect.size.y * 0.24, 64.0)
		var target_sz := _mat_rect.size + Vector2(pad_x * 2.0, pad_y * 2.0)
		var tsz := _l1_rug.texture.get_size()
		if tsz.x > 0.0 and tsz.y > 0.0:
			_l1_rug.position = _mat_rect.get_center()
			_l1_rug.scale = Vector2(target_sz.x / tsz.x, target_sz.y / tsz.y)
			var rsh: Dictionary = _cur_theme.get("rug_shadow", {"offset": [4.0, 5.0]})
			var roff_arr: Array = rsh.get("offset", [4.0, 5.0])
			var roff := Vector2(float(roff_arr[0]), float(roff_arr[1]))
			_l1_rug_shadow.position = _l1_rug.position + roff
			_l1_rug_shadow.scale = _l1_rug.scale

	# Tier-3 bottom outer props tucked neatly into BL & BR corners (never overlapping waiting cats)
	var resp_scale := clampf(vp.x / 720.0, 0.72, 1.05) if is_portrait else clampf(minf(vp.x / 1280.0, vp.y / 720.0), 0.78, 1.12)
	for entry in _prop_entries:
		var pd: Dictionary = entry["def"]
		var sp: Sprite2D = entry["sprite"]
		var sh: Sprite2D = entry["shadow"]
		var corner := str(pd.get("anchor_corner", "BL"))
		var sc := float(pd.get("scale", 0.56)) * resp_scale
		var pos := Vector2.ZERO
		if corner == "BL":
			pos = Vector2(68.0 * resp_scale, vp.y - 54.0 * resp_scale)
		else:
			pos = Vector2(vp.x - 68.0 * resp_scale, vp.y - 56.0 * resp_scale)
		sp.position = pos
		sp.scale = Vector2(sc, sc)
		sp.rotation_degrees = float(entry["base_rot_deg"])
		var sh_arr: Array = pd.get("shadow_offset", [5.0, 7.0])
		sh.position = pos + Vector2(float(sh_arr[0]), float(sh_arr[1]))
		sh.scale = sp.scale
		sh.rotation_degrees = sp.rotation_degrees

	# L3 LightRays & Particles cover Tier-2 + Tier-3 floor area cleanly
	if _l3_rays != null:
		_l3_rays.position = Vector2(0.0, ledge_bottom_y)
		_l3_rays.size = Vector2(vp.x, maxf(1.0, vp.y - ledge_bottom_y))
	if _l3_particles != null:
		_l3_particles.position = Vector2(vp.x * 0.45, ledge_bottom_y + (vp.y - ledge_bottom_y) * 0.42)
		_l3_particles.emission_rect_extents = Vector2(vp.x * 0.44, (vp.y - ledge_bottom_y) * 0.38)
	if _fade_veil != null:
		_fade_veil.position = Vector2.ZERO
		_fade_veil.size = vp


func _update_l3_uniforms(t: float) -> void:
	if _l3_mat == null:
		return
	var l3: Dictionary = _cur_theme.get("l3_light", {})
	var cycle_sec := maxf(1.0, float(l3.get("cycle_sec", 8.0)))
	var min_w := float(l3.get("min_weight", 0.02))
	var max_w := float(l3.get("max_weight", 0.13))

	var w := 0.5 + 0.5 * sin(t * TAU / cycle_sec)
	var mod_a := 1.0 + 0.08 * sin(t * 0.37)
	var mod_b := 1.0 + 0.08 * cos(t * 0.29)
	var wa := lerpf(min_w, max_w, w) * mod_a
	var wb := lerpf(min_w, max_w, 1.0 - w) * mod_b
	var total := wa + wb
	if total > 0.20:
		var cap := 0.20 / total
		wa *= cap
		wb *= cap

	_l3_mat.set_shader_parameter("weight_a", wa)
	_l3_mat.set_shader_parameter("weight_b", wb)
	_l3_mat.set_shader_parameter("time_sec", t)


func _process(delta: float) -> void:
	_time += delta
	if _l3_time_override < 0.0:
		_update_l3_uniforms(_time)

	# Gentle warm breathing on pendant lamp glow
	if _t1_lamp_glow != null and _t1_root != null and _t1_root.visible:
		var gcol := Color(str(_cur_theme.get("lamp_glow_color", "#FFE59E")))
		var pulse := 0.34 + 0.05 * sin(_time * 1.9)
		_t1_lamp_glow.modulate = Color(gcol.r, gcol.g, gcol.b, pulse)
