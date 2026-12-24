extends Control

# The existing Gacha page keeps its own layout until its dedicated UI batch.
signal currency_updated

@onready var _overlay_host: Control = $"../Overlays"
var _time := 0.0
const HUB_DIR := "res://assets/ui/hub/"
const SHELF_DIR := "res://assets/ui/shelf/"
const PROP_DIR := "res://assets/backgrounds/corner_props/"
const SILHOUETTE_SHADOW_SHADER := preload("res://shaders/cat_silhouette_shadow.gdshader")

var _gacha_plaque_sh: TextureRect = null
var _gacha_plaque: TextureRect = null
var _gacha_plaque_lbl: Label = null
var _gacha_rug_sh: TextureRect = null
var _gacha_rug: TextureRect = null
var _gacha_props: Dictionary = {}
var _gacha_machine_root: Node2D = null
var _gacha_machine_body: Node2D = null
var _gacha_knob: Sprite2D = null
var _gacha_capsules_root: Node2D = null
var _gacha_capsule_nodes: Array[Dictionary] = []
var _gacha_result_cap: Sprite2D = null
var _gacha_calico: AnimatedSheetSprite = null
var _gacha_cream: AnimatedSheetSprite = null
var _gacha_info_btn: TextureButton = null
var _gacha_pity_fill: ColorRect = null
var _gacha_pity_lbl: Label = null
var _gacha_pity_crown: TextureRect = null
var _gacha_pull1_btn: Button = null
var _gacha_pull5_btn: Button = null
var _gacha_pulling: bool = false
var is_spinning: bool = false
var _spin_phase: int = 0
var _spin_tween: Tween = null
var _pending_spin_item: Dictionary = {}
var _pending_spin_count: int = 1
var _spin_skip_layer: Control = null
var _reveal_particles: CPUParticles2D = null
var _reveal_dup_lbl: Label = null
var _reveal_fly_cap: Sprite2D = null

# Overlay: GACHA REVEAL
var _reveal_overlay: Control = null
var _reveal_burst: Sprite2D = null
var _reveal_card: TextureRect = null
var _reveal_cat_img: TextureRect = null
var _reveal_badge: TextureRect = null
var _reveal_ribbon_new: TextureRect = null
var _reveal_new_lbl: Label = null
var _reveal_cap_bot: TextureRect = null
var _reveal_cap_top: TextureRect = null
var _reveal_banner: TextureRect = null
var _reveal_name_lbl: Label = null
var _reveal_fx_root: Node2D = null
var _reveal_ok_btn: Button = null
var _reveal_again_btn: Button = null
var _reveal_ticket_badge_lbl: Label = null
var _reveal_fx_items: Array[Dictionary] = []

const GACHA_POOL := [
	{"name": "COZY BERET", "rarity": "SR", "cat": "home_cream", "is_new": true},
	{"name": "SUNNY CALICO", "rarity": "R", "cat": "home_calico", "is_new": true},
	{"name": "STARRY BLANKET", "rarity": "SR", "cat": "home_black", "is_new": true},
	{"name": "ROYAL GREY", "rarity": "SSR", "cat": "home_grey", "is_new": true},
	{"name": "HONEY ORANGE", "rarity": "R", "cat": "home_orange", "is_new": false},
]


func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _make_shadow_mat(alpha: float = 0.26) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SILHOUETTE_SHADOW_SHADER
	m.set_shader_parameter("frame_uv_rect", Vector4(0.0, 0.0, 1.0, 1.0))
	m.set_shader_parameter("feather_px", 2.6)
	m.set_shader_parameter("shadow_color", Color("#5A426E"))
	m.set_shader_parameter("shadow_alpha", alpha)
	return m


func _make_oval_shadow_tex() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.48), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 64
	gt.height = 64
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	return gt


func _ready() -> void:
	_build_gacha_page()
	_build_gacha_reveal_overlay()
	get_viewport().size_changed.connect(_relayout)
	_relayout()


func refresh_currencies() -> void:
	_reveal_ticket_badge_lbl.text = str(SaveManager.get_tickets())
	var pity := SaveManager.get_pity()
	_gacha_pity_lbl.text = "PITY %d/40" % pity
	_gacha_pity_fill.size.x = maxf(18.0, 352.0 * (float(pity) / 40.0))


