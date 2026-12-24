extends Node2D
class_name AnimatedSheetSprite

var sprite: Sprite2D = null
var _atlas: AtlasTexture = null
var _sheet_tex: Texture2D = null
var _frame_w: int = 128
var _frame_h: int = 128
var _cols: int = 4
var _frame_count: int = 1
var _fps: float = 10.0
var _frame: int = 0
var _accum: float = 0.0
var _base_scale: float = 1.0
var _foot_pivot_norm: Vector2 = Vector2(0.5, 0.94)

var _bounce_enabled: bool = false
var _bounce_amp: float = 0.045
var _bounce_speed: float = 4.2
var _bounce_phase: float = 0.0
var _time: float = 0.0


func setup(sheet_path: String, meta_path: String, target_h: float, phase_offset: float = 0.0) -> void:
	_bounce_phase = phase_offset
	if FileAccess.file_exists(meta_path):
		var f := FileAccess.open(meta_path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				_frame_w = maxi(1, int(parsed.get("frame_w", 128)))
				_frame_h = maxi(1, int(parsed.get("frame_h", 128)))
				_cols = maxi(1, int(parsed.get("cols", 4)))
				_frame_count = maxi(1, int(parsed.get("frame_count", 1)))
				_fps = maxf(1.0, float(parsed.get("fps", 10.0)))
				var fp: Array = parsed.get("foot_pivot_norm", [0.5, 0.94])
				if fp.size() >= 2:
					_foot_pivot_norm = Vector2(float(fp[0]), float(fp[1]))

	if ResourceLoader.exists(sheet_path):
		_sheet_tex = load(sheet_path) as Texture2D

	_atlas = AtlasTexture.new()
	_atlas.atlas = _sheet_tex

	sprite = Sprite2D.new()
	sprite.texture = _atlas
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.centered = false
	_base_scale = target_h / maxf(1.0, float(_frame_h))
	sprite.position = Vector2(-float(_frame_w) * _foot_pivot_norm.x, -float(_frame_h) * _foot_pivot_norm.y)
	add_child(sprite)

	scale = Vector2(_base_scale, _base_scale)
	_frame = int(floorf(absf(phase_offset) * 3.0)) % _frame_count
	_apply_frame()


func set_target_height(target_h: float) -> void:
	_base_scale = target_h / maxf(1.0, float(_frame_h))
	if not _bounce_enabled:
		scale = Vector2(_base_scale, _base_scale)


func enable_foot_bounce(amp: float = 0.045, speed: float = 4.2, phase: float = 0.0) -> void:
	_bounce_enabled = true
	_bounce_amp = amp
	_bounce_speed = speed
	_bounce_phase = phase


func set_frame_manual(idx: int) -> void:
	_frame = clampi(idx, 0, maxi(0, _frame_count - 1))
	_apply_frame()


func _apply_frame() -> void:
	if _atlas == null or _sheet_tex == null:
		return
	var col := _frame % _cols
	var row := int(floorf(float(_frame) / float(_cols)))
	_atlas.region = Rect2(col * _frame_w, row * _frame_h, _frame_w, _frame_h)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	if _frame_count > 1:
		_accum += delta * _fps
		if _accum >= 1.0:
			var steps := int(floorf(_accum))
			_accum -= float(steps)
			_frame = (_frame + steps) % _frame_count
			_apply_frame()
	if _bounce_enabled:
		var sy := 1.0 + sin(_time * _bounce_speed + _bounce_phase) * _bounce_amp
		var sx := 1.0 / sqrt(maxf(0.5, sy))
		scale = Vector2(_base_scale * sx, _base_scale * sy)
