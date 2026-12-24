extends Node2D
class_name CalicoRig

const KEYART_SHADER := preload("res://shaders/cat_soft_keyart_shade.gdshader")
const BASE_PARTS_DIR := "res://assets/cats/1x2/calico_1x2/"

@onready var rig_root: Node2D = $RigRoot
@onready var thickness_base: Sprite2D = $RigRoot/ThicknessBase
@onready var body_sprite: Sprite2D = $RigRoot/Body
@onready var tail_pivot: Node2D = $RigRoot/TailPivot
@onready var tail_sprite: Sprite2D = $RigRoot/TailPivot/TailSprite
@onready var ear_l_pivot: Node2D = $RigRoot/EarLPivot
@onready var ear_l_sprite: Sprite2D = $RigRoot/EarLPivot/EarLSprite
@onready var ear_r_pivot: Node2D = $RigRoot/EarRPivot
@onready var ear_r_sprite: Sprite2D = $RigRoot/EarRPivot/EarRSprite
@onready var face_anchor: Node2D = $RigRoot/FaceAnchor
@onready var face_sprite: Sprite2D = $RigRoot/FaceAnchor/FaceSprite

var canvas_size: Vector2 = Vector2(384.0, 230.0)
var base_scale: Vector2 = Vector2.ONE
var flip_sign: float = 1.0
var rig_rot_rad: float = 0.0
var is_vertical: bool = false
var _loaded_subdir: String = ""
var expr_state: String = "awake" # awake, sleep, happy, annoyed
var is_lifted: bool = false
var on_sunbeam: bool = false
var current_map_id: int = 1

var _time: float = 0.0
var _breath_phase: float = 0.0
var _blink_timer: float = 3.5
var _blink_remaining: float = 0.0
var _ear_twitch_timer: float = 2.8
var _ear_twitch_remaining: float = 0.0
var _ear_twitch_left: bool = true

var _local_vel: Vector2 = Vector2.ZERO
var _tail_spring_angle: float = 0.0
var _tail_spring_vel: float = 0.0
var _active_tween: Tween = null
var _part_materials: Array[ShaderMaterial] = []

var _tex_faces: Dictionary = {}
var _ear_l_home: Vector2 = Vector2.ZERO
var _ear_r_home: Vector2 = Vector2.ZERO
var _tail_home: Vector2 = Vector2.ZERO
var _face_home: Vector2 = Vector2.ZERO


func _ready() -> void:
	_breath_phase = randf() * TAU
	_blink_timer = randf_range(3.0, 6.0)
	_ear_twitch_timer = randf_range(2.2, 5.5)
	_load_manifest_and_parts("parts")


func set_vertical(vert: bool) -> bool:
	var subdir := "parts_vert" if vert else "parts"
	if vert and not FileAccess.file_exists(BASE_PARTS_DIR + "parts_vert/parts_manifest.json"):
		return false
	is_vertical = vert
	if _loaded_subdir != subdir:
		_load_manifest_and_parts(subdir)
	return true