func _build_gacha_page() -> void:
	var ptex := _tex(HUB_DIR + "icons/plaque_small.webp")
	_gacha_plaque_sh = TextureRect.new()
	_gacha_plaque_sh.texture = ptex
	_gacha_plaque_sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gacha_plaque_sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_gacha_plaque_sh.material = _make_shadow_mat(0.26)
	_gacha_plaque_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gacha_plaque_sh)

	_gacha_plaque = TextureRect.new()
	_gacha_plaque.texture = ptex
	_gacha_plaque.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gacha_plaque.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_gacha_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gacha_plaque)

	_gacha_plaque_lbl = Label.new()
	_gacha_plaque_lbl.text = "GACHA"
	_gacha_plaque_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gacha_plaque_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gacha_plaque_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gacha_plaque_lbl.add_theme_font_size_override("font_size", 32)
	_gacha_plaque_lbl.add_theme_color_override("font_color", Color("#5C3D34"))
	_gacha_plaque_lbl.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_gacha_plaque_lbl.add_theme_constant_override("outline_size", 4)
	_gacha_plaque.add_child(_gacha_plaque_lbl)

	# Plush oval lavender rug + outer props
	var rtex := _tex(HUB_DIR + "home/rug_oval_lavender.webp")
	_gacha_rug_sh = TextureRect.new()
	_gacha_rug_sh.texture = rtex
	_gacha_rug_sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gacha_rug_sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_gacha_rug_sh.material = _make_shadow_mat(0.20)
	_gacha_rug_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gacha_rug_sh)

	_gacha_rug = TextureRect.new()
	_gacha_rug.texture = rtex
	_gacha_rug.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gacha_rug.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_gacha_rug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gacha_rug)

	for pair in [
		["pot", SHELF_DIR + "decor_sprout_pot.webp"],
		["moon", PROP_DIR + "prop_moon_pillow.webp"],
		["slippers", PROP_DIR + "prop_pink_slippers.webp"],
	]:
		var sh := TextureRect.new()
		sh.texture = _tex(pair[1])
		sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sh.material = _make_shadow_mat(0.18)
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(sh)
		var sp := TextureRect.new()
		sp.texture = _tex(pair[1])
		sp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(sp)
		_gacha_props[pair[0]] = {"sprite": sp, "shadow": sh}

	# Modular Gacha Machine + 2 Animated Cats hugging sides with foot-anchored scale_y bounce!
	_gacha_machine_root = Node2D.new()
	_gacha_machine_root.name = "GachaMachineRoot"
	add_child(_gacha_machine_root)

	# 2 Gacha Cats hugging outer curves of machine (faces & paws fully visible!)
	var oval_sh := _make_oval_shadow_tex()
	var sh_l := Sprite2D.new()
	sh_l.texture = oval_sh
	sh_l.modulate = Color("#5A426E", 0.24)
	sh_l.position = Vector2(-176, 180)
	sh_l.scale = Vector2(2.0, 0.45)
	_gacha_machine_root.add_child(sh_l)

	_gacha_calico = AnimatedSheetSprite.new()
	_gacha_calico.name = "GachaCatCalico"
	_gacha_calico.setup(
		HUB_DIR + "gacha/cats/gacha_calico_sheet.webp",
		HUB_DIR + "gacha/cats/gacha_calico_meta.json",
		186.0,
		0.0
	)
	_gacha_calico.position = Vector2(-170, 178)
	_gacha_calico.enable_foot_bounce(0.055, 4.6, 0.0)
	_gacha_machine_root.add_child(_gacha_calico)

	var sh_r := Sprite2D.new()
	sh_r.texture = oval_sh
	sh_r.modulate = Color("#5A426E", 0.24)
	sh_r.position = Vector2(174, 168)
	sh_r.scale = Vector2(1.9, 0.42)
	_gacha_machine_root.add_child(sh_r)

	_gacha_cream = AnimatedSheetSprite.new()
	_gacha_cream.name = "GachaCatCream"
	_gacha_cream.setup(
		HUB_DIR + "gacha/cats/gacha_cream_sheet.webp",
		HUB_DIR + "gacha/cats/gacha_cream_meta.json",
		172.0,
		1.6
	)
	_gacha_cream.position = Vector2(166, 166)
	_gacha_cream.enable_foot_bounce(0.048, 3.9, 1.55)
	_gacha_machine_root.add_child(_gacha_cream)

	# Machine Body wrapper (squash/wobble cleanly while keeping the 2 cats grounded on the rug!)
	_gacha_machine_body = Node2D.new()
	_gacha_machine_body.name = "MachineBody"
	_gacha_machine_root.add_child(_gacha_machine_body)

	# Machine Base + Door + Knob
	var base_sp := Sprite2D.new()
	base_sp.texture = _tex(HUB_DIR + "gacha/gacha_base.webp")
	base_sp.position = Vector2(0, 102)
	base_sp.scale = Vector2(0.76, 0.76)
	_gacha_machine_body.add_child(base_sp)

	var door_sp := Sprite2D.new()
	door_sp.texture = _tex(HUB_DIR + "gacha/gacha_door.webp")
	door_sp.position = Vector2(0, 146)
	door_sp.scale = Vector2(0.36, 0.36)
	_gacha_machine_body.add_child(door_sp)

	_gacha_knob = Sprite2D.new()
	_gacha_knob.name = "KnobSprite"
	_gacha_knob.texture = _tex(HUB_DIR + "gacha/gacha_knob.webp")
	_gacha_knob.position = Vector2(0, 74)
	_gacha_knob.scale = Vector2(0.42, 0.42)
	_gacha_machine_body.add_child(_gacha_knob)

	# Soft Glass Dome Backing Circle
	var dome_bg := _CircleDrawer.new()
	dome_bg.radius = 114.0
	dome_bg.fill_col = Color("#E8F2F8", 0.56)
	dome_bg.border_col = Color("#B8A4B4", 0.60)
	dome_bg.position = Vector2(0, -56)
	_gacha_machine_body.add_child(dome_bg)

	# Cluster of 10 Pastel Cat-Ear Capsules inside dome (bouncing independently!)
	_gacha_capsules_root = Node2D.new()
	_gacha_capsules_root.position = Vector2(0, -56)
	_gacha_machine_body.add_child(_gacha_capsules_root)
	_gacha_capsule_nodes.clear()
	var cap_defs := [
		["cap_gold", Vector2(-46, -42), -14.0],
		["cap_mint", Vector2(2, -46), 12.0],
		["cap_purple", Vector2(52, -36), 18.0],
		["cap_pink", Vector2(-72, 2), -20.0],
		["cap_blue", Vector2(70, 8), 16.0],
		["cap_purple", Vector2(-28, 8), -8.0],
		["cap_pink", Vector2(26, 12), 10.0],
		["cap_mint", Vector2(4, 52), -6.0],
		["cap_gold", Vector2(-50, 48), -12.0],
		["cap_pink", Vector2(52, 48), 15.0],
	]
	for cd in cap_defs:
		var csp := Sprite2D.new()
		csp.texture = _tex(HUB_DIR + "gacha/%s.webp" % cd[0])
		csp.position = cd[1]
		csp.rotation_degrees = cd[2]
		csp.scale = Vector2(0.47, 0.47)
		_gacha_capsules_root.add_child(csp)
		_gacha_capsule_nodes.append({"node": csp, "base_pos": cd[1], "base_rot": float(cd[2])})

	# Glass Sphere Reflection (blend_add) over capsules
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var refl := Sprite2D.new()
	refl.texture = _tex(HUB_DIR + "gacha/glass_reflection.webp")
	refl.material = add_mat
	refl.modulate = Color(1, 1, 1, 0.85)
	refl.position = Vector2(0, -56)
	refl.scale = Vector2(0.55, 0.55)
	_gacha_machine_body.add_child(refl)

	# Top collar ring + Cat-ear lid
	var ring_top := Sprite2D.new()
	ring_top.texture = _tex(HUB_DIR + "gacha/gacha_ring_bot.webp")
	ring_top.position = Vector2(0, -148)
	ring_top.scale = Vector2(0.68, 0.62)
	_gacha_machine_body.add_child(ring_top)

	var lid_sp := Sprite2D.new()
	lid_sp.texture = _tex(HUB_DIR + "gacha/gacha_lid.webp")
	lid_sp.position = Vector2(0, -176)
	lid_sp.scale = Vector2(0.60, 0.60)
	_gacha_machine_body.add_child(lid_sp)

	# Dropped ResultCapsule emerging from chute door
	_gacha_result_cap = Sprite2D.new()
	_gacha_result_cap.name = "ResultCapsule"
	_gacha_result_cap.texture = _tex(HUB_DIR + "gacha/cap_purple.webp")
	_gacha_result_cap.position = Vector2(0, 128)
	_gacha_result_cap.scale = Vector2(0.56, 0.56)
	_gacha_result_cap.visible = false
	_gacha_machine_body.add_child(_gacha_result_cap)

	# Info icon button
	_gacha_info_btn = TextureButton.new()
	_gacha_info_btn.texture_normal = _tex(HUB_DIR + "icons/btn_info.webp")
	_gacha_info_btn.ignore_texture_size = true
	_gacha_info_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_gacha_info_btn)

	# PITY progress bar + crown
	var pity_bg := PanelContainer.new()
	pity_bg.name = "PityBar"
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#FFF4E4")
	psb.border_color = Color("#B58E7A")
	psb.set_border_width_all(2)
	psb.border_width_bottom = 4
	psb.set_corner_radius_all(18)
	psb.set_content_margin_all(4)
	pity_bg.add_theme_stylebox_override("panel", psb)
	add_child(pity_bg)

	var pity_holder := Control.new()
	pity_holder.custom_minimum_size = Vector2(360, 26)
	pity_bg.add_child(pity_holder)

	_gacha_pity_fill = ColorRect.new()
	_gacha_pity_fill.color = Color("#B99CEB")
	_gacha_pity_fill.position = Vector2(2, 2)
	_gacha_pity_fill.size = Vector2(120, 22)
	pity_holder.add_child(_gacha_pity_fill)

	_gacha_pity_lbl = Label.new()
	_gacha_pity_lbl.text = "PITY 12/40"
	_gacha_pity_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gacha_pity_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gacha_pity_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gacha_pity_lbl.add_theme_font_size_override("font_size", 16)
	_gacha_pity_lbl.add_theme_color_override("font_color", Color("#5C4068"))
	pity_holder.add_child(_gacha_pity_lbl)

	_gacha_pity_crown = TextureRect.new()
	_gacha_pity_crown.texture = _tex(HUB_DIR + "icons/icon_crown.webp")
	_gacha_pity_crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gacha_pity_crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_gacha_pity_crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gacha_pity_crown)

	# 2 PULL buttons (x1 ticket icon, x5 fish icon — matching Mockup 2!)
	_gacha_pull1_btn = Button.new()
	_gacha_pull1_btn.text = ""
	CozyUITheme.apply_25d_button(_gacha_pull1_btn, "secondary", 56.0)
	_gacha_pull1_btn.pressed.connect(func() -> void: _perform_gacha_pull(1))
	add_child(_gacha_pull1_btn)
	_populate_pull_btn(_gacha_pull1_btn, "x1", HUB_DIR + "icons/icon_ticket.webp", "1")

	_gacha_pull5_btn = Button.new()
	_gacha_pull5_btn.text = ""
	CozyUITheme.apply_25d_button(_gacha_pull5_btn, "gold", 56.0)
	_gacha_pull5_btn.pressed.connect(func() -> void: _perform_gacha_pull(5))
	add_child(_gacha_pull5_btn)
	_populate_pull_btn(_gacha_pull5_btn, "x5", HUB_DIR + "icons/coin_fish.webp", "950")


