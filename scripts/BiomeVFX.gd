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


func _ready() -> void:
	_setup_nodes()
	_on_viewport_resized()
	get_viewport().size_changed.connect(_on_viewport_resized)
	if has_node("/root/SaveManager"):
		SaveManager.settings_changed.connect(_apply_fx_toggle)
	set_biome(1)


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
	_particles.amount = 36
	_particles.lifetime = 5.5
	_particles.preprocess = 2.0
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.spread = 35.0
	add_child(_particles)


func _on_viewport_resized() -> void:
	_viewport_size = get_viewport().get_visible_rect().size
	if _ray_rect:
		_ray_rect.position = Vector2.ZERO
		_ray_rect.size = _viewport_size
	if _particles:
		_particles.position = _viewport_size * 0.5
		_particles.emission_rect_extents = _viewport_size * 0.55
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
		var rcol := Color(str(biome_data.get("ray_color", "#FFF2B240")))
		sm.set_shader_parameter("ray_color", rcol)
		sm.set_shader_parameter("intensity", 1.0 if current_map_id in [1, 2, 3] else 0.55)

	if _particles == null:
		return
	var pcol := Color(str(biome_data.get("particle_color", "#FFE082")))
	_particles.color = pcol
	_particles.scale_amount_min = 3.0
	_particles.scale_amount_max = 7.0
	_particles.gravity = Vector2(0, 0)
	_particles.initial_velocity_min = 8.0
	_particles.initial_velocity_max = 22.0
	_particles.angular_velocity_min = -25.0
	_particles.angular_velocity_max = 25.0

	match current_map_id:
		1: # Dust gold drifting gently
			_particles.amount = 34
			_particles.direction = Vector2(0.3, -1.0)
			_particles.scale_amount_min = 2.5
			_particles.scale_amount_max = 5.5
		2: # Warm bakery bokeh
			_particles.amount = 28
			_particles.direction = Vector2(0.0, -1.0)
			_particles.scale_amount_min = 6.0
			_particles.scale_amount_max = 13.0
			_particles.color = Color(pcol.r, pcol.g, pcol.b, 0.45)
		3: # Falling garden leaves
			_particles.amount = 30
			_particles.direction = Vector2(0.4, 1.0)
			_particles.gravity = Vector2(6.0, 14.0)
			_particles.scale_amount_min = 5.0
			_particles.scale_amount_max = 9.0
		4: # Neon pixel stars
			_particles.amount = 42
			_particles.direction = Vector2(0.0, -1.0)
			_particles.scale_amount_min = 3.0
			_particles.scale_amount_max = 6.0
		5: # Space twinkle stars
			_particles.amount = 48
			_particles.direction = Vector2(0.0, 0.0)
			_particles.initial_velocity_min = 2.0
			_particles.initial_velocity_max = 6.0
			_particles.scale_amount_min = 2.0
			_particles.scale_amount_max = 5.0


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


func _draw() -> void:
	var bg_inner := Color(str(biome_data.get("bg_inner", "#FFF6E9")))
	var bg_outer := Color(str(biome_data.get("bg_outer", "#D9C7FF")))
	var burst_col := Color(str(biome_data.get("sunburst_color", "#EFE5FF")))
	burst_col.a = 0.35

	# Full-screen base fill (covers desktop 16:9 cleanly)
	draw_rect(Rect2(Vector2.ZERO, _viewport_size), bg_outer, true)

	# Sunburst rays radiating from upper-center
	var center := Vector2(_viewport_size.x * 0.5, _viewport_size.y * 0.42)
	var radius := _viewport_size.length()
	var ray_count := 16
	var rot_offset := _time * 0.04 if (SaveManager.is_fx_enabled() if has_node("/root/SaveManager") else true) else 0.0
	for i in range(ray_count):
		var a0 := rot_offset + (float(i) / ray_count) * TAU
		var a1 := a0 + (TAU / (ray_count * 2.0))
		var pts := PackedVector2Array([
			center,
			center + Vector2(cos(a0), sin(a0)) * radius,
			center + Vector2(cos(a1), sin(a1)) * radius,
		])
		draw_colored_polygon(pts, burst_col)

	# Soft inner glow circle
	draw_circle(center, minf(_viewport_size.x, _viewport_size.y) * 0.52, Color(bg_inner.r, bg_inner.g, bg_inner.b, 0.55))

	var fx_on := SaveManager.is_fx_enabled() if has_node("/root/SaveManager") else true
	if fx_on:
		match current_map_id:
			2:
				# Two warm hanging ceiling lamps pulsing gently
				var pulse := 0.85 + 0.15 * sin(_time * 2.2)
				var lamp_xs := [_viewport_size.x * 0.28, _viewport_size.x * 0.72]
				for lx in lamp_xs:
					draw_line(Vector2(lx, 0), Vector2(lx, 68), Color("#6E4326"), 3.0)
					draw_circle(Vector2(lx, 74), 48.0 * pulse, Color(1.0, 0.84, 0.42, 0.22))
					draw_circle(Vector2(lx, 74), 16.0, Color("#FFF3C4"))
			4:
				# Pulsing pink/cyan neon border around mat
				var p1 := 0.55 + 0.45 * sin(_time * 3.2)
				var outer_rect := mat_rect.grow(10.0)
				draw_rect(outer_rect, Color(1.0, 0.31, 0.85, 0.32 * p1), false, 8.0)
				draw_rect(mat_rect.grow(5.0), Color(0.20, 0.96, 1.0, 0.55 * (1.1 - p1 * 0.4)), false, 3.0)
			5:
				# 4 corner station beacon lights + occasional shooting star
				var corners := [
					mat_rect.position + Vector2(-8, -8),
					mat_rect.position + Vector2(mat_rect.size.x + 8, -8),
					mat_rect.position + Vector2(-8, mat_rect.size.y + 8),
					mat_rect.position + Vector2(mat_rect.size.x + 8, mat_rect.size.y + 8),
				]
				var blink := 0.5 + 0.5 * sin(_time * 3.5)
				for idx in range(corners.size()):
					var col := Color(0.49, 0.91, 0.98, 0.35 + 0.4 * blink) if idx % 2 == 0 else Color(0.77, 0.61, 1.0, 0.35 + 0.4 * (1.0 - blink))
					draw_circle(corners[idx], 12.0, Color(col.r, col.g, col.b, col.a * 0.45))
					draw_circle(corners[idx], 4.5, col)
				if _shooting_star_active:
					var tail := _shooting_star_pos - _shooting_star_vel.normalized() * 90.0
					draw_line(_shooting_star_pos, tail, Color(1.0, 1.0, 1.0, clampf(_shooting_star_life * 1.4, 0.0, 0.95)), 3.0)
					draw_circle(_shooting_star_pos, 4.0, Color.WHITE)

	# Hard urgency soft orange-red vignette pulse
	if urgency_active:
		var pulse_u := 0.14 + 0.14 * (0.5 + 0.5 * sin(_time * 5.5))
		var vcol := Color(1.0, 0.36, 0.24, pulse_u)
		var border := 26.0
		draw_rect(Rect2(0, 0, _viewport_size.x, border), vcol, true)
		draw_rect(Rect2(0, _viewport_size.y - border, _viewport_size.x, border), vcol, true)
		draw_rect(Rect2(0, border, border, _viewport_size.y - border * 2.0), vcol, true)
		draw_rect(Rect2(_viewport_size.x - border, border, border, _viewport_size.y - border * 2.0), vcol, true)
