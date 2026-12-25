extends Node2D
class_name GameManager

signal level_loaded(level_data: Dictionary)
signal level_won(result: Dictionary)
signal level_failed(reason: String)
signal hud_updated(state: Dictionary)
signal hint_nudge_requested

const CAT_PIECE_SCRIPT := preload("res://scripts/CatPiece.gd")
const FLOOR_PROPS := ["sunbeam", "cushion"]
const OBS_PROPS := ["fish_bowl", "yarn_ball"]

var mat_layer: Node2D = null
var play_layer: Node2D = null
var biome_vfx: BiomeVFX = null
var bg_controller: BackgroundController = null

var current_level_id: int = 1
var level_data: Dictionary = {}
var biome_data: Dictionary = {}
var grid_w: int = 4
var grid_h: int = 3
var cell_size: float = 84.0
var mat_origin: Vector2 = Vector2(160, 260)
var tray_rect: Rect2 = Rect2(40, 820, 640, 320)
var safe_col_rect: Rect2 = Rect2(0, 0, 720, 1280)

var obstacles: Dictionary = {} # Vector2i -> String
var floors: Dictionary = {}    # Vector2i -> String
var cats: Array[CatPiece] = []
var _prop_textures: Dictionary = {}

# Board / gameplay runtime
var is_playing: bool = false
var is_hard: bool = false
var is_tutorial: bool = false
var time_limit: float = 0.0
var time_left: float = 0.0
var move_limit: int = 0
var moves_left: int = 0
var rotations_used: int = 0
var elapsed_sec: float = 0.0
var _used_revive: bool = false
var _urgency_triggered: bool = false
var _catnip_targeting: bool = false
var debug_overlay: bool = false

# Input / drag state (anti double-fire for mobile web)
var _active_piece: CatPiece = null
var _is_dragging: bool = false
var _press_screen_pos: Vector2 = Vector2.ZERO
var _drag_grab_offset: Vector2 = Vector2.ZERO
var _using_touch: bool = false
var _last_touch_ms: int = -1000
var _hover_grid_pos: Vector2i = Vector2i(-99, -99)
var _hover_valid: bool = false

var _mat_drawer: _MatDrawer = null
var _hint_ghost: CatPiece = null
var _hint_target: CatPiece = null
var _hint_stage: int = 0
var _hint_timer: float = 0.0
var _hint_fade_alpha: float = 0.0
var _hint_fading: bool = false
var _hint_fade_tween: Tween = null
var _idle_no_action_sec: float = 0.0
var _consecutive_bad_drops: int = 0
var _nudge_cooldown: float = 0.0
var _ui_time: float = 0.0
var active_skin_preset: String = "default"

# Prop & relationship micro-animation states
var _cushion_bounce: Dictionary = {}   # Vector2i -> float (0..1 decaying)
var _cushion_hearts: Dictionary = {}   # Vector2i -> float (0..1 rising hearts)
var _yarn_hop: Dictionary = {}         # Vector2i -> float (0..1 decaying)
var _loud_wave_sources: Array[Vector2i] = []
var _buddy_links: Array[Array] = []    # Array of [Vector2, Vector2] world centers


func _ready() -> void:
	_load_prop_textures()
	get_viewport().size_changed.connect(_on_viewport_resized)
	if has_node("/root/SaveManager") and not SaveManager.save_changed.is_connected(_sync_equipped_skins_live):
		SaveManager.save_changed.connect(_sync_equipped_skins_live)


func _sync_equipped_skins_live() -> void:
	if cats.is_empty():
		return
	var all_presets: Array[String] = CatPiece.get_available_preset_ids()
	for piece in cats:
		if not is_instance_valid(piece):
			continue
		var eq_key := piece.skin_id
		var equipped := SaveManager.get_equipped_preset(eq_key)
		if equipped == "":
			var base_key := str(CatPiece.BASE_SHAPE_SKIN.get(piece.shape_id, eq_key))
			equipped = SaveManager.get_equipped_preset(base_key)
		if equipped != "" and equipped in all_presets and piece.current_skin_preset != equipped:
			piece.apply_skin_preset(equipped)
			if piece.locked_anchor:
				piece.force_sleep_immediately()


func attach_layers(p_mat_layer: Node2D, p_play_layer: Node2D, p_biome_vfx: BiomeVFX, p_bg_controller: BackgroundController = null) -> void:
	mat_layer = p_mat_layer
	play_layer = p_play_layer
	biome_vfx = p_biome_vfx
	bg_controller = p_bg_controller
	if bg_controller != null and not bg_controller.theme_changed.is_connected(_on_bg_theme_changed):
		bg_controller.theme_changed.connect(_on_bg_theme_changed)
	if _mat_drawer == null:
		_mat_drawer = _MatDrawer.new()
		_mat_drawer.gm = self
		mat_layer.add_child(_mat_drawer)
	_on_viewport_resized()


func _load_prop_textures() -> void:
	for pid: String in ["sunbeam", "cushion", "fish_bowl", "yarn_ball"]:
		for ext: String in ["webp", "png"]:
			var path: String = "res://assets/props/%s.%s" % [pid, ext]
			if ResourceLoader.exists(path):
				var res := load(path)
				if res is Texture2D:
					_prop_textures[pid] = res
					break


func start_level(level_id: int) -> void:
	if not LevelData.levels_by_id.has(level_id):
		return
	clear_board()
	current_level_id = level_id
	level_data = LevelData.get_level(current_level_id)

	grid_w = int(level_data.get("width", 4))
	grid_h = int(level_data.get("height", 3))
	var map_id := int(level_data.get("map_id", 0))
	biome_data = LevelData.get_biome(map_id)
	if biome_vfx:
		biome_vfx.set_biome(map_id)
		biome_vfx.set_urgency_active(false)
	if bg_controller:
		bg_controller.set_theme_for_map(map_id, current_level_id)

	is_hard = bool(level_data.get("is_hard", false)) or str(level_data.get("difficulty", "normal")) in ["hard", "challenge"]
	is_tutorial = bool(level_data.get("is_tutorial", false))
	time_limit = float(level_data.get("time_limit", 0))
	time_left = time_limit
	move_limit = int(level_data.get("move_limit", 0))
	moves_left = move_limit
	rotations_used = 0
	elapsed_sec = 0.0
	_urgency_triggered = false
	_catnip_targeting = false
	is_playing = true
	if has_node("/root/SoundManager"):
		SoundManager.set_hard_urgency(false)

	obstacles.clear()
	for o in level_data.get("obstacles", []):
		var p: Array = o.get("pos", [0, 0])
		obstacles[Vector2i(int(p[0]), int(p[1]))] = str(o.get("type", "fish_bowl"))

	floors.clear()
	for f in level_data.get("floors", []):
		var p: Array = f.get("pos", [0, 0])
		floors[Vector2i(int(p[0]), int(p[1]))] = str(f.get("type", "sunbeam"))

	_recompute_layout()

	var preset_pool: Array[String] = CatPiece.get_available_preset_ids()
	var used_per_shape: Dictionary = {} # shape_id -> Array[String]
	var used_global_count: Dictionary = {}
	for pid in preset_pool:
		used_global_count[pid] = 0
	var start_offset := (current_level_id - 1) % maxi(1, preset_pool.size())

	for cdef in level_data.get("cats", []):
		var piece := CAT_PIECE_SCRIPT.new() as CatPiece
		play_layer.add_child(piece)
		piece.setup(cdef, cell_size)
		piece.set_biome_lighting(map_id, false)
		piece.use_soft_anchor_badge = (current_level_id <= 3)
		piece.debug_mode = debug_overlay
		cats.append(piece)

		if piece.locked_anchor:
			piece.set_rotation_deg(piece.solution_rot)
			piece.is_placed = true
			piece.grid_pos = piece.solution_pos
			piece.scale = Vector2.ONE
			piece.position = grid_to_world(piece.grid_pos)
			piece.force_sleep_immediately()
		else:
			# Respect explicit start_rot if defined; otherwise pick only from allowed orientations per shape_id
			var start_rot := 0
			if piece.start_rot >= 0:
				start_rot = piece.normalize_rotation_deg(piece.start_rot)
			elif piece.can_rotate():
				var allowed_count := piece.get_allowed_rotation_count()
				start_rot = (randi() % allowed_count) * 90
			piece.set_rotation_deg(start_rot)
			piece.is_placed = false
			piece.grid_pos = Vector2i(-1, -1)

		# Keep the original distribution for saves without a selection; apply equipped preset for all 5 cats.
		var chosen_preset := _pick_distinct_preset_for_cat(piece.shape_id, preset_pool, used_per_shape, used_global_count, start_offset)
		var equipped := SaveManager.get_equipped_preset(piece.skin_id)
		if equipped == "":
			var base_key := str(CatPiece.BASE_SHAPE_SKIN.get(piece.shape_id, piece.skin_id))
			equipped = SaveManager.get_equipped_preset(base_key)
		if equipped != "" and (equipped in preset_pool or equipped in CatPiece.get_available_preset_ids()):
			chosen_preset = equipped
		piece.apply_skin_preset(chosen_preset)
		if piece.locked_anchor:
			piece.force_sleep_immediately()

		if bg_controller != null:
			var sh_p := bg_controller.get_current_shadow_params()
			piece.shadow_color = sh_p["shadow_color"]
			piece.shadow_alpha = float(sh_p["cat_shadow_alpha"])

	_layout_tray_pieces(false)
	_evaluate_all_cats()
	_emit_hud_state()
	if _mat_drawer:
		_mat_drawer.queue_redraw()

	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("level_start", {
			"level_id": current_level_id,
			"map_id": map_id,
			"difficulty": str(level_data.get("difficulty", "normal")),
		})
	level_loaded.emit(level_data)


