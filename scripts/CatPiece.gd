extends Node2D
class_name CatPiece

const CAT_MOTION_SHADER := preload("res://shaders/cat_motion.gdshader")

enum AnimState {
	IDLE_TRAY,
	IDLE_PLACED_UNSATISFIED,
	IDLE_PLACED_SATISFIED,
	HOVER_PICKUP,
	DRAGGING,
	ROTATE_POP,
	DROP_VALID,
	DROP_INVALID,
	CATNIP_HIGH,
	HINT_GHOST,
}

# Data
var cat_id: String = ""
var skin_id: String = ""
var shape_id: String = "1x1"
var wants: Array[String] = []
var traits: Array[String] = []
var locked_anchor: bool = false
var use_soft_anchor_badge: bool = false
var start_rot: int = -1
var solution_pos: Vector2i = Vector2i.ZERO
var solution_rot: int = 0

# Runtime state
var rotation_deg: int = 0
var is_placed: bool = false
var grid_pos: Vector2i = Vector2i(-1, -1)
var is_satisfied: bool = false
var catnip_active: bool = false
var hint_highlight: bool = false
var buddy_pulse: bool = false
var pet_taps: int = 0
var cell_size: float = 84.0
var tray_scale: float = 0.56
var tray_home_pos: Vector2 = Vector2.ZERO
var debug_mode: bool = false
var live_preview_text: String = ""
var live_preview_ok: bool = true

var anim_state: AnimState = AnimState.IDLE_TRAY
var _skin_meta: Dictionary = {}
var _breath_phase: float = 0.0
var _time: float = 0.0
var _drag_vel_x: float = 0.0
var _last_global_x: float = 0.0
var _active_tween: Tween = null
var _shader_mat: ShaderMaterial = null

# 4-node hierarchy: ShadowSprite, MotionRig -> VisualRoot -> BodySprite, OverlayUI
var shadow_sprite: Node2D = null
var motion_rig: Node2D = null
var visual_root: Node2D = null
var body_sprite: Sprite2D = null
var procedural_body: Node2D = null
var overlay_ui: Node2D = null

var _tex_awake: Texture2D = null
var _tex_sleep: Texture2D = null


func setup(cat_def: Dictionary, p_cell_size: float) -> void:
	cat_id = str(cat_def.get("id", "cat"))
	shape_id = str(cat_def.get("shape_id", "1x1"))
	var default_skin := str(cat_def.get("skin_id", cat_id))
	skin_id = default_skin
	var eq := SaveManager.get_equipped_skin(shape_id, default_skin)
	if eq != "" and LevelData.skins_by_id.has(default_skin):
		# Keep level-specific theme skins if distinct, or use player's equipped skin when matching default
		skin_id = default_skin if default_skin != "" else eq

	wants.clear()
	for w in cat_def.get("wants", []):
		wants.append(str(w))
	traits.clear()
	for t in cat_def.get("traits", []):
		traits.append(str(t))

	locked_anchor = bool(cat_def.get("locked_anchor", false))
	start_rot = int(cat_def.get("start_rot", -1))
	var sp: Array = cat_def.get("solution_pos", [0, 0])
	solution_pos = Vector2i(int(sp[0]), int(sp[1]))
	solution_rot = int(cat_def.get("solution_rot", 0))
	cell_size = p_cell_size
	_breath_phase = randf() * TAU
	_skin_meta = LevelData.get_skin(skin_id)

	_build_hierarchy()
	_try_load_textures()
	_refresh_visuals()


