extends Node

@onready var backdrop_layer: Node2D = $BackdropLayer
@onready var mat_surface_layer: Node2D = $MatSurfaceLayer
@onready var play_layer: Node2D = $PlayLayer
@onready var ambient_vfx_overlay: CanvasLayer = $AmbientVFXOverlay
@onready var hud_and_popups: CanvasLayer = $HUDAndPopups

var biome_vfx: BiomeVFX = null
var bg_controller: BackgroundController = null
var game_manager: GameManager = null
var screen_router: ScreenRouter = null
var dev_inspector: DevInspector = null
var victory_particles: CPUParticles2D = null


func _ready() -> void:
	# 1. BackdropLayer -> BackgroundController (4-layer 2.5D art) + BiomeVFX (urgency vignette only)
	bg_controller = BackgroundController.new()
	bg_controller.name = "BackgroundController"
	backdrop_layer.add_child(bg_controller)

	biome_vfx = BiomeVFX.new()
	biome_vfx.name = "BiomeVFX"
	biome_vfx.visible = false
	backdrop_layer.add_child(biome_vfx)

	# 2. PlayLayer -> GameManager
	game_manager = GameManager.new()
	game_manager.name = "GameManager"
	play_layer.add_child(game_manager)
	game_manager.attach_layers(mat_surface_layer, play_layer, biome_vfx, bg_controller)

	# 3. AmbientVFXOverlay -> Victory Celebration Particles (non-blocking)
	victory_particles = CPUParticles2D.new()
	victory_particles.name = "VictoryParticles"
	victory_particles.one_shot = true
	victory_particles.emitting = false
	victory_particles.amount = 42
	victory_particles.lifetime = 1.6
	victory_particles.explosiveness = 0.85
	victory_particles.spread = 180.0
	victory_particles.initial_velocity_min = 140.0
	victory_particles.initial_velocity_max = 320.0
	victory_particles.gravity = Vector2(0, 320)
	victory_particles.scale_amount_min = 5.0
	victory_particles.scale_amount_max = 11.0
	victory_particles.color = Color("#FFD166")
	ambient_vfx_overlay.add_child(victory_particles)

	# 4. HUDAndPopups -> ScreenRouter + DevInspector
	screen_router = preload("res://scenes/ScreenRouter.tscn").instantiate() as ScreenRouter
	screen_router.name = "ScreenRouter"
	screen_router.victory_particles = victory_particles
	screen_router.bg_controller = bg_controller
	hud_and_popups.add_child(screen_router)

	dev_inspector = DevInspector.new()
	dev_inspector.name = "DevInspector"
	hud_and_popups.add_child(dev_inspector)
	screen_router.dev_inspector = dev_inspector

	_wire_signals()


func _wire_signals() -> void:
	screen_router.play_level_requested.connect(_start_level)
	screen_router.restart_level_requested.connect(func() -> void:
		_start_level(game_manager.current_level_id)
	)
	screen_router.return_to_map_requested.connect(func() -> void:
		game_manager.abandon_level()
		screen_router.show_home()
	)
	screen_router.revive_hard_requested.connect(func() -> void:
		game_manager.revive_hard_level()
	)
	screen_router.booster_hint_requested.connect(func() -> void:
		game_manager.use_booster_hint()
	)
	screen_router.booster_wand_requested.connect(func() -> void:
		game_manager.use_booster_wand()
	)
	screen_router.booster_catnip_requested.connect(func() -> void:
		game_manager.toggle_booster_catnip()
	)

	game_manager.hud_updated.connect(screen_router.update_gameplay_hud)
	game_manager.hint_nudge_requested.connect(screen_router.nudge_hint_booster)
	game_manager.level_won.connect(screen_router.show_victory)
	game_manager.level_failed.connect(screen_router.show_fail)

	dev_inspector.jump_to_level.connect(_start_level)
	dev_inspector.auto_solve_requested.connect(game_manager.auto_solve)
	dev_inspector.debug_overlay_toggled.connect(game_manager.set_debug_overlay)
	dev_inspector.banner_reserve_toggled.connect(screen_router.set_banner_reserve_visible)


func _start_level(level_id: int) -> void:
	screen_router.show_gameplay(level_id)
	game_manager.start_level(level_id)