func clear_board() -> void:
	is_playing = false
	_active_piece = null
	_is_dragging = false
	_catnip_targeting = false
	_used_revive = false
	_idle_no_action_sec = 0.0
	_consecutive_bad_drops = 0
	_nudge_cooldown = 0.0
	_clear_hint_ghost()
	for c in cats:
		if is_instance_valid(c):
			c.queue_free()
	cats.clear()
	obstacles.clear()
	floors.clear()
	if _mat_drawer:
		_mat_drawer.queue_redraw()


func abandon_level() -> void:
	if is_playing:
		is_playing = false
		_record_skin_usage_end(false)
		if has_node("/root/AnalyticsManager"):
			AnalyticsManager.track("level_abandon", {
				"level_id": current_level_id,
				"duration_sec": snappedf(elapsed_sec, 0.1),
			})
	clear_board()


func _on_viewport_resized() -> void:
	_recompute_layout()
	for c in cats:
		if is_instance_valid(c):
			c.set_cell_size(cell_size)
			if c.is_placed:
				c.scale = Vector2.ONE
				c.position = grid_to_world(c.grid_pos)
	_layout_tray_pieces(false)
	if _mat_drawer:
		_mat_drawer.queue_redraw()


func _recompute_layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var is_portrait := vp.y > vp.x
	var sm := BackgroundController.compute_shelf_metrics(vp)
	var ledge_bottom_y: float = float(sm["ledge_bottom_y"])

	var col_w := vp.x if is_portrait else clampf(vp.x * 0.72, 620.0, 920.0)
	var col_x := (vp.x - col_w) * 0.5
	safe_col_rect = Rect2(col_x, 0.0, col_w, vp.y)

	# Tier-2: Enlarged L1 Rug (~1.48x mat) so ALL grid cells & corner props stay 100% inside the flat inner rug
	var tier2_top := ledge_bottom_y + (34.0 if is_portrait else 22.0)
	var tier2_h := (vp.y * 0.46) if is_portrait else (vp.y * 0.50)
	var max_rug_w := (vp.x * 0.94) if is_portrait else minf(vp.x * 0.54, 620.0)
	var max_mat_w := max_rug_w / 1.48
	var max_mat_h := maxf(150.0, tier2_h / 1.48)

	cell_size = floorf(minf(max_mat_w / maxf(1.0, float(grid_w)), max_mat_h / maxf(1.0, float(grid_h))))
	cell_size = clampf(cell_size, 44.0, 114.0)

	var mat_px := Vector2(grid_w * cell_size, grid_h * cell_size)
	var rug_pad_y := maxf(mat_px.y * 0.24, 64.0)
	mat_origin = Vector2(
		(vp.x - mat_px.x) * 0.5,
		tier2_top + rug_pad_y + maxf(0.0, (tier2_h - (mat_px.y + rug_pad_y * 2.0)) * 0.5)
	)

	# Tier-3: Clean OPEN wooden floor below L1 Rug (no tray box, clear of BL/BR floor props)
	var rug_bottom_y := mat_origin.y + mat_px.y + rug_pad_y
	var tray_top := rug_bottom_y + (16.0 if is_portrait else 12.0)
	var side_pad := (58.0 if is_portrait else maxf(140.0, vp.x * 0.14))
	var bot_pad := 24.0 if is_portrait else 14.0
	if is_portrait and bg_controller != null:
		bot_pad = bg_controller.waiting_clearance()
	var tray_h := maxf(120.0, vp.y - bot_pad - tray_top)
	tray_rect = Rect2(side_pad, tray_top, maxf(240.0, vp.x - side_pad * 2.0), tray_h)

	if biome_vfx:
		biome_vfx.set_mat_rect(Rect2(mat_origin, mat_px))
	if bg_controller:
		bg_controller.set_mat_rect(Rect2(mat_origin, mat_px))


func grid_to_world(gpos: Vector2i) -> Vector2:
	return mat_origin + Vector2(gpos.x * cell_size, gpos.y * cell_size)


func world_to_grid(wpos: Vector2) -> Vector2i:
	var rel := wpos - mat_origin
	return Vector2i(int(floorf(rel.x / cell_size)), int(floorf(rel.y / cell_size)))


