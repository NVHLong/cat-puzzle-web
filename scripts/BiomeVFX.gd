extends Node2D
class_name BiomeVFX

const LIGHT_RAYS_SHADER := preload("res://shaders/light_rays.gdshader")

var current_map_id: int = 1
var biome_data: Dictionary = {}
var mat_rect: Rect2 = Rect2(120, 260, 480, 480)
var urgency_active: bool = false

var _time: float = 0.0
var _ray_rect: ColorRect = null
var _particles: CPUParticles2D = null
var _shooting_star_timer: float = 9.0
var _shooting_star_active: bool = false
var _shooting_star_pos: Vector2 = Vector2.ZERO
var _shooting_star_vel: Vector2 = Vector2.ZERO
var _shooting_star_life: float = 0.0
var _viewport_size: Vector2 = Vector2(720, 1280)
var _space_stars: Array[Vector4] = [] # (x_norm, y_norm, speed, size)


func _ready() -> void:
	_init_space_stars()
	_setup_nodes()
	_on_viewport_resized()
	get_viewport().size_changed.connect(_on_viewport_resized)
	if has_node("/root/SaveManager"):
		SaveManager.settings_changed.connect(_apply_fx_toggle)
	set_biome(1)


func _init_space_stars() -> void:
	_space_stars.clear()
	for i in range(42):
		var layer_speed := 1.4 if (i % 2 == 0) else 3.2
		var sz := 1.8 if (i % 2 == 0) else 3.0
		_space_stars.append(Vector4(randf(), randf(), layer_speed, sz))


func _setup_nodes() -> void:
	_ray_rect = ColorRect.new()
	_ray_rect.name = "LightRays"
	_ray_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = LIGHT_RAYS_SHADER
	_ray_rect.material = mat
	add_child(_ray_rect)

	_particles = CPUParticles2D.new()
	_particles.name = "AmbientParticles"
	_particles.amount = 22
	_particles.lifetime = 6.0
	_particles.preprocess = 2.5
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.spread = 32.0
	add_child(_particles)


func _on_viewport_resized() -> void:
	_viewport_size = get_viewport().get_visible_rect().size
	if _ray_rect:
		_ray_rect.position = Vector2.ZERO
		_ray_rect.size = _viewport_size
	if _particles:
		_particles.position = _viewport_size * 0.5
		_particles.emission_rect_extents = _viewport_size * 0.52
	queue_redraw()


func set_mat_rect(rect: Rect2) -> void:
	mat_rect = rect
	queue_redraw()


func set_urgency_active(active: bool) -> void:
	if urgency_active != active:
		urgency_active = active
		queue_redraw()


func set_biome(map_id: int) -> void:
	current_map_id = clampi(map_id, 1, 5)
	biome_data = LevelData.get_biome(current_map_id) if has_node("/root/LevelData") else {}
	_configure_particles_and_rays()
	_apply_fx_toggle()
	if has_node("/root/SoundManager"):
		SoundManager.play_bgm(str(biome_data.get("bgm_id", "")))
	queue_redraw()


func _apply_fx_toggle() -> void:
	var enabled := SaveManager.is_fx_enabled() if has_node("/root/SaveManager") else true
	if _ray_rect:
		_ray_rect.visible = enabled
	if _particles:
		_particles.visible = enabled
		_particles.emitting = enabled
	queue_redraw()