func _load_manifest_and_parts(subdir: String = "parts") -> void:
	_loaded_subdir = subdir
	_part_materials.clear()
	var parts_dir := BASE_PARTS_DIR + subdir + "/"
	var normals_dir := parts_dir + "normals/"
	var manifest_path := parts_dir + "parts_manifest.json"
	var manifest := {}
	if FileAccess.file_exists(manifest_path):
		var f := FileAccess.open(manifest_path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				manifest = parsed

	var csz: Array = manifest.get("canvas_size", [384, 230])
	canvas_size = Vector2(float(csz[0]), float(csz[1]))
	var half := canvas_size * 0.5
	var outline_hex := str(manifest.get("outline_hex", "#4B2B28"))

	var body_tex := load(parts_dir + "body.png") as Texture2D
	var tail_tex := load(parts_dir + "tail.png") as Texture2D
	var ear_l_tex := load(parts_dir + "ear_l.png") as Texture2D
	var ear_r_tex := load(parts_dir + "ear_r.png") as Texture2D

	_tex_faces["awake"] = load(parts_dir + "face_awake.png") as Texture2D
	_tex_faces["blink"] = load(parts_dir + "face_blink.png") as Texture2D
	_tex_faces["sleep"] = load(parts_dir + "face_sleep.png") as Texture2D
	_tex_faces["judge"] = load(parts_dir + "face_judge.png") as Texture2D

	# ThicknessBase: deep brown silhouette behind body for 2.5D sticker thickness
	thickness_base.texture = body_tex
	thickness_base.centered = true
	thickness_base.position = Vector2(1.2, 2.2)
	thickness_base.modulate = Color(outline_hex)
	thickness_base.z_index = -1

	var parts_meta: Dictionary = manifest.get("parts", {})
	body_sprite.texture = body_tex
	body_sprite.centered = true
	body_sprite.position = Vector2.ZERO
	body_sprite.z_index = int(parts_meta.get("body", {}).get("z_order", 1))
	_attach_shaded_material(body_sprite, normals_dir + "body_normal.png")

	_tail_home = _pivot_to_centered(parts_meta.get("tail", {}).get("pivot_px", [324, 152]), half)
	_ear_l_home = _pivot_to_centered(parts_meta.get("ear_l", {}).get("pivot_px", [64, 72]), half)
	_ear_r_home = _pivot_to_centered(parts_meta.get("ear_r", {}).get("pivot_px", [158, 86]), half)
	_face_home = Vector2.ZERO

	tail_pivot.position = _tail_home
	tail_pivot.z_index = int(parts_meta.get("tail", {}).get("z_order", 2))
	tail_sprite.texture = tail_tex
	tail_sprite.centered = true
	tail_sprite.position = -_tail_home
	_attach_shaded_material(tail_sprite, normals_dir + "tail_normal.png")

	ear_l_pivot.position = _ear_l_home
	ear_l_pivot.z_index = int(parts_meta.get("ear_l", {}).get("z_order", 0))
	ear_l_sprite.texture = ear_l_tex
	ear_l_sprite.centered = true
	ear_l_sprite.position = -_ear_l_home
	_attach_shaded_material(ear_l_sprite, normals_dir + "ear_l_normal.png")

	ear_r_pivot.position = _ear_r_home
	ear_r_pivot.z_index = int(parts_meta.get("ear_r", {}).get("z_order", 3))
	ear_r_sprite.texture = ear_r_tex
	ear_r_sprite.centered = true
	ear_r_sprite.position = -_ear_r_home
	_attach_shaded_material(ear_r_sprite, normals_dir + "ear_r_normal.png")

	face_anchor.position = _face_home
	face_anchor.z_index = 4
	_apply_face_texture()
	set_biome_lighting(current_map_id, on_sunbeam)
	_sync_shader_orientation()


func _pivot_to_centered(px_arr: Array, half: Vector2) -> Vector2:
	return Vector2(float(px_arr[0]) - half.x, float(px_arr[1]) - half.y)


func _attach_shaded_material(sp: Sprite2D, normal_path: String) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = KEYART_SHADER
	if ResourceLoader.exists(normal_path):
		mat.set_shader_parameter("pillow_normal", load(normal_path))
		mat.set_shader_parameter("use_normal_map", 1.0)
	else:
		mat.set_shader_parameter("use_normal_map", 0.0)
	sp.material = mat
	_part_materials.append(mat)


func setup_size(target_px: Vector2, margin_ratio: float = 0.07) -> void:
	var inner_w := target_px.x * (1.0 - margin_ratio * 2.0)
	var inner_h := target_px.y * (1.0 - margin_ratio * 2.0)
	var s := minf(inner_w / maxf(1.0, canvas_size.x), inner_h / maxf(1.0, canvas_size.y))
	base_scale = Vector2(s, s)
	_apply_rig_scale(Vector2.ONE)


func _apply_rig_scale(anim_scale: Vector2) -> void:
	if rig_root == null:
		return
	rig_root.scale = Vector2(base_scale.x * anim_scale.x * flip_sign, base_scale.y * anim_scale.y)


func set_flip_and_rot(p_flip_sign: float, p_rig_rot_rad: float) -> void:
	flip_sign = -1.0 if p_flip_sign < 0.0 else 1.0
	rig_rot_rad = p_rig_rot_rad
	if rig_root:
		rig_root.rotation = rig_rot_rad
	_apply_rig_scale(Vector2.ONE)
	_sync_shader_orientation()


func _sync_shader_orientation() -> void:
	for mat in _part_materials:
		mat.set_shader_parameter("flip_sign", flip_sign)
		mat.set_shader_parameter("rig_rot_rad", rig_rot_rad)
	if thickness_base:
		# Screen-space thickness offset (+1.2, +2.2) mapped back into RigRoot local axes
		var scr_off := Vector2(1.2, 2.2).rotated(-rig_rot_rad)
		thickness_base.position = Vector2(scr_off.x * flip_sign, scr_off.y)


func set_expression_state(state_name: String) -> void:
	expr_state = state_name
	_apply_face_texture()
	_update_warm_tint()


func _apply_face_texture() -> void:
	if face_sprite == null:
		return
	if _blink_remaining > 0.0 and (expr_state == "awake" or expr_state == "happy"):
		face_sprite.texture = _tex_faces.get("blink", _tex_faces.get("awake"))
		return
	match expr_state:
		"sleep":
			face_sprite.texture = _tex_faces.get("sleep", _tex_faces.get("awake"))
		"annoyed", "invalid":
			face_sprite.texture = _tex_faces.get("judge", _tex_faces.get("awake"))
		_:
			face_sprite.texture = _tex_faces.get("awake")


func set_drag_velocity(world_vel: Vector2) -> void:
	var lv := world_vel.rotated(-rig_rot_rad)
	lv.x *= flip_sign
	_local_vel = _local_vel.lerp(lv, 0.35)


func set_lifted(lifted: bool) -> void:
	is_lifted = lifted
	if not lifted:
		_local_vel = Vector2.ZERO


func set_biome_lighting(map_id: int, p_on_sunbeam: bool) -> void:
	current_map_id = map_id
	on_sunbeam = p_on_sunbeam
	var rim_col := Color("#FFF7E6")
	var rim_str := 0.26
	var sh_tint := Color("#8A7CA8")
	if map_id == 4: # Neon Arcade: subtle cyan-magenta rim
		rim_col = Color("#6CEEFF")
		rim_str = 0.42
		sh_tint = Color("#665A99")
	elif map_id == 5: # Space Station: cool starlight rim
		rim_col = Color("#B5E8FF")
		rim_str = 0.36
		sh_tint = Color("#68649C")
	for mat in _part_materials:
		mat.set_shader_parameter("rim_color", rim_col)
		mat.set_shader_parameter("rim_strength", rim_str)
		mat.set_shader_parameter("shadow_tint", sh_tint)
	_update_warm_tint()


func _update_warm_tint() -> void:
	var wt := 0.22 if on_sunbeam else (0.14 if expr_state == "sleep" else 0.0)
	for mat in _part_materials:
		mat.set_shader_parameter("warm_tint", wt)


func set_catnip(active: bool) -> void:
	for mat in _part_materials:
		mat.set_shader_parameter("catnip_mix", 0.82 if active else 0.0)


func trigger_flash(col: Color, duration: float = 0.18) -> void:
	for mat in _part_materials:
		mat.set_shader_parameter("flash_color", col)
		mat.set_shader_parameter("flash_mix", 0.50)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		for mat in _part_materials:
			mat.set_shader_parameter("flash_mix", v)
	, 0.50, 0.0, duration)