func _build_hierarchy() -> void:
	if shadow_sprite != null:
		return

	# Local-to-scene duplicated ShaderMaterial for each cat
	var base_mat := ShaderMaterial.new()
	base_mat.shader = CAT_MOTION_SHADER
	_shader_mat = base_mat.duplicate() as ShaderMaterial
	_shader_mat.set_shader_parameter("jelly_phase", _breath_phase)
	_shader_mat.set_shader_parameter("jelly_strength", 0.0)

	shadow_sprite = _ShadowDrawer.new()
	shadow_sprite.name = "ShadowSprite"
	shadow_sprite.piece = self
	add_child(shadow_sprite)

	motion_rig = Node2D.new()
	motion_rig.name = "MotionRig"
	add_child(motion_rig)

	visual_root = Node2D.new()
	visual_root.name = "VisualRoot"
	motion_rig.add_child(visual_root)

	body_sprite = Sprite2D.new()
	body_sprite.name = "BodySprite"
	body_sprite.material = _shader_mat
	body_sprite.visible = false
	visual_root.add_child(body_sprite)

	procedural_body = _ProceduralCatBody.new()
	procedural_body.name = "ProceduralBody"
	procedural_body.piece = self
	procedural_body.material = _shader_mat
	visual_root.add_child(procedural_body)

	overlay_ui = _CatOverlayDrawer.new()
	overlay_ui.name = "OverlayUI"
	overlay_ui.piece = self
	add_child(overlay_ui)


func _try_load_textures() -> void:
	_tex_awake = _load_cat_tex("awake")
	_tex_sleep = _load_cat_tex("sleep")
	if _tex_awake != null and _tex_sleep == null:
		_tex_sleep = _tex_awake


func _load_cat_tex(state_name: String) -> Texture2D:
	for ext: String in ["webp", "png"]:
		var path: String = "res://assets/cats/%s/%s/%s.%s" % [shape_id, skin_id, state_name, ext]
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is Texture2D:
				return res
	return null


func set_cell_size(new_size: float) -> void:
	cell_size = new_size
	_refresh_visuals()


func get_cells() -> Array[Vector2i]:
	return LevelData.get_rotated_cells(shape_id, rotation_deg)


func get_bounds() -> Vector2i:
	return LevelData.get_shape_bounds(shape_id, rotation_deg)


func get_pixel_size() -> Vector2:
	var b := get_bounds()
	return Vector2(b.x * cell_size, b.y * cell_size)


func get_local_center() -> Vector2:
	return get_pixel_size() * 0.5


func contains_local_point(local_pt: Vector2) -> bool:
	var cells := get_cells()
	for c in cells:
		var r := Rect2(Vector2(c.x * cell_size, c.y * cell_size), Vector2(cell_size, cell_size))
		if r.grow(4.0).has_point(local_pt):
			return true
	return false


func rotate_cw_90() -> void:
	rotation_deg = (rotation_deg + 90) % 360
	_refresh_visuals()
	set_anim_state(AnimState.ROTATE_POP)


func set_rotation_deg(deg: int) -> void:
	rotation_deg = posmod(deg, 360)
	_refresh_visuals()


func set_satisfied(sat: bool) -> void:
	var changed := (is_satisfied != sat)
	is_satisfied = sat
	if anim_state != AnimState.DRAGGING and anim_state != AnimState.HOVER_PICKUP and anim_state != AnimState.HINT_GHOST:
		if catnip_active:
			set_anim_state(AnimState.CATNIP_HIGH)
		elif is_placed:
			set_anim_state(AnimState.IDLE_PLACED_SATISFIED if is_satisfied else AnimState.IDLE_PLACED_UNSATISFIED)
		else:
			set_anim_state(AnimState.IDLE_TRAY)
	if changed and is_satisfied and is_placed:
		_trigger_flash(Color(1.0, 0.98, 0.78, 1.0), 0.28)
	_refresh_visuals()


func activate_catnip() -> void:
	catnip_active = true
	set_anim_state(AnimState.CATNIP_HIGH)
	_trigger_flash(Color(0.85, 1.0, 0.92, 1.0), 0.35)
	_refresh_visuals()


func set_hint_ghost_mode(enabled: bool) -> void:
	if enabled:
		set_anim_state(AnimState.HINT_GHOST)
		if _shader_mat:
			_shader_mat.set_shader_parameter("silhouette_color", Color(0.45, 0.35, 0.85, 0.52))
			_shader_mat.set_shader_parameter("silhouette_mix", 0.85)
		if shadow_sprite:
			shadow_sprite.visible = false
		if overlay_ui:
			overlay_ui.visible = false
	else:
		if _shader_mat:
			_shader_mat.set_shader_parameter("silhouette_mix", 0.0)


