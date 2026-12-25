extends Node2D
class_name CatPiece

const CAT_25D_SHADER := preload("res://shaders/cat_25d_shading.gdshader")
const CAT_SHADOW_SHADER := preload("res://shaders/cat_silhouette_shadow.gdshader")
const KEYART_SHADER := preload("res://shaders/cat_soft_keyart_shade.gdshader")
const CALICO_RIG_SCENE := preload("res://scenes/rigs/CalicoRig.tscn")
const SCREEN_LIGHT_DIR := Vector2(-0.60, -0.80)

@export_group("2.5D Shading & Shadow")
@export_range(0.0, 2.0, 0.05) var shading_strength: float = 0.85:
	set(v):
		shading_strength = v
		_apply_shading_exports()
@export_range(0.0, 1.5, 0.05) var rim_strength: float = 0.45:
	set(v):
		rim_strength = v
		_apply_shading_exports()
@export var rim_color: Color = Color("#FFF6E8"):
	set(v):
		rim_color = v
		_apply_shading_exports()
@export var shade_tint: Color = Color("#8E7599"):
	set(v):
		shade_tint = v
		_apply_shading_exports()
@export var shadow_color: Color = Color("#6B567D"):
	set(v):
		shadow_color = v
		_apply_shading_exports()
@export_range(0.0, 1.0, 0.02) var shadow_alpha: float = 0.28:
	set(v):
		shadow_alpha = v
		_apply_shading_exports()
@export_range(0.0, 8.0, 0.25) var shadow_feather_px: float = 3.0:
	set(v):
		shadow_feather_px = v
		_apply_shading_exports()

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

enum ExprState {
	AWAKE,
	SLEEP,
	HAPPY,
	ANNOYED,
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
var on_sunbeam: bool = false
var annoyed_by_loud: bool = false
var hint_highlight: bool = false
var buddy_pulse: bool = false
var pet_taps: int = 0
var cell_size: float = 84.0
var tray_scale: float = 0.56
var tray_home_pos: Vector2 = Vector2.ZERO
var debug_mode: bool = false
var live_preview_text: String = ""
var live_preview_ok: bool = true
var is_held_preview: bool = false
var missing_wants: Array[String] = []
var _unhappy_age: float = 0.0

var anim_state: AnimState = AnimState.IDLE_TRAY
var expr_state: ExprState = ExprState.AWAKE
var _skin_meta: Dictionary = {}
var _breath_phase: float = 0.0
var _breath_speed_awake: float = 5.0
var _breath_speed_sleep: float = 2.8
var _time: float = 0.0
var _drag_vel_x: float = 0.0
var _last_global_x: float = 0.0
var _active_tween: Tween = null
var _shadow_tween: Tween = null
var _expr_tween: Tween = null
var _shader_mat: ShaderMaterial = null
var _shadow_mat: ShaderMaterial = null
var _keyart_mat: ShaderMaterial = null
var _shadow_screen_offset: Vector2 = Vector2(2.0, 8.0)
var _shadow_scale_mult: float = 1.0
var _shadow_alpha_mult: float = 1.0
var _current_frame_uv_rect: Vector4 = Vector4(0.0, 0.0, 1.0, 1.0)
var _invalid_emote_timer: float = 0.0
var _happy_burst_timer: float = 0.0
var _last_global_pos: Vector2 = Vector2.ZERO
var _current_map_id: int = 1
var _flip_sign: float = 1.0
var _rig_rot_rad: float = 0.0

# Hierarchy: ShadowFallback / ShadowAnchor->ShadowSprite, MotionRig->VisualRoot->(CalicoRig|CatSprite), OverlayUI + DustPuff
var shadow_fallback: Node2D = null
var shadow_anchor: Node2D = null
var _floor_contact: Sprite2D
var _contact_weight := 0.0
var shadow_sprite: Sprite2D = null
var motion_rig: Node2D = null
var visual_root: Node2D = null
var calico_rig: CalicoRig = null
var body_sprite: Sprite2D = null
var accessory_slots: Array[Sprite2D] = []
var accessory_shadows: Array[Sprite2D] = []
var _accessory_shadow_mats: Array[ShaderMaterial] = []
var _accessory_anim_state: Array[Dictionary] = [] # Per-slot optional animated sheet {atlas, tex, meta, frame, accum}
var _accessory_shadows_enabled: bool = true
var _accessory_defs: Array = []
static var _acc_tex_cache: Dictionary = {}
static var _acc_meta_cache: Dictionary = {}
static var _anchors_root_cache: Dictionary = {}
static var _anchors_by_cat: Dictionary = {}
var _frame_anchors: Dictionary = {}
var procedural_body: Node2D = null
var overlay_ui: Node2D = null
var status_bubble: CatStatusBubble = null
var dust_puff: CPUParticles2D = null

var _tex_awake: Texture2D = null
var _tex_awake_normal: Texture2D = null
var _tex_sleep: Texture2D = null
var _tex_react: Texture2D = null
var _tex_awake_vert: Texture2D = null
var _tex_sleep_vert: Texture2D = null
var _tex_awake_top: Texture2D = null
var _tex_sleep_top: Texture2D = null
var _using_fallback_tint: bool = false
var _displayed_expr: ExprState = ExprState.AWAKE
static var _logged_missing_art: Dictionary = {}

# WebP Sprite Sheet AtlasTexture animation player
var _sheet_clips: Dictionary = {}      # "idle" | "to_sleep" | "to_react" -> {tex, meta}
var _base_sheet_clips: Dictionary = {} # Original base sheets for safe full_body override fallback
var _anim_atlas: AtlasTexture = null
var _sheet_mode: String = "IDLE"       # "IDLE" | "SLEEP" | "WAKE" | "REACT_TRANSIENT" | "REACT_HOLD" | "CATNIP"
var _sheet_clip_key: String = "idle"
var _sheet_frame: int = 0
var _sheet_accum: float = 0.0
var _sheet_dir: int = 1
var _sheet_speed_mult: float = 1.0
var _sheet_hold_timer: float = 0.0
var _sheet_holding_last: bool = false
var _was_sleeping_sheet: bool = false
var _react_pingpong_active: bool = false
var _react_microshake_timer: float = 2.5
var _catnip_zoomie_timer: float = 2.8
var _catnip_zoomie_burst: float = 0.0

const BASE_SHAPE_SKIN := {
	"1x1": "cream_1x1",
	"1x2": "calico_1x2",
	"1x3": "white_1x3",
	"2x2": "black_2x2",
	"L-3": "orange_l3",
}


func can_rotate() -> bool:
	return shape_id != "1x1" and shape_id != "2x2"


func get_allowed_rotation_count() -> int:
	if shape_id == "1x1" or shape_id == "2x2":
		return 1
	if shape_id == "1x2" or shape_id == "1x3":
		return 2
	return 4


func normalize_rotation_deg(deg: int) -> int:
	var count := get_allowed_rotation_count()
	if count == 1:
		return 0
	var steps := posmod(int(roundf(float(deg) / 90.0)), count)
	return steps * 90


func setup(cat_def: Dictionary, p_cell_size: float, gameplay: bool = true) -> void:
	cat_id = str(cat_def.get("id", "cat"))
	shape_id = str(cat_def.get("shape_id", "1x1"))
	skin_id = str(cat_def.get("skin_id", cat_id))
	if gameplay and shape_id == "1x2":
		var equipped := SaveManager.get_equipped_skin(shape_id)
		var entry: Dictionary = LevelData.skins_by_id.get(equipped, {})
		if entry.get("shape_id") == shape_id and equipped in SaveManager.data.get("owned_skins", []):
			skin_id = equipped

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
	solution_rot = normalize_rotation_deg(int(cat_def.get("solution_rot", 0)))
	rotation_deg = 0
	cell_size = p_cell_size
	_breath_phase = randf() * TAU
	_breath_speed_awake = randf_range(0.74, 0.88) * TAU
	_breath_speed_sleep = randf_range(0.40, 0.50) * TAU
	_skin_meta = LevelData.get_skin(skin_id)

	_build_hierarchy()
	_try_load_textures()
	if has_anim_sheets():
		var anchor_key := skin_id if _has_anchors_for(skin_id) else str(BASE_SHAPE_SKIN.get(shape_id, skin_id))
		_frame_anchors = _load_cat_anchors(anchor_key)
	_try_attach_cutout_rig()
	_refresh_visuals()


func _try_attach_cutout_rig() -> void:
	if calico_rig != null:
		return
	if skin_id == "calico_1x2" and FileAccess.file_exists("res://assets/cats/1x2/calico_1x2/parts/parts_manifest.json"):
		calico_rig = CALICO_RIG_SCENE.instantiate() as CalicoRig
		visual_root.add_child(calico_rig)
		calico_rig.set_biome_lighting(_current_map_id, on_sunbeam)


func _build_hierarchy() -> void:
	if shadow_sprite != null:
		return

	var base_mat := ShaderMaterial.new()
	base_mat.shader = CAT_25D_SHADER
	_shader_mat = base_mat.duplicate() as ShaderMaterial
	_shader_mat.set_shader_parameter("jelly_phase", _breath_phase)
	_shader_mat.set_shader_parameter("jelly_strength", 0.0)
	_shader_mat.set_shader_parameter("warm_tint_mix", 0.0)
	_shader_mat.set_shader_parameter("recolor_enabled", false)
	_shader_mat.set_shader_parameter("frame_uv_rect", _current_frame_uv_rect)
	_shader_mat.set_shader_parameter("light_dir_local", SCREEN_LIGHT_DIR.normalized())

	var sh_base := ShaderMaterial.new()
	sh_base.shader = CAT_SHADOW_SHADER
	_shadow_mat = sh_base.duplicate() as ShaderMaterial
	_shadow_mat.set_shader_parameter("frame_uv_rect", _current_frame_uv_rect)

	_apply_shading_exports()

	_keyart_mat = ShaderMaterial.new()
	_keyart_mat.shader = KEYART_SHADER
	_keyart_mat.set_shader_parameter("use_normal_map", 0.0)

	_floor_contact = Sprite2D.new()
	_floor_contact.name = "FloorContact"
	_floor_contact.texture = preload("res://assets/ui/props_themes/contact.tres")
	_floor_contact.visible = false
	add_child(_floor_contact)

	shadow_fallback = _ShadowDrawer.new()
	shadow_fallback.name = "ShadowFallback"
	shadow_fallback.piece = self
	shadow_fallback.visible = false
	add_child(shadow_fallback)

	shadow_anchor = Node2D.new()
	shadow_anchor.name = "ShadowAnchor"
	add_child(shadow_anchor)

	shadow_sprite = Sprite2D.new()
	shadow_sprite.name = "ShadowSprite"
	shadow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shadow_sprite.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
	shadow_sprite.material = _shadow_mat
	shadow_sprite.visible = false
	shadow_anchor.add_child(shadow_sprite)

	motion_rig = Node2D.new()
	motion_rig.name = "MotionRig"
	add_child(motion_rig)

	visual_root = Node2D.new()
	visual_root.name = "VisualRoot"
	motion_rig.add_child(visual_root)

	body_sprite = Sprite2D.new()
	body_sprite.name = "CatSprite"
	body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	body_sprite.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
	body_sprite.material = _shader_mat
	body_sprite.visible = false
	visual_root.add_child(body_sprite)

	accessory_slots.clear()
	accessory_shadows.clear()
	_accessory_shadow_mats.clear()
	_accessory_anim_state.clear()
	_ensure_accessory_slot_count(2)

	procedural_body = _ProceduralCatBody.new()
	procedural_body.name = "ProceduralBody"
	procedural_body.piece = self
	procedural_body.material = _shader_mat
	visual_root.add_child(procedural_body)

	dust_puff = CPUParticles2D.new()
	dust_puff.name = "DustPuff"
	dust_puff.one_shot = true
	dust_puff.emitting = false
	dust_puff.amount = 8
	dust_puff.lifetime = 0.36
	dust_puff.explosiveness = 0.92
	dust_puff.direction = Vector2(0, -0.35)
	dust_puff.spread = 155.0
	dust_puff.initial_velocity_min = 42.0
	dust_puff.initial_velocity_max = 95.0
	dust_puff.gravity = Vector2(0, 60.0)
	dust_puff.scale_amount_min = 3.5
	dust_puff.scale_amount_max = 6.5
	dust_puff.color = Color("#FFF4E0")
	add_child(dust_puff)

	overlay_ui = _CatOverlayDrawer.new()
	overlay_ui.name = "OverlayUI"
	overlay_ui.z_index = 35
	overlay_ui.piece = self
	add_child(overlay_ui)

	status_bubble = CatStatusBubble.new()
	status_bubble.name = "CatStatusBubble"
	status_bubble.set_phase_stagger(float(abs(cat_id.hash()) % 5) * 0.55)
	add_child(status_bubble)


func _try_load_textures() -> void:
	_using_fallback_tint = false
	_tex_awake = _load_cat_tex("awake", skin_id)
	_tex_sleep = _load_cat_tex("sleep", skin_id)
	_tex_react = _load_cat_tex("react", skin_id)

	# Fallback to base shape sprite + gentle base_color tint when skin doesn't have its own art yet
	if _tex_awake == null:
		var base_sid: String = str(BASE_SHAPE_SKIN.get(shape_id, ""))
		if base_sid != "" and base_sid != skin_id:
			_tex_awake = _load_cat_tex("awake", base_sid)
			_tex_sleep = _load_cat_tex("sleep", base_sid)
			if _tex_awake != null:
				_using_fallback_tint = true
				_log_missing_art_once("using_tinted_base:" + base_sid)

