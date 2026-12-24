extends Node2D
class_name CatStatusBubble

const CLOUD_CENTER_NORM := Vector2(0.493, 0.411)
const CLOUD_H_PX := 115.0
const PHASE_NEED_DUR := 1.8
const PHASE_UNHAPPY_DUR := 1.0

var _bg: Sprite2D = null
var _content_node: Node2D = null
var _content_sprite: Sprite2D = null
var _badge_sprite: Sprite2D = null

var _phase: String = "NEED" # "NEED" | "UNHAPPY"
var _phase_timer: float = 0.0
var _phase_offset_applied: bool = false
var _swap_tween: Tween = null

var _need_tex: Texture2D = null
var _unhappy_tex: Texture2D = null
var _locked_need: bool = false
var force_phase_override: String = "" # "" | "NEED" | "UNHAPPY"


func _ready() -> void:
	z_index = 40
	visible = false

	_bg = Sprite2D.new()
	_bg.name = "BubbleBg"
	_bg.centered = true
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if ResourceLoader.exists("res://assets/ui/status_fx/bubble_blank.webp"):
		_bg.texture = load("res://assets/ui/status_fx/bubble_blank.webp") as Texture2D
	var bsz := _bg.texture.get_size() if _bg.texture != null else Vector2(140.0, 130.0)
	var target_w := 64.0
	var s := target_w / maxf(1.0, bsz.x)
	_bg.scale = Vector2(s, s)
	add_child(_bg)

	# Hard-anchor ContentNode at exact CLOUD_CENTER_NORM inside BubbleBg so it NEVER drifts!
	_content_node = Node2D.new()
	_content_node.name = "ContentNode"
	_content_node.position = Vector2(
		(CLOUD_CENTER_NORM.x - 0.5) * bsz.x,
		(CLOUD_CENTER_NORM.y - 0.5) * bsz.y
	)
	_bg.add_child(_content_node)

	_content_sprite = Sprite2D.new()
	_content_sprite.name = "ContentSprite"
	_content_sprite.centered = true
	_content_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_content_node.add_child(_content_sprite)

	_badge_sprite = Sprite2D.new()
	_badge_sprite.name = "BadgeSprite"
	_badge_sprite.centered = true
	_badge_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_badge_sprite.position = Vector2(bsz.x * 0.31, bsz.y * 0.17)
	_badge_sprite.visible = false
	_bg.add_child(_badge_sprite)


func set_phase_stagger(offset_sec: float) -> void:
	if _phase_offset_applied:
		return
	_phase_offset_applied = true
	var total := PHASE_NEED_DUR + PHASE_UNHAPPY_DUR
	var t := fmod(absf(offset_sec), total)
	if t < PHASE_NEED_DUR:
		_phase = "NEED"
		_phase_timer = PHASE_NEED_DUR - t
	else:
		_phase = "UNHAPPY"
		_phase_timer = total - t


func configure_state(
	should_show: bool,
	need_tex: Texture2D,
	unhappy_tex: Texture2D,
	locked_need_only: bool,
	badge_tex: Texture2D = null
) -> void:
	if not should_show:
		visible = false
		return

	var became_visible := not visible
	visible = true
	rotation = 0.0
	_need_tex = need_tex
	_unhappy_tex = unhappy_tex
	_locked_need = locked_need_only

	if _badge_sprite != null:
		if badge_tex != null and locked_need_only:
			_badge_sprite.texture = badge_tex
			var tsz := badge_tex.get_size()
			var bs := 44.0 / maxf(1.0, maxf(tsz.x, tsz.y))
			_badge_sprite.scale = Vector2(bs, bs)
			_badge_sprite.visible = true
		else:
			_badge_sprite.visible = false

	if force_phase_override != "":
		if _phase != force_phase_override or became_visible:
			_phase = force_phase_override
			_apply_phase_texture_immediate()
		return

	if _locked_need:
		if _phase != "NEED" or became_visible:
			_phase = "NEED"
			_apply_phase_texture_immediate()
		return

	if became_visible:
		if _phase_timer <= 0.0:
			_phase = "NEED"
			_phase_timer = PHASE_NEED_DUR
		_apply_phase_texture_immediate()
	elif _content_sprite != null and _content_sprite.texture == null:
		_apply_phase_texture_immediate()


func _process(delta: float) -> void:
	if not visible:
		return
	rotation = 0.0
	if force_phase_override != "":
		if _phase != force_phase_override:
			_phase = force_phase_override
			_apply_phase_texture_immediate()
		return
	if _locked_need:
		return

	# If there is no distinct need icon, stay on UNHAPPY cleanly
	if _need_tex == null:
		if _phase != "UNHAPPY":
			_phase = "UNHAPPY"
			_apply_phase_texture_immediate()
		return

	_phase_timer -= delta
	if _phase_timer <= 0.0:
		var next_phase := "UNHAPPY" if _phase == "NEED" else "NEED"
		_phase = next_phase
		_phase_timer = PHASE_NEED_DUR if _phase == "NEED" else PHASE_UNHAPPY_DUR
		_animate_phase_swap()


func _apply_phase_texture_immediate() -> void:
	if _content_sprite == null or _content_node == null:
		return
	if _swap_tween != null and _swap_tween.is_valid():
		_swap_tween.kill()
	_content_node.scale = Vector2.ONE
	_assign_current_phase_visual()


func _assign_current_phase_visual() -> void:
	if _content_sprite == null:
		return
	var use_need := (_phase == "NEED" and _need_tex != null)
	var tex := _need_tex if use_need else _unhappy_tex
	_content_sprite.texture = tex
	if tex != null:
		var tsz := tex.get_size()
		var target_h := CLOUD_H_PX * (0.56 if use_need else 0.58)
		var sc := target_h / maxf(1.0, maxf(tsz.x, tsz.y))
		_content_sprite.scale = Vector2(sc, sc)


func _animate_phase_swap() -> void:
	if _content_node == null:
		return
	if _swap_tween != null and _swap_tween.is_valid():
		_swap_tween.kill()
	_swap_tween = create_tween()
	_swap_tween.tween_property(_content_node, "scale", Vector2(0.2, 0.2), 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_swap_tween.tween_callback(_assign_current_phase_visual)
	_swap_tween.tween_property(_content_node, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