func set_anim_state(new_state: AnimState) -> void:
	anim_state = new_state
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	var center := get_local_center()
	if motion_rig:
		motion_rig.position = center
	if visual_root:
		visual_root.position = -center

	match anim_state:
		AnimState.IDLE_TRAY:
			_set_shader("jelly_strength", 0.0)
			_set_shader("catnip_mix", 0.0)
			if motion_rig:
				motion_rig.rotation = 0.0
				motion_rig.scale = Vector2.ONE
			if shadow_sprite:
				shadow_sprite.position = Vector2(0, 6)
				shadow_sprite.modulate.a = 0.28

		AnimState.IDLE_PLACED_UNSATISFIED:
			_set_shader("jelly_strength", 0.08)
			_set_shader("catnip_mix", 0.0)
			if motion_rig:
				motion_rig.scale = Vector2.ONE
			if shadow_sprite:
				shadow_sprite.position = Vector2(0, 4)
				shadow_sprite.modulate.a = 0.22

		AnimState.IDLE_PLACED_SATISFIED:
			_set_shader("jelly_strength", 0.0)
			_set_shader("catnip_mix", 0.0)
			if motion_rig:
				motion_rig.rotation = 0.0
				motion_rig.scale = Vector2.ONE
			if shadow_sprite:
				shadow_sprite.position = Vector2(0, 4)
				shadow_sprite.modulate.a = 0.20

		AnimState.HOVER_PICKUP:
			_set_shader("jelly_strength", 0.45)
			if shadow_sprite:
				shadow_sprite.position = Vector2(0, 22)
				shadow_sprite.modulate.a = 0.16
			if motion_rig:
				_active_tween = create_tween().set_parallel(true)
				_active_tween.tween_property(motion_rig, "position:y", center.y - 18.0, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				_active_tween.tween_property(motion_rig, "scale", Vector2(1.10, 1.10), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		AnimState.DRAGGING:
			_set_shader("jelly_strength", 0.45)
			if shadow_sprite:
				shadow_sprite.position = Vector2(0, 24)
				shadow_sprite.modulate.a = 0.14
			if motion_rig:
				motion_rig.position = Vector2(center.x, center.y - 18.0)
				motion_rig.scale = Vector2(1.10, 1.10)

		AnimState.ROTATE_POP:
			if motion_rig:
				motion_rig.scale = Vector2(1.18, 0.84)
				_active_tween = create_tween()
				_active_tween.tween_property(motion_rig, "scale", Vector2(0.94, 1.08), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_active_tween.tween_property(motion_rig, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		AnimState.DROP_VALID:
			_set_shader("jelly_strength", 0.25)
			if shadow_sprite:
				shadow_sprite.position = Vector2(0, 4)
				shadow_sprite.modulate.a = 0.22
			if motion_rig:
				motion_rig.rotation = 0.0
				motion_rig.position = center
				motion_rig.scale = Vector2(1.15, 0.86)
				_active_tween = create_tween()
				_active_tween.tween_property(motion_rig, "scale", Vector2(0.96, 1.05), 0.10).set_trans(Tween.TRANS_QUAD)
				_active_tween.tween_property(motion_rig, "scale", Vector2.ONE, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				_active_tween.tween_callback(func() -> void:
					_set_shader("jelly_strength", 0.0)
					if catnip_active:
						anim_state = AnimState.CATNIP_HIGH
					elif is_placed:
						anim_state = AnimState.IDLE_PLACED_SATISFIED if is_satisfied else AnimState.IDLE_PLACED_UNSATISFIED
					else:
						anim_state = AnimState.IDLE_TRAY
				)
			_trigger_flash(Color.WHITE, 0.18)

		AnimState.DROP_INVALID:
			_set_shader("jelly_strength", 0.35)
			if motion_rig:
				motion_rig.rotation = 0.0
				_active_tween = create_tween()
				_active_tween.tween_property(motion_rig, "position:x", center.x - 10.0, 0.045)
				_active_tween.tween_property(motion_rig, "position:x", center.x + 10.0, 0.045)
				_active_tween.tween_property(motion_rig, "position:x", center.x - 6.0, 0.045)
				_active_tween.tween_property(motion_rig, "position:x", center.x, 0.045)
				_active_tween.tween_callback(func() -> void:
					_set_shader("jelly_strength", 0.0)
				)

		AnimState.CATNIP_HIGH:
			_set_shader("catnip_mix", 0.85)
			_set_shader("jelly_strength", 0.22)
			if motion_rig:
				motion_rig.scale = Vector2.ONE

		AnimState.HINT_GHOST:
			_set_shader("jelly_strength", 0.0)

	_refresh_visuals()


func play_locked_shake() -> void:
	set_anim_state(AnimState.DROP_INVALID)


func play_victory_jump(delay_sec: float) -> void:
	if motion_rig == null:
		return
	var center := get_local_center()
	var tw := create_tween()
	tw.tween_interval(delay_sec)
	tw.tween_property(motion_rig, "position:y", center.y - 26.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(motion_rig, "scale", Vector2(0.92, 1.14), 0.18)
	tw.tween_property(motion_rig, "position:y", center.y, 0.20).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(motion_rig, "scale", Vector2.ONE, 0.20)


func _trigger_flash(col: Color, duration: float) -> void:
	if _shader_mat == null:
		return
	_shader_mat.set_shader_parameter("flash_color", col)
	_shader_mat.set_shader_parameter("flash_mix", 0.65)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		if _shader_mat:
			_shader_mat.set_shader_parameter("flash_mix", v)
	, 0.65, 0.0, duration)


func _set_shader(param: String, value: Variant) -> void:
	if _shader_mat:
		_shader_mat.set_shader_parameter(param, value)


func _refresh_visuals() -> void:
	var center := get_local_center()
	if motion_rig and anim_state != AnimState.HOVER_PICKUP and anim_state != AnimState.DRAGGING:
		motion_rig.position = center
	if visual_root:
		visual_root.position = -center

	var use_sleep := (is_placed and (is_satisfied or catnip_active) and anim_state != AnimState.DRAGGING and anim_state != AnimState.HOVER_PICKUP)
	var chosen_tex := _tex_sleep if use_sleep else _tex_awake
	if body_sprite and chosen_tex != null:
		body_sprite.visible = true
		procedural_body.visible = false
		body_sprite.texture = chosen_tex
		body_sprite.centered = true
		body_sprite.position = center
		body_sprite.rotation_degrees = float(rotation_deg)
		var base_b := LevelData.get_shape_bounds(shape_id, 0)
		var target_px := Vector2(base_b.x * cell_size, base_b.y * cell_size)
		var tex_sz := chosen_tex.get_size()
		if tex_sz.x > 0 and tex_sz.y > 0:
			body_sprite.scale = Vector2(target_px.x / tex_sz.x, target_px.y / tex_sz.y)
	else:
		if body_sprite:
			body_sprite.visible = false
		if procedural_body:
			procedural_body.visible = true
			procedural_body.queue_redraw()

	if shadow_sprite:
		shadow_sprite.queue_redraw()
	if overlay_ui:
		overlay_ui.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if motion_rig == null:
		return

	match anim_state:
		AnimState.IDLE_TRAY:
			var b := sin(_time * 2.6 + _breath_phase)
			motion_rig.scale = Vector2(1.0 + b * 0.025, 1.0 - b * 0.025)
		AnimState.IDLE_PLACED_UNSATISFIED:
			var w := sin(_time * 5.2 + _breath_phase)
			motion_rig.rotation = w * 0.035
			if overlay_ui:
				overlay_ui.queue_redraw()
		AnimState.IDLE_PLACED_SATISFIED:
			var s := sin(_time * 1.7 + _breath_phase)
			motion_rig.scale = Vector2(1.0 + s * 0.03, 1.0 - s * 0.025)
			if overlay_ui:
				overlay_ui.queue_redraw()
		AnimState.CATNIP_HIGH:
			var c := sin(_time * 4.2 + _breath_phase)
			motion_rig.rotation = c * 0.045
			motion_rig.scale = Vector2(1.0 + c * 0.035, 1.0 - c * 0.035)
		AnimState.DRAGGING:
			var vx := (global_position.x - _last_global_x) / maxf(delta, 0.001)
			_drag_vel_x = lerpf(_drag_vel_x, vx, clampf(delta * 14.0, 0.0, 1.0))
			motion_rig.rotation = clampf(_drag_vel_x * 0.00055, -0.24, 0.24)
			if overlay_ui:
				overlay_ui.queue_redraw()
	if (hint_highlight or buddy_pulse) and overlay_ui:
		overlay_ui.queue_redraw()
	_last_global_x = global_position.x


# --- Inner Drawing Helpers ---

class _ShadowDrawer extends Node2D:
	var piece: CatPiece
	func _draw() -> void:
		if piece == null:
			return
		var cells := piece.get_cells()
		var cs := piece.cell_size
		var col := Color(0.14, 0.09, 0.24, 0.35)
		for c in cells:
			var rect := Rect2(Vector2(c.x * cs + 6, c.y * cs + 8), Vector2(cs - 12, cs - 12))
			draw_rect(rect, col, true)


class _ProceduralCatBody extends Node2D:
	var piece: CatPiece
	func _draw() -> void:
		if piece == null:
			return
		var cells := piece.get_cells()
		var cs := piece.cell_size
		var body_col := Color(str(piece._skin_meta.get("body_hex", "#FFE7C2")))
		var accent_col := Color(str(piece._skin_meta.get("accent_hex", "#F4B97A")))
		var outline_col := Color(str(piece._skin_meta.get("outline_hex", "#5D4B7A")))

		var pad := cs * 0.09
		var cell_set := {}
		for c in cells:
			cell_set[c] = true

		# 1. Thick cel-shaded outline pass
		for c in cells:
			var pos := Vector2(c.x * cs, c.y * cs)
			var r_out := Rect2(pos + Vector2(pad - 4, pad - 4), Vector2(cs - (pad - 4) * 2.0, cs - (pad - 4) * 2.0))
			draw_rect(r_out, outline_col, true)
			# Bridge outline to adjacent cells of same piece
			if cell_set.has(c + Vector2i(1, 0)):
				draw_rect(Rect2(pos + Vector2(cs * 0.5, pad - 4), Vector2(cs, cs - (pad - 4) * 2.0)), outline_col, true)
			if cell_set.has(c + Vector2i(0, 1)):
				draw_rect(Rect2(pos + Vector2(pad - 4, cs * 0.5), Vector2(cs - (pad - 4) * 2.0, cs)), outline_col, true)

		# 2. Main fur body fill
		for c in cells:
			var pos := Vector2(c.x * cs, c.y * cs)
			var r_in := Rect2(pos + Vector2(pad, pad), Vector2(cs - pad * 2.0, cs - pad * 2.0))
			draw_rect(r_in, body_col, true)
			if cell_set.has(c + Vector2i(1, 0)):
				draw_rect(Rect2(pos + Vector2(cs * 0.5, pad), Vector2(cs, cs - pad * 2.0)), body_col, true)
			if cell_set.has(c + Vector2i(0, 1)):
				draw_rect(Rect2(pos + Vector2(pad, cs * 0.5), Vector2(cs - pad * 2.0, cs)), body_col, true)
			# Soft bottom cel-shadow patch
			var r_shade := Rect2(pos + Vector2(pad + 2, cs - pad - cs * 0.22), Vector2(cs - (pad + 2) * 2.0, cs * 0.20))
			draw_rect(r_shade, Color(accent_col.r, accent_col.g, accent_col.b, 0.55), true)

		# 3. Cute ears & face on the first cell (head)
		var head := cells[0]
		var hc := Vector2((head.x + 0.5) * cs, (head.y + 0.5) * cs)
		var ear_s := cs * 0.16
		var left_ear := PackedVector2Array([
			hc + Vector2(-cs * 0.26, -cs * 0.24),
			hc + Vector2(-cs * 0.34, -cs * 0.44),
			hc + Vector2(-cs * 0.08, -cs * 0.30),
		])
		var right_ear := PackedVector2Array([
			hc + Vector2(cs * 0.26, -cs * 0.24),
			hc + Vector2(cs * 0.34, -cs * 0.44),
			hc + Vector2(cs * 0.08, -cs * 0.30),
		])
		draw_colored_polygon(left_ear, outline_col)
		draw_colored_polygon(right_ear, outline_col)
		draw_polyline(left_ear, body_col, 2.0)
		draw_polyline(right_ear, body_col, 2.0)
		draw_circle(hc + Vector2(-cs * 0.22, -cs * 0.31), ear_s * 0.36, Color("#FFB5C8"))
		draw_circle(hc + Vector2(cs * 0.22, -cs * 0.31), ear_s * 0.36, Color("#FFB5C8"))

		var sleeping := (piece.is_placed and (piece.is_satisfied or piece.catnip_active) and piece.anim_state != AnimState.DRAGGING)
		var eye_y := hc.y - cs * 0.03
		var eye_dx := cs * 0.16
		if sleeping:
			# Cozy closed happy eyes
			draw_arc(hc + Vector2(-eye_dx, eye_y), cs * 0.08, 0.15, PI - 0.15, 10, outline_col, 2.8)
			draw_arc(hc + Vector2(eye_dx, eye_y), cs * 0.08, 0.15, PI - 0.15, 10, outline_col, 2.8)
		else:
			# Big round white-rimmed derpy eyes
			for sx in [-1.0, 1.0]:
				var ep := Vector2(hc.x + sx * eye_dx, eye_y)
				draw_circle(ep, cs * 0.115, Color.WHITE)
				draw_arc(ep, cs * 0.115, 0, TAU, 16, outline_col, 2.2)
				draw_circle(ep + Vector2(sx * 1.5, 1.0), cs * 0.055, Color("#241B35"))
				draw_circle(ep + Vector2(-2.0, -2.5), cs * 0.025, Color.WHITE)

		# Pink nose & whiskers
		draw_circle(hc + Vector2(0, cs * 0.08), cs * 0.04, Color("#FF88AA"))
		draw_line(hc + Vector2(-cs * 0.22, cs * 0.08), hc + Vector2(-cs * 0.36, cs * 0.05), outline_col, 1.8)
		draw_line(hc + Vector2(-cs * 0.22, cs * 0.13), hc + Vector2(-cs * 0.35, cs * 0.15), outline_col, 1.8)
		draw_line(hc + Vector2(cs * 0.22, cs * 0.08), hc + Vector2(cs * 0.36, cs * 0.05), outline_col, 1.8)
		draw_line(hc + Vector2(cs * 0.22, cs * 0.13), hc + Vector2(cs * 0.35, cs * 0.15), outline_col, 1.8)


class _CatOverlayDrawer extends Node2D:
	var piece: CatPiece
	func _draw() -> void:
		if piece == null or piece.anim_state == AnimState.HINT_GHOST:
			return
		var font := ThemeDB.fallback_font
		var center := piece.get_local_center()
		var cs := piece.cell_size

		# Badges for wants & traits (compact pill at bottom of piece)
		var tags: PackedStringArray = []
		for w in piece.wants:
			match w:
				"sunbeam": tags.append("SUN")
				"cushion": tags.append("PAD")
				"fish_bowl": tags.append("FISH")
				"yarn_ball": tags.append("YARN")
		for t in piece.traits:
			match t:
				"buddy": tags.append("BUD")
				"shy": tags.append("SHY")
				"loud": tags.append("LOUD")
		if piece.locked_anchor:
			tags.append("PIN" if piece.use_soft_anchor_badge else "LOCK")
		if piece.catnip_active:
			tags.append("NIP")

		if not tags.is_empty():
			var label_txt := " ".join(tags)
			var sz := font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
			var pill := Rect2(Vector2(center.x - sz.x * 0.5 - 6, piece.get_pixel_size().y - 20), Vector2(sz.x + 12, 16))
			var bg := Color(0.18, 0.12, 0.32, 0.82)
			if piece.catnip_active:
				bg = Color(0.16, 0.56, 0.42, 0.90)
			elif piece.locked_anchor and piece.use_soft_anchor_badge:
				bg = Color(0.76, 0.50, 0.30, 0.90)
			elif piece.is_placed and piece.is_satisfied:
				bg = Color(0.20, 0.55, 0.32, 0.85)
			draw_rect(pill, bg, true)
			draw_string(font, pill.position + Vector2(6, 12), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)

		# Soft ribbon/wood pin ornament on top-right for LVL 1-3 locked anchors
		if piece.locked_anchor and piece.use_soft_anchor_badge:
			var pin_pos := Vector2(piece.get_pixel_size().x - 14, 14)
			draw_circle(pin_pos, 9.0, Color("#F6C28B"))
			draw_arc(pin_pos, 9.0, 0, TAU, 14, Color("#8C532B"), 2.0)
			draw_circle(pin_pos, 3.5, Color("#FF7B9C"))

		# Hint Level 1: pulsing golden highlight border around this cat
		if piece.hint_highlight:
			var pulse := 0.55 + 0.45 * sin(piece._time * 7.0)
			var hcol := Color(1.0, 0.84, 0.22, 0.55 + 0.45 * pulse)
			for c in piece.get_cells():
				var hr := Rect2(Vector2(c.x * cs + 2, c.y * cs + 2), Vector2(cs - 4, cs - 4))
				draw_rect(hr, Color(1.0, 0.92, 0.45, 0.22 * pulse), true)
				draw_rect(hr, hcol, false, 4.5)
			var h_pos := Vector2(center.x, -12 - pulse * 5.0)
			draw_circle(h_pos, 12.0, Color("#F59E0B"))
			draw_string(font, h_pos + Vector2(-4, 5), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)

		# Buddy pulse heart while dragging another buddy cat
		if piece.buddy_pulse:
			var hp := 0.5 + 0.5 * sin(piece._time * 6.5)
			var heart_pos := Vector2(center.x, -10 - hp * 6.0)
			draw_circle(heart_pos, 12.0 + hp * 2.5, Color(1.0, 0.45, 0.68, 0.32))
			draw_string(font, heart_pos + Vector2(-6, 5), "♥", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#FF4D8D"))

		# Floating status icon (! or Zzz)
		if piece.is_placed and piece.anim_state != AnimState.DRAGGING:
			if piece.is_satisfied or piece.catnip_active:
				var bob := sin(piece._time * 2.5 + piece._breath_phase) * 4.0
				draw_string(font, Vector2(center.x + cs * 0.18, 8 + bob), "Zzz", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#6C5CE7"))
			else:
				var pop := absf(sin(piece._time * 5.0)) * 5.0
				var badge_pos := Vector2(center.x, -4 - pop)
				draw_circle(badge_pos, 11.0, Color("#FF5277"))
				draw_string(font, badge_pos + Vector2(-3.5, 5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)

		# Live Bubble Preview while dragging over mat
		if piece.anim_state == AnimState.DRAGGING and piece.live_preview_text != "":
			var tsz := font.get_string_size(piece.live_preview_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
			var b_rect := Rect2(Vector2(center.x - tsz.x * 0.5 - 10, -44), Vector2(tsz.x + 20, 24))
			var b_col := Color(0.18, 0.68, 0.38, 0.94) if piece.live_preview_ok else Color(0.86, 0.25, 0.36, 0.94)
			draw_rect(b_rect, b_col, true)
			draw_string(font, b_rect.position + Vector2(10, 16), piece.live_preview_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

		# Debug TRUE/FALSE flag
		if piece.debug_mode:
			var ok_txt := "TRUE" if (piece.is_placed and piece.is_satisfied) else "FALSE"
			var col := Color("#38D39F") if (piece.is_placed and piece.is_satisfied) else Color("#FF6B6B")
			draw_string(font, Vector2(4, 14), ok_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