	if _tex_awake != null and _tex_sleep == null:
		_tex_sleep = _tex_awake
	var load_sid := str(BASE_SHAPE_SKIN.get(shape_id, skin_id)) if _using_fallback_tint else skin_id
	_tex_awake_normal = _load_cat_tex("awake_normal", load_sid)
	if _keyart_mat != null:
		if _tex_awake_normal != null:
			_keyart_mat.set_shader_parameter("pillow_normal", _tex_awake_normal)
			_keyart_mat.set_shader_parameter("use_normal_map", 1.0)
		else:
			_keyart_mat.set_shader_parameter("use_normal_map", 0.0)
	_try_load_anim_sheets(load_sid)
	if shape_id == "1x3":
		_tex_awake_vert = _load_cat_tex("awake_vert", load_sid)
		_tex_sleep_vert = _load_cat_tex("sleep_vert", load_sid)
		if _tex_awake_vert != null and _tex_sleep_vert == null:
			_tex_sleep_vert = _tex_awake_vert
	elif shape_id == "L-3":
		_tex_awake_top = _load_cat_tex("awake_top", load_sid)
		_tex_sleep_top = _load_cat_tex("sleep_top", load_sid)
		if _tex_awake_top != null and _tex_sleep_top == null:
			_tex_sleep_top = _tex_awake_top


func _try_load_anim_sheets(target_skin_id: String) -> void:
	_sheet_clips.clear()
	_base_sheet_clips.clear()
	var base_dir := "res://assets/cats/%s/%s/" % [shape_id, target_skin_id]
	var clip_aliases := {
		"idle": ["idle"],
		"to_sleep": ["to_sleep", "sleep"],
		"to_react": ["to_react", "react"],
	}
	for key: String in ["idle", "to_sleep", "to_react"]:
		for stem: String in clip_aliases[key]:
			var sheet_path: String = base_dir + stem + "_sheet.webp"
			var meta_path: String = base_dir + stem + "_meta.json"
			if ResourceLoader.exists(sheet_path) and FileAccess.file_exists(meta_path):
				var tex := load(sheet_path) as Texture2D
				var f := FileAccess.open(meta_path, FileAccess.READ)
				if tex != null and f != null:
					var parsed: Variant = JSON.parse_string(f.get_as_text())
					f.close()
					if parsed is Dictionary:
						_sheet_clips[key] = {"tex": tex, "meta": parsed}
						_base_sheet_clips[key] = {"tex": tex, "meta": parsed}
						break
	if _sheet_clips.has("idle"):
		_anim_atlas = AtlasTexture.new()
		_play_sheet_mode("IDLE")


func _apply_override_sheets(override_dict: Dictionary) -> void:
	if _base_sheet_clips.is_empty():
		return
	_sheet_clips.clear()
	for k in _base_sheet_clips:
		var base_entry: Dictionary = _base_sheet_clips[k]
		_sheet_clips[k] = {"tex": base_entry["tex"], "meta": base_entry["meta"]}
	if not override_dict.is_empty():
		for key: String in ["idle", "to_sleep", "to_react"]:
			var spath := str(override_dict.get(key, ""))
			if spath == "" or not ResourceLoader.exists(spath):
				continue
			var otex := load(spath) as Texture2D
			if otex == null:
				continue
			var ometa: Dictionary = _base_sheet_clips.get(key, {}).get("meta", {})
			if spath.ends_with("_sheet.webp") or spath.ends_with("_sheet.png"):
				var ext_len := 11 if spath.ends_with("_sheet.webp") else 10
				var mpath := spath.substr(0, spath.length() - ext_len) + "_meta.json"
				if FileAccess.file_exists(mpath):
					var f := FileAccess.open(mpath, FileAccess.READ)
					if f != null:
						var parsed: Variant = JSON.parse_string(f.get_as_text())
						f.close()
						if parsed is Dictionary:
							ometa = parsed
			if not ometa.is_empty():
				_sheet_clips[key] = {"tex": otex, "meta": ometa}
	if has_anim_sheets():
		_apply_sheet_frame()


func has_anim_sheets() -> bool:
	return _anim_atlas != null and _sheet_clips.has("idle")


func _play_sheet_mode(mode: String) -> void:
	if not has_anim_sheets():
		return
	_sheet_mode = mode
	_sheet_accum = 0.0
	_sheet_hold_timer = 0.0
	_sheet_holding_last = false
	_react_pingpong_active = false

	match mode:
		"IDLE":
			_sheet_clip_key = "idle"
			_sheet_frame = 0
			_sheet_dir = 1
			_sheet_speed_mult = 1.0
			_was_sleeping_sheet = false
		"SLEEP":
			if _sheet_clips.has("to_sleep"):
				_sheet_clip_key = "to_sleep"
				var m: Dictionary = _sheet_clips["to_sleep"]["meta"]
				var cnt := int(m.get("frame_count", 1))
				if _was_sleeping_sheet:
					_sheet_frame = maxi(0, cnt - 1)
					_sheet_holding_last = true
				else:
					_sheet_frame = 0
					_sheet_dir = 1
					_sheet_speed_mult = 1.0
				_was_sleeping_sheet = true
			else:
				_sheet_clip_key = "idle"
				_sheet_frame = 0
		"WAKE":
			if _sheet_clips.has("to_sleep"):
				_sheet_clip_key = "to_sleep"
				var m2: Dictionary = _sheet_clips["to_sleep"]["meta"]
				_sheet_frame = maxi(0, int(m2.get("frame_count", 1)) - 1)
				_sheet_dir = -1
				_sheet_speed_mult = 1.5
				_was_sleeping_sheet = false
			else:
				_play_sheet_mode("IDLE")
				return
		"REACT_TRANSIENT":
			if _sheet_clips.has("to_react"):
				_sheet_clip_key = "to_react"
				_sheet_frame = 0
				_sheet_dir = 1
				_sheet_speed_mult = 1.0
				_was_sleeping_sheet = false
			else:
				_play_sheet_mode("IDLE")
				return
		"REACT_HOLD":
			if _sheet_clips.has("to_react"):
				_sheet_clip_key = "to_react"
				_sheet_frame = 0
				_sheet_dir = 1
				_sheet_speed_mult = 1.0
				_was_sleeping_sheet = false
				_react_microshake_timer = randf_range(2.0, 2.8)
			else:
				_play_sheet_mode("IDLE")
				return
		"CATNIP":
			if _sheet_clips.has("to_sleep"):
				_sheet_clip_key = "to_sleep"
				var ms: Dictionary = _sheet_clips["to_sleep"]["meta"]
				var cnt_s := maxi(1, int(ms.get("frame_count", 1)))
				_sheet_frame = clampi(int(ms.get("catnip_frame", int(cnt_s / 2.0))), 0, cnt_s - 1)
				_sheet_holding_last = true
				_was_sleeping_sheet = false
			else:
				_sheet_clip_key = "idle"
				_sheet_frame = 0
				_sheet_holding_last = true

	_apply_sheet_frame()
	if _frame_anchors.is_empty():
		_update_accessory_transforms()


func _apply_sheet_frame() -> void:
	if not has_anim_sheets() or not _sheet_clips.has(_sheet_clip_key):
		return
	var entry: Dictionary = _sheet_clips[_sheet_clip_key]
	var tex: Texture2D = entry["tex"]
	var m: Dictionary = entry["meta"]
	var cols := maxi(1, int(m.get("cols", 1)))
	var fw := maxi(1, int(m.get("frame_w", 128)))
	var fh := maxi(1, int(m.get("frame_h", 128)))
	var pad := int(m.get("padding", 2))
	var cnt := maxi(1, int(m.get("frame_count", 1)))
	var fidx := clampi(_sheet_frame, 0, cnt - 1)
	var col := fidx % cols
	var row := int(floorf(float(fidx) / float(cols)))
	_anim_atlas.atlas = tex
	_anim_atlas.region = Rect2(
		float(pad + col * (fw + pad)),
		float(pad + row * (fh + pad)),
		float(fw),
		float(fh)
	)
	var atlas_sz := tex.get_size()
	if atlas_sz.x > 0.0 and atlas_sz.y > 0.0:
		_current_frame_uv_rect = Vector4(
			_anim_atlas.region.position.x / atlas_sz.x,
			_anim_atlas.region.position.y / atlas_sz.y,
			_anim_atlas.region.size.x / atlas_sz.x,
			_anim_atlas.region.size.y / atlas_sz.y
		)
	else:
		_current_frame_uv_rect = Vector4(0.0, 0.0, 1.0, 1.0)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("frame_uv_rect", _current_frame_uv_rect)
	if _shadow_mat != null:
		_shadow_mat.set_shader_parameter("frame_uv_rect", _current_frame_uv_rect)
	if shadow_sprite != null and body_sprite != null and body_sprite.visible:
		shadow_sprite.texture = body_sprite.texture
	# Same frame on reverse, hold and multi-frame steps, before the tween callback.
	if not _frame_anchors.is_empty() and not _accessory_defs.is_empty():
		_update_accessory_transforms()


func _step_anim_sheet(delta: float) -> void:
	if not has_anim_sheets() or not _sheet_clips.has(_sheet_clip_key):
		return
	if _sheet_holding_last:
		return
	var m: Dictionary = _sheet_clips[_sheet_clip_key]["meta"]
	var cnt := maxi(1, int(m.get("frame_count", 1)))
	var fps := maxf(1.0, float(m.get("fps", 12)) * _sheet_speed_mult)

	if _sheet_hold_timer > 0.0:
		_sheet_hold_timer -= delta
		if _sheet_hold_timer <= 0.0:
			# After holding REACT peak ~300ms, reverse back to IDLE at 1.4x
			_sheet_dir = -1
			_sheet_speed_mult = 1.4
		return

	_sheet_accum += delta * fps
	if _sheet_accum < 1.0:
		return
	var steps := int(floorf(_sheet_accum))
	_sheet_accum -= float(steps)

	if _sheet_mode == "IDLE":
		_sheet_frame = (_sheet_frame + steps) % cnt
		_apply_sheet_frame()
	elif _sheet_mode == "SLEEP":
		_sheet_frame = mini(cnt - 1, _sheet_frame + steps)
		_apply_sheet_frame()
		if _sheet_frame >= cnt - 1:
			_sheet_holding_last = true
	elif _sheet_mode == "WAKE":
		_sheet_frame = maxi(0, _sheet_frame - steps)
		_apply_sheet_frame()
		if _sheet_frame <= 0:
			_play_sheet_mode("IDLE")
	elif _sheet_mode == "REACT_TRANSIENT":
		var ret_mode := str(m.get("return_mode", "hold_and_reverse"))
		if ret_mode == "forward_to_idle":
			_sheet_frame = mini(cnt - 1, _sheet_frame + steps)
			_apply_sheet_frame()
			if _sheet_frame >= cnt - 1:
				if locked_anchor or (is_placed and is_satisfied):
					expr_state = ExprState.SLEEP
					_was_sleeping_sheet = false
					_play_sheet_mode("SLEEP")
				else:
					_play_sheet_mode("IDLE")
		elif _sheet_dir > 0:
			_sheet_frame = mini(cnt - 1, _sheet_frame + steps)
			_apply_sheet_frame()
			if _sheet_frame >= cnt - 1:
				var hold_ms := float(m.get("hold_last_ms", 300))
				_sheet_hold_timer = clampf(hold_ms / 1000.0, 0.25, 0.40)
		else:
			_sheet_frame = maxi(0, _sheet_frame - steps)
			_apply_sheet_frame()
			if _sheet_frame <= 0:
				if locked_anchor or (is_placed and is_satisfied):
					expr_state = ExprState.SLEEP
					_was_sleeping_sheet = false
					_play_sheet_mode("SLEEP")
				else:
					_play_sheet_mode("IDLE")
	elif _sheet_mode == "REACT_HOLD":
		var peak := clampi(int(m.get("react_peak_frame", cnt - 1)), 0, cnt - 1)
		var hrange: Array = m.get("react_hold_range", [peak, peak])
		var r_lo := clampi(int(hrange[0]), 0, cnt - 1)
		var r_hi := clampi(int(hrange[1]), r_lo, cnt - 1)
		if not _react_pingpong_active:
			_sheet_frame = mini(peak, _sheet_frame + steps)
			_apply_sheet_frame()
			if _sheet_frame >= peak:
				_react_pingpong_active = true
				_sheet_speed_mult = 0.25 # Gentle ~3.5 fps hold ping-pong at peak
				_sheet_dir = -1 if peak >= r_hi else 1
		elif r_hi > r_lo:
			_sheet_frame += _sheet_dir * steps
			if _sheet_frame >= r_hi:
				_sheet_frame = r_hi
				_sheet_dir = -1
			elif _sheet_frame <= r_lo:
				_sheet_frame = r_lo
				_sheet_dir = 1
			_apply_sheet_frame()


func _load_cat_tex(state_name: String, target_skin_id: String) -> Texture2D:
	for ext: String in ["webp", "png"]:
		var path: String = "res://assets/cats/%s/%s/%s.%s" % [shape_id, target_skin_id, state_name, ext]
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


func get_bottom_pivot() -> Vector2:
	var sz := get_pixel_size()
	return Vector2(sz.x * 0.5, sz.y)


func contains_local_point(local_pt: Vector2) -> bool:
	var cells := get_cells()
	for c in cells:
		var r := Rect2(Vector2(c.x * cell_size, c.y * cell_size), Vector2(cell_size, cell_size))
		if r.grow(4.0).has_point(local_pt):
			return true
	# Expanded >= 44x44px invisible tap target around the rotate hint badge on waiting rotatable cats
	if not is_placed and can_rotate():
		var rot_center := _get_rotate_badge_local_pos()
		var half_hit := 24.0 / maxf(scale.x, 0.25)
		var rot_rect := Rect2(rot_center - Vector2(half_hit, half_hit), Vector2(half_hit * 2.0, half_hit * 2.0))
		if rot_rect.has_point(local_pt):
			return true
	return false


static var _fx_anchors_cache: Dictionary = {}
static var _fx_anchors_loaded: bool = false
static var _status_fx_tex: Dictionary = {}
static var _prop_fx_tex: Dictionary = {}


static func _ensure_fx_assets_loaded() -> void:
	if not _fx_anchors_loaded:
		_fx_anchors_loaded = true
		var apath := "res://data/cat_fx_anchors.json"
		if FileAccess.file_exists(apath):
			var f := FileAccess.open(apath, FileAccess.READ)
			if f != null:
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if parsed is Dictionary:
					_fx_anchors_cache = parsed.get("cats", {})
	if _status_fx_tex.is_empty():
		var fx_names := [
			"fx_z_large", "fx_z_medium", "fx_z_small", "fx_zzz_cluster",
			"status_alert_bang", "status_anger_vein", "status_check_ok",
			"status_cross_bad", "status_question",
			"bubble_blank", "bubble_fish", "bubble_sun", "bubble_pillow",
			"fx_star_gold", "fx_heart_pink",
		]
		for n in fx_names:
			var p := "res://assets/ui/status_fx/%s.webp" % n
			if ResourceLoader.exists(p):
				_status_fx_tex[n] = load(p) as Texture2D
	if _prop_fx_tex.is_empty():
		for pn in ["yarn_ball", "fish_bowl", "sunbeam", "cushion"]:
			var pp := "res://assets/props/%s.webp" % pn
			if ResourceLoader.exists(pp):
				_prop_fx_tex[pn] = load(pp) as Texture2D


func get_head_anchor_local() -> Vector2:
	_ensure_fx_assets_loaded()
	var base_key := str(BASE_SHAPE_SKIN.get(shape_id, skin_id))
	var sz := get_pixel_size()
	var uv := Vector2(0.5, 0.12)
	if _fx_anchors_cache.has(base_key):
		var cinfo: Dictionary = _fx_anchors_cache[base_key]
		var amap: Dictionary = cinfo.get("anchors", {})
		var akey := "0"
		if shape_id == "L-3":
			akey = get_l3_empty_corner()
		elif shape_id == "1x2" or shape_id == "1x3":
			var b := get_bounds()
			akey = "90" if b.y > b.x else "0"
		if amap.has(akey):
			var arr: Array = amap[akey]
			uv = Vector2(float(arr[0]), float(arr[1]))
		elif amap.has("0"):
			var arr0: Array = amap["0"]
			uv = Vector2(float(arr0[0]), float(arr0[1]))
	var local_pt := Vector2(sz.x * uv.x, sz.y * uv.y)
	# Clamp so icons on top-row cats never clip or collide with Tier-1 scalloped wooden shelf!
	if get_viewport() != null:
		var vp := get_viewport().get_visible_rect().size
		var sm := BackgroundController.compute_shelf_metrics(vp)
		var min_world_y := float(sm["ledge_bottom_y"]) + 34.0
		var world_y := global_position.y + local_pt.y * scale.y
		if world_y < min_world_y:
			local_pt.y += (min_world_y - world_y) / maxf(scale.y, 0.25)
	return local_pt


func get_sleep_fx_params() -> Dictionary:
	_ensure_fx_assets_loaded()
	var base_key := str(BASE_SHAPE_SKIN.get(shape_id, skin_id))
	if _fx_anchors_cache.has(base_key):
		var cinfo: Dictionary = _fx_anchors_cache[base_key]
		return {
			"scale": float(cinfo.get("sleep_scale", 1.0)),
			"speed": float(cinfo.get("sleep_speed", 1.0)),
		}
	return {"scale": 1.0, "speed": 1.0}


func trigger_happy_burst() -> void:
	_happy_burst_timer = 0.78
	if overlay_ui:
		overlay_ui.queue_redraw()


func _resolve_need_icon_tex(want_key: String) -> Texture2D:
	_ensure_fx_assets_loaded()
	if _prop_fx_tex.has(want_key):
		return _prop_fx_tex[want_key]
	match want_key:
		"buddy":
			return _status_fx_tex.get("fx_heart_pink", null)
		"shy", "loud":
			return _status_fx_tex.get("status_anger_vein", null)
	return null


func _sync_status_bubble() -> void:
	if status_bubble == null:
		return
	if anim_state == AnimState.HINT_GHOST or catnip_active or _invalid_emote_timer > 0.0:
		status_bubble.configure_state(false, null, null, false, null)
		return