func _populate_pull_btn(btn: Button, prefix: String, icon_p: String, suffix: String) -> void:
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_bottom = -4
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hb)
	var l1 := Label.new()
	l1.text = prefix
	l1.add_theme_font_size_override("font_size", 24)
	l1.add_theme_color_override("font_color", Color("#5C3D2E"))
	hb.add_child(l1)
	var ic := TextureRect.new()
	ic.texture = _tex(icon_p)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(32, 32)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var l2 := Label.new()
	l2.text = suffix
	l2.add_theme_font_size_override("font_size", 24)
	l2.add_theme_color_override("font_color", Color("#5C3D2E"))
	hb.add_child(l2)


func _build_gacha_reveal_overlay() -> void:
	_reveal_overlay = ColorRect.new()
	_reveal_overlay.name = "GachaRevealOverlay"
	_reveal_overlay.z_index = 50
	_reveal_overlay.color = Color("#2C203B", 0.72)
	_reveal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_reveal_overlay.visible = false
	_overlay_host.add_child(_reveal_overlay)

	# Full-screen tap catcher during spin (Step 2+) to skip right to Step 5 reward!
	_spin_skip_layer = Control.new()
	_spin_skip_layer.name = "SpinSkipTrap"
	_spin_skip_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_spin_skip_layer.z_index = 60
	_spin_skip_layer.visible = false
	_spin_skip_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_spin_skip_layer.gui_input.connect(func(ev: InputEvent) -> void:
		if is_spinning and _spin_phase >= 2:
			if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
				_skip_to_reward_step()
	)
	_overlay_host.add_child(_spin_skip_layer)

	# Center flying capsule used during Step 4 pop transition
	_reveal_fly_cap = Sprite2D.new()
	_reveal_fly_cap.texture = _tex(HUB_DIR + "gacha/cap_purple.webp")
	_reveal_fly_cap.visible = false
	_reveal_overlay.add_child(_reveal_fly_cap)

	# Sparkle / confetti burst particles scaling with rarity!
	_reveal_particles = CPUParticles2D.new()
	_reveal_particles.emitting = false
	_reveal_particles.one_shot = true
	_reveal_particles.explosiveness = 0.88
	_reveal_particles.amount = 34
	_reveal_particles.lifetime = 1.15
	_reveal_particles.direction = Vector2(0, -1)
	_reveal_particles.spread = 180.0
	_reveal_particles.initial_velocity_min = 120.0
	_reveal_particles.initial_velocity_max = 310.0
	_reveal_particles.gravity = Vector2(0, 260)
	_reveal_particles.scale_amount_min = 5.0
	_reveal_particles.scale_amount_max = 11.0
	var p_grad := Gradient.new()
	p_grad.colors = PackedColorArray([Color("#FFE48A", 1.0), Color("#FF99B8", 1.0), Color("#B89BF5", 0.0)])
	_reveal_particles.color_ramp = p_grad
	_reveal_overlay.add_child(_reveal_particles)

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_reveal_burst = Sprite2D.new()
	_reveal_burst.texture = _tex(HUB_DIR + "gacha/reward_burst.webp")
	_reveal_burst.material = add_mat
	_reveal_burst.scale = Vector2(1.5, 1.5)
	_reveal_overlay.add_child(_reveal_burst)

	_reveal_fx_root = Node2D.new()
	_reveal_overlay.add_child(_reveal_fx_root)
	var fx_defs := [
		["sparkle_gold", Vector2(-175, -165), Color.WHITE, 0.72],
		["sparkle_gold", Vector2(185, -145), Color.WHITE, 0.65],
		["sparkle_white", Vector2(-155, 20), Color.WHITE, 0.56],
		["sparkle_white", Vector2(170, 55), Color.WHITE, 0.60],
		["star_purple", Vector2(-190, -70), Color.WHITE, 0.45],
		["confetti_pink", Vector2(-140, -210), Color("#FF99AA"), 0.52],
		["confetti_pink", Vector2(145, -200), Color("#9CE2B8"), 0.48],
		["confetti_pink", Vector2(-115, 130), Color("#FFD978"), 0.45],
		["confetti_pink", Vector2(125, 145), Color("#C5A8F5"), 0.45],
	]
	for fd in fx_defs:
		var sp := Sprite2D.new()
		sp.texture = _tex(HUB_DIR + "fx/%s.webp" % fd[0])
		sp.modulate = fd[2]
		sp.scale = Vector2(fd[3], fd[3])
		_reveal_fx_root.add_child(sp)
		_reveal_fx_items.append({"node": sp, "offset": fd[1], "phase": randf() * TAU, "base_s": fd[3]})

	_reveal_card = TextureRect.new()
	_reveal_card.texture = _tex(HUB_DIR + "gacha/card_sr.webp")
	_reveal_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reveal_card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reveal_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_overlay.add_child(_reveal_card)

	_reveal_cat_img = TextureRect.new()
	_reveal_cat_img.texture = _tex(HUB_DIR + "cats/cat_sleep_cream_beret.webp")
	_reveal_cat_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reveal_cat_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reveal_cat_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_card.add_child(_reveal_cat_img)

	_reveal_badge = TextureRect.new()
	_reveal_badge.texture = _tex(HUB_DIR + "icons/badge_star_sr.webp")
	_reveal_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reveal_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reveal_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_card.add_child(_reveal_badge)

	_reveal_ribbon_new = TextureRect.new()
	_reveal_ribbon_new.texture = _tex(HUB_DIR + "icons/ribbon_new.webp")
	_reveal_ribbon_new.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reveal_ribbon_new.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reveal_ribbon_new.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_card.add_child(_reveal_ribbon_new)

	_reveal_new_lbl = Label.new()
	_reveal_new_lbl.text = "NEW!"
	_reveal_new_lbl.rotation_degrees = -42.0
	_reveal_new_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reveal_new_lbl.add_theme_font_size_override("font_size", 20)
	_reveal_new_lbl.add_theme_color_override("font_color", Color.WHITE)
	_reveal_new_lbl.add_theme_color_override("font_outline_color", Color("#9B3A32"))
	_reveal_new_lbl.add_theme_constant_override("outline_size", 3)
	_reveal_ribbon_new.add_child(_reveal_new_lbl)

	_reveal_cap_bot = TextureRect.new()
	_reveal_cap_bot.texture = _tex(HUB_DIR + "gacha/cap_open_bot.webp")
	_reveal_cap_bot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reveal_cap_bot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reveal_cap_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_overlay.add_child(_reveal_cap_bot)

	_reveal_cap_top = TextureRect.new()
	_reveal_cap_top.texture = _tex(HUB_DIR + "gacha/cap_open_top.webp")
	_reveal_cap_top.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reveal_cap_top.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reveal_cap_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_overlay.add_child(_reveal_cap_top)

	_reveal_banner = TextureRect.new()
	_reveal_banner.texture = _tex(HUB_DIR + "gacha/banner_wood.webp")
	_reveal_banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reveal_banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reveal_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_overlay.add_child(_reveal_banner)

	_reveal_name_lbl = Label.new()
	_reveal_name_lbl.text = "COZY BERET"
	_reveal_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reveal_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reveal_name_lbl.add_theme_font_size_override("font_size", 26)
	_reveal_name_lbl.add_theme_color_override("font_color", Color("#5C3D34"))
	_reveal_name_lbl.add_theme_color_override("font_outline_color", Color("#FFF8EC"))
	_reveal_name_lbl.add_theme_constant_override("outline_size", 3)
	_reveal_banner.add_child(_reveal_name_lbl)

	_reveal_dup_lbl = Label.new()
	_reveal_dup_lbl.text = ""
	_reveal_dup_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reveal_dup_lbl.add_theme_font_size_override("font_size", 18)
	_reveal_dup_lbl.add_theme_color_override("font_color", Color("#FFE89E"))
	_reveal_dup_lbl.add_theme_color_override("font_outline_color", Color("#5C3D2E"))
	_reveal_dup_lbl.add_theme_constant_override("outline_size", 4)
	_reveal_dup_lbl.visible = false
	_reveal_overlay.add_child(_reveal_dup_lbl)

	_reveal_ok_btn = Button.new()
	_reveal_ok_btn.text = "OK"
	CozyUITheme.apply_25d_button(_reveal_ok_btn, "secondary", 54.0)
	_reveal_ok_btn.add_theme_font_size_override("font_size", 22)
	_reveal_ok_btn.pressed.connect(func() -> void: _reveal_overlay.visible = false)
	_reveal_overlay.add_child(_reveal_ok_btn)

	_reveal_again_btn = Button.new()
	_reveal_again_btn.text = ""
	CozyUITheme.apply_25d_button(_reveal_again_btn, "gold", 54.0)
	_reveal_again_btn.pressed.connect(func() -> void:
		_reveal_overlay.visible = false
		_perform_gacha_pull(1)
	)
	_reveal_overlay.add_child(_reveal_again_btn)
	_populate_pull_btn(_reveal_again_btn, "", HUB_DIR + "icons/icon_ticket.webp", "PULL x1")

	var tkt_badge := PanelContainer.new()
	tkt_badge.add_theme_stylebox_override("panel", CozyUITheme.make_badge_25d_style())
	tkt_badge.size = Vector2(30, 30)
	tkt_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_again_btn.add_child(tkt_badge)
	_reveal_ticket_badge_lbl = Label.new()
	_reveal_ticket_badge_lbl.text = "1"
	_reveal_ticket_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reveal_ticket_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reveal_ticket_badge_lbl.add_theme_font_size_override("font_size", 15)
	_reveal_ticket_badge_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	tkt_badge.add_child(_reveal_ticket_badge_lbl)
	_reveal_again_btn.set_meta("tkt_badge", tkt_badge)