func play_drop_valid(target_expr: String = "sleep") -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	# 85ms bottom squash -> hide face swap at bottom -> TRANS_BACK rebound
	_active_tween = create_tween()
	_active_tween.tween_method(func(sy: float) -> void:
		_apply_rig_scale(Vector2(1.0 / sqrt(maxf(sy, 0.5)), sy))
	, 1.0, 0.84, 0.085).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_callback(func() -> void:
		set_expression_state(target_expr)
	)
	_active_tween.tween_method(func(sy: float) -> void:
		_apply_rig_scale(Vector2(1.0 / sqrt(maxf(sy, 0.5)), sy))
	, 0.84, 1.0, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	trigger_flash(Color.WHITE, 0.14)


func play_invalid() -> void:
	set_expression_state("annoyed")
	trigger_flash(Color("#FF9CB5"), 0.18)
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = create_tween()
	_active_tween.tween_property(rig_root, "position:x", -9.0, 0.045)
	_active_tween.tween_property(rig_root, "position:x", 8.0, 0.05)
	_active_tween.tween_property(rig_root, "position:x", -4.5, 0.045)
	_active_tween.tween_property(rig_root, "position:x", 2.0, 0.04)
	_active_tween.tween_property(rig_root, "position:x", 0.0, 0.04)


func play_victory_wave(delay_sec: float) -> void:
	set_expression_state("happy")
	var tw := create_tween()
	tw.tween_interval(delay_sec)
	tw.tween_property(rig_root, "position:y", -24.0, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(rig_root, "position:y", 0.0, 0.20).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_time += delta
	if rig_root == null:
		return

	# Auto-blink timer (110ms every 3-6s when awake/happy)
	if expr_state == "awake" or expr_state == "happy":
		if _blink_remaining > 0.0:
			_blink_remaining -= delta
			if _blink_remaining <= 0.0:
				_apply_face_texture()
		else:
			_blink_timer -= delta
			if _blink_timer <= 0.0:
				_blink_remaining = 0.11
				_blink_timer = randf_range(3.0, 6.0)
				_apply_face_texture()

	# Random ear twitch timer
	if _ear_twitch_remaining > 0.0:
		_ear_twitch_remaining = maxf(0.0, _ear_twitch_remaining - delta)
	else:
		_ear_twitch_timer -= delta
		if _ear_twitch_timer <= 0.0:
			_ear_twitch_remaining = 0.22
			_ear_twitch_left = randf() < 0.5
			_ear_twitch_timer = randf_range(2.6, 6.0)

	# 1. Volume-preserving breathing (skipped during active squash tween)
	var breath_hz := 0.45 if expr_state == "sleep" else (0.95 if expr_state == "happy" else 0.78)
	var breath_amp := 0.018 if expr_state == "sleep" else 0.028
	var breath := sin(_time * breath_hz * TAU + _breath_phase)
	if _active_tween == null or not _active_tween.is_valid():
		var sy := 1.0 + breath * breath_amp
		_apply_rig_scale(Vector2(1.0 / sqrt(maxf(sy, 0.5)), sy))

	# 2. Tail spring wag + drag inertia lag
	var wag_speed := 1.8 if expr_state == "sleep" else (11.5 if expr_state == "annoyed" else (6.5 if expr_state == "happy" else 3.4))
	var wag_amp := 0.05 if expr_state == "sleep" else (0.14 if expr_state == "annoyed" else (0.24 if expr_state == "happy" else 0.16))
	var target_tail := sin(_time * wag_speed + _breath_phase) * wag_amp
	if is_lifted:
		target_tail += clampf(-_local_vel.x * 0.0005, -0.28, 0.28)
	var acc := (target_tail - _tail_spring_angle) * 42.0 - _tail_spring_vel * 7.5
	_tail_spring_vel += acc * delta
	_tail_spring_angle += _tail_spring_vel * delta
	if tail_pivot:
		tail_pivot.rotation = _tail_spring_angle

	# 3. 2.5D Parallax on FaceAnchor & Ears
	var vel_shift := Vector2(
		clampf(_local_vel.x * 0.004, -3.5, 3.5),
		clampf(_local_vel.y * 0.004, -2.5, 2.5)
	)
	if face_anchor:
		face_anchor.position = _face_home + vel_shift + Vector2(0.0, -breath * 1.4)

	var ear_droop := 0.16 if expr_state == "annoyed" else (0.09 if expr_state == "sleep" or is_lifted else (-0.06 if expr_state == "happy" else 0.0))
	var twitch_val := sin((_ear_twitch_remaining / 0.22) * PI) * 0.22 if _ear_twitch_remaining > 0.0 else 0.0
	if ear_l_pivot:
		ear_l_pivot.position = _ear_l_home + vel_shift * 0.45
		ear_l_pivot.rotation = -ear_droop - (twitch_val if _ear_twitch_left else 0.0)
	if ear_r_pivot:
		ear_r_pivot.position = _ear_r_home + vel_shift * 0.45
		ear_r_pivot.rotation = ear_droop + (twitch_val if not _ear_twitch_left else 0.0)

	if not is_lifted:
		_local_vel = _local_vel.lerp(Vector2.ZERO, clampf(delta * 8.0, 0.0, 1.0))