	_ensure_fx_assets_loaded()
	var head := get_head_anchor_local()
	var bubble_pos := head + Vector2(10.0, -24.0)
	# Clamp bubble cleanly inside viewport & below Tier-1 wooden shelf
	if get_viewport() != null:
		var vp := get_viewport().get_visible_rect().size
		var sm := BackgroundController.compute_shelf_metrics(vp)
		var min_wy := float(sm["ledge_bottom_y"]) + 36.0
		var wpos := global_position + bubble_pos * scale
		wpos.x = clampf(wpos.x, 42.0, vp.x - 42.0)
		wpos.y = maxf(wpos.y, min_wy)
		bubble_pos = (wpos - global_position) / Vector2(maxf(scale.x, 0.25), maxf(scale.y, 0.25))
	status_bubble.position = bubble_pos
	status_bubble.rotation = 0.0

	var alert_key := "status_anger_vein" if annoyed_by_loud else "status_alert_bang"
	var unhappy_tex: Texture2D = _status_fx_tex.get(alert_key, null)

	# 1) Held or Dragging -> lock bubble to NEED phase + mini ✓ / X / ? badge
	if anim_state == AnimState.DRAGGING or is_held_preview:
		var show_want := ""
		if not wants.is_empty():
			show_want = wants[0]
		elif not traits.is_empty():
			show_want = traits[0]
		var need_tex := _resolve_need_icon_tex(show_want)
		if need_tex == null:
			status_bubble.configure_state(false, null, null, false, null)
			return
		var badge_key := "status_question"
		if anim_state == AnimState.DRAGGING and live_preview_text != "":
			badge_key = "status_check_ok" if live_preview_ok else "status_cross_bad"
		status_bubble.configure_state(true, need_tex, unhappy_tex, true, _status_fx_tex.get(badge_key, null))
		return

	# 2) Placed & Unhappy -> single unified bubble toggling NEED (1.8s) <-> UNHAPPY (1.0s)
	if is_placed and not is_satisfied:
		var primary_missing := ""
		if not missing_wants.is_empty():
			primary_missing = missing_wants[0]
		elif not wants.is_empty():
			primary_missing = wants[0]
		elif not traits.is_empty():
			primary_missing = traits[0]
		var need_tex := _resolve_need_icon_tex(primary_missing)
		status_bubble.configure_state(true, need_tex, unhappy_tex, false, null)
		return

	# 3) Sleeping / Satisfied / Waiting at rest -> hide bubble completely
	status_bubble.configure_state(false, null, null, false, null)


func _get_rotate_badge_local_pos() -> Vector2:
	var center := get_local_center()
	return Vector2(center.x, get_pixel_size().y + 10.0)


func rotate_cw_90() -> void:
	if not can_rotate():
		set_anim_state(AnimState.ROTATE_POP)
		return
	var prev_corner := get_l3_empty_corner() if shape_id == "L-3" else ""
	var count := get_allowed_rotation_count()
	var next_step := (int(roundf(float(rotation_deg) / 90.0)) + 1) % count
	var next_deg := next_step * 90

	if motion_rig == null:
		rotation_deg = next_deg
		_refresh_visuals()
		return

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	# Smooth orientation swap: 2.5D card-flip for L-3 horizontal mirror, or 55ms shrink-pop for 1x2/1x3
	rotation_deg = next_deg
	var next_corner := get_l3_empty_corner() if shape_id == "L-3" else ""
	var is_l3_mirror := (shape_id == "L-3") and ((prev_corner == "TR" and next_corner == "TL") or (prev_corner == "TL" and next_corner == "TR") or (prev_corner == "BR" and next_corner == "BL") or (prev_corner == "BL" and next_corner == "BR"))
	_refresh_visuals()