func _capsule_tex_for_rarity(rar: String) -> Texture2D:
	match rar:
		"C": return _tex(HUB_DIR + "gacha/cap_blue.webp")
		"R": return _tex(HUB_DIR + "gacha/cap_pink.webp")
		"SR": return _tex(HUB_DIR + "gacha/cap_purple.webp")
		"SSR": return _tex(HUB_DIR + "gacha/cap_gold.webp")
		_: return _tex(HUB_DIR + "gacha/cap_purple.webp")


func _perform_gacha_pull(count: int) -> void:
	if is_spinning:
		return
	_pending_spin_count = count
	var pick: Dictionary = GACHA_POOL[randi() % GACHA_POOL.size()].duplicate()
	play_gacha_spin(pick)


func play_gacha_spin(result_data: Dictionary) -> void:
	if is_spinning:
		return
	is_spinning = true
	_gacha_pulling = true
	_spin_phase = 1
	_pending_spin_item = result_data.duplicate()
	var rar := str(result_data.get("rarity", "SR"))
	var vp := get_viewport().get_visible_rect().size
	var cx := vp.x * 0.5
	var center := Vector2(cx, vp.y * 0.42)

	if _spin_tween != null and _spin_tween.is_valid():
		_spin_tween.kill()
	if _spin_skip_layer != null:
		_spin_skip_layer.visible = true
	_reset_gacha_visuals()

	# Step 1 (0.0s - 0.45s): Dial turn + squash-stretch machine body
	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("gacha_shake")
	_spin_tween = create_tween()
	_spin_tween.set_parallel(true)
	if _gacha_knob != null:
		_spin_tween.tween_property(_gacha_knob, "rotation_degrees", _gacha_knob.rotation_degrees + 360.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _gacha_machine_body != null:
		_spin_tween.tween_property(_gacha_machine_body, "scale", Vector2(1.03, 0.97), 0.14)
		_spin_tween.chain().tween_property(_gacha_machine_body, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Step 2 (0.45s - 1.15s): Machine shake + 10 inner dome capsules bouncing!
	_spin_tween.chain().tween_callback(func() -> void:
		_spin_phase = 2
		if _gacha_machine_body != null:
			var wob := create_tween()
			wob.tween_property(_gacha_machine_body, "rotation_degrees", -3.0, 0.08)
			wob.tween_property(_gacha_machine_body, "rotation_degrees", 3.0, 0.10)
			wob.tween_property(_gacha_machine_body, "rotation_degrees", -2.0, 0.10)
			wob.tween_property(_gacha_machine_body, "rotation_degrees", 2.0, 0.10)
			wob.tween_property(_gacha_machine_body, "rotation_degrees", 0.0, 0.12)
		for info in _gacha_capsule_nodes:
			var csp: Sprite2D = info["node"]
			var bp: Vector2 = info["base_pos"]
			var br: float = float(info["base_rot"])
			var lift := randf_range(16.0, 34.0)
			var btw := create_tween()
			btw.tween_interval(randf_range(0.0, 0.10))
			btw.tween_property(csp, "position:y", bp.y - lift, 0.14).set_ease(Tween.EASE_OUT)
			btw.tween_property(csp, "position:y", bp.y + 4.0, 0.14).set_ease(Tween.EASE_IN)
			btw.tween_property(csp, "position:y", bp.y - lift * 0.55, 0.12)
			btw.tween_property(csp, "position:y", bp.y, 0.12)
			var rtw := create_tween()
			rtw.tween_property(csp, "rotation_degrees", br + randf_range(-28.0, 28.0), 0.28)
			rtw.tween_property(csp, "rotation_degrees", br, 0.26)
	)
	_spin_tween.tween_interval(0.70)

	# Step 3 (1.15s - 1.55s): Drop ResultCapsule out of chute with bounce!
	_spin_tween.chain().tween_callback(func() -> void:
		_spin_phase = 3
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("gacha_pop")
		if _gacha_result_cap != null:
			_gacha_result_cap.texture = _capsule_tex_for_rarity(rar)
			_gacha_result_cap.position = Vector2(0, 128)
			_gacha_result_cap.scale = Vector2(0.56, 0.56)
			_gacha_result_cap.visible = true
			var dtw := create_tween()
			dtw.tween_property(_gacha_result_cap, "position:y", 214.0, 0.36).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	)
	_spin_tween.tween_interval(0.40)

	# Step 4 (1.55s - 2.15s): Fade dimmer, fly capsule to center 2.2x, split halves + starburst + particles!
	_spin_tween.chain().tween_callback(func() -> void:
		_spin_phase = 4
		_reveal_overlay.visible = true
		_reveal_overlay.color = Color("#2A1E38", 0.0)
		_reveal_card.visible = false
		_reveal_banner.visible = false
		_reveal_ok_btn.visible = false
		_reveal_again_btn.visible = false
		_reveal_dup_lbl.visible = false
		_reveal_burst.visible = false
		_reveal_cap_top.visible = false
		_reveal_cap_bot.visible = false
		_reveal_fx_root.visible = false
		_relayout()

		var fade := create_tween()
		fade.tween_property(_reveal_overlay, "color:a", 0.72, 0.24)

		var start_g := _gacha_result_cap.global_position if _gacha_result_cap != null else center + Vector2(0, 180)
		if _gacha_result_cap != null:
			_gacha_result_cap.visible = false
		_reveal_fly_cap.texture = _capsule_tex_for_rarity(rar)
		_reveal_fly_cap.position = start_g
		_reveal_fly_cap.scale = Vector2(0.58, 0.58)
		_reveal_fly_cap.rotation_degrees = 0.0
		_reveal_fly_cap.visible = true

		var ftw := create_tween()
		ftw.set_parallel(true)
		ftw.tween_property(_reveal_fly_cap, "position", center, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ftw.tween_property(_reveal_fly_cap, "scale", Vector2(2.2, 2.2), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ftw.chain().tween_property(_reveal_fly_cap, "rotation_degrees", -12.0, 0.06)
		ftw.tween_property(_reveal_fly_cap, "rotation_degrees", 12.0, 0.06)
		ftw.tween_property(_reveal_fly_cap, "rotation_degrees", 0.0, 0.05)
		ftw.tween_callback(func() -> void:
			_reveal_fly_cap.visible = false
			_trigger_capsule_split_fx(rar, center)
		)
	)
	_spin_tween.tween_interval(0.62)

	# Step 5 (2.15s+): Pop reward card + update currencies/pity
	_spin_tween.chain().tween_callback(func() -> void:
		_finish_spin_to_reward()
	)


func _trigger_capsule_split_fx(rar: String, center: Vector2) -> void:
	_reveal_cap_top.visible = true
	_reveal_cap_bot.visible = true
	_reveal_cap_top.modulate.a = 1.0
	_reveal_cap_bot.modulate.a = 1.0
	_reveal_cap_top.rotation_degrees = 0.0
	_reveal_cap_bot.rotation_degrees = 0.0
	_reveal_cap_top.position = center + Vector2(-102, -108)
	_reveal_cap_bot.position = center + Vector2(-102, -2)

	var stw := create_tween().set_parallel(true)
	stw.tween_property(_reveal_cap_top, "position:y", _reveal_cap_top.position.y - 125.0, 0.34).set_ease(Tween.EASE_OUT)
	stw.tween_property(_reveal_cap_top, "rotation_degrees", -25.0, 0.34)
	stw.tween_property(_reveal_cap_top, "modulate:a", 0.0, 0.34)
	stw.tween_property(_reveal_cap_bot, "position:y", _reveal_cap_bot.position.y + 110.0, 0.34).set_ease(Tween.EASE_OUT)
	stw.tween_property(_reveal_cap_bot, "rotation_degrees", 25.0, 0.34)
	stw.tween_property(_reveal_cap_bot, "modulate:a", 0.0, 0.34)

	_reveal_burst.visible = true
	_reveal_burst.position = center
	_reveal_fx_root.visible = true
	_reveal_fx_root.position = center

	var amt := 14 if rar == "C" else (22 if rar == "R" else (34 if rar == "SR" else 48))
	_reveal_particles.amount = amt
	_reveal_particles.position = center
	_reveal_particles.restart()
	_reveal_particles.emitting = true

	if has_node("/root/SoundManager"):
		if rar == "SSR":
			SoundManager.play_sfx("gacha_epic")
		elif rar == "SR":
			SoundManager.play_sfx("gacha_rare")
		else:
			SoundManager.play_sfx("fish_collect")


func _skip_to_reward_step() -> void:
	if _spin_tween != null and _spin_tween.is_valid():
		_spin_tween.kill()
	_reset_gacha_visuals()
	_finish_spin_to_reward()


func _finish_spin_to_reward() -> void:
	is_spinning = false
	_gacha_pulling = false
	_spin_phase = 5
	if _spin_skip_layer != null:
		_spin_skip_layer.visible = false
	if has_node("/root/SaveManager"):
		SaveManager.set_pity((SaveManager.get_pity() + _pending_spin_count) % 40)
		if _pending_spin_count == 1 and SaveManager.get_tickets() > 0:
			SaveManager.add_tickets(-1, "gacha_pull")
		elif _pending_spin_count == 5 and SaveManager.get_fish() >= 950:
			SaveManager.add_fish(-950, "gacha_pull_x5")
		if not bool(_pending_spin_item.get("is_new", true)):
			SaveManager.add_yarn(15)
	currency_updated.emit()
	show_gacha_reveal(_pending_spin_item, true)


func _reset_gacha_visuals() -> void:
	if _gacha_machine_body != null:
		_gacha_machine_body.scale = Vector2.ONE
		_gacha_machine_body.rotation_degrees = 0.0
	if _gacha_result_cap != null:
		_gacha_result_cap.visible = false
	if _reveal_fly_cap != null:
		_reveal_fly_cap.visible = false
	for info in _gacha_capsule_nodes:
		var csp: Sprite2D = info["node"]
		csp.position = info["base_pos"]
		csp.rotation_degrees = float(info["base_rot"])


func set_gacha_spin_qa_frame(step_idx: int, item: Dictionary) -> void:
	# Deterministic snapshot helper for 4-frame QA (1=shake, 2=drop, 3=split+burst, 4=reward card)
	var rar := str(item.get("rarity", "SR"))
	var vp := get_viewport().get_visible_rect().size
	var center := Vector2(vp.x * 0.5, vp.y * 0.42)
	_reset_gacha_visuals()
	_reveal_overlay.visible = false
	if step_idx == 1:
		if _gacha_knob: _gacha_knob.rotation_degrees = 145.0
		if _gacha_machine_body: _gacha_machine_body.rotation_degrees = -2.6
		for i in range(_gacha_capsule_nodes.size()):
			var info: Dictionary = _gacha_capsule_nodes[i]
			var csp: Sprite2D = info["node"]
			csp.position.y = (info["base_pos"] as Vector2).y - (22.0 if i % 2 == 0 else 8.0)
	elif step_idx == 2:
		if _gacha_result_cap:
			_gacha_result_cap.texture = _capsule_tex_for_rarity(rar)
			_gacha_result_cap.position = Vector2(0, 212)
			_gacha_result_cap.visible = true
	elif step_idx == 3:
		_reveal_overlay.visible = true
		_reveal_overlay.color = Color("#2A1E38", 0.68)
		_reveal_card.visible = false
		_reveal_banner.visible = false
		_reveal_ok_btn.visible = false
		_reveal_again_btn.visible = false
		_reveal_dup_lbl.visible = false
		_reveal_burst.visible = true
		_reveal_burst.position = center
		_reveal_fx_root.visible = true
		_reveal_fx_root.position = center
		_reveal_cap_top.visible = true
		_reveal_cap_bot.visible = true
		_reveal_cap_top.modulate.a = 0.92
		_reveal_cap_bot.modulate.a = 0.92
		_reveal_cap_top.rotation_degrees = -18.0
		_reveal_cap_bot.rotation_degrees = 18.0
		_reveal_cap_top.position = center + Vector2(-102, -162)
		_reveal_cap_bot.position = center + Vector2(-102, 54)
		_reveal_particles.amount = 34
		_reveal_particles.position = center
		_reveal_particles.emitting = true
	elif step_idx == 4:
		show_gacha_reveal(item, false)


func show_gacha_reveal(item: Dictionary, animate: bool = true) -> void:
	if _reveal_overlay == null:
		return
	_reveal_overlay.visible = true
	_reveal_overlay.color = Color("#2C203B", 0.72)
	_reveal_card.visible = true
	_reveal_banner.visible = true
	_reveal_ok_btn.visible = true
	_reveal_again_btn.visible = true
	_reveal_burst.visible = true
	_reveal_fx_root.visible = true
	_reveal_cap_top.visible = true
	_reveal_cap_bot.visible = true
	_reveal_cap_top.modulate.a = 1.0
	_reveal_cap_bot.modulate.a = 1.0
	_reveal_cap_top.rotation_degrees = 0.0
	_reveal_cap_bot.rotation_degrees = 0.0
	var rar := str(item.get("rarity", "SR"))
	var frame_map := {"C": "card_r.webp", "R": "card_r.webp", "SR": "card_sr.webp", "SSR": "card_ssr.webp"}
	_reveal_card.texture = _tex(HUB_DIR + "gacha/" + str(frame_map.get(rar, "card_sr.webp")))
	_reveal_badge.texture = _tex(HUB_DIR + "icons/" + ("badge_heart_r.webp" if (rar == "R" or rar == "C") else "badge_star_sr.webp"))
	var cat_id := str(item.get("cat", "home_cream"))
	if cat_id == "home_cream":
		_reveal_cat_img.texture = _tex(HUB_DIR + "cats/cat_sleep_cream_beret.webp")
	else:
		_reveal_cat_img.texture = _tex(HUB_DIR + "avatars/%s.webp" % cat_id.replace("home_", "av_"))
	_reveal_name_lbl.text = str(item.get("name", "COZY BERET"))
	var is_new := bool(item.get("is_new", true))
	_reveal_ribbon_new.visible = is_new
	_reveal_dup_lbl.visible = not is_new
	_reveal_dup_lbl.text = "TRÙNG -> +15 SỢI LEN"
	_relayout()
	if has_node("/root/SoundManager") and animate:
		SoundManager.play_sfx("gacha_rare" if rar == "SR" else ("gacha_epic" if rar == "SSR" else "gacha_pop"))
	if animate:
		_reveal_card.pivot_offset = _reveal_card.size * 0.5
		_reveal_card.scale = Vector2(0.2, 0.2)
		var tw := create_tween()
		tw.tween_property(_reveal_card, "scale", Vector2(1.08, 1.08), 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_reveal_card, "scale", Vector2.ONE, 0.12)
	else:
		_reveal_card.scale = Vector2.ONE


func _relayout() -> void:
	if get_viewport() == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var cx := vp.x * 0.5
	# --- GACHA LAYOUT ---
	var gp_w := minf(vp.x * 0.56, 380.0)
	var gp_h := gp_w * (185.0 / 360.0)
	_gacha_plaque.size = Vector2(gp_w, gp_h)
	_gacha_plaque.position = Vector2(cx - gp_w * 0.5, vp.y * 0.10)
	_gacha_plaque_sh.size = _gacha_plaque.size
	_gacha_plaque_sh.position = _gacha_plaque.position + Vector2(3.0, 6.0)
	_gacha_plaque_lbl.position = Vector2(0.0, gp_h * 0.28)
	_gacha_plaque_lbl.size = Vector2(gp_w, gp_h * 0.56)

	var gr_w := minf(vp.x * 0.84, 580.0)
	var gr_h := gr_w * 0.56
	_gacha_rug.size = Vector2(gr_w, gr_h)
	_gacha_rug.position = Vector2(cx - gr_w * 0.5, vp.y * 0.43)
	_gacha_rug_sh.size = _gacha_rug.size
	_gacha_rug_sh.position = _gacha_rug.position + Vector2(4.0, 10.0)

	_gacha_machine_root.position = Vector2(cx, vp.y * 0.46)
	var m_sc := clampf(minf(vp.x / 720.0, vp.y / 1280.0), 0.72, 1.05)
	_gacha_machine_root.scale = Vector2(m_sc, m_sc)

	_place_prop(_gacha_props["pot"], Vector2(36.0, vp.y * 0.25), Vector2(78.0, 118.0))
	_place_prop(_gacha_props["moon"], Vector2(vp.x - 166.0, vp.y * 0.34), Vector2(132.0, 126.0))
	_place_prop(_gacha_props["slippers"], Vector2(18.0, vp.y * 0.62), Vector2(132.0, 96.0))

	_gacha_info_btn.size = Vector2(46.0, 46.0)
	_gacha_info_btn.position = Vector2(cx + 126.0 * m_sc, vp.y * 0.28)

	var pity_node: PanelContainer = get_node("PityBar")
	pity_node.position = Vector2(cx - 184.0, vp.y * 0.715)
	pity_node.size = Vector2(368.0, 38.0)
	_gacha_pity_crown.size = Vector2(48.0, 48.0)
	_gacha_pity_crown.position = Vector2(cx + 162.0, vp.y * 0.715 - 12.0)

	_gacha_pull1_btn.size = Vector2(204.0, 62.0)
	_gacha_pull1_btn.position = Vector2(cx - 216.0, vp.y * 0.775)
	_gacha_pull5_btn.size = Vector2(204.0, 62.0)
	_gacha_pull5_btn.position = Vector2(cx + 12.0, vp.y * 0.775)

	# --- GACHA REVEAL LAYOUT (full-screen plum dimmer + burst + crisp vertical spacing) ---
	_reveal_overlay.position = Vector2.ZERO
	_reveal_overlay.size = vp
	var rcy_ov := vp.y * 0.40
	_reveal_burst.position = Vector2(cx, rcy_ov - 40.0)
	_reveal_fx_root.position = Vector2(cx, rcy_ov - 40.0)
	_reveal_card.size = Vector2(288.0, 354.0)
	_reveal_card.position = Vector2(cx - 144.0, rcy_ov - 260.0)
	_reveal_cat_img.position = Vector2(34.0, 88.0)
	_reveal_cat_img.size = Vector2(220.0, 204.0)
	_reveal_badge.size = Vector2(66.0, 66.0)
	_reveal_badge.position = Vector2(111.0, 14.0)
	_reveal_ribbon_new.size = Vector2(118.0, 118.0)
	_reveal_ribbon_new.position = Vector2(-10.0, 32.0)
	_reveal_new_lbl.position = Vector2(6.0, 52.0)
	_reveal_new_lbl.size = Vector2(92.0, 28.0)

	_reveal_cap_top.size = Vector2(204.0, 156.0)
	_reveal_cap_top.position = Vector2(cx - 102.0, rcy_ov + 114.0)
	_reveal_cap_bot.size = Vector2(204.0, 142.0)
	_reveal_cap_bot.position = Vector2(cx - 102.0, rcy_ov + 224.0)

	_reveal_banner.size = Vector2(360.0, 100.0)
	_reveal_banner.position = Vector2(cx - 180.0, rcy_ov + 356.0)
	_reveal_name_lbl.position = Vector2(0.0, 18.0)
	_reveal_name_lbl.size = Vector2(360.0, 56.0)
	if _reveal_dup_lbl != null:
		_reveal_dup_lbl.position = Vector2(cx - 160.0, rcy_ov + 436.0)
		_reveal_dup_lbl.size = Vector2(320.0, 28.0)

	_reveal_ok_btn.size = Vector2(204.0, 58.0)
	_reveal_ok_btn.position = Vector2(cx - 216.0, rcy_ov + 468.0)
	_reveal_again_btn.size = Vector2(204.0, 58.0)
	_reveal_again_btn.position = Vector2(cx + 12.0, rcy_ov + 468.0)
	var tb: PanelContainer = _reveal_again_btn.get_meta("tkt_badge")
	tb.position = Vector2(180.0, -10.0)


func _place_prop(pair: Dictionary, pos: Vector2, sz: Vector2) -> void:
	var sp: TextureRect = pair["sprite"]
	var sh: TextureRect = pair["shadow"]
	sp.position = pos
	sp.size = sz
	sh.position = pos + Vector2(4.0, 6.0)
	sh.size = sz


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	# Gacha Reveal sparkle/burst rotation & float
	if _reveal_overlay != null and _reveal_overlay.visible:
		_reveal_burst.rotation += delta * 0.28
		for fx in _reveal_fx_items:
			var sp: Sprite2D = fx["node"]
			var off: Vector2 = fx["offset"]
			var ph: float = float(fx["phase"])
			var bs: float = float(fx["base_s"])
			sp.position = off + Vector2(sin(_time * 1.8 + ph) * 5.0, cos(_time * 2.1 + ph) * 6.0)
			var twk := 0.85 + 0.25 * sin(_time * 3.8 + ph)
			sp.scale = Vector2(bs * twk, bs * twk)


class _CircleDrawer extends Node2D:
	var radius: float = 100.0
	var fill_col: Color = Color.WHITE
	var border_col: Color = Color.GRAY

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, fill_col)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, border_col, 3.5)