func _layout_tray_pieces(animate: bool) -> void:
	var tray_cats: Array[CatPiece] = []
	for c in cats:
		if is_instance_valid(c) and not c.is_placed and c != _active_piece:
			tray_cats.append(c)

	var count := tray_cats.size()
	if count == 0:
		return

	# 1 horizontal row for <= 4 waiting cats; 2 neat centered rows if > 4
	var rows := 1 if count <= 4 else 2
	var row_lists: Array = []
	if rows == 1:
		row_lists.append(tray_cats)
	else:
		var split := int(ceilf(float(count) * 0.5))
		row_lists.append(tray_cats.slice(0, split))
		row_lists.append(tray_cats.slice(split, count))

	var row_h := tray_rect.size.y / float(rows)
	var gap_x := 22.0

	for r_idx in range(row_lists.size()):
		var r_cats: Array = row_lists[r_idx]
		var r_cnt := r_cats.size()
		if r_cnt == 0:
			continue
		var row_cy := tray_rect.position.y + (float(r_idx) + 0.46) * row_h

		# Proportional horizontal fit so waiting cats sit cleanly at ~0.58-0.68 preview scale
		var total_w_units := 0.0
		var max_h_units := 1.0
		for item in r_cats:
			var cp := item as CatPiece
			var ps := cp.get_pixel_size()
			total_w_units += maxf(cell_size * 0.9, ps.x)
			max_h_units = maxf(max_h_units, ps.y)

		var avail_w := maxf(180.0, tray_rect.size.x - gap_x * float(maxi(0, r_cnt - 1)))
		var avail_h := maxf(88.0, row_h * 0.76)
		var uniform_s := minf(avail_w / maxf(1.0, total_w_units), avail_h / maxf(1.0, max_h_units))
		var row_scale := clampf(uniform_s, 0.48, 0.66)

		var used_w := 0.0
		for item in r_cats:
			var cp := item as CatPiece
			used_w += cp.get_pixel_size().x * row_scale
		# Distribute spare space in short rows, without enlarging hit regions.
		var row_gap := gap_x
		if r_cnt > 1 and tray_rect.size.y >= 240.0:
			var spare := (tray_rect.size.x - used_w) / float(r_cnt - 1)
			# Leave the outer corners of the lowest row for foreground props.
			row_gap = clampf(spare * 0.65, gap_x, 68.0 if r_idx > 0 else 84.0)
		used_w += row_gap * float(maxi(0, r_cnt - 1))

		var cur_x := tray_rect.position.x + (tray_rect.size.x - used_w) * 0.5
		for item in r_cats:
			var c := item as CatPiece
			var psize := c.get_pixel_size()
			var fit_single := minf(row_scale, (avail_h / maxf(1.0, psize.y)))
			c.tray_scale = clampf(fit_single, 0.48, 0.66)
			var scaled_sz := psize * c.tray_scale
			var slot_w := psize.x * row_scale
			var target_pos := Vector2(cur_x + (slot_w - scaled_sz.x) * 0.5, row_cy - scaled_sz.y * 0.5)
			cur_x += slot_w + row_gap
			c.tray_home_pos = target_pos
			if animate:
				var tw := create_tween().set_parallel(true)
				tw.tween_property(c, "position", target_pos, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw.tween_property(c, "scale", Vector2(c.tray_scale, c.tray_scale), 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			else:
				c.position = target_pos
				c.scale = Vector2(c.tray_scale, c.tray_scale)
			c.set_anim_state(CatPiece.AnimState.IDLE_TRAY)


func _process(delta: float) -> void:
	_ui_time += delta
	if _hint_timer > 0.0 and not _hint_fading:
		_hint_timer -= delta
		if _hint_timer <= 0.0:
			_fade_out_hint()

	if _hint_ghost != null and is_instance_valid(_hint_ghost):
		_hint_ghost.modulate.a = _hint_fade_alpha

	# Decay prop micro-animation impulses
	for k in _cushion_bounce.keys():
		_cushion_bounce[k] = maxf(0.0, float(_cushion_bounce[k]) - delta * 2.8)
	for k in _cushion_hearts.keys():
		_cushion_hearts[k] = maxf(0.0, float(_cushion_hearts[k]) - delta * 1.1)
	for k in _yarn_hop.keys():
		_yarn_hop[k] = maxf(0.0, float(_yarn_hop[k]) - delta * 2.5)

	if _mat_drawer != null and (is_playing or is_tutorial):
		_mat_drawer.queue_redraw()

	if not is_playing:
		return
	elapsed_sec += delta
	if _nudge_cooldown > 0.0:
		_nudge_cooldown = maxf(0.0, _nudge_cooldown - delta)
	if not _is_dragging and _active_piece == null and _hint_target == null:
		_idle_no_action_sec += delta
		if _idle_no_action_sec >= 12.0 and _nudge_cooldown <= 0.0:
			_trigger_hint_nudge()
	else:
		_idle_no_action_sec = 0.0

	if is_hard and time_limit > 0.0:
		time_left = maxf(0.0, time_left - delta)
		_check_hard_urgency()
		_emit_hud_state()
		if time_left <= 0.0:
			_trigger_fail("time_up")


func _check_hard_urgency() -> void:
	if not is_hard:
		return
	var urgent := (time_limit > 0.0 and time_left < 15.0) or (move_limit > 0 and moves_left <= 3)
	if urgent != _urgency_triggered:
		_urgency_triggered = urgent
		if biome_vfx:
			biome_vfx.set_urgency_active(urgent)
		if has_node("/root/SoundManager"):
			SoundManager.set_hard_urgency(urgent)


func _on_bg_theme_changed(theme_id: String, sh_col: Color, cat_sh_alpha: float) -> void:
	SoundManager.play_bgm(theme_id)
	for c in cats:
		if is_instance_valid(c):
			c.shadow_color = sh_col
			c.shadow_alpha = cat_sh_alpha


func _input(event: InputEvent) -> void:
	# Debug hotkeys (F5 testing): B = cycle 4 background themes, K = cycle skin presets, C = toggle CATNIP
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B and is_playing and bg_controller != null:
			var next_theme := bg_controller.cycle_next_theme()
			print("[BG] Active theme -> ", next_theme)
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_K:
			var cycle := ["default", "pastel_cafe", "starry_pajama", "cozy_pajama"]
			var idx := cycle.find(active_skin_preset)
			active_skin_preset = cycle[(idx + 1) % cycle.size()]
			for c in cats:
				if is_instance_valid(c):
					c.apply_skin_preset(active_skin_preset)
			print("[SKIN] Active preset -> ", active_skin_preset)
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_C and is_playing:
			var target_cats: Array[CatPiece] = []
			for c in cats:
				if is_instance_valid(c) and c.is_placed:
					target_cats.append(c)
			if target_cats.is_empty():
				for c in cats:
					if is_instance_valid(c):
						target_cats.append(c)
			var any_off := false
			for c in target_cats:
				if not c.catnip_active:
					any_off = true
					break
			for c in target_cats:
				c.set_catnip(any_off)
			if any_off:
				_evaluate_all_cats()
			get_viewport().set_input_as_handled()
			return


func _unhandled_input(event: InputEvent) -> void:
	if not is_playing:
		return

	# Guard against mobile web emulated mouse events firing right after touch events
	if event is InputEventScreenTouch:
		_using_touch = true
		_last_touch_ms = Time.get_ticks_msec()
		if event.pressed:
			_handle_pointer_down(event.position, true)
		else:
			_handle_pointer_up(event.position)
	elif event is InputEventScreenDrag:
		_using_touch = true
		_last_touch_ms = Time.get_ticks_msec()
		_handle_pointer_move(event.position, true)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if Time.get_ticks_msec() - _last_touch_ms < 350:
			return
		_using_touch = false
		if event.pressed:
			_handle_pointer_down(event.position, false)
		else:
			_handle_pointer_up(event.position)
	elif event is InputEventMouseMotion:
		if Time.get_ticks_msec() - _last_touch_ms < 350:
			return
		if _active_piece != null:
			_handle_pointer_move(event.position, false)


func _pick_piece_at(screen_pos: Vector2) -> CatPiece:
	# Top-most piece first
	for i in range(cats.size() - 1, -1, -1):
		var c := cats[i]
		if not is_instance_valid(c):
			continue
		var local_pt := (screen_pos - c.global_position) / maxf(c.scale.x, 0.01)
		if c.contains_local_point(local_pt):
			return c
	return null


func _handle_pointer_down(screen_pos: Vector2, _is_touch: bool) -> void:
	_idle_no_action_sec = 0.0
	var hit := _pick_piece_at(screen_pos)
	if hit == null:
		# Check if player tapped a yarn_ball prop for playful micro-hop
		var gpos := world_to_grid(screen_pos)
		if str(obstacles.get(gpos, "")) == "yarn_ball":
			_yarn_hop[gpos] = 1.0
			if has_node("/root/SoundManager"):
				SoundManager.play_sfx("ui_click", 1.25)
		return

	# Catnip targeting mode: tap any placed cat to bless it with catnip!
	if _catnip_targeting:
		if hit.is_placed and not hit.catnip_active:
			_apply_catnip_to_piece(hit)
		return

	if hit.locked_anchor:
		hit.play_locked_shake()
		hit.pet_taps += 1
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("cat_locked")
		return

	_active_piece = hit
	_active_piece.is_held_preview = true
	_is_dragging = false
	_press_screen_pos = screen_pos
	_drag_grab_offset = hit.get_local_center()
	# Bring to front
	play_layer.move_child(hit, play_layer.get_child_count() - 1)


func _handle_pointer_move(screen_pos: Vector2, is_touch: bool) -> void:
	if _active_piece == null:
		return
	if not _is_dragging:
		if screen_pos.distance_to(_press_screen_pos) < 12.0:
			return
		_is_dragging = true
		_active_piece.is_placed = false
		_active_piece.grid_pos = Vector2i(-1, -1)
		var pickup_tw := create_tween()
		pickup_tw.tween_property(_active_piece, "scale", Vector2.ONE, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_active_piece.set_anim_state(CatPiece.AnimState.HOVER_PICKUP)
		_set_buddy_drag_pulse(_active_piece, true)
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("sfx_cat_pickup")
		_evaluate_all_cats()
		if _mat_drawer:
			_mat_drawer.queue_redraw()

	_active_piece.anim_state = CatPiece.AnimState.DRAGGING
	var touch_lift := Vector2(0, -80.0) if is_touch else Vector2.ZERO
	_active_piece.position = screen_pos + touch_lift - _drag_grab_offset
	_update_drag_preview()


func _handle_pointer_up(_screen_pos: Vector2) -> void:
	if _active_piece == null:
		return
	var piece := _active_piece
	_active_piece = null
	piece.is_held_preview = false
	piece.live_preview_text = ""
	_set_buddy_drag_pulse(piece, false)

	if not _is_dragging:
		# Tap (<12px): rotate 90° CW + pet tap count
		_handle_tap_rotate(piece)
	else:
		_is_dragging = false
		_handle_drop_piece(piece)

	_hover_grid_pos = Vector2i(-99, -99)
	if _mat_drawer:
		_mat_drawer.queue_redraw()


func _handle_tap_rotate(piece: CatPiece) -> void:
	piece.pet_taps += 1
	if not piece.can_rotate():
		# 1x1 and 2x2 use a meow and squish on tap.
		piece.set_anim_state(CatPiece.AnimState.ROTATE_POP)
		if has_node("/root/SoundManager"):
			SoundManager.play_meow(piece.shape_id)
		return

	rotations_used += 1
	var old_rot := piece.rotation_deg
	piece.rotate_cw_90()
	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("sfx_cat_rotate")

	if piece.is_placed:
		if _can_place_at(piece, piece.grid_pos):
			piece.position = grid_to_world(piece.grid_pos)
			_consume_hard_move()
		else:
			# Revert if rotated piece collides on mat, and shake
			piece.set_rotation_deg(old_rot)
			piece.set_anim_state(CatPiece.AnimState.DROP_INVALID)
			if has_node("/root/SoundManager"):
				SoundManager.play_sfx("sfx_cat_drop_bad")
	else:
		_layout_tray_pieces(true)

	_emit_hud_state()
	if _mat_drawer:
		_mat_drawer.queue_redraw()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("piece_rotate", {
			"level_id": current_level_id,
			"cat_id": piece.cat_id,
			"rot": piece.rotation_deg,
		})
	var satisfied := _evaluate_all_cats()
	if piece.is_placed and piece.rotation_deg != old_rot:
		_play_mood(piece, satisfied)
	if _hint_target == piece and _is_piece_at_solution(piece):
		_fade_out_hint()
	_check_victory()


func _play_mood(piece: CatPiece, newly_satisfied: bool) -> void:
	if not piece.is_satisfied:
		SoundManager.play_sfx("sfx_cat_unhappy")
	elif newly_satisfied:
		SoundManager.play_sfx("sfx_cat_purr_happy")


func _update_drag_preview() -> void:
	if _active_piece == null:
		return
	var snap_origin := _active_piece.position + Vector2(cell_size * 0.5, cell_size * 0.5)
	var gpos := world_to_grid(snap_origin)
	_hover_grid_pos = gpos
	_hover_valid = _can_place_at(_active_piece, gpos)

	if _hover_valid:
		var preview := _evaluate_piece_hypothetical(_active_piece, gpos)
		_active_piece.live_preview_ok = bool(preview["ok"])
		_active_piece.live_preview_text = str(preview["label"])
	else:
		_active_piece.live_preview_ok = false
		_active_piece.live_preview_text = ""

	if _mat_drawer:
		_mat_drawer.queue_redraw()


func _handle_drop_piece(piece: CatPiece) -> void:
	var snap_origin := piece.position + Vector2(cell_size * 0.5, cell_size * 0.5)
	var gpos := world_to_grid(snap_origin)
	var valid := _can_place_at(piece, gpos)

	if valid:
		_consecutive_bad_drops = 0
		_idle_no_action_sec = 0.0
		piece.is_placed = true
		piece.grid_pos = gpos
		piece.scale = Vector2.ONE
		piece.position = grid_to_world(gpos)
		piece.set_anim_state(CatPiece.AnimState.DROP_VALID)
		_trigger_prop_land_reactions(piece)
		_consume_hard_move()
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("sfx_cat_drop_ok")
		if _hint_target == piece and _is_piece_at_solution(piece):
			_fade_out_hint()
	else:
		_consecutive_bad_drops += 1
		_idle_no_action_sec = 0.0
		piece.is_placed = false
		piece.grid_pos = Vector2i(-1, -1)
		piece.set_anim_state(CatPiece.AnimState.DROP_INVALID)
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("sfx_cat_drop_bad")
		if _consecutive_bad_drops >= 3 and _hint_target == null and _nudge_cooldown <= 0.0:
			_trigger_hint_nudge()

	_layout_tray_pieces(true)
	var newly_satisfied := _evaluate_all_cats()
	if valid:
		_play_mood(piece, newly_satisfied)

	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("piece_drop", {
			"level_id": current_level_id,
			"cat_id": piece.cat_id,
			"valid": valid,
			"x": gpos.x,
			"y": gpos.y,
		})

	_check_victory()


func _consume_hard_move() -> void:
	if not is_hard or move_limit <= 0:
		return
	moves_left = maxi(0, moves_left - 1)
	_check_hard_urgency()
	_emit_hud_state()


func _can_place_at(piece: CatPiece, gpos: Vector2i) -> bool:
	var occupied := _get_occupied_map(piece)
	for c in piece.get_cells():
		var p := gpos + c
		if p.x < 0 or p.x >= grid_w or p.y < 0 or p.y >= grid_h:
			return false
		if obstacles.has(p):
			return false
		if occupied.has(p):
			return false
	return true


func _get_occupied_map(exclude_piece: CatPiece = null) -> Dictionary:
	var occ := {}
	for c in cats:
		if not is_instance_valid(c) or not c.is_placed or c == exclude_piece:
			continue
		for rc in c.get_cells():
			occ[c.grid_pos + rc] = c
	return occ


func _are_cell_sets_adjacent(set_a: Array[Vector2i], set_b: Array[Vector2i]) -> bool:
	for a in set_a:
		for b in set_b:
			if absi(a.x - b.x) + absi(a.y - b.y) == 1:
				return true
	return false


func _get_piece_world_cells(piece: CatPiece, override_pos: Vector2i = Vector2i(-99, -99)) -> Array[Vector2i]:
	var base := override_pos if override_pos.x != -99 else piece.grid_pos
	var out: Array[Vector2i] = []
	for rc in piece.get_cells():
		out.append(base + rc)
	return out


func _evaluate_piece_hypothetical(piece: CatPiece, test_pos: Vector2i) -> Dictionary:
	if piece.catnip_active:
		return {"ok": true, "label": "CATNIP OK!", "missing_keys": []}
	var my_cells := _get_piece_world_cells(piece, test_pos)
	var missing: PackedStringArray = []
	var missing_keys: Array[String] = []

	for w in piece.wants:
		if FLOOR_PROPS.has(w):
			var covered := false
			for cell in my_cells:
				if str(floors.get(cell, "")) == w:
					covered = true
					break
			if not covered:
				missing.append(w.to_upper())
				missing_keys.append(w)
		elif OBS_PROPS.has(w):
			var obs_cells: Array[Vector2i] = []
			for opos in obstacles.keys():
				if str(obstacles[opos]) == w:
					obs_cells.append(opos)
			if not _are_cell_sets_adjacent(my_cells, obs_cells):
				missing.append(w.to_upper())
				missing_keys.append(w)

	if piece.traits.has("buddy"):
		var found_buddy := false
		for other in cats:
			if other == piece or not other.is_placed or not other.traits.has("buddy"):
				continue
			if _are_cell_sets_adjacent(my_cells, _get_piece_world_cells(other)):
				found_buddy = true
				break
		if not found_buddy:
			missing.append("BUDDY")
			missing_keys.append("buddy")

	if piece.traits.has("shy"):
		for other in cats:
			if other == piece or not other.is_placed or not other.traits.has("loud"):
				continue
			if _are_cell_sets_adjacent(my_cells, _get_piece_world_cells(other)):
				missing.append("NO LOUD!")
				missing_keys.append("shy")
				break

	if missing.is_empty():
		return {"ok": true, "label": "PURR-FECT!", "missing_keys": []}
	return {"ok": false, "label": "Need: " + ", ".join(missing), "missing_keys": missing_keys}


func _trigger_prop_land_reactions(piece: CatPiece) -> void:
	var pcells := _get_piece_world_cells(piece)
	for cell in pcells:
		if str(floors.get(cell, "")) == "cushion":
			_cushion_bounce[cell] = 1.0
			if piece.wants.has("cushion"):
				_cushion_hearts[cell] = 1.0
	for opos in obstacles.keys():
		if str(obstacles[opos]) == "yarn_ball":
			if _are_cell_sets_adjacent(pcells, [opos]):
				_yarn_hop[opos] = 1.0


func _pick_distinct_preset_for_cat(
	shape_id: String,
	preset_pool: Array[String],
	used_per_shape: Dictionary,
	used_global_count: Dictionary,
	start_offset: int
) -> String:
	if preset_pool.is_empty():
		return "default"
	var shape_used: Array = used_per_shape.get(shape_id, [])
	var best_pid := ""
	var best_score := 999999
	var n := preset_pool.size()
	for i in range(n):
		var pid: String = preset_pool[(start_offset + i) % n]
		var already_on_shape := shape_used.has(pid)
		var gcount := int(used_global_count.get(pid, 0))
		# Strongly prefer presets never used on this shape AND least used globally across the level
		var score := (1000 if already_on_shape else 0) + gcount * 10 + i
		if score < best_score:
			best_score = score
			best_pid = pid
	if best_pid == "":
		best_pid = preset_pool[0]
	shape_used.append(best_pid)
	used_per_shape[shape_id] = shape_used
	used_global_count[best_pid] = int(used_global_count.get(best_pid, 0)) + 1
	return best_pid


func _evaluate_all_cats() -> bool:
	var any_newly_satisfied := false
	_loud_wave_sources.clear()
	_buddy_links.clear()

	for c in cats:
		if not is_instance_valid(c):
			continue
		var was_sat := c.is_satisfied
		c.on_sunbeam = false
		c.annoyed_by_loud = false
		if c.locked_anchor:
			var my_cells_a := _get_piece_world_cells(c)
			for cell in my_cells_a:
				if str(floors.get(cell, "")) == "sunbeam":
					c.on_sunbeam = true
					break
			c.is_satisfied = true
			if c._sheet_mode != "REACT_TRANSIENT":
				c.force_sleep_immediately()
			c.set_biome_lighting(int(level_data.get("map_id", 1)), c.on_sunbeam)
			continue
		if not c.is_placed:
			c.missing_wants.clear()
			c.set_satisfied(false)
		else:
			var my_cells := _get_piece_world_cells(c)
			for cell in my_cells:
				if str(floors.get(cell, "")) == "sunbeam":
					c.on_sunbeam = true
					break
			if c.traits.has("shy"):
				for other in cats:
					if other == c or not other.is_placed or not other.traits.has("loud"):
						continue
					if _are_cell_sets_adjacent(my_cells, _get_piece_world_cells(other)):
						c.annoyed_by_loud = true
						var lpos := other.grid_pos
						if not _loud_wave_sources.has(lpos):
							_loud_wave_sources.append(lpos)
			var res := _evaluate_piece_hypothetical(c, c.grid_pos)
			var now_sat := bool(res["ok"])
			c.missing_wants.clear()
			for mk in res.get("missing_keys", []):
				c.missing_wants.append(str(mk))
			if not now_sat and was_sat:
				c._unhappy_age = 0.0
			c.set_satisfied(now_sat)
			if now_sat and not was_sat:
				c.trigger_happy_burst()
				any_newly_satisfied = true
			c.set_biome_lighting(int(level_data.get("map_id", 1)), c.on_sunbeam)

	# Collect satisfied adjacent buddy pairs for heart/sparkle link VFX
	for i in range(cats.size()):
		var a := cats[i]
		if not is_instance_valid(a) or not a.is_placed or not a.traits.has("buddy"):
			continue
		for j in range(i + 1, cats.size()):
			var b := cats[j]
			if not is_instance_valid(b) or not b.is_placed or not b.traits.has("buddy"):
				continue
			if _are_cell_sets_adjacent(_get_piece_world_cells(a), _get_piece_world_cells(b)):
				var ca := a.position + a.get_local_center()
				var cb := b.position + b.get_local_center()
				_buddy_links.append([ca, cb])

	return any_newly_satisfied


func _check_victory() -> void:
	if not is_playing:
		return
	var all_placed := true
	var all_sat := true
	for c in cats:
		if not c.is_placed:
			all_placed = false
			break
		if not c.is_satisfied:
			all_sat = false

	if all_placed and all_sat:
		is_playing = false
		if biome_vfx:
			biome_vfx.set_urgency_active(false)
		if has_node("/root/SoundManager"):
			SoundManager.set_hard_urgency(false)
			SoundManager.play_sfx("sfx_victory_fanfare")

		# Diagonal wave jump celebration (cell.x + cell.y)!
		for c in cats:
			var diag_delay := float(c.grid_pos.x + c.grid_pos.y) * 0.08
			c.play_victory_jump(diag_delay)

		# Standardized 1-3 Star evaluation (never penalizes shop boosters)
		var stars := 1
		var star3_ratio := 0.45 if is_hard else 0.50
		var star2_ratio := 0.25
		var star_reason_vi := "Hoàn thành màn chơi!"
		var star_reason_en := "Level cleared!"
		if _used_revive:
			stars = 1
			star_reason_vi = "Qua màn nhờ thêm giờ"
			star_reason_en = "Cleared with extra time"
		elif time_limit > 0.0:
			var remain_ratio := clampf(time_left / time_limit, 0.0, 1.0)
			if remain_ratio >= star3_ratio:
				stars = 3
				var rem_s := maxi(0, floori(time_left))
				var rem_str := "%02d:%02d" % [floori(rem_s / 60.0), rem_s % 60]
				star_reason_vi = "Xuất sắc! Còn dư %s" % rem_str
				star_reason_en = "Awesome! %s left" % rem_str
			elif remain_ratio >= star2_ratio:
				stars = 2
				var need3 := maxi(1, ceili(time_limit * star3_ratio - time_left))
				star_reason_vi = "Còn thêm %ds nữa để đạt 3★" % need3
				star_reason_en = "%ds faster for 3★" % need3
			else:
				stars = 1
				var need2 := maxi(1, ceili(time_limit * star2_ratio - time_left))
				star_reason_vi = "Còn thêm %ds nữa để đạt 2★" % need2
				star_reason_en = "%ds faster for 2★" % need2
		else:
			var ref_time := maxf(45.0, float(cats.size()) * 22.0)
			var remain_ratio := clampf((ref_time - elapsed_sec) / ref_time, 0.0, 1.0)
			if remain_ratio >= star3_ratio:
				stars = 3
				star_reason_vi = "Xuất sắc! Hoàn thành trong %ds" % maxi(1, roundi(elapsed_sec))
				star_reason_en = "Awesome! Cleared in %ds" % maxi(1, roundi(elapsed_sec))
			elif remain_ratio >= star2_ratio:
				stars = 2
				var need3_u := maxi(1, ceili(elapsed_sec - ref_time * (1.0 - star3_ratio)))
				star_reason_vi = "Nhanh thêm %ds để đạt 3★" % need3_u
				star_reason_en = "%ds faster for 3★" % need3_u
			else:
				stars = 1
				star_reason_vi = "Hoàn thành màn chơi!"
				star_reason_en = "Level cleared!"

		var base_fish := 25 + current_level_id * 5 + (15 if is_hard else 0)
		var star_mult := 1.4 if stars >= 3 else (1.2 if stars == 2 else 1.0)
		var fish_reward := int(roundf(float(base_fish) * star_mult))
		if has_node("/root/SaveManager"):
			SaveManager.record_level_win(current_level_id, stars)
			SaveManager.add_fish(fish_reward, "level_win")

		_record_skin_usage_end(true)
		if has_node("/root/AnalyticsManager"):
			AnalyticsManager.track("level_complete", {
				"level_id": current_level_id,
				"stars": stars,
				"duration_sec": snappedf(elapsed_sec, 0.1),
				"fish_reward": fish_reward,
				"used_revive": _used_revive,
			})

		level_won.emit({
			"level_id": current_level_id,
			"stars": stars,
			"fish_reward": fish_reward,
			"duration_sec": elapsed_sec,
			"time_limit": time_limit,
			"time_left": time_left,
			"is_hard": is_hard,
			"used_revive": _used_revive,
			"star_reason_vi": star_reason_vi,
			"star_reason_en": star_reason_en,
		})
	elif is_hard and move_limit > 0 and moves_left <= 0:
		_trigger_fail("out_of_moves")


func _trigger_fail(reason: String) -> void:
	if not is_playing:
		return
	is_playing = false
	if biome_vfx:
		biome_vfx.set_urgency_active(false)
	if has_node("/root/SoundManager"):
		SoundManager.set_hard_urgency(false)
		SoundManager.play_sfx("sfx_cat_unhappy")

	_record_skin_usage_end(false)
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("level_fail", {
			"level_id": current_level_id,
			"reason": reason,
			"duration_sec": snappedf(elapsed_sec, 0.1),
		})
	level_failed.emit(reason)


func revive_hard_level() -> void:
	if not is_hard:
		return
	_used_revive = true
	if time_limit > 0.0:
		time_left += 30.0
	if move_limit > 0:
		moves_left += 5
	is_playing = true
	_check_hard_urgency()
	_emit_hud_state()


func _record_skin_usage_end(won: bool) -> void:
	if not has_node("/root/AnalyticsManager"):
		return
	var eq_map := {}
	var taps_map := {}
	for c in cats:
		if is_instance_valid(c):
			eq_map[c.cat_id] = c.skin_id
			if c.pet_taps > 0:
				taps_map[c.skin_id] = int(taps_map.get(c.skin_id, 0)) + c.pet_taps
	AnalyticsManager.record_level_skin_usage(current_level_id, eq_map, taps_map, won)


# --- Boosters ---

func _trigger_hint_nudge() -> void:
	_idle_no_action_sec = 0.0
	_consecutive_bad_drops = 0
	_nudge_cooldown = 14.0
	if has_node("/root/SaveManager") and SaveManager.get_booster_count("hint") <= 0:
		return
	hint_nudge_requested.emit()


func use_booster_hint() -> bool:
	if not is_playing:
		return false
	_idle_no_action_sec = 0.0
	_consecutive_bad_drops = 0

	# If a cozy hint is already active on an unsolved target, just refresh its timer without double-spending
	if _hint_target != null and is_instance_valid(_hint_target) and not _hint_fading and not _is_piece_at_solution(_hint_target):
		_hint_timer = 12.0
		return true

	var target := _find_unsolved_piece()
	if target == null:
		return false
	if has_node("/root/SaveManager") and not SaveManager.consume_booster("hint"):
		return false

	_clear_hint_ghost()
	_hint_target = target
	_hint_stage = 2
	_hint_fade_alpha = 1.0
	_hint_fading = false
	target.hint_highlight = true
	if target.overlay_ui:
		target.overlay_ui.queue_redraw()
	_spawn_hint_ghost(target)
	_hint_timer = 12.0

	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("booster_hint")
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("booster_use", {"level_id": current_level_id, "booster": "hint", "cat_id": target.cat_id})
	_emit_hud_state()
	return true


func _spawn_hint_ghost(target: CatPiece) -> void:
	_hint_ghost = CAT_PIECE_SCRIPT.new() as CatPiece
	play_layer.add_child(_hint_ghost)
	play_layer.move_child(_hint_ghost, 0)
	_hint_ghost.setup({
		"id": target.cat_id + "_hint",
		"skin_id": target.skin_id,
		"shape_id": target.shape_id,
		"solution_pos": [target.solution_pos.x, target.solution_pos.y],
		"solution_rot": target.solution_rot,
	}, cell_size, false)
	if target.current_skin_preset != "":
		_hint_ghost.apply_skin_preset(target.current_skin_preset)
	_hint_ghost.set_rotation_deg(target.solution_rot)
	_hint_ghost.position = grid_to_world(target.solution_pos)
	_hint_ghost.set_hint_ghost_mode(true)
	_hint_ghost.modulate.a = _hint_fade_alpha


func _fade_out_hint() -> void:
	if _hint_fading or (_hint_ghost == null and _hint_target == null):
		return
	_hint_fading = true
	_hint_timer = 0.0
	if _hint_fade_tween != null and _hint_fade_tween.is_valid():
		_hint_fade_tween.kill()
	_hint_fade_tween = create_tween()
	_hint_fade_tween.tween_property(self, "_hint_fade_alpha", 0.0, 0.20).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_hint_fade_tween.tween_callback(_clear_hint_ghost)


func _is_piece_at_solution(c: CatPiece) -> bool:
	return c.is_placed and c.grid_pos == c.solution_pos and c.normalize_rotation_deg(c.rotation_deg) == c.normalize_rotation_deg(c.solution_rot)


func _set_buddy_drag_pulse(dragged: CatPiece, active: bool) -> void:
	var is_buddy := dragged != null and dragged.traits.has("buddy")
	for other in cats:
		if not is_instance_valid(other):
			continue
		other.buddy_pulse = active and is_buddy and other != dragged and other.is_placed and other.traits.has("buddy")
		if other.overlay_ui:
			other.overlay_ui.queue_redraw()


func use_booster_wand() -> bool:
	if not is_playing:
		return false
	var target := _find_unsolved_piece()
	if target == null:
		return false
	if has_node("/root/SaveManager") and not SaveManager.consume_booster("wand"):
		return false

	# Evict any non-locked pieces overlapping target's solution cells
	target.set_rotation_deg(target.solution_rot)
	var target_cells := _get_piece_world_cells(target, target.solution_pos)
	for other in cats:
		if other == target or not other.is_placed or other.locked_anchor:
			continue
		var ocells := _get_piece_world_cells(other)
		var overlaps := false
		for tc in target_cells:
			if ocells.has(tc):
				overlaps = true
				break
		if overlaps:
			other.is_placed = false
			other.grid_pos = Vector2i(-1, -1)

	target.is_placed = true
	target.grid_pos = target.solution_pos
	target.scale = Vector2.ONE
	target.position = grid_to_world(target.solution_pos)
	target.set_anim_state(CatPiece.AnimState.DROP_VALID)
	_layout_tray_pieces(true)
	_evaluate_all_cats()

	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("booster_wand")
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("booster_use", {"level_id": current_level_id, "booster": "wand"})
	_emit_hud_state()
	_check_victory()
	return true


func toggle_booster_catnip() -> bool:
	if not is_playing:
		return false
	if _catnip_targeting:
		_catnip_targeting = false
		_emit_hud_state()
		return false
	if has_node("/root/SaveManager") and SaveManager.get_booster_count("catnip") <= 0:
		return false
	_catnip_targeting = true
	_emit_hud_state()
	return true


func _apply_catnip_to_piece(piece: CatPiece) -> void:
	if has_node("/root/SaveManager") and not SaveManager.consume_booster("catnip"):
		_catnip_targeting = false
		_emit_hud_state()
		return
	_catnip_targeting = false
	piece.activate_catnip()
	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("booster_catnip")
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("booster_use", {"level_id": current_level_id, "booster": "catnip", "cat_id": piece.cat_id})
	if _evaluate_all_cats():
		SoundManager.play_sfx("sfx_cat_purr_happy")
	_emit_hud_state()
	_check_victory()


func _find_unsolved_piece() -> CatPiece:
	for c in cats:
		if not c.locked_anchor and not _is_piece_at_solution(c):
			return c
	return null


func _clear_hint_ghost() -> void:
	if _hint_fade_tween != null and _hint_fade_tween.is_valid():
		_hint_fade_tween.kill()
	_hint_fade_tween = null
	_hint_fading = false
	_hint_fade_alpha = 0.0
	if _hint_ghost != null and is_instance_valid(_hint_ghost):
		_hint_ghost.queue_free()
	_hint_ghost = null
	if _hint_target != null and is_instance_valid(_hint_target):
		_hint_target.hint_highlight = false
		if _hint_target.overlay_ui:
			_hint_target.overlay_ui.queue_redraw()
	_hint_target = null
	_hint_stage = 0
	_hint_timer = 0.0


# --- Dev Tools ---

func set_debug_overlay(enabled: bool) -> void:
	debug_overlay = enabled
	for c in cats:
		if is_instance_valid(c):
			c.debug_mode = enabled
			if c.overlay_ui:
				c.overlay_ui.queue_redraw()
	if _mat_drawer:
		_mat_drawer.queue_redraw()


func auto_solve() -> void:
	if not is_playing:
		return
	for c in cats:
		c.set_rotation_deg(c.solution_rot)
		c.is_placed = true
		c.grid_pos = c.solution_pos
		c.scale = Vector2.ONE
		c.position = grid_to_world(c.solution_pos)
		c.set_anim_state(CatPiece.AnimState.DROP_VALID)
	_evaluate_all_cats()
	_check_victory()


func _emit_hud_state() -> void:
	hud_updated.emit({
		"level_id": current_level_id,
		"is_hard": is_hard,
		"time_left": time_left,
		"moves_left": moves_left,
		"move_limit": move_limit,
		"rotations_used": rotations_used,
		"catnip_targeting": _catnip_targeting,
	})


# --- Mat & Props Drawer ---

class _MatDrawer extends Node2D:
	var gm: GameManager

	func _make_box(bg: Color, border: Color, rad: int, bw_all: int = 0, bw_bot: int = 0) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_corner_radius_all(rad)
		if bw_all > 0:
			sb.set_border_width_all(bw_all)
		if bw_bot > 0:
			sb.border_width_bottom = bw_bot
		return sb

	func _draw_dashed_rect(r: Rect2, col: Color, dash_len: float = 10.0, gap_len: float = 8.0) -> void:
		var step := dash_len + gap_len
		var x := r.position.x
		while x < r.end.x - 4.0:
			var x2 := minf(x + dash_len, r.end.x)
			draw_line(Vector2(x, r.position.y), Vector2(x2, r.position.y), col, 2.0)
			draw_line(Vector2(x, r.end.y), Vector2(x2, r.end.y), col, 2.0)
			x += step
		var y := r.position.y
		while y < r.end.y - 4.0:
			var y2 := minf(y + dash_len, r.end.y)
			draw_line(Vector2(r.position.x, y), Vector2(r.position.x, y2), col, 2.0)
			draw_line(Vector2(r.end.x, y), Vector2(r.end.x, y2), col, 2.0)
			y += step

	func _draw_vec_heart(c: Vector2, s: float, col: Color) -> void:
		draw_circle(c + Vector2(-s * 0.34, -s * 0.18), s * 0.36, col)
		draw_circle(c + Vector2(s * 0.34, -s * 0.18), s * 0.36, col)
		var tri := PackedVector2Array([
			c + Vector2(-s * 0.68, -s * 0.05),
			c + Vector2(s * 0.68, -s * 0.05),
			c + Vector2(0.0, s * 0.72),
		])
		draw_colored_polygon(tri, col)

	func _draw_sparkle_4pt(c: Vector2, r: float, col: Color) -> void:
		var inner := r * 0.30
		var pts := PackedVector2Array([
			c + Vector2(0.0, -r),
			c + Vector2(inner, -inner),
			c + Vector2(r, 0.0),
			c + Vector2(inner, inner),
			c + Vector2(0.0, r),
			c + Vector2(-inner, inner),
			c + Vector2(-r, 0.0),
			c + Vector2(-inner, -inner),
		])
		draw_colored_polygon(pts, col)

	func _draw() -> void:
		if gm == null or gm.grid_w <= 0 or gm.grid_h <= 0:
			return
		var cs := gm.cell_size
		var orig := gm.mat_origin
		var mat_px := Vector2(gm.grid_w * cs, gm.grid_h * cs)

		var mat_fill := Color(str(gm.biome_data.get("mat_fill", "#FFFDF8")))
		var cell_a := Color(str(gm.biome_data.get("mat_cell_a", "#F8F1FF")))
		var cell_b := Color(str(gm.biome_data.get("mat_cell_b", "#F2E7FE")))
		var border_col := Color(str(gm.biome_data.get("mat_border", "#6F53A8")))
		var border_dark := border_col.darkened(0.28)

		var font := ThemeDB.fallback_font
		var sb_cell_a: StyleBoxFlat
		var sb_cell_b: StyleBoxFlat

		if gm.bg_controller != null:
			# New 4-layer BackgroundController renders L1 Rug + RugShadow directly beneath the grid!
			# Draw only clean translucent tile cells so the scalloped/woven rug texture shines through 100%.
			sb_cell_a = _make_box(Color(1.0, 1.0, 1.0, 0.20), Color(0.45, 0.36, 0.52, 0.24), 10, 1, 0)
			sb_cell_b = _make_box(Color(0.28, 0.20, 0.36, 0.06), Color(0.45, 0.36, 0.52, 0.24), 10, 1, 0)
		else:
			# Legacy fallback frame when BackgroundController is absent
			var shadow_sb := _make_box(Color(0.10, 0.07, 0.22, 0.24), Color.TRANSPARENT, 30)
			draw_style_box(shadow_sb, Rect2(orig + Vector2(-18, -4), mat_px + Vector2(36, 40)))
			var outer_sb := _make_box(border_col, border_dark, 26, 3, 13)
			draw_style_box(outer_sb, Rect2(orig + Vector2(-18, -18), mat_px + Vector2(36, 44)))
			var inner_sb := _make_box(mat_fill, border_col.lightened(0.25), 20, 2, 0)
			draw_style_box(inner_sb, Rect2(orig + Vector2(-10, -10), mat_px + Vector2(20, 20)))
			_draw_dashed_rect(Rect2(orig + Vector2(-5, -5), mat_px + Vector2(10, 10)), Color(border_col.r, border_col.g, border_col.b, 0.36))
			sb_cell_a = _make_box(cell_a, Color(border_col.r, border_col.g, border_col.b, 0.14), 9, 1, 0)
			sb_cell_b = _make_box(cell_b, Color(border_col.r, border_col.g, border_col.b, 0.14), 9, 1, 0)

		for y in range(gm.grid_h):
			for x in range(gm.grid_w):
				var p := Vector2i(x, y)
				var r := Rect2(orig + Vector2(x * cs, y * cs), Vector2(cs, cs))
				draw_style_box(sb_cell_a if (x + y) % 2 == 0 else sb_cell_b, r.grow(-2.5))

				if gm.floors.has(p):
					_draw_prop(str(gm.floors[p]), r)
				if gm.obstacles.has(p):
					_draw_prop(str(gm.obstacles[p]), r)

				if gm.debug_overlay:
					draw_string(font, r.position + Vector2(5, 15), "%d,%d" % [x, y], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.3, 0.25, 0.45, 0.75))

		# When dragging a SHY cat: tint & stripe cells adjacent to any placed LOUD cat in soft red
		if gm._is_dragging and gm._active_piece != null and gm._active_piece.traits.has("shy"):
			var danger_cells := {}
			for other in gm.cats:
				if not is_instance_valid(other) or not other.is_placed or not other.traits.has("loud"):
					continue
				for lc in gm._get_piece_world_cells(other):
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var adj: Vector2i = lc + d
						if adj.x >= 0 and adj.x < gm.grid_w and adj.y >= 0 and adj.y < gm.grid_h:
							danger_cells[adj] = true
			var danger_sb := _make_box(Color(1.0, 0.26, 0.34, 0.22), Color(0.95, 0.24, 0.34, 0.78), 9, 2, 0)
			for dcell in danger_cells.keys():
				var dr := Rect2(orig + Vector2(dcell.x * cs, dcell.y * cs), Vector2(cs, cs)).grow(-2.5)
				draw_style_box(danger_sb, dr)
				draw_line(dr.position + Vector2(8, dr.size.y * 0.5), dr.position + Vector2(dr.size.x * 0.5, 8), Color(1.0, 0.30, 0.38, 0.48), 2.0)
				draw_line(dr.position + Vector2(dr.size.x * 0.5, dr.size.y - 8), dr.position + Vector2(dr.size.x - 8, dr.size.y * 0.5), Color(1.0, 0.30, 0.38, 0.48), 2.0)

		# Ghost Preview when dragging a piece
		if gm._is_dragging and gm._active_piece != null and gm._hover_grid_pos.x != -99:
			var gcol := Color(0.25, 0.85, 0.48, 0.46) if gm._hover_valid else Color(0.95, 0.28, 0.36, 0.46)
			var g_sb := _make_box(gcol, Color(1, 1, 1, 0.65), 9, 2, 0)
			for rc in gm._active_piece.get_cells():
				var cell := gm._hover_grid_pos + rc
				if cell.x >= 0 and cell.x < gm.grid_w and cell.y >= 0 and cell.y < gm.grid_h:
					var rr := Rect2(orig + Vector2(cell.x * cs, cell.y * cs), Vector2(cs, cs)).grow(-3.0)
					draw_style_box(g_sb, rr)

		# Expanding concentric soundwaves ONLY while actively dragging a SHY or LOUD cat (clean static board!)
		if gm._active_piece != null and (gm._active_piece.traits.has("shy") or gm._active_piece.traits.has("loud")):
			for lpos in gm._loud_wave_sources:
				var lcenter := orig + Vector2((lpos.x + 0.5) * cs, (lpos.y + 0.5) * cs)
				for ring in range(2):
					var p := fmod(gm._ui_time * 1.15 + float(ring) * 0.5, 1.0)
					var rad := cs * (0.35 + p * 1.15)
					var al := (1.0 - p) * 0.55
					draw_arc(lcenter, rad, 0.0, TAU, 28, Color(1.0, 0.36, 0.24, al), 2.5)

		# Cozy 3-layer HINT visualization (soft warm cell glow + 4-pt stars + waiting cat halo + dotted arc)
		if gm._hint_fade_alpha > 0.01 and gm._hint_target != null and is_instance_valid(gm._hint_target):
			var ha := gm._hint_fade_alpha
			var pulse_h := 0.5 + 0.5 * sin(gm._ui_time * 3.6)

			# Layer 1: Warm glowing border (#FFD166) conforming to target cells + 3 twinkling stars
			if gm._hint_ghost != null and is_instance_valid(gm._hint_ghost):
				var ghost_cells := gm._hint_ghost.get_cells()
				var outer_sb := _make_box(Color(1.0, 0.82, 0.40, (0.14 + 0.10 * pulse_h) * ha), Color(1.0, 0.82, 0.40, (0.72 + 0.24 * pulse_h) * ha), 14, 3, 0)
				var min_p := Vector2(INF, INF)
				var max_p := Vector2(-INF, -INF)
				for rc in ghost_cells:
					var cell := gm._hint_target.solution_pos + rc
					if cell.x >= 0 and cell.x < gm.grid_w and cell.y >= 0 and cell.y < gm.grid_h:
						var rr := Rect2(orig + Vector2(cell.x * cs, cell.y * cs), Vector2(cs, cs)).grow(-2.0)
						draw_style_box(outer_sb, rr)
						min_p = Vector2(minf(min_p.x, rr.position.x), minf(min_p.y, rr.position.y))
						max_p = Vector2(maxf(max_p.x, rr.end.x), maxf(max_p.y, rr.end.y))
				if min_p.x < max_p.x:
					var star_pts := [
						Vector2(min_p.x + 6.0, min_p.y + 6.0),
						Vector2(max_p.x - 6.0, min_p.y + 10.0),
						Vector2((min_p.x + max_p.x) * 0.5, max_p.y - 6.0),
					]
					for si in range(star_pts.size()):
						var tw_s := 0.45 + 0.55 * sin(gm._ui_time * 4.4 + float(si) * 2.1)
						_draw_sparkle_4pt(star_pts[si] + Vector2(0.0, -tw_s * 3.0), 5.5 + tw_s * 3.5, Color(1.0, 0.90, 0.48, tw_s * 0.95 * ha))

			# Layer 2 & 3: Under-paw warm halo + dotted curved arc (hidden while dragging target cat)
			var dragging_target := gm._is_dragging and gm._active_piece == gm._hint_target
			if not dragging_target:
				var cat_ctr := gm._hint_target.position + (gm._hint_target.get_local_center() * gm._hint_target.scale)
				var cat_sz := gm._hint_target.get_pixel_size() * gm._hint_target.scale
				var halo_r := maxf(34.0, maxf(cat_sz.x, cat_sz.y) * 0.52)
				# Warm layered glow under waiting cat's feet
				draw_set_transform(cat_ctr + Vector2(0.0, cat_sz.y * 0.04), 0.0, Vector2(1.0, 0.62))
				draw_circle(Vector2.ZERO, halo_r * (1.16 + 0.08 * pulse_h), Color(1.0, 0.78, 0.24, (0.34 + 0.14 * pulse_h) * ha))
				draw_circle(Vector2.ZERO, halo_r * (0.82 + 0.06 * pulse_h), Color(1.0, 0.92, 0.56, (0.48 + 0.16 * pulse_h) * ha))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

				# Dotted curved arc from waiting cat up to target ghost center
				if gm._hint_ghost != null and is_instance_valid(gm._hint_ghost):
					var dst_ctr := gm._hint_ghost.position + gm._hint_ghost.get_local_center()
					var span := dst_ctr - cat_ctr
					if span.length() > 28.0:
						var mid_pt := (cat_ctr + dst_ctr) * 0.5
						var arch_side := Vector2(-span.y, span.x).normalized()
						if arch_side.y > 0.0:
							arch_side = -arch_side
						var ctrl_pt := mid_pt + arch_side * clampf(span.length() * 0.22, 26.0, 72.0)
						var dot_count := 11
						var phase := fmod(gm._ui_time * 0.65, 1.0)
						for di in range(dot_count):
							var t := clampf((float(di) + phase) / float(dot_count), 0.05, 0.95)
							var inv_t := 1.0 - t
							var pt := (inv_t * inv_t) * cat_ctr + (2.0 * inv_t * t) * ctrl_pt + (t * t) * dst_ctr
							var edge_fade := sin(t * PI)
							var dot_r := 3.6 + 2.4 * edge_fade
							draw_circle(pt, dot_r + 2.4, Color(0.91, 0.62, 0.14, 0.58 * edge_fade * ha))
							draw_circle(pt, dot_r, Color(1.0, 0.96, 0.78, 0.96 * edge_fade * ha))

		# Sparkle/heart link between satisfied adjacent BUDDY cats (pure vector heart)
		for pair in gm._buddy_links:
			var p0: Vector2 = pair[0]
			var p1: Vector2 = pair[1]
			var mid := (p0 + p1) * 0.5
			var pulse_b := 0.55 + 0.45 * sin(gm._ui_time * 4.2)
			draw_line(p0, p1, Color(1.0, 0.45, 0.72, 0.45 * pulse_b), 3.0)
			draw_circle(mid, 10.5, Color(1.0, 0.90, 0.95, 0.94))
			draw_arc(mid, 10.5, 0, TAU, 16, Color("#FF4D8D"), 2.0)
			_draw_vec_heart(mid, 7.5, Color("#FF4D8D"))

		# Tier-3 is an OPEN wooden floor (no translucent tray rectangle!)

		# LVL 1 Tutorial callout + soft animated arrow for p_white -> sunbeam (2,1)
		if gm.is_tutorial and gm.is_playing:
			var p_white: CatPiece = null
			for c in gm.cats:
				if is_instance_valid(c) and c.cat_id == "p_white":
					p_white = c
					break
			if p_white != null and not (p_white.is_placed and p_white.is_satisfied):
				var tip_txt := "Chạm mèo đêm để xoay ngang" if p_white.rotation_deg != 0 else "Kéo mèo đêm xuống ô Nắng"
				var tsz := font.get_string_size(tip_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
				var pill := Rect2(Vector2(orig.x + mat_px.x * 0.5 - tsz.x * 0.5 - 14, orig.y - 52), Vector2(tsz.x + 28, 30))
				var tip_sb := _make_box(Color(0.24, 0.17, 0.42, 0.92), Color("#FFFDF8"), 15, 2, 4)
				draw_style_box(tip_sb, pill)
				draw_string(font, pill.position + Vector2(14, 19), tip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#FFE699"))
				var from_pt := p_white.position + (p_white.get_local_center() * p_white.scale)
				var to_pt := orig + Vector2(2.5 * cs, 1.5 * cs)
				var pulse := 0.45 + 0.35 * sin(gm._ui_time * 4.5)
				var acol := Color(1.0, 0.80, 0.25, pulse)
				var dir := (to_pt - from_pt).normalized()
				var end_pt := to_pt - dir * 14.0
				draw_line(from_pt, end_pt, acol, 4.0)
				var perp := Vector2(-dir.y, dir.x)
				var head := PackedVector2Array([
					to_pt,
					end_pt - dir * 10.0 + perp * 9.0,
					end_pt - dir * 10.0 - perp * 9.0,
				])
				draw_colored_polygon(head, acol)


	func _draw_prop(prop_type: String, r: Rect2) -> void:
		var gpos := gm.world_to_grid(r.get_center())
		var t := gm._ui_time
		var draw_rect_target := r.grow(-6.0)

		if prop_type == "sunbeam":
			var breath := 0.5 + 0.5 * sin(t * 0.6 * TAU)
			var sun_sb := _make_box(Color(1.0, 0.90, 0.36, 0.18 + 0.16 * breath), Color(1.0, 0.78, 0.16, 0.75 + 0.22 * breath), 9, 3, 0)
			draw_style_box(sun_sb, r.grow(-2.5))
			draw_circle(r.position + Vector2(10, 10), 4.0, Color("#FFD54F"))
			draw_circle(r.position + Vector2(r.size.x - 10, 10), 4.0, Color("#FFD54F"))
		elif prop_type == "cushion":
			var b_imp := float(gm._cushion_bounce.get(gpos, 0.0))
			var halo := 0.5 + 0.5 * sin(t * 2.4)
			var pad_sb := _make_box(Color(1.0, 0.56, 0.76, 0.16 + 0.12 * halo), Color(0.95, 0.42, 0.66, 0.75 + 0.22 * halo), 9, 3, 0)
			draw_style_box(pad_sb, r.grow(-2.5))
			draw_circle(r.position + Vector2(10, 10), 4.0, Color("#FF85B3"))
			draw_circle(r.position + Vector2(r.size.x - 10, 10), 4.0, Color("#FF85B3"))
			if b_imp > 0.01:
				var sq := sin(b_imp * PI) * 5.0
				draw_rect_target = Rect2(draw_rect_target.position + Vector2(-sq, sq * 0.7), draw_rect_target.size + Vector2(sq * 2.0, -sq * 1.4))
		elif prop_type == "yarn_ball":
			var hop := float(gm._yarn_hop.get(gpos, 0.0))
			var lift := sin(hop * PI) * 9.0 if hop > 0.01 else 0.0
			var rock := sin(t * 2.2 + float(gpos.x)) * 2.2
			draw_rect_target = Rect2(draw_rect_target.position + Vector2(rock, -lift), draw_rect_target.size)
		elif prop_type == "fish_bowl":
			var sway := sin(t * 1.9 + float(gpos.y)) * 1.8
			draw_rect_target = Rect2(draw_rect_target.position + Vector2(sway, 0.0), draw_rect_target.size)

		if gm._prop_textures.has(prop_type):
			var tex: Texture2D = gm._prop_textures[prop_type]
			draw_texture_rect(tex, draw_rect_target, false)
		else:
			var center := draw_rect_target.get_center()
			var rad := draw_rect_target.size.x * 0.34
			match prop_type:
				"sunbeam":
					draw_circle(center, rad * 0.65, Color(1.0, 0.82, 0.25, 0.85))
				"cushion":
					draw_rect(draw_rect_target.grow(-2.0), Color("#FF9EC4"), true)
				"fish_bowl":
					draw_circle(center, rad * 1.0, Color("#7DE2FF"))
				"yarn_ball":
					draw_circle(center, rad * 1.0, Color("#FF6B9D"))

		if prop_type == "sunbeam":
			for i in range(4):
				var p := fmod(t * 0.35 + float(i) * 0.27, 1.0)
				var mx := r.position.x + r.size.x * (0.2 + 0.6 * fmod(float(i) * 0.37 + p * 0.35, 1.0))
				var my := r.position.y + r.size.y * (0.85 - p * 0.72)
				draw_circle(Vector2(mx, my), 2.4, Color(1.0, 0.95, 0.55, sin(p * PI) * 0.85))
		elif prop_type == "fish_bowl":
			for i in range(3):
				var p := fmod(t * 0.55 + float(i) * 0.34, 1.0)
				var bx := r.get_center().x + sin(p * TAU + float(i)) * 6.0 + float(i - 1) * 5.0
				var by := r.position.y + r.size.y * 0.32 - p * 22.0
				draw_arc(Vector2(bx, by), 2.5 + p * 1.8, 0, TAU, 10, Color(0.85, 0.97, 1.0, sin(p * PI) * 0.85), 1.5)
		elif prop_type == "cushion":
			var ch_t := float(gm._cushion_hearts.get(gpos, 0.0))
			if ch_t > 0.01:
				var rise := (1.0 - ch_t) * 26.0
				for s in [-1.0, 1.0]:
					var hp := Vector2(r.get_center().x + s * 14.0, r.position.y + 8.0 - rise)
					_draw_vec_heart(hp, 7.0, Color(1.0, 0.35, 0.60, ch_t))