func _configure_particles_and_rays() -> void:
	if _ray_rect and _ray_rect.material is ShaderMaterial:
		var sm := _ray_rect.material as ShaderMaterial
		var rcol := Color(str(biome_data.get("ray_color", "#FFF2B230")))
		sm.set_shader_parameter("ray_color", rcol)
		sm.set_shader_parameter("intensity", 0.58 if current_map_id in [1, 3] else 0.36)

	if _particles == null:
		return
	var pcol := Color(str(biome_data.get("particle_color", "#FFE082")))
	_particles.color = pcol
	_particles.gravity = Vector2.ZERO
	_particles.initial_velocity_min = 6.0
	_particles.initial_velocity_max = 18.0
	_particles.angular_velocity_min = -20.0
	_particles.angular_velocity_max = 20.0

	match current_map_id:
		1: # Living Room: gentle golden sun dust
			_particles.amount = 22
			_particles.direction = Vector2(0.25, -1.0)
			_particles.scale_amount_min = 2.5
			_particles.scale_amount_max = 5.0
			_particles.color = Color(1.0, 0.88, 0.48, 0.65)
		2: # Bakery: warm honey-butter bokeh
			_particles.amount = 20
			_particles.direction = Vector2(0.0, -1.0)
			_particles.scale_amount_min = 5.0
			_particles.scale_amount_max = 11.0
			_particles.color = Color(1.0, 0.84, 0.45, 0.42)
		3: # Garden: slow pollen & small leaves
			_particles.amount = 22
			_particles.direction = Vector2(0.35, 1.0)
			_particles.gravity = Vector2(5.0, 11.0)
			_particles.scale_amount_min = 4.0
			_particles.scale_amount_max = 7.5
			_particles.color = Color(0.55, 0.88, 0.62, 0.65)
		4: # Neon Arcade: floating cyan/pink neon bokeh
			_particles.amount = 24
			_particles.direction = Vector2(0.0, -1.0)
			_particles.scale_amount_min = 3.5
			_particles.scale_amount_max = 7.0
			_particles.color = Color(0.30, 0.96, 1.0, 0.55)
		5: # Space Station: cosmic dust motes
			_particles.amount = 24
			_particles.direction = Vector2(0.0, 0.0)
			_particles.initial_velocity_min = 2.0
			_particles.initial_velocity_max = 6.0
			_particles.scale_amount_min = 2.0
			_particles.scale_amount_max = 4.5
			_particles.color = Color(0.88, 0.96, 1.0, 0.65)


func _process(delta: float) -> void:
	_time += delta
	var fx_on := SaveManager.is_fx_enabled() if has_node("/root/SaveManager") else true

	if current_map_id == 5 and fx_on:
		if not _shooting_star_active:
			_shooting_star_timer -= delta
			if _shooting_star_timer <= 0.0:
				_shooting_star_active = true
				_shooting_star_life = 0.75
				_shooting_star_pos = Vector2(randf_range(0.15, 0.85) * _viewport_size.x, randf_range(40.0, 220.0))
				_shooting_star_vel = Vector2(-560.0, 260.0)
				_shooting_star_timer = randf_range(8.0, 15.0)
		else:
			_shooting_star_pos += _shooting_star_vel * delta
			_shooting_star_life -= delta
			if _shooting_star_life <= 0.0:
				_shooting_star_active = false

	if urgency_active or current_map_id in [2, 4, 5]:
		queue_redraw()


func _draw_vertical_gradient(top_col: Color, mid_col: Color, bot_col: Color) -> void:
	var w := _viewport_size.x
	var h := _viewport_size.y
	var bands := 14
	for i in range(bands):
		var t0 := float(i) / float(bands)
		var t1 := float(i + 1) / float(bands)
		var tm := (t0 + t1) * 0.5
		var col := top_col.lerp(mid_col, tm * 2.0) if tm < 0.5 else mid_col.lerp(bot_col, (tm - 0.5) * 2.0)
		draw_rect(Rect2(0, t0 * h, w, (t1 - t0) * h + 1.0), col, true)


func _draw_soft_vignette(tint: Color, strength: float) -> void:
	var w := _viewport_size.x
	var h := _viewport_size.y
	var edge := minf(w, h) * 0.10
	for step in range(3):
		var k := float(3 - step) / 3.0
		var a := strength * k * 0.35
		var col := Color(tint.r, tint.g, tint.b, a)
		var d := edge * (float(step + 1) / 3.0)
		draw_rect(Rect2(0, 0, w, d), col, true)
		draw_rect(Rect2(0, h - d, w, d), col, true)
		draw_rect(Rect2(0, d, d * 0.65, h - d * 2.0), col, true)
		draw_rect(Rect2(w - d * 0.65, d, d * 0.65, h - d * 2.0), col, true)


