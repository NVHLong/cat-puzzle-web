extends CanvasLayer

@export_range(24, 192, 1) var waiting_clearance := 94.0

# BackgroundController owns the map selection and time base. All artwork and
# local transforms stay in GameplayEnvironment.tscn, behind the play layer.
@onready var _wood: ShaderMaterial = $Floor.material
@onready var _shade: TextureRect = $LeafShade
@onready var _rest_angle: float = _shade.rotation
@onready var _leaves: Sprite2D = $Foreground/matcha_balcony/Leaves
@onready var _leaf_angle: float = _leaves.rotation
@onready var _lamp: Sprite2D = $Foreground/starry_room/StarGlow
@onready var _stars: Node2D = $Foreground/starry_room/Sparkles

var _room := ""
var _period := 7.0


func apply_room(id: String, room: Dictionary) -> void:
	_room = id
	$Floor.texture = load(room.floor)
	_period = float(room.l3_light.cycle_sec)
	_wood.set_shader_parameter("wood", Color(room.floor_tint))
	_wood.set_shader_parameter("light_pool", Color(room.light_pool))
	for group in $Foreground.get_children():
		group.visible = group.name == &"Shared" or String(group.name) == id
	_shade.visible = id == "matcha_balcony"


func animate_room(seconds: float) -> void:
	var phase := seconds * TAU / _period
	if _room == "matcha_balcony":
		_shade.rotation = _rest_angle + sin(phase) * 0.055
		_shade.modulate.a = 0.12 + 0.035 * sin(phase)
		_leaves.rotation = _leaf_angle + sin(phase) * 0.05
	elif _room == "starry_room":
		_lamp.modulate.a = 0.6 + 0.13 * sin(phase)
		for star in _stars.get_children():
			var i := star.get_index()
			star.modulate.a = 0.18 + 0.82 * pow(0.5 + 0.5 * sin(phase * (2.35 + i * 0.43) + i * 4.8), 3.0)