	if is_l3_mirror:
		motion_rig.scale = Vector2(0.14, 1.04)
		_active_tween = create_tween()
		_active_tween.tween_property(motion_rig, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		motion_rig.scale = Vector2(0.76, 0.76)
		_active_tween = create_tween()
		_active_tween.tween_property(motion_rig, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_biome_lighting(map_id: int, p_on_sunbeam: bool) -> void:
	_current_map_id = map_id
	on_sunbeam = p_on_sunbeam
	if calico_rig != null:
		calico_rig.set_biome_lighting(map_id, p_on_sunbeam)
	if _keyart_mat != null:
		var rim_col := Color("#FFF7E6")
		var rim_str := 0.26
		var sh_tint := Color("#8A7CA8")
		if map_id == 4:
			rim_col = Color("#6CEEFF")
			rim_str = 0.42
			sh_tint = Color("#665A99")
		elif map_id == 5:
			rim_col = Color("#B5E8FF")
			rim_str = 0.36
			sh_tint = Color("#68649C")
		_keyart_mat.set_shader_parameter("rim_color", rim_col)
		_keyart_mat.set_shader_parameter("rim_strength", rim_str)
		_keyart_mat.set_shader_parameter("shadow_tint", sh_tint)
	_update_warm_tint()


func set_rotation_deg(deg: int) -> void:
	rotation_deg = normalize_rotation_deg(deg)
	_refresh_visuals()


func get_l3_empty_corner() -> String:
	var cells := get_cells()
	var occupied := {}
	for c in cells:
		occupied[c] = true
	if not occupied.has(Vector2i(1, 0)):
		return "TR"
	if not occupied.has(Vector2i(0, 0)):
		return "TL"
	if not occupied.has(Vector2i(1, 1)):
		return "BR"
	return "BL"


func set_expression_state(new_expr: ExprState) -> void:
	if expr_state == new_expr:
		_update_warm_tint()
		return
	expr_state = new_expr
	if new_expr == ExprState.HAPPY:
		_happy_burst_timer = 1.15
	if calico_rig != null:
		var ename := "awake"
		match new_expr:
			ExprState.SLEEP: ename = "sleep"
			ExprState.HAPPY: ename = "happy"
			ExprState.ANNOYED: ename = "annoyed"
		calico_rig.set_expression_state(ename)
	if has_anim_sheets():
		if catnip_active:
			_play_sheet_mode("CATNIP")
		else:
			match new_expr:
				ExprState.SLEEP:
					_play_sheet_mode("SLEEP")
				ExprState.ANNOYED:
					if is_placed:
						_play_sheet_mode("REACT_HOLD")
					else:
						_play_sheet_mode("REACT_TRANSIENT")
				ExprState.AWAKE:
					if _was_sleeping_sheet:
						_play_sheet_mode("WAKE")
					elif _sheet_mode != "IDLE" and _sheet_mode != "REACT_TRANSIENT":
						_play_sheet_mode("IDLE")

	# Cancel a pending Calico swap even when the next state bypasses squash.
	var squash := motion_rig != null and anim_state not in [AnimState.DRAGGING, AnimState.HOVER_PICKUP, AnimState.HINT_GHOST]
	if (squash or not _frame_anchors.is_empty()) and _expr_tween != null and _expr_tween.is_valid():
		_expr_tween.kill()
	if squash:
		_expr_tween = create_tween()
		_expr_tween.tween_property(motion_rig, "scale", Vector2(1.07, 0.90), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_expr_tween.tween_callback(func() -> void:
			_displayed_expr = expr_state
			_update_warm_tint()
			_refresh_visuals()
		)
		_expr_tween.tween_property(motion_rig, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_displayed_expr = expr_state
		_update_warm_tint()
		_refresh_visuals()


func _update_warm_tint() -> void:
	var warm := (expr_state == ExprState.SLEEP or on_sunbeam) and is_placed
	var wt := 0.22 if on_sunbeam else (0.12 if warm else 0.0)
	_set_shader("warm_tint_color", Color(1.0, 0.92, 0.68, 1.0))
	_set_shader("warm_tint_mix", wt)
	if _keyart_mat != null:
		_keyart_mat.set_shader_parameter("warm_tint", wt)
	if calico_rig != null:
		calico_rig.set_biome_lighting(_current_map_id, on_sunbeam)


const RECOLOR_UNIFORM_KEYS := [
	"recolor_enabled",
	"recolor_mode",
	"hue_shift",
	"sat_mult",
	"val_mult",
	"tint_color",
	"tint_strength",
	"outline_val_cutoff",
	"keep_white_min_val",
	"keep_white_max_sat",
	"use_target_hue_mask",
	"target_hue",
	"target_hue_range",
	"target_hue_feather",
	"target_sat_min",
	"protect_enabled",
	"protect_hue",
	"protect_hue_range",
	"protect_sat_min",
]


func set_recolor_params(params: Dictionary) -> void:
	if _shader_mat == null:
		return
	var enabled := bool(params.get("recolor_enabled", true))
	_shader_mat.set_shader_parameter("recolor_enabled", enabled)
	for key: String in RECOLOR_UNIFORM_KEYS:
		if key == "recolor_enabled" or not params.has(key):
			continue
		var val: Variant = params[key]
		if key == "tint_color":
			var c: Color = Color(val) if val is String else (val if val is Color else Color.WHITE)
			_shader_mat.set_shader_parameter("tint_color", Vector3(c.r, c.g, c.b))
		elif key == "recolor_mode":
			_shader_mat.set_shader_parameter(key, int(val))
		elif key == "use_target_hue_mask" or key == "protect_enabled":
			_shader_mat.set_shader_parameter(key, bool(val))
		else:
			_shader_mat.set_shader_parameter(key, float(val))


static var _skin_presets_cache: Dictionary = {}
static var _skin_presets_loaded: bool = false
var current_skin_preset: String = "default"


static func reload_skin_presets() -> void:
	_skin_presets_loaded = false
	_skin_presets_cache.clear()
	_acc_tex_cache.clear()
	_acc_meta_cache.clear()
	_ensure_skin_presets_loaded()


static func _ensure_skin_presets_loaded() -> void:
	if _skin_presets_loaded:
		return
	_skin_presets_loaded = true
	var path := "res://data/skin_presets.json"
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_skin_presets_cache = parsed.get("presets", {})


static func get_available_preset_ids() -> Array[String]:
	_ensure_skin_presets_loaded()
	var out: Array[String] = []
	for k in ["default", "pastel_cafe", "starry_pajama", "cozy_pajama"]:
		if _skin_presets_cache.has(k):
			out.append(k)
	for k in _skin_presets_cache.keys():
		var ks := str(k)
		if not out.has(ks):
			out.append(ks)
	if out.is_empty():
		out.append("default")
	return out


func apply_skin_preset(preset_id: String) -> void:
	_ensure_skin_presets_loaded()
	current_skin_preset = preset_id
	if not _skin_presets_cache.has(preset_id):
		_apply_override_sheets({})
		clear_recolor()
		_clear_accessories()
		return
	var preset: Dictionary = _skin_presets_cache[preset_id]
	var cats_map: Dictionary = preset.get("cats", preset) if preset.has("cats") else preset
	var base_key := str(BASE_SHAPE_SKIN.get(shape_id, skin_id))
	var key := skin_id if cats_map.has(skin_id) else base_key
	if not cats_map.has(key) or not (cats_map[key] is Dictionary):
		_apply_override_sheets({})
		clear_recolor()
		_clear_accessories()
		return
	# Use clean preset colors/accessories instead of crude fallback modulate tint
	_using_fallback_tint = false
	if body_sprite != null:
		body_sprite.modulate = Color.WHITE
	var params: Dictionary = cats_map[key]

	# Type 2 (full_body): apply override_sheets safely if files exist; otherwise fall back to base sheets
	var ov_sheets: Variant = params.get("override_sheets", null)
	if ov_sheets is Dictionary:
		_apply_override_sheets(ov_sheets as Dictionary)
	else:
		_apply_override_sheets({})

	if not bool(params.get("recolor_enabled", false)):
		clear_recolor()
	else:
		set_recolor_params(params)

	var merged_acc: Array = []
	var acc_list: Variant = params.get("accessories", [])
	if acc_list is Array:
		for item in (acc_list as Array):
			if item is Dictionary:
				var tp := str((item as Dictionary).get("texture", ""))
				if tp != "" and ResourceLoader.exists(tp):
					merged_acc.append(item)

	# Schema v2: anchor_accessories (only attach entries with existing textures — silent safe fallback)
	var anchor_acc_list: Variant = params.get("anchor_accessories", [])
	if anchor_acc_list is Array:
		for item in (anchor_acc_list as Array):
			if item is Dictionary:
				var d_in: Dictionary = item
				var tp := str(d_in.get("texture", ""))
				if tp != "" and ResourceLoader.exists(tp):
					var norm := d_in.duplicate(true)
					if not norm.has("z_offset"):
						norm["z_offset"] = int(d_in.get("z_index", 2))
					if not norm.has("flip_follow"):
						norm["flip_follow"] = true
					merged_acc.append(norm)

	# Schema v2: costume_overlay (full-body / torso overlay anchored to frame_anchors)
	var overlay: Variant = params.get("costume_overlay", null)
	if overlay is Dictionary:
		var ov_d: Dictionary = overlay
		var ov_tex := str(ov_d.get("texture", ""))
		if ov_tex != "" and ResourceLoader.exists(ov_tex):
			var ov_norm := ov_d.duplicate(true)
			if not ov_norm.has("id"):
				ov_norm["id"] = "costume_overlay"
			if not ov_norm.has("scale_rel"):
				ov_norm["scale_rel"] = 1.0
			if not ov_norm.has("z_offset"):
				ov_norm["z_offset"] = int(ov_d.get("z_index", 2))
			if not ov_norm.has("flip_follow"):
				ov_norm["flip_follow"] = true
			merged_acc.append(ov_norm)

	if not merged_acc.is_empty():
		_set_accessories(merged_acc)
	else:
		_clear_accessories()


func force_sleep_immediately() -> void:
	is_satisfied = true
	expr_state = ExprState.SLEEP
	_happy_burst_timer = 0.0
	_was_sleeping_sheet = true
	anim_state = AnimState.IDLE_PLACED_SATISFIED
	if has_anim_sheets():
		_play_sheet_mode("SLEEP")
	_refresh_visuals()
	if overlay_ui:
		overlay_ui.queue_redraw()


func set_accessory_shadows_visible(enabled: bool) -> void:
	_accessory_shadows_enabled = enabled
	_update_accessory_transforms()


func _clear_accessories() -> void:
	_accessory_defs.clear()
	if is_instance_valid(visual_root):
		visual_root.z_index = 0
	for sp in accessory_slots:
		if is_instance_valid(sp):
			sp.texture = null
			sp.visible = false
	for sh in accessory_shadows:
		if is_instance_valid(sh):
			sh.texture = null
			sh.visible = false


func _ensure_accessory_slot_count(count: int) -> void:
	if visual_root == null:
		return
	var target := clampi(count, 2, 8)
	while accessory_slots.size() < target:
		var slot_i := accessory_slots.size()
		var sh_mat := ShaderMaterial.new()
		sh_mat.shader = CAT_SHADOW_SHADER
		sh_mat.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
		sh_mat.set_shader_parameter("feather_px", 1.8)
		sh_mat.set_shader_parameter("shadow_color", Color("#5A4668"))
		sh_mat.set_shader_parameter("shadow_alpha", 0.24)
		_accessory_shadow_mats.append(sh_mat)

		var acc_sh := Sprite2D.new()
		acc_sh.name = "AccessoryShadow%d" % (slot_i + 1)
		acc_sh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		acc_sh.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
		acc_sh.material = sh_mat
		acc_sh.visible = false
		acc_sh.z_index = 1
		visual_root.add_child(acc_sh)
		accessory_shadows.append(acc_sh)

		var acc_sp := Sprite2D.new()
		acc_sp.name = "AccessorySlot%d" % (slot_i + 1)
		acc_sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		acc_sp.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
		acc_sp.material = null
		acc_sp.visible = false
		acc_sp.z_index = 2
		visual_root.add_child(acc_sp)
		accessory_slots.append(acc_sp)
		_accessory_anim_state.append({})


static func _load_acc_anim_meta(tex_path: String) -> Dictionary:
	if _acc_meta_cache.has(tex_path):
		return _acc_meta_cache[tex_path]
	var meta: Dictionary = {}
	if tex_path.ends_with("_sheet.webp") or tex_path.ends_with("_sheet.png"):
		var ext_len := 11 if tex_path.ends_with("_sheet.webp") else 10
		var meta_path := tex_path.substr(0, tex_path.length() - ext_len) + "_meta.json"
		if FileAccess.file_exists(meta_path):
			var f := FileAccess.open(meta_path, FileAccess.READ)
			if f != null:
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if parsed is Dictionary:
					meta = parsed
	_acc_meta_cache[tex_path] = meta
	return meta


func _apply_acc_anim_frame(slot_i: int) -> void:
	if slot_i < 0 or slot_i >= _accessory_anim_state.size():
		return
	var st: Dictionary = _accessory_anim_state[slot_i]
	if st.is_empty():
		return
	var atlas: AtlasTexture = st["atlas"]
	var tex: Texture2D = st["tex"]
	var m: Dictionary = st["meta"]
	var cols := maxi(1, int(m.get("cols", 1)))
	var fw := maxi(1, int(m.get("frame_w", 128)))
	var fh := maxi(1, int(m.get("frame_h", 128)))
	var pad := int(m.get("padding", 2))
	var cnt := maxi(1, int(m.get("frame_count", 1)))
	var fidx := clampi(int(st["frame"]), 0, cnt - 1)
	var col := fidx % cols
	var row := int(floorf(float(fidx) / float(cols)))
	atlas.atlas = tex
	atlas.region = Rect2(
		float(pad + col * (fw + pad)),
		float(pad + row * (fh + pad)),
		float(fw),
		float(fh)
	)
	var asz := tex.get_size()
	if slot_i < _accessory_shadow_mats.size() and _accessory_shadow_mats[slot_i] != null and asz.x > 0.0 and asz.y > 0.0:
		_accessory_shadow_mats[slot_i].set_shader_parameter("frame_uv_rect", Vector4(
			atlas.region.position.x / asz.x,
			atlas.region.position.y / asz.y,
			atlas.region.size.x / asz.x,
			atlas.region.size.y / asz.y
		))


func _step_accessory_anims(delta: float) -> void:
	for i in range(_accessory_anim_state.size()):
		var st: Dictionary = _accessory_anim_state[i]
		if st.is_empty():
			continue
		if i >= accessory_slots.size() or not accessory_slots[i].visible:
			continue
		var m: Dictionary = st["meta"]
		var cnt := maxi(1, int(m.get("frame_count", 1)))
		if cnt <= 1:
			continue
		var fps := maxf(1.0, float(m.get("fps", 10)))
		var accum := float(st["accum"]) + delta * fps
		if accum >= 1.0:
			var steps := int(floorf(accum))
			st["accum"] = accum - float(steps)
			st["frame"] = (int(st["frame"]) + steps) % cnt
			_apply_acc_anim_frame(i)
		else:
			st["accum"] = accum


func _set_accessories(defs: Array) -> void:
	_accessory_defs = defs.duplicate(true)
	# Keep rear layers below the body but above the board and preview background.
	if is_instance_valid(visual_root):
		visual_root.z_index = 0
		for item in defs:
			if item is Dictionary:
				visual_root.z_index = maxi(visual_root.z_index, -int(item.get("z_index", 2)))
	_ensure_accessory_slot_count(_accessory_defs.size())
	for i in range(accessory_slots.size()):
		var sp := accessory_slots[i]
		var sh := accessory_shadows[i] if i < accessory_shadows.size() else null
		var sh_mat := _accessory_shadow_mats[i] if i < _accessory_shadow_mats.size() else null
		_accessory_anim_state[i] = {}
		if not is_instance_valid(sp):
			continue
		if i < _accessory_defs.size() and _accessory_defs[i] is Dictionary:
			var d: Dictionary = _accessory_defs[i]
			var tex_path := str(d.get("texture", ""))
			if tex_path != "" and ResourceLoader.exists(tex_path):
				var raw_tex := load(tex_path) as Texture2D
				var anim_meta := _load_acc_anim_meta(tex_path)
				var display_tex: Texture2D = raw_tex
				if raw_tex != null and not anim_meta.is_empty():
					var at := AtlasTexture.new()
					_accessory_anim_state[i] = {
						"atlas": at,
						"tex": raw_tex,
						"meta": anim_meta,
						"frame": 0,
						"accum": 0.0,
					}
					_apply_acc_anim_frame(i)
					display_tex = at
				elif sh_mat != null:
					sh_mat.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
				sp.texture = display_tex
				var z_val := int(d.get("z_index", d.get("z_offset", 2)))
				sp.z_index = z_val
				sp.visible = display_tex != null
				if is_instance_valid(sh):
					sh.texture = display_tex
					sh.z_index = z_val - 1
					sh.visible = (display_tex != null) and _accessory_shadows_enabled
				if sh_mat != null:
					var sh_col := Color(str(d.get("shadow_color", "#5A4668")))
					var sh_alpha := float(d.get("shadow_alpha", 0.24))
					sh_mat.set_shader_parameter("shadow_color", sh_col)
					sh_mat.set_shader_parameter("shadow_alpha", sh_alpha)
			else:
				sp.texture = null
				sp.visible = false
				if is_instance_valid(sh):
					sh.texture = null
					sh.visible = false
		else:
			sp.texture = null
			sp.visible = false
			if is_instance_valid(sh):
				sh.texture = null
				sh.visible = false
	_update_accessory_transforms()


static func _ensure_anchors_root_loaded() -> void:
	if not _anchors_root_cache.is_empty():
		return
	if not FileAccess.file_exists("res://data/frame_anchors.json"):
		return
	var root: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/frame_anchors.json"))
	if root is Dictionary and int(root.get("version", 0)) == 1:
		_anchors_root_cache = root


static func _has_anchors_for(cat_key: String) -> bool:
	_ensure_anchors_root_loaded()
	return _anchors_root_cache.get("characters", {}).has(cat_key)


func _load_cat_anchors(cat_key: String) -> Dictionary:
	if _anchors_by_cat.has(cat_key):
		return _anchors_by_cat[cat_key]
	_ensure_anchors_root_loaded()
	if _anchors_root_cache.is_empty():
		return {}
	var view: Dictionary = _anchors_root_cache.get("characters", {}).get(cat_key, {}).get("views", {}).get("gameplay", {})
	if view.is_empty():
		return {}
	var bindings: Dictionary = view.get("bindings", {})
	for key in bindings:
		var binding: Dictionary = bindings[key]
		if not binding.has_all(["offset", "rotation", "scale", "z_index"]) or binding.get("anchor") not in ["head", "neck", "body", "back"] or binding.get("occlusion", "none") != "none":
			push_error("Invalid or unsupported anchor binding for %s: %s" % [cat_key, str(key)])
			return {}
	var clips_ref: Dictionary = _base_sheet_clips if not _base_sheet_clips.is_empty() else _sheet_clips
	for key in ["idle", "to_sleep", "to_react"]:
		var clip: Dictionary = view.get("clips", {}).get(key, {})
		var meta: Dictionary = clips_ref.get(key, {}).get("meta", {})
		var frames: Array = clip.get("frames", [])
		var fs: Array = clip.get("frame_size", [])
		if frames.is_empty() or frames.size() != int(meta.get("frame_count", -1)) or frames.size() != int(clip.get("frame_count", -1)) or fs.size() < 2 or int(fs[0]) != int(meta.get("frame_w", -1)) or int(fs[1]) != int(meta.get("frame_h", -1)):
			push_error("Anchor metadata mismatch for %s/%s" % [cat_key, key])
			return {}
		for i in frames.size():
			if int(frames[i].get("index", -1)) != i or not frames[i].has_all(["head", "neck", "body"]):
				push_error("Incomplete anchors: %s/%s/%d" % [cat_key, key, i])
				return {}
	_anchors_by_cat[cat_key] = view
	return view


func _anchor_pose(slot: int, accessory: Dictionary) -> Dictionary:
	if _frame_anchors.is_empty():
		return {}
	var clips_dict: Dictionary = _frame_anchors.get("clips", {})
	if not clips_dict.has(_sheet_clip_key):
		return {}
	var frames: Array = clips_dict[_sheet_clip_key].get("frames", [])
	if frames.is_empty():
		return {}
	var fidx := clampi(_sheet_frame, 0, frames.size() - 1)
	var frame: Dictionary = frames[fidx]

	var key := "%s/%d/%s" % [current_skin_preset, slot, accessory.get("id", "")]
	var binding: Dictionary = _frame_anchors.get("bindings", {}).get(key, {})
	if binding.is_empty():
		# Support inline v2 anchor declaration (anchor_accessories / costume_overlay)
		if accessory.has("anchor") and bool(accessory.get("follow_frame_anchors", true)):
			binding = {
				"anchor": str(accessory.get("anchor", "body")),
				"offset": accessory.get("offset", [0.0, 0.0]),
				"rotation": float(accessory.get("rotation", accessory.get("rot_deg", 0.0))),
				"scale": accessory.get("scale", [1.0, 1.0]),
				"z_index": int(accessory.get("z_index", accessory.get("z_offset", 2))),
			}
		else:
			return {}

	var edit: Dictionary = frame.get("overrides", {}).get(key, {})
	var anchor_name := str(binding.get("anchor", "body"))
	if not frame.has(anchor_name):
		anchor_name = "body"
	var anchor: Dictionary = frame[anchor_name]
	var off: Array = edit.get("offset", binding.get("offset", [0.0, 0.0]))
	var factor: Array = edit.get("scale", binding.get("scale", [1.0, 1.0]))
	var local_scale := Vector2(float(anchor.scale[0]), float(anchor.scale[1]))
	var pos := Vector2(float(anchor.xy[0]), float(anchor.xy[1]))
	pos += (Vector2(float(off[0]), float(off[1])) * local_scale).rotated(deg_to_rad(float(anchor.rotation)))
	return {
		"point": pos,
		"scale": local_scale * Vector2(float(factor[0]), float(factor[1])),
		"angle": float(anchor.rotation) + float(edit.get("rotation", binding.get("rotation", 0.0))),
		"z": int(edit.get("z_index", binding.get("z_index", 2))),
	}


func _update_accessory_transforms() -> void:
	if accessory_slots.is_empty():
		return
	var hide_all := (body_sprite == null or not body_sprite.visible or anim_state == AnimState.HINT_GHOST or _accessory_defs.is_empty())
	if hide_all:
		for sp in accessory_slots:
			if is_instance_valid(sp):
				sp.visible = false
		for sh in accessory_shadows:
			if is_instance_valid(sh):
				sh.visible = false
		return

	var center := get_local_center()
	var sprite_rot_deg := body_sprite.rotation_degrees
	var sprite_flip_h := body_sprite.flip_h
	var fit_s := body_sprite.scale.x
	var tex_sz := body_sprite.texture.get_size() if body_sprite.texture != null else Vector2(128.0, 128.0)

	var bx := 0.0
	var by := 0.0
	var bw := tex_sz.x
	var bh := tex_sz.y
	var bcx := tex_sz.x * 0.5
	var bcy := tex_sz.y * 0.5
	if has_anim_sheets() and _sheet_clips.has(_sheet_clip_key):
		var m: Dictionary = _sheet_clips[_sheet_clip_key]["meta"]
		var brect: Array = m.get("body_rect_in_frame", [0, 0, tex_sz.x, tex_sz.y])
		var bctr: Array = m.get("body_center_in_frame", [tex_sz.x * 0.5, tex_sz.y * 0.5])
		bx = float(brect[0])
		by = float(brect[1])
		bw = maxf(1.0, float(brect[2]))
		bh = maxf(1.0, float(brect[3]))
		bcx = float(bctr[0])
		bcy = float(bctr[1])

	var ref_world := minf(bw, bh) * fit_s
	var state_key := _sheet_mode

	for i in range(accessory_slots.size()):
		var sp := accessory_slots[i]
		var sh := accessory_shadows[i] if i < accessory_shadows.size() else null
		if not is_instance_valid(sp):
			continue
		if i >= _accessory_defs.size() or sp.texture == null:
			sp.visible = false
			if is_instance_valid(sh):
				sh.visible = false
			continue
		var d: Dictionary = _accessory_defs[i]
		var pose := _anchor_pose(i, d)
		# Per-state transform override (SLEEP / REACT_HOLD / CATNIP) if defined
		var st_map: Variant = d.get("state_transforms", {})
		var st_ov: Dictionary = {}
		if pose.is_empty() and st_map is Dictionary and (st_map as Dictionary).has(state_key) and (st_map as Dictionary)[state_key] is Dictionary:
			st_ov = (st_map as Dictionary)[state_key]

		var is_enabled := bool(st_ov.get("enabled", d.get("enabled", true)))
		if not is_enabled:
			sp.visible = false
			if is_instance_valid(sh):
				sh.visible = false
			continue

		# Per-state texture override (e.g. state-specific erased .webp)
		var want_tex_path := str(st_ov.get("texture", d.get("texture", "")))
		if want_tex_path != "":
			var loaded_t: Texture2D = null
			if _acc_tex_cache.has(want_tex_path):
				loaded_t = _acc_tex_cache[want_tex_path]
			elif ResourceLoader.exists(want_tex_path):
				loaded_t = load(want_tex_path) as Texture2D
				if loaded_t != null:
					_acc_tex_cache[want_tex_path] = loaded_t
			if loaded_t != null and sp.texture != loaded_t:
				sp.texture = loaded_t
		if sp.texture == null:
			sp.visible = false
			if is_instance_valid(sh):
				sh.visible = false
			continue

		var pn: Array = st_ov.get("pos_norm", d.get("pos_norm", [0.5, 0.2]))
		var u := float(pn[0])
		var v := float(pn[1])
		var scale_rel := float(st_ov.get("scale_rel", d.get("scale_rel", 0.4)))
		var scale_x := scale_rel
		var scale_y := scale_rel
		var sxy: Variant = st_ov.get("scale_xy", d.get("scale_xy", null))
		if sxy is Array and (sxy as Array).size() >= 2:
			scale_x = float(sxy[0])
			scale_y = float(sxy[1])
		var piv_u := 0.5
		var piv_v := 0.5
		var piv: Variant = st_ov.get("pivot_norm", d.get("pivot_norm", null))
		if piv is Array and (piv as Array).size() >= 2:
			piv_u = float(piv[0])
			piv_v = float(piv[1])
		var rot_deg := float(st_ov.get("rot_deg", d.get("rot_deg", 0.0)))
		var skew_deg := float(st_ov.get("skew_deg", d.get("skew_deg", 0.0)))
		var flip_follow := bool(d.get("flip_follow", true))
		var base_flip_h := bool(st_ov.get("base_flip_h", d.get("base_flip_h", false)))
		var base_flip_v := bool(st_ov.get("base_flip_v", d.get("base_flip_v", false)))

		# Backward-compatible legacy state_offsets (applied only if state_transforms[state_key] isn't set)
		if pose.is_empty() and st_ov.is_empty():
			var st_offs: Variant = d.get("state_offsets", {})
			if st_offs is Dictionary and (st_offs as Dictionary).has(state_key):
				var off_arr: Variant = (st_offs as Dictionary)[state_key]
				if off_arr is Array and (off_arr as Array).size() >= 2:
					u += float(off_arr[0])
					v += float(off_arr[1])
					if (off_arr as Array).size() >= 3:
						rot_deg += float(off_arr[2])

		var px_in_frame := Vector2(bx + u * bw, by + v * bh)
		if not pose.is_empty():
			px_in_frame = pose.point
			scale_x *= pose.scale.x
			scale_y *= pose.scale.y
			rot_deg = pose.angle
		var rel_from_bctr := px_in_frame - Vector2(bcx, bcy)
		if sprite_flip_h and flip_follow:
			rel_from_bctr.x = -rel_from_bctr.x

		sp.position = center + (rel_from_bctr * fit_s).rotated(deg_to_rad(sprite_rot_deg))
		sp.flip_h = (not base_flip_h) if (sprite_flip_h and flip_follow) else base_flip_h
		sp.flip_v = base_flip_v
		sp.rotation_degrees = (-rot_deg if (sprite_flip_h and flip_follow) else rot_deg) + sprite_rot_deg
		sp.skew = deg_to_rad(-skew_deg if (sprite_flip_h and flip_follow) else skew_deg)
		var acc_sz := sp.texture.get_size()
		var acc_max := maxf(1.0, maxf(acc_sz.x, acc_sz.y))
		var sx := (ref_world * scale_x) / acc_max
		var sy := (ref_world * scale_y) / acc_max
		sp.scale = Vector2(sx, sy)
		var off_x := (0.5 - piv_u) * acc_sz.x * (-1.0 if sp.flip_h else 1.0)
		var off_y := (0.5 - piv_v) * acc_sz.y * (-1.0 if sp.flip_v else 1.0)
		sp.offset = Vector2(off_x, off_y)
		var default_z := int(d.get("z_index", d.get("z_offset", 2)))
		var z_val := int(pose.get("z", default_z))
		sp.z_index = z_val
		sp.visible = true

		if is_instance_valid(sh):
			var sh_off_arr: Variant = st_ov.get("shadow_offset", d.get("shadow_offset", [1.5, 3.0]))
			var sh_off := Vector2(1.5, 3.0)
			if sh_off_arr is Array and (sh_off_arr as Array).size() >= 2:
				sh_off = Vector2(float(sh_off_arr[0]), float(sh_off_arr[1]))
			if i < _accessory_shadow_mats.size() and _accessory_shadow_mats[i] != null:
				var sh_alpha := float(st_ov.get("shadow_alpha", d.get("shadow_alpha", 0.24)))
				_accessory_shadow_mats[i].set_shader_parameter("shadow_alpha", sh_alpha)
			sh.texture = sp.texture
			# Screen-space top-left -> bottom-right contact shadow offset (independent of cat rotation)
			sh.position = sp.position + sh_off
			sh.flip_h = sp.flip_h
			sh.flip_v = sp.flip_v
			sh.rotation_degrees = sp.rotation_degrees
			sh.skew = sp.skew
			sh.scale = sp.scale
			sh.offset = sp.offset
			sh.z_index = z_val - 1
			sh.visible = _accessory_shadows_enabled


func clear_recolor() -> void:
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("recolor_enabled", false)


func trigger_invalid_emote() -> void:
	_invalid_emote_timer = 0.72
	if overlay_ui:
		overlay_ui.queue_redraw()


func set_satisfied(sat: bool) -> void:
	var changed := (is_satisfied != sat)
	is_satisfied = sat
	if anim_state != AnimState.DRAGGING and anim_state != AnimState.HOVER_PICKUP and anim_state != AnimState.HINT_GHOST:
		if catnip_active:
			set_anim_state(AnimState.CATNIP_HIGH)
			set_expression_state(ExprState.HAPPY)
		elif is_placed:
			if is_satisfied:
				set_anim_state(AnimState.IDLE_PLACED_SATISFIED)
				if changed:
					_happy_burst_timer = 1.1
				set_expression_state(ExprState.SLEEP)
			else:
				set_anim_state(AnimState.IDLE_PLACED_UNSATISFIED)
				set_expression_state(ExprState.ANNOYED)
		else:
			set_anim_state(AnimState.IDLE_TRAY)
			set_expression_state(ExprState.AWAKE)
	if changed and is_satisfied and is_placed:
		_trigger_flash(Color(1.0, 0.96, 0.75, 1.0), 0.24)
	_update_warm_tint()
	_refresh_visuals()


func activate_catnip() -> void:
	set_catnip(true)


func set_catnip(active: bool) -> void:
	catnip_active = active
	if active:
		set_anim_state(AnimState.CATNIP_HIGH)
		set_expression_state(ExprState.HAPPY)
		if has_anim_sheets():
			_play_sheet_mode("CATNIP")
		_trigger_flash(Color(0.85, 1.0, 0.92, 1.0), 0.26)
		# Initial 0.35s playful bliss bounce
		if motion_rig != null:
			var pivot := get_bottom_pivot()
			var tw := create_tween()
			tw.tween_property(motion_rig, "scale", Vector2(1.10, 0.88), 0.09)
			tw.tween_property(motion_rig, "position:y", pivot.y - 12.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(motion_rig, "scale", Vector2(0.95, 1.07), 0.13)
			tw.tween_property(motion_rig, "position:y", pivot.y - 3.0, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(motion_rig, "scale", Vector2.ONE, 0.13)
	else:
		_set_shader("catnip_mix", 0.0)
		if calico_rig != null:
			calico_rig.set_catnip(false)
		set_satisfied(is_satisfied)
	_refresh_visuals()


func set_hint_ghost_mode(enabled: bool) -> void:
	if enabled:
		if calico_rig != null:
			calico_rig.visible = false
		if body_sprite != null:
			body_sprite.material = _shader_mat
			body_sprite.modulate = Color(1.0, 0.97, 0.88, 0.40)
		set_anim_state(AnimState.HINT_GHOST)
		if _shader_mat:
			_shader_mat.set_shader_parameter("silhouette_mix", 0.0)
			_shader_mat.set_shader_parameter("warm_tint_mix", 0.18)
		if shadow_sprite:
			shadow_sprite.visible = false
		if shadow_fallback:
			shadow_fallback.visible = false
		if overlay_ui:
			overlay_ui.visible = false
	else:
		if body_sprite != null:
			body_sprite.modulate = Color.WHITE
		if _shader_mat:
			_shader_mat.set_shader_parameter("silhouette_mix", 0.0)
			_shader_mat.set_shader_parameter("warm_tint_mix", 0.0)


func _apply_shading_exports() -> void:
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("shading_strength", shading_strength)
		_shader_mat.set_shader_parameter("rim_strength", rim_strength)
		_shader_mat.set_shader_parameter("rim_color", rim_color)
		_shader_mat.set_shader_parameter("shade_tint", shade_tint)
	if _shadow_mat != null:
		_shadow_mat.set_shader_parameter("shadow_color", shadow_color)
		_shadow_mat.set_shader_parameter("shadow_alpha", shadow_alpha * _shadow_alpha_mult)
		_shadow_mat.set_shader_parameter("feather_px", shadow_feather_px)


func _update_floor_contact(delta: float) -> void:
	if _floor_contact == null:
		return
	var resting := not is_placed and not is_held_preview and anim_state == AnimState.IDLE_TRAY
	_contact_weight = move_toward(_contact_weight, 1.0 if resting else 0.0, delta / 0.14)
	_floor_contact.visible = _contact_weight > 0.0 and anim_state != AnimState.HINT_GHOST
	if not _floor_contact.visible:
		return
	var footprint := get_pixel_size()
	var lift := 1.0 - _contact_weight
	_floor_contact.position = get_bottom_pivot() + Vector2(3.0, cell_size * (lift * 0.27 - 0.06))
	_floor_contact.scale = Vector2(footprint.x * 1.08, cell_size * 0.42) / 128.0
	_floor_contact.modulate = Color(shadow_color, 0.38 * _contact_weight)


func _sync_shadow_sprite() -> void:
	var pivot := get_bottom_pivot()
	if shadow_anchor != null:
		shadow_anchor.position = pivot + _shadow_screen_offset
		if motion_rig != null:
			shadow_anchor.scale = Vector2(motion_rig.scale.x * _shadow_scale_mult, motion_rig.scale.y * _shadow_scale_mult)
			shadow_anchor.rotation = motion_rig.rotation * 0.45
		else:
			shadow_anchor.scale = Vector2(_shadow_scale_mult, _shadow_scale_mult)
			shadow_anchor.rotation = 0.0
	var show_sil := body_sprite != null and body_sprite.visible and body_sprite.texture != null and anim_state != AnimState.HINT_GHOST
	if shadow_sprite != null:
		shadow_sprite.visible = show_sil
		if show_sil:
			shadow_sprite.texture = body_sprite.texture
			shadow_sprite.centered = body_sprite.centered
			shadow_sprite.flip_h = body_sprite.flip_h
			shadow_sprite.flip_v = body_sprite.flip_v
			shadow_sprite.rotation_degrees = body_sprite.rotation_degrees
			shadow_sprite.scale = body_sprite.scale
			shadow_sprite.position = body_sprite.position - pivot
	if shadow_fallback != null:
		shadow_fallback.visible = (not show_sil) and (anim_state != AnimState.HINT_GHOST)
		if shadow_fallback.visible:
			shadow_fallback.position = _shadow_screen_offset - Vector2(2.0, 6.0)
			shadow_fallback.queue_redraw()


func _animate_shadow(lifted: bool) -> void:
	if shadow_anchor == null:
		return
	if _shadow_tween != null and _shadow_tween.is_valid():
		_shadow_tween.kill()
	var target_off := Vector2(10.0, 16.0) if lifted else Vector2(2.0, 8.0)
	var target_sc := 1.05 if lifted else 1.0
	var target_am := 0.64 if lifted else 1.0
	var dur := 0.12 if lifted else 0.10
	_shadow_tween = create_tween().set_parallel(true)
	_shadow_tween.tween_property(self, "_shadow_screen_offset", target_off, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shadow_tween.tween_property(self, "_shadow_scale_mult", target_sc, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_shadow_tween.tween_method(func(v: float) -> void:
		_shadow_alpha_mult = v
		if _shadow_mat != null:
			_shadow_mat.set_shader_parameter("shadow_alpha", shadow_alpha * _shadow_alpha_mult)
	, _shadow_alpha_mult, target_am, dur)


func set_anim_state(new_state: AnimState) -> void:
	anim_state = new_state
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	var pivot := get_bottom_pivot()
	if motion_rig:
		motion_rig.position = pivot
	if visual_root:
		visual_root.position = -pivot

	match anim_state:
		AnimState.IDLE_TRAY:
			_set_shader("jelly_strength", 0.0)
			_set_shader("catnip_mix", 0.0)
			if motion_rig:
				motion_rig.rotation = 0.0
				motion_rig.scale = Vector2.ONE
			_animate_shadow(false)

		AnimState.IDLE_PLACED_UNSATISFIED:
			_set_shader("jelly_strength", 0.08)
			_set_shader("catnip_mix", 0.0)
			if motion_rig:
				motion_rig.scale = Vector2.ONE
			_animate_shadow(false)

		AnimState.IDLE_PLACED_SATISFIED:
			_set_shader("jelly_strength", 0.0)
			_set_shader("catnip_mix", 0.0)
			if motion_rig:
				motion_rig.rotation = 0.0
				motion_rig.scale = Vector2.ONE
			_animate_shadow(false)

		AnimState.HOVER_PICKUP:
			_set_shader("jelly_strength", 0.42)
			_animate_shadow(true)
			if calico_rig != null:
				calico_rig.set_lifted(true)
			if has_anim_sheets() and not catnip_active:
				if _was_sleeping_sheet:
					_play_sheet_mode("WAKE")
				elif _sheet_mode == "REACT_HOLD":
					_play_sheet_mode("IDLE")
			if motion_rig:
				# 40ms anticipation crouch -> overshoot pop to 1.06x & lift -16px
				_active_tween = create_tween()
				_active_tween.tween_property(motion_rig, "scale", Vector2(1.06, 0.90), 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				_active_tween.tween_property(motion_rig, "scale", Vector2(1.06, 1.06), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				_active_tween.parallel().tween_property(motion_rig, "position:y", pivot.y - 16.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		AnimState.HINT_GHOST:
			if body_sprite != null:
				body_sprite.modulate = Color(1.0, 0.97, 0.88, 0.40 + 0.12 * sin(_time * 3.4))
		AnimState.DRAGGING:
			_set_shader("jelly_strength", 0.42)
			_animate_shadow(true)
			if motion_rig:
				motion_rig.position = Vector2(pivot.x, pivot.y - 16.0)
				motion_rig.scale = Vector2(1.06, 1.06)

		AnimState.ROTATE_POP:
			if motion_rig:
				motion_rig.scale = Vector2(1.14, 0.86)
				_active_tween = create_tween()
				_active_tween.tween_property(motion_rig, "scale", Vector2(0.94, 1.08), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_active_tween.tween_property(motion_rig, "scale", Vector2.ONE, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		AnimState.DROP_VALID:
			_set_shader("jelly_strength", 0.24)
			_animate_shadow(false)
			if calico_rig != null:
				calico_rig.set_lifted(false)
				calico_rig.play_drop_valid("sleep" if (is_satisfied or catnip_active) else "annoyed")
			if dust_puff != null and SaveManager.is_fx_enabled():
				dust_puff.position = pivot + Vector2(0, -6)
				dust_puff.restart()
				dust_puff.emitting = true
			if motion_rig:
				motion_rig.rotation = 0.0
				motion_rig.position = pivot
				# 80ms squash -> TRANS_BACK overshoot rebound to 1.0
				_active_tween = create_tween()
				_active_tween.tween_property(motion_rig, "scale", Vector2(1.13, 0.86), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_active_tween.tween_property(motion_rig, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				_active_tween.tween_callback(func() -> void:
					_set_shader("jelly_strength", 0.0)
					if catnip_active:
						anim_state = AnimState.CATNIP_HIGH
					elif is_placed:
						anim_state = AnimState.IDLE_PLACED_SATISFIED if is_satisfied else AnimState.IDLE_PLACED_UNSATISFIED
					else:
						anim_state = AnimState.IDLE_TRAY
				)
			_trigger_flash(Color.WHITE, 0.14)

		AnimState.DROP_INVALID:
			_set_shader("jelly_strength", 0.30)
			_animate_shadow(false)
			if calico_rig != null:
				calico_rig.set_lifted(false)
				calico_rig.play_invalid()
			if has_anim_sheets():
				_play_sheet_mode("REACT_TRANSIENT")
			_trigger_flash(Color("#FF9CB5"), 0.18)
			trigger_invalid_emote()
			if motion_rig:
				motion_rig.rotation = 0.0
				motion_rig.scale = Vector2.ONE
				_active_tween = create_tween()
				_active_tween.tween_property(motion_rig, "position:x", pivot.x - 10.0, 0.04)
				_active_tween.tween_property(motion_rig, "position:x", pivot.x + 9.0, 0.045)
				_active_tween.tween_property(motion_rig, "position:x", pivot.x - 5.0, 0.045)
				_active_tween.tween_property(motion_rig, "position:x", pivot.x + 2.5, 0.04)
				_active_tween.tween_property(motion_rig, "position:x", pivot.x, 0.035)
				_active_tween.tween_callback(func() -> void:
					_set_shader("jelly_strength", 0.0)
				)

		AnimState.CATNIP_HIGH:
			_set_shader("catnip_mix", 0.85)
			_set_shader("jelly_strength", 0.22)
			if calico_rig != null:
				calico_rig.set_catnip(true)
			if _keyart_mat != null:
				_keyart_mat.set_shader_parameter("catnip_mix", 0.85)
			if motion_rig:
				motion_rig.scale = Vector2.ONE

		AnimState.HINT_GHOST:
			_set_shader("jelly_strength", 0.0)

	_refresh_visuals()


func play_locked_shake() -> void:
	# Play grumpy/surprised REACT animation briefly (without Zzz), then smoothly return to SLEEP!
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	expr_state = ExprState.ANNOYED
	_invalid_emote_timer = 0.0
	if has_anim_sheets():
		_play_sheet_mode("REACT_TRANSIENT")
	if motion_rig != null:
		var pivot := get_bottom_pivot()
		motion_rig.position = pivot
		_active_tween = create_tween()
		_active_tween.tween_property(motion_rig, "position:x", pivot.x - 8.0, 0.05)
		_active_tween.tween_property(motion_rig, "position:x", pivot.x + 8.0, 0.06)
		_active_tween.tween_property(motion_rig, "position:x", pivot.x - 4.0, 0.05)
		_active_tween.tween_property(motion_rig, "position:x", pivot.x, 0.06)
	if overlay_ui != null:
		overlay_ui.queue_redraw()


func play_victory_jump(delay_sec: float) -> void:
	if motion_rig == null:
		return
	var pivot := get_bottom_pivot()
	set_expression_state(ExprState.HAPPY)
	if calico_rig != null and calico_rig.visible:
		calico_rig.play_victory_wave(delay_sec)
		return
	var tw := create_tween()
	tw.tween_interval(delay_sec)
	tw.tween_property(motion_rig, "scale", Vector2(1.12, 0.86), 0.06)
	tw.tween_property(motion_rig, "position:y", pivot.y - 28.0, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(motion_rig, "scale", Vector2(0.91, 1.15), 0.17)
	tw.tween_property(motion_rig, "position:y", pivot.y, 0.20).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(motion_rig, "scale", Vector2.ONE, 0.20)
	if dust_puff != null and SaveManager.is_fx_enabled():
		tw.tween_callback(func() -> void:
			dust_puff.color = Color("#FFD166")
			dust_puff.position = pivot + Vector2(0, -14)
			dust_puff.restart()
			dust_puff.emitting = true
		)


func _trigger_flash(col: Color, duration: float) -> void:
	if _shader_mat == null:
		return
	_shader_mat.set_shader_parameter("flash_color", col)
	_shader_mat.set_shader_parameter("flash_mix", 0.55)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		if _shader_mat:
			_shader_mat.set_shader_parameter("flash_mix", v)
	, 0.55, 0.0, duration)


func _set_shader(param: String, value: Variant) -> void:
	if _shader_mat:
		_shader_mat.set_shader_parameter(param, value)


func _refresh_visuals() -> void:
	var pivot := get_bottom_pivot()
	var center := get_local_center()
	if motion_rig and anim_state != AnimState.HOVER_PICKUP and anim_state != AnimState.DRAGGING:
		motion_rig.position = pivot
	if visual_root:
		visual_root.position = -pivot

	var use_sleep := (_displayed_expr == ExprState.SLEEP and is_placed and anim_state != AnimState.DRAGGING and anim_state != AnimState.HOVER_PICKUP)
	var use_react := (_displayed_expr == ExprState.ANNOYED and _tex_react != null)
	var base_tex: Texture2D = _tex_react if use_react else (_tex_sleep if use_sleep else _tex_awake)

	# Unified WebP animation sheets for both horizontal & vertical 1x2 (legacy parts_vert capsule disabled)
	var bounds_check := get_bounds()
	if calico_rig != null and anim_state != AnimState.HINT_GHOST and (not has_anim_sheets()):
		calico_rig.visible = true
		if body_sprite:
			body_sprite.visible = false
		if procedural_body:
			procedural_body.visible = false
		var want_vert := bounds_check.y > bounds_check.x
		var has_real_vert := calico_rig.set_vertical(want_vert)
		calico_rig.position = center
		if has_real_vert:
			calico_rig.setup_size(Vector2(bounds_check.x * cell_size, bounds_check.y * cell_size), 0.05)
			_flip_sign = 1.0
			_rig_rot_rad = 0.0
		else:
			var base_b_r := LevelData.get_shape_bounds(shape_id, 0)
			calico_rig.setup_size(Vector2(base_b_r.x * cell_size, base_b_r.y * cell_size), 0.05)
			_flip_sign = 1.0
			_rig_rot_rad = PI * 0.5 if want_vert else 0.0
		calico_rig.set_flip_and_rot(_flip_sign, _rig_rot_rad)
		_sync_shadow_sprite()
		if overlay_ui:
			overlay_ui.queue_redraw()
		return
	elif calico_rig != null:
		calico_rig.visible = false

	var using_sheet := has_anim_sheets()
	var active_base_tex: Texture2D = _anim_atlas if using_sheet else base_tex

	if body_sprite and active_base_tex != null:
		body_sprite.visible = true
		procedural_body.visible = false
		body_sprite.centered = true
		body_sprite.position = center
		body_sprite.material = _shader_mat

		var chosen_tex: Texture2D = active_base_tex
		var sprite_rot_deg := 0.0
		var sprite_flip_h := false
		var bounds := get_bounds()
		var target_px := Vector2(bounds.x * cell_size, bounds.y * cell_size)

		if shape_id == "1x1" or shape_id == "2x2":
			sprite_rot_deg = 0.0
			sprite_flip_h = false
		elif shape_id == "1x2" or shape_id == "1x3":
			if bounds.y > bounds.x:
				var vert_tex := null if using_sheet else (_tex_sleep_vert if use_sleep else _tex_awake_vert)
				if vert_tex != null:
					chosen_tex = vert_tex
					sprite_rot_deg = 0.0
				else:
					chosen_tex = active_base_tex
					sprite_rot_deg = 90.0
					var base_b := LevelData.get_shape_bounds(shape_id, 0)
					target_px = Vector2(base_b.x * cell_size, base_b.y * cell_size)
			else:
				sprite_rot_deg = 0.0
				sprite_flip_h = false
		elif shape_id == "L-3":
			var empty_corner := get_l3_empty_corner()
			match empty_corner:
				"TR":
					chosen_tex = active_base_tex
					sprite_flip_h = false
					sprite_rot_deg = 0.0
				"TL":
					chosen_tex = active_base_tex
					sprite_flip_h = true
					sprite_rot_deg = 0.0
				"BR":
					var top_tex := null if using_sheet else (_tex_sleep_top if use_sleep else _tex_awake_top)
					if top_tex != null:
						chosen_tex = top_tex
						sprite_flip_h = false
						sprite_rot_deg = 0.0
					else:
						_log_missing_art_once("awake_top.webp")
						chosen_tex = active_base_tex
						sprite_flip_h = false
						sprite_rot_deg = 90.0
				"BL":
					var top_tex_bl := null if using_sheet else (_tex_sleep_top if use_sleep else _tex_awake_top)
					if top_tex_bl != null:
						chosen_tex = top_tex_bl
						sprite_flip_h = true
						sprite_rot_deg = 0.0
					else:
						_log_missing_art_once("awake_top.webp")
						chosen_tex = active_base_tex
						sprite_flip_h = true
						sprite_rot_deg = -90.0

		_flip_sign = -1.0 if sprite_flip_h else 1.0
		_rig_rot_rad = deg_to_rad(sprite_rot_deg)
		var l_local := SCREEN_LIGHT_DIR.normalized().rotated(-_rig_rot_rad)
		l_local.x *= _flip_sign
		if _shader_mat != null:
			_shader_mat.set_shader_parameter("light_dir_local", l_local)
			var uv_rect := _current_frame_uv_rect if (chosen_tex == _anim_atlas) else Vector4(0.0, 0.0, 1.0, 1.0)
			_shader_mat.set_shader_parameter("frame_uv_rect", uv_rect)
			if _shadow_mat != null:
				_shadow_mat.set_shader_parameter("frame_uv_rect", uv_rect)
		if _keyart_mat != null:
			_keyart_mat.set_shader_parameter("flip_sign", _flip_sign)
			_keyart_mat.set_shader_parameter("rig_rot_rad", _rig_rot_rad)

		body_sprite.texture = chosen_tex
		body_sprite.flip_h = sprite_flip_h
		body_sprite.flip_v = false
		body_sprite.rotation_degrees = sprite_rot_deg
		body_sprite.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
		if _using_fallback_tint:
			var base_hex := str(_skin_meta.get("base_color", _skin_meta.get("body_hex", "#FFFFFF")))
			body_sprite.modulate = Color.WHITE.lerp(Color(base_hex), 0.52)
		else:
			body_sprite.modulate = Color.WHITE
		var tex_sz := chosen_tex.get_size()
		if tex_sz.x > 0 and tex_sz.y > 0:
			if using_sheet and _sheet_clips.has(_sheet_clip_key):
				# Body-Anchored Fit: scale body_rect_in_frame to fit logical footprint while letting tails overflow!
				var m: Dictionary = _sheet_clips[_sheet_clip_key]["meta"]
				var brect: Array = m.get("body_rect_in_frame", [0, 0, tex_sz.x, tex_sz.y])
				var bctr: Array = m.get("body_center_in_frame", [tex_sz.x * 0.5, tex_sz.y * 0.5])
				var bfill: float = float(m.get("body_fill", 1.0))
				var bw := maxf(1.0, float(brect[2]))
				var bh := maxf(1.0, float(brect[3]))
				var fit_s := minf((target_px.x * 0.92 * bfill) / bw, (target_px.y * 0.92 * bfill) / bh)
				body_sprite.scale = Vector2(fit_s, fit_s)
				# Anchor body_center_in_frame onto logical footprint center (accounting for flip_h & rotation)
				var offset_in_tex := Vector2(float(bctr[0]) - tex_sz.x * 0.5, float(bctr[1]) - tex_sz.y * 0.5)
				if sprite_flip_h:
					offset_in_tex.x = -offset_in_tex.x
				var world_off := (offset_in_tex * fit_s).rotated(deg_to_rad(sprite_rot_deg))
				body_sprite.position = center - world_off
			else:
				body_sprite.position = center
				body_sprite.scale = Vector2(target_px.x / tex_sz.x, target_px.y / tex_sz.y)
	else:
		if body_sprite:
			body_sprite.visible = false
		if procedural_body:
			procedural_body.visible = true
			procedural_body.queue_redraw()

	_sync_shadow_sprite()
	_update_accessory_transforms()
	if overlay_ui:
		overlay_ui.queue_redraw()


func _log_missing_art_once(file_name: String) -> void:
	var key := skin_id + ":" + file_name
	if not _logged_missing_art.has(key):
		_logged_missing_art[key] = true
		print("[ART TODO] missing %s for %s" % [file_name, skin_id])


func _apply_volume_scale(sy: float) -> void:
	var sx := 1.0 / sqrt(maxf(sy, 0.45))
	motion_rig.scale = Vector2(sx, sy)


func _process(delta: float) -> void:
	_time += delta
	_update_floor_contact(delta)
	if has_anim_sheets() and anim_state != AnimState.HINT_GHOST:
		_step_anim_sheet(delta)
	if not _accessory_anim_state.is_empty() and anim_state != AnimState.HINT_GHOST:
		_step_accessory_anims(delta)
	if _invalid_emote_timer > 0.0:
		_invalid_emote_timer = maxf(0.0, _invalid_emote_timer - delta)
		if overlay_ui:
			overlay_ui.queue_redraw()
	if _happy_burst_timer > 0.0:
		_happy_burst_timer = maxf(0.0, _happy_burst_timer - delta)
		if overlay_ui:
			overlay_ui.queue_redraw()
	if is_placed and not is_satisfied and not catnip_active:
		_unhappy_age += delta
	else:
		_unhappy_age = 0.0
	_sync_status_bubble()

	if motion_rig == null:
		return

	var tween_busy := (_active_tween != null and _active_tween.is_valid()) or (_expr_tween != null and _expr_tween.is_valid())
	match anim_state:
		AnimState.IDLE_TRAY:
			if not tween_busy:
				var sy := 1.0 + sin(_time * _breath_speed_awake * 0.38 + _breath_phase) * 0.02
				_apply_volume_scale(sy)
		AnimState.IDLE_PLACED_UNSATISFIED:
			if not tween_busy:
				var sy_u := 1.0 + sin(_time * _breath_speed_awake * 1.15 + _breath_phase) * 0.025
				_apply_volume_scale(sy_u)
				# Subtle periodic micro-shake every ~2.5s while holding REACT_HOLD
				_react_microshake_timer -= delta
				var micro_x := 0.0
				if _react_microshake_timer <= 0.0:
					if _react_microshake_timer > -0.22:
						micro_x = sin(_react_microshake_timer * 52.0) * 3.2
					else:
						_react_microshake_timer = randf_range(2.2, 2.8)
				motion_rig.position.x = get_bottom_pivot().x + micro_x
				var wobble := sin(_time * (14.0 if annoyed_by_loud else 4.5) + _breath_phase)
				motion_rig.rotation = wobble * (0.045 if annoyed_by_loud else 0.018)
			if overlay_ui:
				overlay_ui.queue_redraw()
		AnimState.IDLE_PLACED_SATISFIED:
			if not tween_busy:
				var sy_s := 1.0 + sin(_time * _breath_speed_sleep + _breath_phase) * 0.022
				_apply_volume_scale(sy_s)
			if overlay_ui:
				overlay_ui.queue_redraw()
		AnimState.CATNIP_HIGH:
			if not tween_busy:
				var pivot_c := get_bottom_pivot()
				# Dreamy slow sway +-5 deg, gentle breathing, float 2-4px above contact shadow
				var sway := sin(_time * 2.1 + _breath_phase)
				var float_y := 3.0 + sin(_time * 1.7 + _breath_phase) * 1.2
				var extra_x := 0.0
				var sy_c := 1.0 + sin(_time * 1.9 + _breath_phase) * 0.032
				var sx_c := 1.0 / sqrt(maxf(sy_c, 0.5))
				if shape_id == "1x3":
					# white_1x3 gentle length stretch
					sx_c *= (1.0 + sin(_time * 1.6 + _breath_phase) * 0.04)
				elif shape_id == "L-3":
					# orange_l3 occasional short zoomies wiggle
					_catnip_zoomie_timer -= delta
					if _catnip_zoomie_timer <= 0.0:
						_catnip_zoomie_burst = 0.28
						_catnip_zoomie_timer = randf_range(2.6, 4.2)
					if _catnip_zoomie_burst > 0.0:
						_catnip_zoomie_burst = maxf(0.0, _catnip_zoomie_burst - delta)
						extra_x = sin(_catnip_zoomie_burst * 48.0) * 4.5
				motion_rig.position = Vector2(pivot_c.x + extra_x, pivot_c.y - float_y)
				motion_rig.scale = Vector2(sx_c, sy_c)
				motion_rig.rotation = sway * deg_to_rad(5.0)
				_shadow_screen_offset = Vector2(2.0 + float_y * 0.75 + extra_x * 0.35, 8.0 + float_y * 1.15)
				_shadow_scale_mult = 1.0 + float_y * 0.008
				_shadow_alpha_mult = 0.84
				if _shadow_mat != null:
					_shadow_mat.set_shader_parameter("shadow_alpha", shadow_alpha * _shadow_alpha_mult)
			if overlay_ui:
				overlay_ui.queue_redraw()
		AnimState.HINT_GHOST:
			if body_sprite != null:
				body_sprite.modulate = Color(1.0, 0.97, 0.88, 0.40 + 0.12 * sin(_time * 3.4))
		AnimState.DRAGGING:
			var world_vel := (global_position - _last_global_pos) / maxf(delta, 0.001)
			_drag_vel_x = lerpf(_drag_vel_x, world_vel.x, clampf(delta * 14.0, 0.0, 1.0))
			motion_rig.rotation = clampf(_drag_vel_x * 0.00055, -0.22, 0.22)
			if calico_rig != null:
				calico_rig.set_drag_velocity(world_vel)
			if overlay_ui:
				overlay_ui.queue_redraw()

	if hint_highlight and motion_rig != null and anim_state != AnimState.DRAGGING and anim_state != AnimState.HOVER_PICKUP and anim_state != AnimState.HINT_GHOST:
		var hop := absf(sin(_time * 4.2))
		motion_rig.position.y -= hop * 5.5
		motion_rig.scale *= Vector2(1.0 + 0.025 * (1.0 - hop), 1.0 + 0.03 * hop)

	_sync_shadow_sprite()
	if buddy_pulse and overlay_ui:
		overlay_ui.queue_redraw()
	_last_global_x = global_position.x
	_last_global_pos = global_position


# --- Inner Drawing Helpers ---

class _ShadowDrawer extends Node2D:
	var piece: CatPiece
	func _draw() -> void:
		if piece == null:
			return
		var cells := piece.get_cells()
		var cs := piece.cell_size
		# Warm brown-purple contact shadow (alpha ~0.18, never pure black!)
		var col_ao := Color(0.28, 0.20, 0.34, 0.21)
		var col_soft := Color(0.36, 0.27, 0.44, 0.11)

		if piece.shape_id == "L-3":
			# 2 compact ovals hugging the occupied L-shape cells only (ZERO shadow in empty corner!)
			for c in cells:
				var center := Vector2((c.x + 0.50) * cs, (c.y + 0.80) * cs)
				_draw_ellipse(center + Vector2(2.0, 2.0), cs * 0.43, cs * 0.17, col_soft)
				_draw_ellipse(center, cs * 0.37, cs * 0.13, col_ao)
		else:
			# Single unified soft oval fitted to logical body footprint
			var px_sz := piece.get_pixel_size()
			var center := Vector2(px_sz.x * 0.50, px_sz.y - cs * 0.17)
			var rx := px_sz.x * 0.43
			var ry := minf(cs * 0.18, px_sz.y * 0.16)
			_draw_ellipse(center + Vector2(2.5, 2.5), rx * 1.08, ry * 1.25, col_soft)
			_draw_ellipse(center, rx * 0.94, ry * 0.85, col_ao)

	func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in range(18):
			var a := float(i) / 18.0 * TAU
			pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
		draw_colored_polygon(pts, col)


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

		for c in cells:
			var pos := Vector2(c.x * cs, c.y * cs)
			var r_out := Rect2(pos + Vector2(pad - 4, pad - 4), Vector2(cs - (pad - 4) * 2.0, cs - (pad - 4) * 2.0))
			draw_rect(r_out, outline_col, true)
			if cell_set.has(c + Vector2i(1, 0)):
				draw_rect(Rect2(pos + Vector2(cs * 0.5, pad - 4), Vector2(cs, cs - (pad - 4) * 2.0)), outline_col, true)
			if cell_set.has(c + Vector2i(0, 1)):
				draw_rect(Rect2(pos + Vector2(pad - 4, cs * 0.5), Vector2(cs - (pad - 4) * 2.0, cs)), outline_col, true)

		for c in cells:
			var pos := Vector2(c.x * cs, c.y * cs)
			var r_in := Rect2(pos + Vector2(pad, pad), Vector2(cs - pad * 2.0, cs - pad * 2.0))
			draw_rect(r_in, body_col, true)
			if cell_set.has(c + Vector2i(1, 0)):
				draw_rect(Rect2(pos + Vector2(cs * 0.5, pad), Vector2(cs, cs - pad * 2.0)), body_col, true)
			if cell_set.has(c + Vector2i(0, 1)):
				draw_rect(Rect2(pos + Vector2(pad, cs * 0.5), Vector2(cs - pad * 2.0, cs)), body_col, true)
			var r_shade := Rect2(pos + Vector2(pad + 2, cs - pad - cs * 0.22), Vector2(cs - (pad + 2) * 2.0, cs * 0.20))
			draw_rect(r_shade, Color(accent_col.r, accent_col.g, accent_col.b, 0.55), true)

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
		draw_circle(hc + Vector2(-cs * 0.22, -cs * 0.31), ear_s * 0.36, Color("#FFB5C8"))
		draw_circle(hc + Vector2(cs * 0.22, -cs * 0.31), ear_s * 0.36, Color("#FFB5C8"))

		var sleeping := (piece.is_placed and (piece.is_satisfied or piece.catnip_active) and piece.anim_state != AnimState.DRAGGING)
		var eye_y := hc.y - cs * 0.03
		var eye_dx := cs * 0.16
		if sleeping:
			draw_arc(hc + Vector2(-eye_dx, eye_y), cs * 0.08, 0.15, PI - 0.15, 10, outline_col, 2.8)
			draw_arc(hc + Vector2(eye_dx, eye_y), cs * 0.08, 0.15, PI - 0.15, 10, outline_col, 2.8)
		else:
			for sx in [-1.0, 1.0]:
				var ep := Vector2(hc.x + sx * eye_dx, eye_y)
				draw_circle(ep, cs * 0.115, Color.WHITE)
				draw_arc(ep, cs * 0.115, 0, TAU, 16, outline_col, 2.2)
				draw_circle(ep + Vector2(sx * 1.5, 1.0), cs * 0.055, Color("#241B35"))
				draw_circle(ep + Vector2(-2.0, -2.5), cs * 0.025, Color.WHITE)

		draw_circle(hc + Vector2(0, cs * 0.08), cs * 0.04, Color("#FF88AA"))


class _CatOverlayDrawer extends Node2D:
	var piece: CatPiece

	func _draw_comic_bubble(pos: Vector2, rad: float, fill: Color, border: Color) -> void:
		draw_circle(pos + Vector2(1.5, 2.5), rad, Color(0.14, 0.09, 0.26, 0.22))
		draw_circle(pos, rad + 2.5, border)
		draw_circle(pos, rad, fill)

	func _draw_pill_capsule(rect: Rect2, fill: Color, border: Color) -> void:
		var r := rect.size.y * 0.5
		var c_left := Vector2(rect.position.x + r, rect.position.y + r)
		var c_right := Vector2(rect.position.x + rect.size.x - r, rect.position.y + r)
		# Soft drop shadow
		var sh := Color(0.14, 0.09, 0.26, 0.24)
		draw_circle(c_left + Vector2(0, 2.5), r + 1.5, sh)
		draw_circle(c_right + Vector2(0, 2.5), r + 1.5, sh)
		draw_rect(Rect2(c_left.x, rect.position.y + 1.0, maxf(0.0, c_right.x - c_left.x), rect.size.y + 3.0), sh, true)
		# Thick cream border (2px)
		draw_circle(c_left, r + 2.0, border)
		draw_circle(c_right, r + 2.0, border)
		draw_rect(Rect2(c_left.x, rect.position.y - 2.0, maxf(0.0, c_right.x - c_left.x), rect.size.y + 4.0), border, true)
		# Main fill
		draw_circle(c_left, r, fill)
		draw_circle(c_right, r, fill)
		draw_rect(Rect2(c_left.x, rect.position.y, maxf(0.0, c_right.x - c_left.x), rect.size.y), fill, true)

	func _draw_vector_heart(c: Vector2, s: float, col: Color) -> void:
		draw_circle(c + Vector2(-s * 0.34, -s * 0.18), s * 0.36, col)
		draw_circle(c + Vector2(s * 0.34, -s * 0.18), s * 0.36, col)
		var tri := PackedVector2Array([
			c + Vector2(-s * 0.68, -s * 0.05),
			c + Vector2(s * 0.68, -s * 0.05),
			c + Vector2(0.0, s * 0.72),
		])
		draw_colored_polygon(tri, col)

	func _draw_vector_icon(icon_type: String, c: Vector2) -> void:
		match icon_type:
			"sunbeam":
				draw_circle(c, 4.2, Color("#FFD54F"))
				for i in range(6):
					var a := float(i) / 6.0 * TAU
					draw_line(c + Vector2(cos(a), sin(a)) * 5.2, c + Vector2(cos(a), sin(a)) * 7.2, Color("#FFE082"), 1.6)
			"cushion":
				var pts := PackedVector2Array([
					c + Vector2(0, -6), c + Vector2(6, 0), c + Vector2(0, 6), c + Vector2(-6, 0)
				])
				draw_colored_polygon(pts, Color("#FF9EC4"))
				draw_circle(c, 2.0, Color("#FFF3F8"))
			"fish_bowl":
				draw_circle(c + Vector2(-1.2, 0), 4.2, Color("#7DE2FF"))
				var tail := PackedVector2Array([
					c + Vector2(2.5, 0), c + Vector2(6.5, -3.5), c + Vector2(6.5, 3.5)
				])
				draw_colored_polygon(tail, Color("#7DE2FF"))
				draw_circle(c + Vector2(-2.5, -1.0), 1.1, Color("#1E293B"))
			"yarn_ball":
				draw_circle(c, 5.2, Color("#FF7597"))
				draw_arc(c, 3.4, 0.3, 2.5, 8, Color("#FFE4EC"), 1.4)
				draw_arc(c, 3.4, 3.4, 5.6, 8, Color("#FFE4EC"), 1.4)
			"buddy":
				_draw_vector_heart(c, 7.0, Color("#FF6B9D"))
			"shy":
				draw_arc(c, 5.0, 0.4, 2.8, 10, Color("#C4B5FD"), 2.0)
				draw_circle(c + Vector2(-2.2, -1.2), 1.3, Color("#EDE9FE"))
				draw_circle(c + Vector2(2.2, -1.2), 1.3, Color("#EDE9FE"))
			"loud":
				draw_circle(c + Vector2(-2.5, 0), 2.8, Color("#FF9F43"))
				draw_arc(c + Vector2(-1.0, 0), 5.0, -0.75, 0.75, 8, Color("#FFD166"), 1.8)
				draw_arc(c + Vector2(-1.0, 0), 7.5, -0.75, 0.75, 8, Color("#FF7B54"), 1.6)
			"pin":
				draw_circle(c, 4.8, Color("#F6C28B"))
				draw_circle(c, 2.0, Color("#FF7B9C"))
			"lock":
				draw_rect(Rect2(c + Vector2(-4.5, -1.0), Vector2(9, 7)), Color("#FFD166"), true)
				draw_arc(c + Vector2(0, -1.5), 3.4, PI, TAU, 10, Color("#FFF3C4"), 1.8)

	func _draw_tex_centered(tex: Texture2D, center: Vector2, target_max_px: float, alpha: float = 1.0, rot: float = 0.0, sx: float = 1.0, sy: float = 1.0) -> void:
		if tex == null or alpha <= 0.01:
			return
		var tsz := tex.get_size()
		if tsz.x <= 0.0 or tsz.y <= 0.0:
			return
		var base_s := target_max_px / maxf(tsz.x, tsz.y)
		var draw_sz := Vector2(tsz.x * base_s * sx, tsz.y * base_s * sy)
		if absf(rot) > 0.001:
			draw_set_transform(center, rot, Vector2.ONE)
			draw_texture_rect(tex, Rect2(-draw_sz * 0.5, draw_sz), false, Color(1.0, 1.0, 1.0, alpha))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_texture_rect(tex, Rect2(center - draw_sz * 0.5, draw_sz), false, Color(1.0, 1.0, 1.0, alpha))

	func _draw_thought_bubble(anchor: Vector2, want_key: String, badge_key: String, scale_mult: float = 1.0) -> void:
		CatPiece._ensure_fx_assets_loaded()
		var fx: Dictionary = CatPiece._status_fx_tex
		var b_tex: Texture2D = fx.get("bubble_blank", null)
		var custom_icon_key := ""
		match want_key:
			"fish_bowl":
				b_tex = fx.get("bubble_fish", b_tex)
			"sunbeam":
				b_tex = fx.get("bubble_sun", b_tex)
			"cushion":
				b_tex = fx.get("bubble_pillow", b_tex)
			_:
				custom_icon_key = want_key

		var b_size := 56.0 * scale_mult
		var b_center := anchor + Vector2(18.0 * scale_mult, -22.0 * scale_mult)
		_draw_tex_centered(b_tex, b_center, b_size, 0.96)

		if custom_icon_key != "":
			var ic_center := b_center + Vector2(2.0 * scale_mult, -4.0 * scale_mult)
			var prop_tex: Texture2D = CatPiece._prop_fx_tex.get(custom_icon_key, null)
			if prop_tex != null:
				_draw_tex_centered(prop_tex, ic_center, 26.0 * scale_mult, 0.96)
			else:
				_draw_vector_icon(custom_icon_key, ic_center)

		if badge_key != "" and fx.has(badge_key):
			var badge_pos := b_center + Vector2(19.0 * scale_mult, 12.0 * scale_mult)
			_draw_tex_centered(fx[badge_key], badge_pos, 22.0 * scale_mult, 0.98)

	func _draw() -> void:
		if piece == null or piece.anim_state == AnimState.HINT_GHOST:
			return
		CatPiece._ensure_fx_assets_loaded()
		var fx: Dictionary = CatPiece._status_fx_tex
		var font := ThemeDB.fallback_font
		var cs := piece.cell_size
		var head := piece.get_head_anchor_local()

		# Enlarged Rotate Hint Badge (+18%) below waiting rotatable cats (when not dragging)
		if not piece.is_placed and piece.can_rotate() and piece.anim_state != AnimState.DRAGGING and not piece.is_held_preview:
			var rc := piece._get_rotate_badge_local_pos()
			var r_rad := 15.0
			draw_circle(rc + Vector2(1.5, 2.5), r_rad + 1.5, Color(0.24, 0.16, 0.34, 0.22))
			draw_circle(rc, r_rad + 2.4, Color("#6B4A3A"))
			draw_circle(rc, r_rad, Color("#FFF6E6"))
			draw_arc(rc, 7.6, -2.2, 2.35, 16, Color("#5C403B"), 2.4)
			var tip := rc + Vector2(cos(2.35), sin(2.35)) * 7.6
			var arr := PackedVector2Array([
				tip + Vector2(-4.5, -2.0),
				tip + Vector2(3.5, -3.5),
				tip + Vector2(1.5, 4.5),
			])
			draw_colored_polygon(arr, Color("#5C403B"))

		# Buddy pulse heart while dragging another buddy cat (2.5D pink heart sprite)
		if piece.buddy_pulse:
			var hp := 0.5 + 0.5 * sin(piece._time * 6.5)
			_draw_tex_centered(fx.get("fx_heart_pink", null), head + Vector2(0.0, -24.0 - hp * 6.0), 30.0 + hp * 4.0, 0.96)

		# --- SINGLE-PRIORITY 2.5D FX (UNHAPPY & NEED handled cleanly by CatStatusBubble) ---
		# Priority 1: Invalid drop transient "?"
		if piece._invalid_emote_timer > 0.0:
			var u := clampf(piece._invalid_emote_timer / 0.72, 0.0, 1.0)
			_draw_tex_centered(fx.get("status_question", null), head + Vector2(0.0, -20.0 - (1.0 - u) * 14.0), 34.0, u)

		# Priority 2: Catnip high -> dreamy mint leaves & gold sparkles around head_anchor
		elif piece.catnip_active:
			for idx in range(4):
				var ph := fmod(piece._time * 0.45 + float(idx) * 0.26 + piece._breath_phase * 0.1, 1.0)
				var lx := head.x + sin(ph * TAU + float(idx) * 1.4) * 14.0 + float(idx - 1.5) * 8.0
				var ly := head.y - 6.0 - ph * 34.0
				var la := sin(ph * PI)
				if idx % 2 == 0:
					var leaf := PackedVector2Array([
						Vector2(lx, ly - 5.5), Vector2(lx + 4.0, ly), Vector2(lx, ly + 5.5), Vector2(lx - 4.0, ly)
					])
					draw_colored_polygon(leaf, Color(0.35, 0.92, 0.66, la * 0.92))
				else:
					_draw_tex_centered(fx.get("fx_star_gold", null), Vector2(lx, ly), 16.0, la * 0.90, ph * 1.8)

		# Priority 3: Placed on mat (HAPPY burst or SLEEP Zzz only — never during REACT or DRAGGING)
		elif piece.is_placed and piece.anim_state != AnimState.DRAGGING and not piece.is_held_preview:
			if piece._happy_burst_timer > 0.0:
				var p := clampf(1.0 - (piece._happy_burst_timer / 0.78), 0.0, 1.0)
				var fade := clampf((1.0 - p) * 2.2, 0.0, 1.0)
				var pop := clampf(p * 4.5, 0.0, 1.0)
				var heart_pos := head + Vector2(0.0, -18.0 - p * 26.0)
				_draw_tex_centered(fx.get("fx_heart_pink", null), heart_pos, 32.0 * (0.75 + 0.35 * pop), fade, sin(p * PI) * 0.14)
				var star_l := head + Vector2(-20.0 - p * 16.0, -14.0 - p * 22.0)
				var star_r := head + Vector2(22.0 + p * 16.0, -16.0 - p * 20.0)
				_draw_tex_centered(fx.get("fx_star_gold", null), star_l, 24.0 * pop, fade, -p * 0.9)
				_draw_tex_centered(fx.get("fx_star_gold", null), star_r, 22.0 * pop, fade, p * 0.9)
			elif piece.is_satisfied and (not piece.has_anim_sheets() or piece._sheet_mode == "SLEEP"):
				var sp := piece.get_sleep_fx_params()
				var s_mult: float = float(sp["scale"])
				var v_mult: float = float(sp["speed"])
				var cycle := 1.85 / maxf(0.4, v_mult)
				var offsets := [0.0, 0.55, 1.10]
				var z_keys := ["fx_z_small", "fx_z_medium", "fx_z_large"]
				var z_sizes := [20.0, 26.0, 32.0]
				for idx in range(3):
					var ph := fmod((piece._time + offsets[idx] + piece._breath_phase * 0.15) / cycle, 1.0)
					var zx := head.x + 10.0 * s_mult + ph * 20.0 * s_mult + sin(ph * TAU) * 5.5 * s_mult
					var zy := head.y - 6.0 - ph * 38.0 * s_mult
					var sc_curve := lerpf(0.45, 1.0, clampf(ph * 2.2, 0.0, 1.0)) if ph < 0.55 else lerpf(1.0, 0.85, (ph - 0.55) / 0.45)
					var alpha_z := sin(ph * PI) * 0.92
					var rot_z := sin(ph * TAU + float(idx)) * 0.12
					_draw_tex_centered(fx.get(z_keys[idx], null), Vector2(zx, zy), z_sizes[idx] * s_mult * sc_curve, alpha_z, rot_z)

		# Debug TRUE/FALSE flag
		if piece.debug_mode:
			var ok_txt := "TRUE" if (piece.is_placed and piece.is_satisfied) else "FALSE"
			var col := Color("#38D39F") if (piece.is_placed and piece.is_satisfied) else Color("#FF6B6B")
			draw_string(font, Vector2(4, 14), ok_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