func _draw() -> void:
	var w := _viewport_size.x
	var h := _viewport_size.y
	var fx_on := SaveManager.is_fx_enabled() if has_node("/root/SaveManager") else true

	# --- FAR LAYER: Rich 3-band depth gradient + horizon + stylized biome silhouettes ---
	match current_map_id:
		1: # Living Room: warm peach-cream wall, diagonal window silhouette, wooden wainscoting
			_draw_vertical_gradient(Color("#FFF1DF"), Color("#F9DFC7"), Color("#E6C0A2"))
			# Subtle diagonal window-frame sunlight silhouette on upper-left wall
			var win_col := Color(1.0, 0.98, 0.90, 0.42)
			var win_poly := PackedVector2Array([
				Vector2(w * 0.04, h * 0.06),
				Vector2(w * 0.42, h * 0.02),
				Vector2(w * 0.56, h * 0.44),
				Vector2(w * 0.14, h * 0.48),
			])
			draw_colored_polygon(win_poly, win_col)
			# Crossbar of window silhouette
			draw_line(Vector2(w * 0.23, h * 0.04), Vector2(w * 0.35, h * 0.46), Color("#F6D6BC"), 8.0)
			draw_line(Vector2(w * 0.09, h * 0.26), Vector2(w * 0.49, h * 0.23), Color("#F6D6BC"), 8.0)
			# Wooden wainscoting & floor horizon
			var floor_y := h * 0.68
			draw_rect(Rect2(0, floor_y, w, h - floor_y), Color("#DFB48E"), true)
			draw_rect(Rect2(0, floor_y - 14, w, 14), Color("#FFF6EC"), true)
			draw_rect(Rect2(0, floor_y - 16, w, 3), Color("#C99972"), true)
			# Soft floorboard lines
			for bx in range(1, 7):
				var lx := w * float(bx) / 7.0
				draw_line(Vector2(lx, floor_y), Vector2(lx + (lx - w * 0.5) * 0.35, h), Color(0.75, 0.54, 0.38, 0.22), 2.0)
			_draw_soft_vignette(Color("#8A5B40"), 0.28)

		2: # Bakery: pastel pink-cream vertical stripes + scalloped awning trim + warm hanging lamps
			_draw_vertical_gradient(Color("#FFF2EC"), Color("#FCE1D5"), Color("#EBC1A6"))
			# Vertical pastel stripes
			var stripe_w := 44.0
			var x_pos := 0.0
			var idx_s := 0
			while x_pos < w:
				if idx_s % 2 == 0:
					draw_rect(Rect2(x_pos, 0, stripe_w, h * 0.72), Color(1.0, 0.85, 0.88, 0.32), true)
				x_pos += stripe_w
				idx_s += 1
			# Countertop wooden horizon
			var cnt_y := h * 0.70
			draw_rect(Rect2(0, cnt_y, w, h - cnt_y), Color("#D8A176"), true)
			draw_rect(Rect2(0, cnt_y - 10, w, 10), Color("#FFF5E8"), true)
			# Scalloped pastel bakery awning along top
			var sc_r := 32.0
			var sx := sc_r
			var si := 0
			while sx < w + sc_r:
				var scol := Color("#FF9EBB") if (si % 2 == 0) else Color("#FFF8EE")
				draw_circle(Vector2(sx, 22), sc_r, scol)
				draw_rect(Rect2(sx - sc_r, 0, sc_r * 2.0, 22), scol, true)
				sx += sc_r * 1.9
				si += 1
			if fx_on:
				var pulse := 0.88 + 0.12 * sin(_time * 2.2)
				for lx in [w * 0.24, w * 0.76]:
					draw_line(Vector2(lx, 36), Vector2(lx, 84), Color("#7D4B2C"), 3.0)
					draw_circle(Vector2(lx, 90), 46.0 * pulse, Color(1.0, 0.84, 0.42, 0.22))
					draw_circle(Vector2(lx, 90), 14.0, Color("#FFF4C9"))
			_draw_soft_vignette(Color("#8C4D34"), 0.26)

		3: # Garden: mint morning sky + soft rounded foliage silhouettes in upper corners + grass horizon
			_draw_vertical_gradient(Color("#E9FFF2"), Color("#C9F3DC"), Color("#9EDBB8"))
			# Soft sunlit hills / grass horizon
			var hill_y := h * 0.72
			draw_circle(Vector2(w * 0.20, hill_y + 160), 260.0, Color("#88CFA6"))
			draw_circle(Vector2(w * 0.82, hill_y + 170), 280.0, Color("#7EC79D"))
			draw_rect(Rect2(0, hill_y + 30, w, h - hill_y), Color("#7EC79D"), true)
			# Soft rounded foliage clusters framing upper-left & upper-right corners
			var leaf_c1 := Color(0.32, 0.68, 0.48, 0.26)
			var leaf_c2 := Color(0.42, 0.78, 0.56, 0.22)
			for pt in [Vector2(18, 22), Vector2(88, 12), Vector2(40, 82), Vector2(w - 22, 24), Vector2(w - 92, 16), Vector2(w - 42, 86)]:
				draw_circle(pt, 56.0, leaf_c1)
				draw_circle(pt + Vector2(18, 14), 38.0, leaf_c2)
			_draw_soft_vignette(Color("#2D6B4A"), 0.25)

		4: # Neon Arcade: deep indigo #1E1A3D + subtle cyan/magenta perspective grid on floor + neon mat glow
			_draw_vertical_gradient(Color("#1E1A3D"), Color("#181434"), Color("#110D28"))
			# Subtle cyan/magenta perspective grid along lower 36%
			var horiz_y := h * 0.66
			draw_line(Vector2(0, horiz_y), Vector2(w, horiz_y), Color(1.0, 0.31, 0.85, 0.35), 2.0)
			for row in range(1, 7):
				var frac := pow(float(row) / 6.0, 1.5)
				var gy := horiz_y + frac * (h - horiz_y)
				draw_line(Vector2(0, gy), Vector2(w, gy), Color(0.20, 0.96, 1.0, 0.16 + frac * 0.14), 1.5)
			var vp_x := w * 0.5
			for col in range(-5, 6):
				var top_x := vp_x + float(col) * (w * 0.08)
				var bot_x := vp_x + float(col) * (w * 0.26)
				draw_line(Vector2(top_x, horiz_y), Vector2(bot_x, h), Color(1.0, 0.31, 0.85, 0.18), 1.5)
			if fx_on:
				var p1 := 0.55 + 0.45 * sin(_time * 3.0)
				draw_rect(mat_rect.grow(14.0), Color(1.0, 0.31, 0.85, 0.24 * p1), false, 8.0)
				draw_rect(mat_rect.grow(8.0), Color(0.20, 0.96, 1.0, 0.42 * (1.1 - p1 * 0.3)), false, 3.0)
			_draw_soft_vignette(Color("#080514"), 0.45)

		5: # Space Station: cosmic deep indigo + soft circular porthole window + 2-speed twinkling stars
			_draw_vertical_gradient(Color("#171C44"), Color("#101433"), Color("#080A1E"))
			# Large soft circular porthole window silhouette behind center
			var p_center := Vector2(w * 0.5, h * 0.36)
			var p_rad := minf(w, h) * 0.38
			draw_circle(p_center, p_rad, Color(0.18, 0.24, 0.52, 0.35))
			draw_arc(p_center, p_rad, 0, TAU, 48, Color(0.49, 0.91, 0.98, 0.22), 6.0)
			draw_arc(p_center, p_rad + 14.0, 0, TAU, 48, Color(0.77, 0.61, 1.0, 0.14), 3.0)
			# Two-speed twinkling starfield
			for st in _space_stars:
				var sx := st.x * w
				var sy := st.y * h
				var tw := 0.35 + 0.65 * (0.5 + 0.5 * sin(_time * st.z + sx * 0.05))
				draw_circle(Vector2(sx, sy), st.w, Color(0.92, 0.97, 1.0, tw * 0.78))
			if fx_on and _shooting_star_active:
				var tail := _shooting_star_pos - _shooting_star_vel.normalized() * 90.0
				draw_line(_shooting_star_pos, tail, Color(1.0, 1.0, 1.0, clampf(_shooting_star_life * 1.4, 0.0, 0.95)), 3.0)
				draw_circle(_shooting_star_pos, 4.0, Color.WHITE)
			_draw_soft_vignette(Color("#040614"), 0.50)

	# Hard urgency soft orange-red vignette pulse
	if urgency_active:
		var pulse_u := 0.14 + 0.14 * (0.5 + 0.5 * sin(_time * 5.5))
		var vcol := Color(1.0, 0.36, 0.24, pulse_u)
		var border := 24.0
		draw_rect(Rect2(0, 0, w, border), vcol, true)
		draw_rect(Rect2(0, h - border, w, border), vcol, true)
		draw_rect(Rect2(0, border, border, h - border * 2.0), vcol, true)
		draw_rect(Rect2(w - border, border, border, h - border * 2.0), vcol, true)
