extends Node2D
class_name GameManager

signal level_loaded(level_data: Dictionary)
signal level_won(result: Dictionary)
signal level_failed(reason: String)
signal hud_updated(state: Dictionary)

const CAT_PIECE_SCRIPT := preload("res://scripts/CatPiece.gd")
const FLOOR_PROPS := ["sunbeam", "cushion"]
const OBS_PROPS := ["fish_bowl", "yarn_ball"]

var mat_layer: Node2D = null
var play_layer: Node2D = null
var biome_vfx: BiomeVFX = null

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
var _ui_time: float = 0.0


func _ready() -> void:
	_load_prop_textures()
	get_viewport().size_changed.connect(_on_viewport_resized)


func attach_layers(p_mat_layer: Node2D, p_play_layer: Node2D, p_biome_vfx: BiomeVFX) -> void:
	mat_layer = p_mat_layer
	play_layer = p_play_layer
	biome_vfx = p_biome_vfx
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
	clear_board()
	current_level_id = clampi(level_id, 1, 10)
	level_data = LevelData.get_level(current_level_id)
	if level_data.is_empty():
		return

	grid_w = int(level_data.get("width", 4))
	grid_h = int(level_data.get("height", 3))
	var map_id := int(level_data.get("map_id", 1))
	biome_data = LevelData.get_biome(map_id)
	if biome_vfx:
		biome_vfx.set_biome(map_id)
		biome_vfx.set_urgency_active(false)

	is_hard = str(level_data.get("difficulty", "normal")) == "hard"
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

	for cdef in level_data.get("cats", []):
		var piece := CAT_PIECE_SCRIPT.new() as CatPiece
		play_layer.add_child(piece)
		piece.setup(cdef, cell_size)
		piece.use_soft_anchor_badge = (current_level_id <= 3)
		piece.debug_mode = debug_overlay
		cats.append(piece)

		if piece.locked_anchor:
			piece.set_rotation_deg(piece.solution_rot)
			piece.is_placed = true
			piece.grid_pos = piece.solution_pos
			piece.scale = Vector2.ONE
			piece.position = grid_to_world(piece.grid_pos)
		else:
			# Respect explicit start_rot if defined (e.g., LVL 1 tutorial p_white starts vertical 90°)
			var start_rot: int = piece.start_rot if piece.start_rot >= 0 else [0, 90, 180, 270][randi() % 4]
			piece.set_rotation_deg(start_rot)
			piece.is_placed = false
			piece.grid_pos = Vector2i(-1, -1)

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
	# Safe Play Column centered for desktop 16:9 while filling mobile 9:16
	var col_w := minf(vp.x, vp.y * 0.62)
	col_w = maxf(col_w, minf(vp.x, 540.0))
	var col_x := (vp.x - col_w) * 0.5
	safe_col_rect = Rect2(col_x, 0.0, col_w, vp.y)

	var top_hud_h := 148.0
	var bottom_reserve := 60.0
	var usable_h := maxf(360.0, vp.y - top_hud_h - bottom_reserve)

	var max_mat_w := col_w - 48.0
	var max_mat_h := usable_h * 0.56
	cell_size = floorf(minf(max_mat_w / maxf(1.0, float(grid_w)), max_mat_h / maxf(1.0, float(grid_h))))
	cell_size = clampf(cell_size, 48.0, 118.0)

	var mat_px := Vector2(grid_w * cell_size, grid_h * cell_size)
	mat_origin = Vector2(
		col_x + (col_w - mat_px.x) * 0.5,
		top_hud_h + (max_mat_h - mat_px.y) * 0.5 + 8.0
	)

	var tray_top := mat_origin.y + mat_px.y + 24.0
	var tray_h := maxf(160.0, vp.y - bottom_reserve - tray_top - 12.0)
	tray_rect = Rect2(col_x + 20.0, tray_top, col_w - 40.0, tray_h)

	if biome_vfx:
		biome_vfx.set_mat_rect(Rect2(mat_origin, mat_px))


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
	var cols := mini(4, maxi(2, int(ceilf(float(count) / 2.0))))
	var rows := int(ceilf(float(count) / float(cols)))
	var slot_w := tray_rect.size.x / float(cols)
	var slot_h := tray_rect.size.y / float(maxi(1, rows))

	for i in range(count):
		var c := tray_cats[i]
		var col := i % cols
		var row := int(floorf(float(i) / float(cols)))
		var slot_center := tray_rect.position + Vector2((col + 0.5) * slot_w, (row + 0.5) * slot_h)
		var psize := c.get_pixel_size()
		var fit_s := minf((slot_w * 0.80) / maxf(1.0, psize.x), (slot_h * 0.80) / maxf(1.0, psize.y))
		c.tray_scale = clampf(fit_s, 0.38, 0.68)
		var target_pos := slot_center - (psize * c.tray_scale) * 0.5
		c.tray_home_pos = target_pos
		if animate:
			var tw := create_tween().set_parallel(true)
			tw.tween_property(c, "position", target_pos, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(c, "scale", Vector2(c.tray_scale, c.tray_scale), 0.22)
		else:
			c.position = target_pos
			c.scale = Vector2(c.tray_scale, c.tray_scale)
		c.set_anim_state(CatPiece.AnimState.IDLE_TRAY)


func _process(delta: float) -> void:
	_ui_time += delta
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 0.0:
			_clear_hint_ghost()

	if is_tutorial and _mat_drawer != null:
		_mat_drawer.queue_redraw()

	if not is_playing:
		return
	elapsed_sec += delta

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
	var hit := _pick_piece_at(screen_pos)
	if hit == null:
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
		_active_piece.scale = Vector2.ONE
		_active_piece.set_anim_state(CatPiece.AnimState.HOVER_PICKUP)
		_set_buddy_drag_pulse(_active_piece, true)
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("cat_pickup")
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
	rotations_used += 1
	var old_rot := piece.rotation_deg
	piece.rotate_cw_90()
	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("cat_rotate")
		SoundManager.play_meow(piece.shape_id)

	if piece.is_placed:
		if _can_place_at(piece, piece.grid_pos):
			piece.position = grid_to_world(piece.grid_pos)
			_consume_hard_move()
		else:
			# Revert if rotated piece collides on mat, and shake
			piece.set_rotation_deg(old_rot)
			piece.set_anim_state(CatPiece.AnimState.DROP_INVALID)
			if has_node("/root/SoundManager"):
				SoundManager.play_sfx("cat_drop_bad")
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
	_evaluate_all_cats()
	_check_victory()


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
		piece.is_placed = true
		piece.grid_pos = gpos
		piece.scale = Vector2.ONE
		piece.position = grid_to_world(gpos)
		piece.set_anim_state(CatPiece.AnimState.DROP_VALID)
		_consume_hard_move()
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("cat_drop_ok")
	else:
		piece.is_placed = false
		piece.grid_pos = Vector2i(-1, -1)
		piece.set_anim_state(CatPiece.AnimState.DROP_INVALID)
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("cat_drop_bad")

	_layout_tray_pieces(true)
	var newly_satisfied := _evaluate_all_cats()
	if valid and newly_satisfied and has_node("/root/SoundManager"):
		SoundManager.play_sfx("cat_satisfy")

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
		return {"ok": true, "label": "CATNIP OK!"}
	var my_cells := _get_piece_world_cells(piece, test_pos)
	var missing: PackedStringArray = []

	for w in piece.wants:
		if FLOOR_PROPS.has(w):
			var covered := false
			for cell in my_cells:
				if str(floors.get(cell, "")) == w:
					covered = true
					break
			if not covered:
				missing.append(w.to_upper())
		elif OBS_PROPS.has(w):
			var obs_cells: Array[Vector2i] = []
			for opos in obstacles.keys():
				if str(obstacles[opos]) == w:
					obs_cells.append(opos)
			if not _are_cell_sets_adjacent(my_cells, obs_cells):
				missing.append(w.to_upper())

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

	if piece.traits.has("shy"):
		for other in cats:
			if other == piece or not other.is_placed or not other.traits.has("loud"):
				continue
			if _are_cell_sets_adjacent(my_cells, _get_piece_world_cells(other)):
				missing.append("NO LOUD!")
				break

	if missing.is_empty():
		return {"ok": true, "label": "PURR-FECT!"}
	return {"ok": false, "label": "Need: " + ", ".join(missing)}


func _evaluate_all_cats() -> bool:
	var any_newly_satisfied := false
	for c in cats:
		if not is_instance_valid(c):
			continue
		var was_sat := c.is_satisfied
		if not c.is_placed:
			c.set_satisfied(false)
		else:
			var res := _evaluate_piece_hypothetical(c, c.grid_pos)
			var now_sat := bool(res["ok"])
			c.set_satisfied(now_sat)
			if now_sat and not was_sat:
				any_newly_satisfied = true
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
			SoundManager.play_sfx("victory_jingle")

		# Wave jump celebration!
		for i in range(cats.size()):
			cats[i].play_victory_jump(float(i) * 0.06)

		var stars := 3
		if is_hard:
			var star3_rot_cap := 18 if current_level_id <= 8 else 22
			if (time_limit > 0 and time_left < time_limit * 0.25) or rotations_used > star3_rot_cap:
				stars = 2
			if move_limit > 0 and moves_left <= 2:
				stars = 2
		var fish_reward := 25 + current_level_id * 5 + (15 if is_hard else 0)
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
			})

		level_won.emit({
			"level_id": current_level_id,
			"stars": stars,
			"fish_reward": fish_reward,
			"duration_sec": elapsed_sec,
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
		SoundManager.play_sfx("fail_soft")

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

func use_booster_hint() -> bool:
	if not is_playing:
		return false

	# Level 2 Hint: if Level 1 highlight is currently active on an unsolved target, reveal its ghost solution
	if _hint_stage == 1 and _hint_target != null and is_instance_valid(_hint_target):
		if not _is_piece_at_solution(_hint_target):
			var target2 := _hint_target
			_clear_hint_ghost()
			_spawn_hint_ghost(target2)
			_hint_target = target2
			_hint_stage = 2
			_hint_timer = 3.2
			if has_node("/root/SoundManager"):
				SoundManager.play_sfx("booster_hint", 1.15)
			if has_node("/root/AnalyticsManager"):
				AnalyticsManager.track("booster_use", {"level_id": current_level_id, "booster": "hint_tier2", "cat_id": target2.cat_id})
			_emit_hud_state()
			return true

	# Level 1 Hint: highlight the right cat to place next without spoiling position/rotation yet
	var target := _find_unsolved_piece()
	if target == null:
		return false
	if has_node("/root/SaveManager") and not SaveManager.consume_booster("hint"):
		return false

	_clear_hint_ghost()
	_hint_target = target
	_hint_stage = 1
	target.hint_highlight = true
	if target.overlay_ui:
		target.overlay_ui.queue_redraw()
	_hint_timer = 4.5

	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("booster_hint")
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("booster_use", {"level_id": current_level_id, "booster": "hint_tier1", "cat_id": target.cat_id})
	_emit_hud_state()
	return true


func _spawn_hint_ghost(target: CatPiece) -> void:
	_hint_ghost = CAT_PIECE_SCRIPT.new() as CatPiece
	play_layer.add_child(_hint_ghost)
	_hint_ghost.setup({
		"id": target.cat_id + "_hint",
		"skin_id": target.skin_id,
		"shape_id": target.shape_id,
		"solution_pos": [target.solution_pos.x, target.solution_pos.y],
		"solution_rot": target.solution_rot,
	}, cell_size)
	_hint_ghost.set_rotation_deg(target.solution_rot)
	_hint_ghost.position = grid_to_world(target.solution_pos)
	_hint_ghost.set_hint_ghost_mode(true)


func _is_piece_at_solution(c: CatPiece) -> bool:
	return c.is_placed and c.grid_pos == c.solution_pos and c.rotation_deg == c.solution_rot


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
	_evaluate_all_cats()
	_emit_hud_state()
	_check_victory()


func _find_unsolved_piece() -> CatPiece:
	for c in cats:
		if not c.locked_anchor and (not c.is_placed or c.grid_pos != c.solution_pos or c.rotation_deg != c.solution_rot):
			return c
	return null


func _clear_hint_ghost() -> void:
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

		# Soft drop shadow under mat
		draw_rect(Rect2(orig + Vector2(-10, -4), mat_px + Vector2(20, 22)), Color(0.10, 0.07, 0.20, 0.24), true)
		# Outer border frame
		draw_rect(Rect2(orig + Vector2(-10, -10), mat_px + Vector2(20, 20)), border_col, true)
		draw_rect(Rect2(orig + Vector2(-4, -4), mat_px + Vector2(8, 8)), mat_fill, true)

		var font := ThemeDB.fallback_font
		for y in range(gm.grid_h):
			for x in range(gm.grid_w):
				var p := Vector2i(x, y)
				var r := Rect2(orig + Vector2(x * cs, y * cs), Vector2(cs, cs))
				var ccol := cell_a if (x + y) % 2 == 0 else cell_b
				draw_rect(r.grow(-1.5), ccol, true)

				# Floor props (sunbeam / cushion)
				if gm.floors.has(p):
					_draw_prop(str(gm.floors[p]), r)
				# Obstacle props (fish_bowl / yarn_ball)
				if gm.obstacles.has(p):
					_draw_prop(str(gm.obstacles[p]), r)

				if gm.debug_overlay:
					draw_string(font, r.position + Vector2(4, 14), "%d,%d" % [x, y], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.3, 0.25, 0.45, 0.75))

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
			for dcell in danger_cells.keys():
				var dr := Rect2(orig + Vector2(dcell.x * cs, dcell.y * cs), Vector2(cs, cs)).grow(-2.0)
				draw_rect(dr, Color(1.0, 0.26, 0.34, 0.20), true)
				draw_rect(dr, Color(0.95, 0.24, 0.34, 0.72), false, 2.5)
				# Soft diagonal warning stripes
				draw_line(dr.position + Vector2(6, dr.size.y * 0.5), dr.position + Vector2(dr.size.x * 0.5, 6), Color(1.0, 0.30, 0.38, 0.45), 2.0)
				draw_line(dr.position + Vector2(dr.size.x * 0.5, dr.size.y - 6), dr.position + Vector2(dr.size.x - 6, dr.size.y * 0.5), Color(1.0, 0.30, 0.38, 0.45), 2.0)

		# Ghost Preview when dragging a piece
		if gm._is_dragging and gm._active_piece != null and gm._hover_grid_pos.x != -99:
			var gcol := Color(0.25, 0.85, 0.48, 0.45) if gm._hover_valid else Color(0.95, 0.28, 0.36, 0.45)
			for rc in gm._active_piece.get_cells():
				var cell := gm._hover_grid_pos + rc
				if cell.x >= 0 and cell.x < gm.grid_w and cell.y >= 0 and cell.y < gm.grid_h:
					var rr := Rect2(orig + Vector2(cell.x * cs, cell.y * cs), Vector2(cs, cs)).grow(-3.0)
					draw_rect(rr, gcol, true)

		# Waiting tray backdrop
		var tray_box := gm.tray_rect
		draw_rect(tray_box, Color(1.0, 1.0, 1.0, 0.24), true)
		draw_rect(tray_box, Color(border_col.r, border_col.g, border_col.b, 0.42), false, 3.0)

		# LVL 1 Tutorial callout + soft animated arrow for p_white -> sunbeam (2,1)
		if gm.is_tutorial and gm.is_playing:
			var p_white: CatPiece = null
			for c in gm.cats:
				if is_instance_valid(c) and c.cat_id == "p_white":
					p_white = c
					break
			if p_white != null and not (p_white.is_placed and p_white.is_satisfied):
				var tip_txt := "Chạm mèo trắng để xoay ngang ↻" if p_white.rotation_deg != 0 else "Kéo mèo trắng xuống ô Nắng ☀"
				var tsz := font.get_string_size(tip_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
				var pill := Rect2(Vector2(orig.x + mat_px.x * 0.5 - tsz.x * 0.5 - 12, orig.y - 44), Vector2(tsz.x + 24, 28))
				draw_rect(pill, Color(0.24, 0.17, 0.42, 0.88), true)
				draw_string(font, pill.position + Vector2(12, 19), tip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#FFE699"))
				# Soft pulsing arrow from p_white toward sunbeam cell (2,1)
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
		if gm._prop_textures.has(prop_type):
			var tex: Texture2D = gm._prop_textures[prop_type]
			draw_texture_rect(tex, r.grow(-6.0), false)
			return

		var center := r.get_center()
		var rad := r.size.x * 0.32
		match prop_type:
			"sunbeam":
				draw_rect(r.grow(-4.0), Color(1.0, 0.90, 0.45, 0.45), true)
				draw_circle(center, rad * 0.65, Color(1.0, 0.82, 0.25, 0.85))
			"cushion":
				draw_rect(r.grow(-8.0), Color("#FF9EC4"), true)
				draw_rect(r.grow(-8.0), Color("#B84A7A"), false, 2.5)
				draw_circle(center, rad * 0.22, Color("#FFE4EE"))
			"fish_bowl":
				draw_rect(r.grow(-4.0), Color(0.18, 0.14, 0.30, 0.20), true)
				draw_circle(center, rad * 1.05, Color("#7DE2FF"))
				draw_arc(center, rad * 1.05, 0, TAU, 20, Color("#246894"), 3.0)
				draw_circle(center + Vector2(-rad * 0.12, 2), rad * 0.35, Color("#FF8A47"))
			"yarn_ball":
				draw_rect(r.grow(-4.0), Color(0.18, 0.14, 0.30, 0.20), true)
				draw_circle(center, rad * 1.0, Color("#FF6B9D"))
				draw_arc(center, rad * 1.0, 0, TAU, 20, Color("#7A2346"), 3.0)
				draw_arc(center, rad * 0.6, 0.2, 2.6, 10, Color("#FFD1E2"), 2.0)
				draw_arc(center, rad * 0.6, 3.4, 5.8, 10, Color("#FFD1E2"), 2.0)
