extends Control
class_name HubDataTabs

signal currency_updated
signal toast_requested(msg: String)

const HUB_DIR := "res://assets/ui/hub/"
const SHELF_DIR := "res://assets/ui/shelf/"
const CAT_PIECE_SCRIPT := preload("res://scripts/CatPiece.gd")

const CAT_ROSTER := [
	{"id": "cream_1x1", "shape_id": "1x1", "name_vi": "Kem", "name_en": "Cream"},
	{"id": "calico_1x2", "shape_id": "1x2", "name_vi": "Tam Thể", "name_en": "Calico"},
	{"id": "white_1x3", "shape_id": "1x3", "name_vi": "Midnight", "name_en": "Midnight"},
	{"id": "black_2x2", "shape_id": "2x2", "name_vi": "Silver", "name_en": "Silver"},
	{"id": "orange_l3", "shape_id": "L-3", "name_vi": "Cam", "name_en": "Orange"},
]

const SKIN_CATALOG := [
	{"id": "default", "name_vi": "Mặc định", "name_en": "Default", "rarity": "R", "owned": true, "source_vi": "Cơ bản", "source_en": "Base"},
	{"id": "pastel_cafe", "name_vi": "Tiệm Bánh", "name_en": "Pastel Cafe", "rarity": "R", "owned": true, "source_vi": "Cơ bản", "source_en": "Unlocked"},
	{"id": "cozy_pajama", "name_vi": "Đồ Ngủ Ấm", "name_en": "Cozy Pajama", "rarity": "SR", "owned": true, "source_vi": "Gacha", "source_en": "Gacha"},
	{"id": "starry_pajama", "name_vi": "Đêm Đầy Sao", "name_en": "Starry Night", "rarity": "SR", "owned": true, "source_vi": "Gacha", "source_en": "Gacha"},
	{"id": "christmas_cozy", "name_vi": "Giáng Sinh", "name_en": "Christmas", "rarity": "SSR", "owned": false, "source_vi": "Sự kiện", "source_en": "Event"},
	{"id": "superhero_squad", "name_vi": "Siêu Anh Hùng", "name_en": "Superhero", "rarity": "SSR", "owned": false, "source_vi": "Sự kiện", "source_en": "Event"},
]

var _active_tab: String = ""
var _shop_page: Control = null
var _cats_page: Control = null
var _rank_page: Control = null

# SHOP state
var _shop_sub: String = "boost"
var _shop_tab_btns: Dictionary = {}
var _shop_grid: GridContainer = null
var _shop_plaque_sh: TextureRect = null
var _shop_plaque: TextureRect = null
var _shop_plaque_lbl: Label = null
var _shop_tabs_row: HBoxContainer = null
var _shop_shelf_holder: Control = null
var _shop_shelf_art: TextureRect = null
var _shop_awning: TextureRect = null
var _shop_shelf_frame: Panel = null

# CATS / ALBUM state
var _cats_sub: String = "album"
var _album_page_idx: int = 0
var _cats_tab_btns: Dictionary = {}
var _cats_plaque_sh: TextureRect = null
var _cats_plaque: TextureRect = null
var _cats_plaque_lbl: Label = null
var _cats_tabs_row: HBoxContainer = null
var _album_holder: Control = null
var _album_book: NinePatchRect = null
var _album_rings: Array[TextureRect] = []
var _album_content: Control = null
var _album_set_lbl: Label = null
var _album_prog_fill: Panel = null
var _album_claim_btn: Button = null
var _album_claim_state: String = "locked" # "locked" | "ready" | "claimed"
var _album_claim_wiggle_t: float = 0.0
var _album_toast_pill: PanelContainer = null
var _album_toast_lbl: Label = null
var _album_toast_tween: Tween = null
var _album_grid: GridContainer = null
var _album_nav_row: HBoxContainer = null
var _album_prev_btn: Button = null
var _album_next_btn: Button = null
var _album_dots_row: HBoxContainer = null
var _album_page_lbl: Label = null
var _skins_scroll: ScrollContainer = null
var _skins_list: VBoxContainer = null
var _skins_root: Control = null
var _skins_cat_strip: HBoxContainer = null
var _skins_preview_card: Panel = null
var _skins_preview_stage: Control = null
var _skins_preview_cat: CatPiece = null
var _skins_preview_title: Label = null
var _skins_preview_pill: PanelContainer = null
var _skins_preview_pill_lbl: Label = null
var _skins_preview_dashed: _DashedPreviewBorder = null
var _skins_equip_burst: CPUParticles2D = null
var _skins_cards_scroll: ScrollContainer = null
var _skins_cards_grid: GridContainer = null
var _skins_toast_pill: PanelContainer = null
var _skins_toast_lbl: Label = null
var _skins_toast_tween: Tween = null
var _skins_selected_cat: String = "calico_1x2"
var _skins_preview_preset: String = "default"
var _album_claimed_sets: Dictionary = {}

# RANK state
var _rank_sub: String = "global"
var _rank_tab_btns: Dictionary = {}
var _rank_plaque_sh: TextureRect = null
var _rank_plaque: TextureRect = null
var _rank_plaque_lbl: Label = null
var _rank_tabs_row: HBoxContainer = null
var _rank_podium_holder: Control = null
var _rank_podium_img: TextureRect = null
var _rank_podium_slots: Array[Dictionary] = []
var _rank_list_frame: PanelContainer = null
var _rank_list_vbox: VBoxContainer = null
var _rank_fx_items: Array[Dictionary] = []
var _time: float = 0.0

const SHOP_DATA := {
	"boost": [
		{"id": "hint_1", "name": "HINT", "icon": SHELF_DIR + "tool_hint_bulb.webp", "cost": 80, "cur": "fish", "give": "hint", "qty": 1, "hot": false},
		{"id": "wand_1", "name": "WAND", "icon": SHELF_DIR + "tool_wand_cup.webp", "cost": 110, "cur": "fish", "give": "wand", "qty": 1, "hot": false},
		{"id": "nip_1", "name": "NIP", "icon": SHELF_DIR + "tool_nip_jar.webp", "cost": 150, "cur": "fish", "give": "catnip", "qty": 1, "hot": false},
		{"id": "hint_3", "name": "x3", "icon": HUB_DIR + "icons/bundle_hint_x3.webp", "cost": 210, "cur": "fish", "give": "hint", "qty": 3, "hot": false},
		{"id": "tkt_1", "name": "TICKET", "icon": HUB_DIR + "icons/icon_ticket.webp", "cost": 150, "cur": "fish", "give": "ticket", "qty": 1, "hot": true},
		{"id": "theme_1", "name": "THEME", "icon": HUB_DIR + "icons/rolled_rug.webp", "cost": 650, "cur": "fish", "give": "theme", "qty": 1, "hot": false},
	],
	"ticket": [
		{"id": "tkt_1b", "name": "TICKET x1", "icon": HUB_DIR + "icons/icon_ticket.webp", "cost": 150, "cur": "fish", "give": "ticket", "qty": 1, "hot": false},
		{"id": "tkt_3", "name": "TICKET x3", "icon": HUB_DIR + "icons/icon_ticket.webp", "cost": 420, "cur": "fish", "give": "ticket", "qty": 3, "hot": false},
		{"id": "tkt_5", "name": "TICKET x5", "icon": HUB_DIR + "icons/icon_ticket.webp", "cost": 680, "cur": "fish", "give": "ticket", "qty": 5, "hot": true},
		{"id": "tkt_10", "name": "TICKET x10", "icon": HUB_DIR + "icons/icon_ticket.webp", "cost": 1250, "cur": "fish", "give": "ticket", "qty": 10, "hot": true},
		{"id": "wand_3", "name": "WAND x3", "icon": SHELF_DIR + "tool_wand_cup.webp", "cost": 290, "cur": "fish", "give": "wand", "qty": 3, "hot": false},
		{"id": "nip_3", "name": "NIP x3", "icon": SHELF_DIR + "tool_nip_jar.webp", "cost": 390, "cur": "fish", "give": "catnip", "qty": 3, "hot": false},
	],
	"shard": [
		{"id": "s_hint", "name": "HINT", "icon": SHELF_DIR + "tool_hint_bulb.webp", "cost": 15, "cur": "yarn", "give": "hint", "qty": 1, "hot": false},
		{"id": "s_wand", "name": "WAND", "icon": SHELF_DIR + "tool_wand_cup.webp", "cost": 20, "cur": "yarn", "give": "wand", "qty": 1, "hot": false},
		{"id": "s_nip", "name": "NIP", "icon": SHELF_DIR + "tool_nip_jar.webp", "cost": 25, "cur": "yarn", "give": "catnip", "qty": 1, "hot": false},
		{"id": "s_tkt", "name": "TICKET", "icon": HUB_DIR + "icons/icon_ticket.webp", "cost": 35, "cur": "yarn", "give": "ticket", "qty": 1, "hot": true},
		{"id": "s_fish", "name": "FISH x120", "icon": HUB_DIR + "icons/icon_fish.webp", "cost": 20, "cur": "yarn", "give": "fish", "qty": 120, "hot": false},
		{"id": "s_rug", "name": "THEME", "icon": HUB_DIR + "icons/rolled_rug.webp", "cost": 90, "cur": "yarn", "give": "theme", "qty": 1, "hot": false},
	],
}

const ALBUM_SETS := [
	{
		"name": "BAKERY",
		"reward_tickets": 2,
		"reward_fish": 150,
		"items": [
			{"rarity": "R", "cat_id": "calico_1x2", "shape_id": "1x2", "skin_preset_id": "pastel_cafe", "album_portrait": "", "unlocked": true, "name": "CALICO"},
			{"rarity": "R", "cat_id": "cream_1x1", "shape_id": "1x1", "skin_preset_id": "pastel_cafe", "album_portrait": "", "unlocked": true, "name": "CREAM"},
			{"rarity": "SR", "cat_id": "black_2x2", "shape_id": "2x2", "skin_preset_id": "pastel_cafe", "album_portrait": "", "unlocked": true, "name": "SILVER"},
			{"rarity": "R", "cat_id": "orange_l3", "shape_id": "L-3", "skin_preset_id": "pastel_cafe", "album_portrait": "", "unlocked": false, "name": "???"},
			{"rarity": "R", "cat_id": "cream_1x1", "shape_id": "1x1", "skin_preset_id": "pastel_cafe", "album_portrait": "", "unlocked": false, "name": "???"},
			{"rarity": "SR", "cat_id": "white_1x3", "shape_id": "1x3", "skin_preset_id": "pastel_cafe", "album_portrait": "", "unlocked": true, "name": "MIDNIGHT"},
		],
	},
	{
		"name": "LIVING ROOM",
		"reward_tickets": 2,
		"reward_fish": 200,
		"items": [
			{"rarity": "R", "cat_id": "orange_l3", "shape_id": "L-3", "skin_preset_id": "cozy_pajama", "album_portrait": "", "unlocked": true, "name": "ORANGE"},
			{"rarity": "R", "cat_id": "cream_1x1", "shape_id": "1x1", "skin_preset_id": "cozy_pajama", "album_portrait": "", "unlocked": true, "name": "CREAM"},
			{"rarity": "SR", "cat_id": "black_2x2", "shape_id": "2x2", "skin_preset_id": "cozy_pajama", "album_portrait": "", "unlocked": false, "name": "???"},
			{"rarity": "R", "cat_id": "calico_1x2", "shape_id": "1x2", "skin_preset_id": "cozy_pajama", "album_portrait": "", "unlocked": true, "name": "CALICO"},
			{"rarity": "SR", "cat_id": "white_1x3", "shape_id": "1x3", "skin_preset_id": "cozy_pajama", "album_portrait": "", "unlocked": false, "name": "???"},
			{"rarity": "R", "cat_id": "orange_l3", "shape_id": "L-3", "skin_preset_id": "cozy_pajama", "album_portrait": "", "unlocked": false, "name": "???"},
		],
	},
	{
		"name": "STARRY NIGHT",
		"reward_tickets": 3,
		"reward_fish": 250,
		"items": [
			{"rarity": "SR", "cat_id": "white_1x3", "shape_id": "1x3", "skin_preset_id": "starry_pajama", "album_portrait": "", "unlocked": true, "name": "MIDNIGHT"},
			{"rarity": "SSR", "cat_id": "orange_l3", "shape_id": "L-3", "skin_preset_id": "starry_pajama", "album_portrait": "", "unlocked": false, "name": "???"},
			{"rarity": "SR", "cat_id": "black_2x2", "shape_id": "2x2", "skin_preset_id": "starry_pajama", "album_portrait": "", "unlocked": true, "name": "SILVER"},
			{"rarity": "R", "cat_id": "cream_1x1", "shape_id": "1x1", "skin_preset_id": "starry_pajama", "album_portrait": "", "unlocked": false, "name": "???"},
			{"rarity": "R", "cat_id": "calico_1x2", "shape_id": "1x2", "skin_preset_id": "starry_pajama", "album_portrait": "", "unlocked": false, "name": "???"},
			{"rarity": "SSR", "cat_id": "cream_1x1", "shape_id": "1x1", "skin_preset_id": "starry_pajama", "album_portrait": "", "unlocked": false, "name": "???"},
		],
	},
	{
		"name": "CHRISTMAS",
		"preview_only": true,
		"items": [
			{"rarity": "SSR", "cat_id": "cream_1x1", "shape_id": "1x1", "skin_preset_id": "christmas_cozy", "album_portrait": "", "unlocked": false, "name": "CREAM"},
			{"rarity": "SSR", "cat_id": "calico_1x2", "shape_id": "1x2", "skin_preset_id": "christmas_cozy", "album_portrait": "", "unlocked": false, "name": "CALICO"},
			{"rarity": "SSR", "cat_id": "white_1x3", "shape_id": "1x3", "skin_preset_id": "christmas_cozy", "album_portrait": "", "unlocked": false, "name": "MIDNIGHT"},
			{"rarity": "SSR", "cat_id": "black_2x2", "shape_id": "2x2", "skin_preset_id": "christmas_cozy", "album_portrait": "", "unlocked": false, "name": "SILVER"},
			{"rarity": "SSR", "cat_id": "orange_l3", "shape_id": "L-3", "skin_preset_id": "christmas_cozy", "album_portrait": "", "unlocked": false, "name": "ORANGE"},
		],
	},
	{
		"name": "SUPERHERO",
		"preview_only": true,
		"items": [
			{"rarity": "SSR", "cat_id": "cream_1x1", "shape_id": "1x1", "skin_preset_id": "superhero_squad", "album_portrait": "", "unlocked": false, "name": "CREAM"},
			{"rarity": "SSR", "cat_id": "calico_1x2", "shape_id": "1x2", "skin_preset_id": "superhero_squad", "album_portrait": "", "unlocked": false, "name": "CALICO"},
			{"rarity": "SSR", "cat_id": "white_1x3", "shape_id": "1x3", "skin_preset_id": "superhero_squad", "album_portrait": "", "unlocked": false, "name": "MIDNIGHT"},
			{"rarity": "SSR", "cat_id": "black_2x2", "shape_id": "2x2", "skin_preset_id": "superhero_squad", "album_portrait": "", "unlocked": false, "name": "SILVER"},
			{"rarity": "SSR", "cat_id": "orange_l3", "shape_id": "L-3", "skin_preset_id": "superhero_squad", "album_portrait": "", "unlocked": false, "name": "ORANGE"},
		],
	},
]

const RANK_DATA := {
	"global": {
		"top": [
			{"rank": 1, "name": "Luna", "score": 8420, "av": HUB_DIR + "avatars/av_calico.webp", "medal": HUB_DIR + "icons/medal_gold.webp"},
			{"rank": 2, "name": "Milo", "score": 7980, "av": HUB_DIR + "avatars/av_grey.webp", "medal": HUB_DIR + "icons/medal_silver.webp"},
			{"rank": 3, "name": "Creamy", "score": 7650, "av": HUB_DIR + "avatars/av_cream.webp", "medal": HUB_DIR + "icons/medal_bronze.webp"},
		],
		"rows": [
			{"rank": 4, "name": "Mochi", "score": 7410, "av": HUB_DIR + "avatars/av_cream.webp"},
			{"rank": 5, "name": "Nori", "score": 7180, "av": HUB_DIR + "avatars/av_black.webp"},
			{"rank": 6, "name": "Yuzu", "score": 6950, "av": HUB_DIR + "avatars/av_orange.webp"},
		],
		"you_rank": 42,
		"you_base": 3840,
	},
	"week": {
		"top": [
			{"rank": 1, "name": "Yuzu", "score": 2180, "av": HUB_DIR + "avatars/av_orange.webp", "medal": HUB_DIR + "icons/medal_gold.webp"},
			{"rank": 2, "name": "Nori", "score": 1940, "av": HUB_DIR + "avatars/av_black.webp", "medal": HUB_DIR + "icons/medal_silver.webp"},
			{"rank": 3, "name": "Mochi", "score": 1720, "av": HUB_DIR + "avatars/av_cream.webp", "medal": HUB_DIR + "icons/medal_bronze.webp"},
		],
		"rows": [
			{"rank": 4, "name": "Luna", "score": 1590, "av": HUB_DIR + "avatars/av_calico.webp"},
			{"rank": 5, "name": "Milo", "score": 1410, "av": HUB_DIR + "avatars/av_grey.webp"},
			{"rank": 6, "name": "Boba", "score": 1260, "av": HUB_DIR + "avatars/av_cream.webp"},
		],
		"you_rank": 18,
		"you_base": 920,
	},
}


func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _ready() -> void:
	theme = CozyUITheme.get_theme()
	_build_shop_page()
	_build_cats_page()
	_build_rank_page()
	visible = false
	if get_viewport() != null:
		get_viewport().size_changed.connect(_relayout)
	call_deferred("_relayout")


func _make_plaque(parent: Control, title_txt: String) -> Dictionary:
	var sh := TextureRect.new()
	sh.texture = _tex(HUB_DIR + "icons/plaque_small.webp")
	sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sh.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sh.modulate = Color("#5A426E", 0.25)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(sh)

	var p := TextureRect.new()
	p.texture = _tex(HUB_DIR + "icons/plaque_small.webp")
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)

	var lbl := Label.new()
	lbl.text = title_txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	lbl.add_theme_font_size_override("font_size", 42)
	lbl.add_theme_color_override("font_color", Color("#5C403B"))
	lbl.add_theme_color_override("font_outline_color", Color("#FFF8EE"))
	lbl.add_theme_constant_override("outline_size", 5)
	p.add_child(lbl)
	return {"shadow": sh, "plaque": p, "label": lbl}


func _style_sub_tab(btn: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFCF6B") if active else Color("#F2E5D5")
	sb.border_color = Color("#5C403B")
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 6
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 6
	sb.content_margin_bottom = 9
	sb.shadow_color = Color("#5C403B", 0.18)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	btn.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = sb.bg_color.lightened(0.06)
	btn.add_theme_stylebox_override("hover", sbh)
	var sbp := sb.duplicate() as StyleBoxFlat
	sbp.bg_color = sb.bg_color.darkened(0.08)
	sbp.border_width_bottom = 3
	sbp.shadow_size = 2
	sbp.shadow_offset = Vector2(0, 1)
	btn.add_theme_stylebox_override("pressed", sbp)
	btn.add_theme_color_override("font_color", Color("#5C403B") if active else Color("#7A5E4E"))
	btn.add_theme_color_override("font_hover_color", Color("#5C403B"))
	btn.add_theme_color_override("font_pressed_color", Color("#5C403B"))
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		btn.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	var gloss: Panel = btn.get_node_or_null("Gloss") as Panel
	if gloss == null:
		gloss = Panel.new()
		gloss.name = "Gloss"
		gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
		gloss.offset_left = 14
		gloss.offset_top = 5
		gloss.offset_right = -14
		gloss.offset_bottom = 11
		gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gsb := StyleBoxFlat.new()
		gsb.bg_color = Color(1.0, 0.992, 0.972, 0.48)
		gsb.set_corner_radius_all(4)
		gloss.add_theme_stylebox_override("panel", gsb)
		btn.add_child(gloss)
	gloss.modulate.a = 1.0 if active else 0.55


func show_tab(tab_key: String) -> void:
	_active_tab = tab_key
	var show_any := (tab_key == "shop" or tab_key == "cats" or tab_key == "rank")
	visible = show_any
	_shop_page.visible = (tab_key == "shop")
	_cats_page.visible = (tab_key == "cats")
	_rank_page.visible = (tab_key == "rank")
	if tab_key == "shop":
		_refresh_shop()
	elif tab_key == "cats":
		_refresh_cats()
	elif tab_key == "rank":
		_refresh_rank()
	_relayout()


# ==============================================================================
# 1. SHOP PAGE
# ==============================================================================
func _build_shop_page() -> void:
	_shop_page = Control.new()
	_shop_page.name = "ShopPage"
	_shop_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shop_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shop_page)

	var pq := _make_plaque(_shop_page, "SHOP")
	_shop_plaque_sh = pq["shadow"]
	_shop_plaque = pq["plaque"]
	_shop_plaque_lbl = pq["label"]

	_shop_tabs_row = HBoxContainer.new()
	_shop_tabs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_shop_tabs_row.add_theme_constant_override("separation", 16)
	_shop_page.add_child(_shop_tabs_row)

	for pair in [["boost", "BOOST"], ["ticket", "TICKET"], ["shard", "SHARD"]]:
		var b := Button.new()
		b.text = pair[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(148, 48)
		b.add_theme_font_size_override("font_size", 21)
		var key: String = pair[0]
		b.pressed.connect(func() -> void:
			_shop_sub = key
			if has_node("/root/SoundManager"): SoundManager.play_ui("ui_tab")
			_refresh_shop()
		)
		_shop_tabs_row.add_child(b)
		_shop_tab_btns[key] = b

	_shop_shelf_holder = Control.new()
	_shop_shelf_holder.name = "ShelfHolder"
	_shop_shelf_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_page.add_child(_shop_shelf_holder)

	# Soft warm wood drop shadow behind bookcase
	var shelf_sh := Panel.new()
	shelf_sh.name = "ShelfShadow"
	var sh_sb := StyleBoxFlat.new()
	sh_sb.bg_color = Color("#5C403B", 0.16)
	sh_sb.set_corner_radius_all(24)
	shelf_sh.add_theme_stylebox_override("panel", sh_sb)
	shelf_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_shelf_holder.add_child(shelf_sh)

	# Cozy bright oak bookcase outer frame (2.5D depth matching mockup)
	_shop_shelf_frame = Panel.new()
	var f_sb := StyleBoxFlat.new()
	f_sb.bg_color = Color("#DDA97E")
	f_sb.border_color = Color("#5C403B")
	f_sb.border_width_left = 4
	f_sb.border_width_top = 4
	f_sb.border_width_right = 4
	f_sb.border_width_bottom = 6
	f_sb.set_corner_radius_all(22)
	_shop_shelf_frame.add_theme_stylebox_override("panel", f_sb)
	_shop_shelf_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_shelf_holder.add_child(_shop_shelf_frame)

	# Recessed warm honey-wood backing
	var inner_bg := Panel.new()
	inner_bg.name = "InnerWood"
	var ib_sb := StyleBoxFlat.new()
	ib_sb.bg_color = Color("#B9845B")
	ib_sb.border_color = Color("#7A4F36")
	ib_sb.set_border_width_all(3)
	ib_sb.set_corner_radius_all(14)
	inner_bg.add_theme_stylebox_override("panel", ib_sb)
	inner_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_shelf_frame.add_child(inner_bg)

	# Horizontal wood planks for the 3 shelf rows (light highlight top + thick bottom edge + soft warm shadow)
	for i in range(3):
		var plank := Panel.new()
		plank.name = "Plank%d" % i
		var p_sb := StyleBoxFlat.new()
		p_sb.bg_color = Color("#F2CFA4")
		p_sb.border_color = Color("#6E4836")
		p_sb.border_width_top = 3
		p_sb.border_width_bottom = 6
		p_sb.set_corner_radius_all(8)
		p_sb.shadow_color = Color("#5C403B", 0.18)
		p_sb.shadow_size = 5
		p_sb.shadow_offset = Vector2(0, 4)
		plank.add_theme_stylebox_override("panel", p_sb)
		plank.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shop_shelf_frame.add_child(plank)

	_shop_grid = GridContainer.new()
	_shop_grid.columns = 2
	_shop_grid.add_theme_constant_override("h_separation", 22)
	_shop_grid.add_theme_constant_override("v_separation", 40)
	_shop_shelf_frame.add_child(_shop_grid)

	# Awning drop shadow strip + full-width overhanging canopy
	var awn_sh := ColorRect.new()
	awn_sh.name = "AwningShadow"
	awn_sh.color = Color("#5C3528", 0.24)
	awn_sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_shelf_holder.add_child(awn_sh)

	_shop_awning = TextureRect.new()
	_shop_awning.texture = _tex(HUB_DIR + "icons/awning_shop.webp")
	_shop_awning.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shop_awning.stretch_mode = TextureRect.STRETCH_SCALE
	_shop_awning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_shelf_holder.add_child(_shop_awning)

	# Real 2.5D wooden shop shelf artwork (replaces procedural frame when available)
	var shelf_tex := _tex("res://assets/ui/shop_shelf.webp")
	if shelf_tex != null:
		_shop_shelf_art = TextureRect.new()
		_shop_shelf_art.name = "ShopShelfArt"
		_shop_shelf_art.texture = shelf_tex
		_shop_shelf_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_shop_shelf_art.stretch_mode = TextureRect.STRETCH_SCALE
		_shop_shelf_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shop_shelf_holder.add_child(_shop_shelf_art)
		shelf_sh.visible = false
		_shop_shelf_frame.visible = false
		awn_sh.visible = false
		_shop_awning.visible = false
		_shop_shelf_frame.remove_child(_shop_grid)
		_shop_shelf_holder.add_child(_shop_grid)

	_refresh_shop()


func _refresh_shop() -> void:
	for k in _shop_tab_btns.keys():
		_style_sub_tab(_shop_tab_btns[k], str(k) == _shop_sub)
	if _shop_grid == null:
		return
	for ch in _shop_grid.get_children():
		ch.queue_free()

	var items: Array = SHOP_DATA.get(_shop_sub, [])
	for item in items:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(226, 134)
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("#FFFBF4")
		csb.border_color = Color("#B99274")
		csb.border_width_left = 3
		csb.border_width_top = 3
		csb.border_width_right = 3
		csb.border_width_bottom = 5
		csb.set_corner_radius_all(20)
		csb.content_margin_left = 10
		csb.content_margin_right = 10
		csb.content_margin_top = 6
		csb.content_margin_bottom = 8
		csb.shadow_color = Color("#5C403B", 0.14)
		csb.shadow_size = 5
		csb.shadow_offset = Vector2(0, 3)
		card.add_theme_stylebox_override("panel", csb)
		_shop_grid.add_child(card)

		var wrap := Control.new()
		wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(wrap)

		var top_row := HBoxContainer.new()
		top_row.alignment = BoxContainer.ALIGNMENT_CENTER
		top_row.add_theme_constant_override("separation", 8)
		top_row.set_anchors_preset(Control.PRESET_FULL_RECT)
		top_row.offset_top = 4
		top_row.offset_bottom = -16
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(top_row)

		var ic := TextureRect.new()
		ic.texture = _tex(str(item["icon"]))
		ic.custom_minimum_size = Vector2(78, 74)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(ic)

		var name_lbl := Label.new()
		name_lbl.text = str(item["name"])
		name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 21)
		name_lbl.add_theme_color_override("font_color", Color("#5C403B"))
		top_row.add_child(name_lbl)

		if bool(item.get("hot", false)):
			var hot := PanelContainer.new()
			var hsb := StyleBoxFlat.new()
			hsb.bg_color = Color("#DF564F")
			hsb.border_color = Color("#8D2F2A")
			hsb.set_border_width_all(2)
			hsb.set_corner_radius_all(12)
			hsb.content_margin_left = 8
			hsb.content_margin_right = 8
			hsb.content_margin_top = 1
			hsb.content_margin_bottom = 2
			hot.add_theme_stylebox_override("panel", hsb)
			hot.position = Vector2(-12, -14)
			hot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wrap.add_child(hot)
			var hl := Label.new()
			hl.text = "HOT"
			hl.add_theme_font_size_override("font_size", 14)
			hl.add_theme_color_override("font_color", Color.WHITE)
			hot.add_child(hl)

		# 2.5D price button overhanging ~45-50% past the bottom edge of the white card
		var is_yarn := str(item["cur"]) == "yarn"
		var buy_btn := Button.new()
		buy_btn.focus_mode = Control.FOCUS_NONE
		buy_btn.custom_minimum_size = Vector2(148, 44)
		buy_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		buy_btn.offset_left = -74
		buy_btn.offset_right = 74
		buy_btn.offset_top = -14
		buy_btn.offset_bottom = 30
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color("#DCC2FF") if is_yarn else Color("#FFD166")
		bsb.border_color = Color("#5C403B")
		bsb.border_width_left = 3
		bsb.border_width_top = 3
		bsb.border_width_right = 3
		bsb.border_width_bottom = 6
		bsb.set_corner_radius_all(18)
		bsb.shadow_color = Color("#5C403B", 0.22)
		bsb.shadow_size = 4
		bsb.shadow_offset = Vector2(0, 2)
		var bsbh := bsb.duplicate() as StyleBoxFlat
		bsbh.bg_color = bsb.bg_color.lightened(0.08)
		var bsbp := bsb.duplicate() as StyleBoxFlat
		bsbp.bg_color = bsb.bg_color.darkened(0.08)
		bsbp.border_width_bottom = 3
		bsbp.shadow_size = 2
		bsbp.shadow_offset = Vector2(0, 1)
		buy_btn.add_theme_stylebox_override("normal", bsb)
		buy_btn.add_theme_stylebox_override("hover", bsbh)
		buy_btn.add_theme_stylebox_override("pressed", bsbp)
		var it_copy: Dictionary = item
		buy_btn.pressed.connect(func() -> void: _on_buy_item(it_copy))
		wrap.add_child(buy_btn)

		var b_gloss := Panel.new()
		b_gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
		b_gloss.offset_left = 14
		b_gloss.offset_top = 5
		b_gloss.offset_right = -14
		b_gloss.offset_bottom = 10
		b_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(1.0, 0.992, 0.972, 0.50)
		bg_sb.set_corner_radius_all(4)
		b_gloss.add_theme_stylebox_override("panel", bg_sb)
		buy_btn.add_child(b_gloss)

		var bh := HBoxContainer.new()
		bh.alignment = BoxContainer.ALIGNMENT_CENTER
		bh.set_anchors_preset(Control.PRESET_FULL_RECT)
		bh.offset_bottom = -4
		bh.add_theme_constant_override("separation", 6)
		bh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		buy_btn.add_child(bh)

		var cur_ic := TextureRect.new()
		cur_ic.texture = _tex(HUB_DIR + ("icons/icon_yarn.webp" if is_yarn else "icons/icon_fish.webp"))
		cur_ic.custom_minimum_size = Vector2(28, 28)
		cur_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cur_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cur_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bh.add_child(cur_ic)

		var cost_lbl := Label.new()
		cost_lbl.text = str(item["cost"])
		cost_lbl.add_theme_font_size_override("font_size", 21)
		cost_lbl.add_theme_color_override("font_color", Color("#5C403B"))
		bh.add_child(cost_lbl)


func _on_buy_item(item: Dictionary) -> void:
	if not has_node("/root/SaveManager"):
		return
	var cost := int(item["cost"])
	var cur := str(item["cur"])
	var ok := false
	if cur == "fish" and SaveManager.get_fish() >= cost:
		SaveManager.add_fish(-cost, "shop_" + str(item["id"]))
		ok = true
	elif cur == "yarn" and SaveManager.get_yarn() >= cost:
		SaveManager.add_yarn(-cost)
		ok = true
	if not ok:
		if has_node("/root/SoundManager"): SoundManager.play_sfx("sfx_cat_drop_bad")
		toast_requested.emit(SaveManager.tr_text(
			"Không đủ %s!" % ("Cá" if cur == "fish" else "Cuộn len"),
			"Not enough %s!" % ("Fish" if cur == "fish" else "Yarn")
		))
		return
	var give := str(item["give"])
	var qty := int(item["qty"])
	match give:
		"hint", "wand", "catnip": SaveManager.add_booster(give, qty)
		"ticket": SaveManager.add_tickets(qty, "shop")
		"fish": SaveManager.add_fish(qty, "shop_exchange")
		"theme":
			var owned_t: Array = SaveManager.data.get("owned_themes", [])
			var tid := str(item["id"])
			if not owned_t.has(tid):
				owned_t.append(tid)
				SaveManager.data["owned_themes"] = owned_t
				SaveManager.save_data()
			toast_requested.emit(SaveManager.tr_text("Đã mở khóa Theme mới!", "New Theme unlocked!"))
	if has_node("/root/SoundManager"): SoundManager.play_sfx("sfx_coin_collect")
	currency_updated.emit()


# ==============================================================================
# 2. CATS / ALBUM PAGE
# ==============================================================================
func _build_cats_page() -> void:
	_cats_page = Control.new()
	_cats_page.name = "CatsPage"
	_cats_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cats_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cats_page)

	var pq := _make_plaque(_cats_page, "CATS")
	_cats_plaque_sh = pq["shadow"]
	_cats_plaque = pq["plaque"]
	_cats_plaque_lbl = pq["label"]

	_cats_tabs_row = HBoxContainer.new()
	_cats_tabs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cats_tabs_row.add_theme_constant_override("separation", 18)
	_cats_page.add_child(_cats_tabs_row)

	for pair in [["skins", "SKINS"], ["album", "ALBUM"]]:
		var b := Button.new()
		b.text = pair[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(184, 50)
		b.add_theme_font_size_override("font_size", 22)
		var key: String = pair[0]
		b.pressed.connect(func() -> void:
			_cats_sub = key
			if has_node("/root/SoundManager"): SoundManager.play_ui("ui_tab")
			_refresh_cats()
		)
		_cats_tabs_row.add_child(b)
		_cats_tab_btns[key] = b

	_album_holder = Control.new()
	_album_holder.name = "AlbumHolder"
	_album_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cats_page.add_child(_album_holder)

	_album_book = NinePatchRect.new()
	var new_book := _tex("res://assets/ui/cats_album_book.webp")
	_album_book.texture = new_book if new_book != null else _tex(HUB_DIR + "album/album_book_open.webp")
	# Protect top spiral rings & paw corners, bottom spine, and left/right edges from stretching
	_album_book.patch_margin_left = 112
	_album_book.patch_margin_right = 74
	_album_book.patch_margin_top = 104
	_album_book.patch_margin_bottom = 94
	_album_book.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	_album_book.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	_album_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_holder.add_child(_album_book)

	# No fake CCC rings when cats_album_book.webp already has real 3D spiral rings
	_album_rings.clear()

	_album_content = Control.new()
	_album_content.name = "AlbumContent"
	_album_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_holder.add_child(_album_content)

	# Header bar inside book: swallowtail ribbon + glossy progress bar + 2.5D overhanging chest CLAIM button
	var hdr := HBoxContainer.new()
	hdr.name = "AlbumHeader"
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 12)
	_album_content.add_child(hdr)

	var ribbon_box := _SwallowtailRibbon.new()
	ribbon_box.name = "SetRibbon"
	ribbon_box.custom_minimum_size = Vector2(152, 58)
	ribbon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ribbon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(ribbon_box)

	_album_set_lbl = Label.new()
	_album_set_lbl.text = "BAKERY\n4/6"
	_album_set_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_album_set_lbl.offset_left = 8
	_album_set_lbl.offset_right = -20
	_album_set_lbl.offset_top = 2
	_album_set_lbl.offset_bottom = -4
	_album_set_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_album_set_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		_album_set_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	_album_set_lbl.add_theme_font_size_override("font_size", 16)
	_album_set_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	ribbon_box.add_child(_album_set_lbl)

	var prog_track := Panel.new()
	prog_track.custom_minimum_size = Vector2(168, 28)
	prog_track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prog_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pt_sb := StyleBoxFlat.new()
	pt_sb.bg_color = Color("#DFCBB3")
	pt_sb.border_color = Color("#5C403B")
	pt_sb.border_width_left = 2
	pt_sb.border_width_top = 3
	pt_sb.border_width_right = 2
	pt_sb.border_width_bottom = 2
	pt_sb.set_corner_radius_all(14)
	prog_track.add_theme_stylebox_override("panel", pt_sb)
	hdr.add_child(prog_track)

	_album_prog_fill = Panel.new()
	var pf_sb := StyleBoxFlat.new()
	pf_sb.bg_color = Color("#6BD17D")
	pf_sb.set_corner_radius_all(11)
	_album_prog_fill.add_theme_stylebox_override("panel", pf_sb)
	_album_prog_fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_album_prog_fill.anchor_right = 0.66
	_album_prog_fill.offset_left = 3
	_album_prog_fill.offset_top = 3
	_album_prog_fill.offset_right = -3
	_album_prog_fill.offset_bottom = -3
	_album_prog_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog_track.add_child(_album_prog_fill)

	var pf_gloss := Panel.new()
	var pfg_sb := StyleBoxFlat.new()
	pfg_sb.bg_color = Color(1.0, 1.0, 1.0, 0.45)
	pfg_sb.set_corner_radius_all(5)
	pf_gloss.add_theme_stylebox_override("panel", pfg_sb)
	pf_gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	pf_gloss.offset_left = 6
	pf_gloss.offset_top = 3
	pf_gloss.offset_right = -6
	pf_gloss.offset_bottom = 9
	pf_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_prog_fill.add_child(pf_gloss)

	_album_claim_btn = Button.new()
	_album_claim_btn.text = ""
	_album_claim_btn.focus_mode = Control.FOCUS_NONE
	_album_claim_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_album_claim_btn.custom_minimum_size = Vector2(102, 66)
	_album_claim_btn.pressed.connect(_on_album_claim_pressed)
	hdr.add_child(_album_claim_btn)

	# Rotating sunburst halo behind the chest when Ready to Claim
	var sunburst := _SunburstHalo.new()
	sunburst.name = "SunburstHalo"
	sunburst.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sunburst.offset_left = -46
	sunburst.offset_top = -36
	sunburst.offset_right = 46
	sunburst.offset_bottom = 56
	sunburst.show_behind_parent = true
	sunburst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_claim_btn.add_child(sunburst)

	var c_gloss := Panel.new()
	c_gloss.name = "ClaimGloss"
	var cgl_sb := StyleBoxFlat.new()
	cgl_sb.bg_color = Color(1.0, 0.992, 0.972, 0.50)
	cgl_sb.set_corner_radius_all(5)
	c_gloss.add_theme_stylebox_override("panel", cgl_sb)
	c_gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
	c_gloss.offset_left = 10
	c_gloss.offset_top = 5
	c_gloss.offset_right = -10
	c_gloss.offset_bottom = 11
	c_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_claim_btn.add_child(c_gloss)

	# Chest icon protruding slightly above top edge of CLAIM button
	var chest_ic := TextureRect.new()
	chest_ic.name = "ChestIcon"
	chest_ic.texture = _tex(HUB_DIR + "map/chest_closed.webp")
	chest_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chest_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chest_ic.set_anchors_preset(Control.PRESET_CENTER_TOP)
	chest_ic.offset_left = -28
	chest_ic.offset_top = -18
	chest_ic.offset_right = 28
	chest_ic.offset_bottom = 34
	chest_ic.pivot_offset = Vector2(28, 30)
	chest_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_claim_btn.add_child(chest_ic)

	# Twinkling 4-pt stars + shine sweep overlay for Ready state
	var ready_fx := _ChestReadyFX.new()
	ready_fx.name = "ReadyFX"
	ready_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	ready_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_claim_btn.add_child(ready_fx)

	# Star burst particles on claim!
	var burst := CPUParticles2D.new()
	burst.name = "ClaimBurst"
	burst.position = Vector2(51, 14)
	burst.one_shot = true
	burst.emitting = false
	burst.amount = 18
	burst.lifetime = 0.75
	burst.explosiveness = 0.92
	burst.spread = 180.0
	burst.initial_velocity_min = 65.0
	burst.initial_velocity_max = 155.0
	burst.gravity = Vector2(0, 190)
	burst.scale_amount_min = 4.0
	burst.scale_amount_max = 8.5
	burst.color = Color("#FFD166")
	_album_claim_btn.add_child(burst)

	var cl_lbl := Label.new()
	cl_lbl.name = "ClaimTxt"
	cl_lbl.text = "CLAIM"
	cl_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cl_lbl.offset_top = -30
	cl_lbl.offset_bottom = -6
	cl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		cl_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	cl_lbl.add_theme_font_size_override("font_size", 15)
	cl_lbl.add_theme_color_override("font_color", Color.WHITE)
	cl_lbl.add_theme_color_override("font_outline_color", Color("#5C403B"))
	cl_lbl.add_theme_constant_override("outline_size", 5)
	cl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_claim_btn.add_child(cl_lbl)
	_album_claim_btn.set_meta("txt_lbl", cl_lbl)
	_album_claim_btn.set_meta("sunburst", sunburst)
	_album_claim_btn.set_meta("chest", chest_ic)
	_album_claim_btn.set_meta("ready_fx", ready_fx)
	_album_claim_btn.set_meta("burst", burst)
	_album_claim_btn.set_meta("gloss", c_gloss)

	# Floating 1-line preview / reward toast pill inside album page
	_album_toast_pill = PanelContainer.new()
	_album_toast_pill.name = "AlbumToast"
	var ts_sb := StyleBoxFlat.new()
	ts_sb.bg_color = Color("#FFF9EE", 0.98)
	ts_sb.border_color = Color("#5C403B")
	ts_sb.border_width_left = 2
	ts_sb.border_width_top = 2
	ts_sb.border_width_right = 2
	ts_sb.border_width_bottom = 4
	ts_sb.set_corner_radius_all(16)
	ts_sb.content_margin_left = 16
	ts_sb.content_margin_right = 16
	ts_sb.content_margin_top = 6
	ts_sb.content_margin_bottom = 7
	ts_sb.shadow_color = Color("#5C403B", 0.22)
	ts_sb.shadow_size = 5
	ts_sb.shadow_offset = Vector2(0, 3)
	_album_toast_pill.add_theme_stylebox_override("panel", ts_sb)
	_album_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_toast_pill.visible = false
	_album_toast_pill.z_index = 10
	_album_content.add_child(_album_toast_pill)

	_album_toast_lbl = Label.new()
	_album_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_album_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		_album_toast_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	_album_toast_lbl.add_theme_font_size_override("font_size", 17)
	_album_toast_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	_album_toast_pill.add_child(_album_toast_lbl)

	_album_grid = GridContainer.new()
	_album_grid.name = "AlbumGrid"
	_album_grid.columns = 3
	_album_grid.add_theme_constant_override("h_separation", 14)
	_album_grid.add_theme_constant_override("v_separation", 14)
	_album_content.add_child(_album_grid)

	_album_nav_row = HBoxContainer.new()
	_album_nav_row.name = "NavRow"
	_album_nav_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_album_nav_row.add_theme_constant_override("separation", 18)
	_album_content.add_child(_album_nav_row)

	_album_prev_btn = _make_album_arrow_btn(true)
	_album_prev_btn.pressed.connect(func() -> void:
		if _album_page_idx > 0:
			_album_page_idx -= 1
			if has_node("/root/SoundManager"): SoundManager.play_ui("ui_tab")
			_refresh_cats()
	)
	_album_nav_row.add_child(_album_prev_btn)

	var mid_pager := VBoxContainer.new()
	mid_pager.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_pager.add_theme_constant_override("separation", 4)
	_album_nav_row.add_child(mid_pager)

	_album_dots_row = HBoxContainer.new()
	_album_dots_row.name = "DotsRow"
	_album_dots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_album_dots_row.add_theme_constant_override("separation", 10)
	mid_pager.add_child(_album_dots_row)

	for i in range(ALBUM_SETS.size()):
		var dot_btn := Button.new()
		dot_btn.custom_minimum_size = Vector2(18, 18)
		dot_btn.focus_mode = Control.FOCUS_NONE
		var idx := i
		dot_btn.pressed.connect(func() -> void:
			_album_page_idx = idx
			if has_node("/root/SoundManager"): SoundManager.play_ui("ui_tab")
			_refresh_cats()
		)
		_album_dots_row.add_child(dot_btn)

	_album_page_lbl = Label.new()
	_album_page_lbl.name = "PageLbl"
	_album_page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		_album_page_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	_album_page_lbl.add_theme_font_size_override("font_size", 18)
	_album_page_lbl.add_theme_color_override("font_color", Color("#7B6050"))
	mid_pager.add_child(_album_page_lbl)

	_album_next_btn = _make_album_arrow_btn(false)
	_album_next_btn.pressed.connect(func() -> void:
		if _album_page_idx < ALBUM_SETS.size() - 1:
			_album_page_idx += 1
			if has_node("/root/SoundManager"): SoundManager.play_ui("ui_tab")
			_refresh_cats()
	)
	_album_nav_row.add_child(_album_next_btn)

	# SKINS sub-view inside the same cozy scrapbook right page
	_build_skins_view()

	_refresh_cats()


func _refresh_cats() -> void:
	if _active_tab != "cats":
		return
	for k in _cats_tab_btns.keys():
		_style_sub_tab(_cats_tab_btns[k], str(k) == _cats_sub)
	if _album_content == null:
		return
	var is_album := (_cats_sub == "album")
	_album_content.visible = is_album
	if _skins_root != null:
		_skins_root.visible = not is_album
	if is_album:
		_refresh_album_page()
	else:
		_refresh_skins_view()


func _refresh_album_page() -> void:
	if _active_tab != "cats" or _cats_sub != "album":
		return
	var set_info: Dictionary = ALBUM_SETS[_album_page_idx]
	var preview_only := bool(set_info.get("preview_only", false))
	var items: Array = set_info["items"]
	var unlocked_cnt := 0
	for it in items:
		if bool(it["unlocked"]):
			unlocked_cnt += 1
	_album_set_lbl.text = "%s\n%d/%d" % [str(set_info["name"]), unlocked_cnt, items.size()]
	var ratio := float(unlocked_cnt) / maxf(1.0, float(items.size()))
	_album_prog_fill.visible = ratio > 0.0
	_album_prog_fill.anchor_right = clampf(ratio, 0.06, 1.0)
	var set_name := str(set_info["name"])
	var claimed := (has_node("/root/SaveManager") and SaveManager.is_album_set_claimed(set_name)) or bool(_album_claimed_sets.get(_album_page_idx, false))
	var ready := (unlocked_cnt >= items.size()) and not claimed
	_apply_album_claim_visual("claimed" if claimed else ("ready" if ready else "locked"))
	if preview_only:
		_album_claim_btn.get_meta("txt_lbl").text = SaveManager.tr_text("S\u1ef0 KI\u1ec6N", "EVENT")
	_album_page_lbl.text = "%d/%d" % [_album_page_idx + 1, ALBUM_SETS.size()]
	if _album_prev_btn != null:
		_album_prev_btn.disabled = (_album_page_idx <= 0)
		_album_prev_btn.modulate.a = 0.45 if _album_prev_btn.disabled else 1.0
	if _album_next_btn != null:
		_album_next_btn.disabled = (_album_page_idx >= ALBUM_SETS.size() - 1)
		_album_next_btn.modulate.a = 0.45 if _album_next_btn.disabled else 1.0

	for i in range(_album_dots_row.get_child_count()):
		var db := _album_dots_row.get_child(i) as Button
		var dsb := StyleBoxFlat.new()
		dsb.set_corner_radius_all(9)
		dsb.bg_color = Color("#8E6550") if i == _album_page_idx else Color("#D8C2B0")
		dsb.border_color = Color("#5F4132") if i == _album_page_idx else Color("#BEA490")
		dsb.set_border_width_all(2)
		db.add_theme_stylebox_override("normal", dsb)
		db.add_theme_stylebox_override("hover", dsb)
		db.add_theme_stylebox_override("pressed", dsb)

	for ch in _album_grid.get_children():
		ch.queue_free()
	for it in items:
		var unl := bool(it["unlocked"])
		var card := Panel.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(148, 142)
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("#FFFBF4") if unl else Color("#C7B6E2")
		csb.border_color = Color("#B99274") if unl else Color("#7D65A6")
		csb.border_width_left = 3
		csb.border_width_top = 3
		csb.border_width_right = 3
		csb.border_width_bottom = 6
		csb.set_corner_radius_all(20)
		csb.shadow_color = Color("#5C403B", 0.14)
		csb.shadow_size = 5
		csb.shadow_offset = Vector2(0, 3)
		card.add_theme_stylebox_override("panel", csb)
		_album_grid.add_child(card)

		if unl or preview_only:
			# Clipped inner container so cat paws/tails/hats NEVER overflow outside the card frame
			var clip_box := Panel.new()
			var clip_sb := StyleBoxFlat.new()
			clip_sb.bg_color = Color.WHITE
			clip_sb.set_corner_radius_all(16)
			clip_box.add_theme_stylebox_override("panel", clip_sb)
			clip_box.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
			clip_box.set_anchors_preset(Control.PRESET_FULL_RECT)
			clip_box.offset_left = 4
			clip_box.offset_top = 4
			clip_box.offset_right = -4
			clip_box.offset_bottom = -7
			clip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(clip_box)

			var pic := _add_thumbnail(clip_box, it.cat_id, it.skin_preset_id, it.get("album_portrait", ""))
			pic.offset_left = 9
			pic.offset_top = 16
			pic.offset_right = -9
			pic.offset_bottom = -8

			var rar := str(it["rarity"])
			var badge := TextureRect.new()
			badge.texture = _tex(HUB_DIR + ("icons/badge_heart_r.webp" if rar == "R" else "icons/badge_star_sr.webp"))
			badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			badge.custom_minimum_size = Vector2(48, 46)
			badge.position = Vector2(-10, -10)
			badge.size = Vector2(48, 46)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(badge)

			var bl := Label.new()
			bl.text = rar
			bl.set_anchors_preset(Control.PRESET_FULL_RECT)
			bl.offset_top = -2
			bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
				bl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
			bl.add_theme_font_size_override("font_size", 17)
			bl.add_theme_color_override("font_color", Color.WHITE)
			bl.add_theme_color_override("font_outline_color", Color("#5C403B"))
			bl.add_theme_constant_override("outline_size", 5)
			badge.add_child(bl)
		else:
			var sil := TextureRect.new()
			sil.texture = _tex(HUB_DIR + "album/cat_silhouette.webp")
			sil.set_anchors_preset(Control.PRESET_FULL_RECT)
			sil.offset_left = 20
			sil.offset_top = 14
			sil.offset_right = -20
			sil.offset_bottom = -16
			sil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			sil.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			sil.modulate = Color("#8C79AE", 0.88)
			sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(sil)

			var q := Label.new()
			q.text = "?"
			q.set_anchors_preset(Control.PRESET_FULL_RECT)
			q.offset_top = -6
			q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
				q.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
			q.add_theme_font_size_override("font_size", 44)
			q.add_theme_color_override("font_color", Color("#F8F4FF"))
			card.add_child(q)

			# Soft lavender-white lock icon matching the locked card palette
			var lk := _PurpleLockIcon.new()
			lk.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
			lk.offset_left = 10
			lk.offset_top = -42
			lk.offset_right = 38
			lk.offset_bottom = -10
			lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(lk)


# Cache a single still per outfit. Only the large wardrobe preview stays animated.
const THUMB_SIDE := 192
const THUMB_LIMIT := 30
var _thumb_cache: Dictionary = {}
var _thumb_queue: Dictionary = {}
var _thumb_busy := false


func _add_thumbnail(holder: Control, cat_id: String, preset_id: String, portrait: String = "") -> TextureRect:
	var pic := TextureRect.new()
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(pic)
	if portrait != "" and ResourceLoader.exists(portrait):
		pic.texture = _tex(portrait)
		return pic
	var key := cat_id + "/" + preset_id
	if _thumb_cache.has(key):
		pic.texture = _thumb_cache[key]
		return pic
	if not _thumb_queue.has(key):
		_thumb_queue[key] = []
	_thumb_queue[key].append(pic)
	if not _thumb_busy:
		_thumb_busy = true
		_render_thumbnails.call_deferred()
	return pic


func _render_thumbnails() -> void:
	# One offscreen pass per frame. Drop requests from pages already left.
	while not _thumb_queue.is_empty():
		var key := str(_thumb_queue.keys()[0])
		var targets: Array = _thumb_queue[key]
		if not targets.any(_needs_thumbnail):
			_thumb_queue.erase(key)
			continue
		var ids := key.split("/", true, 1)
		var shape := str(_get_cat_roster_entry(ids[0]).shape_id)
		var piece := _spawn_static_cat_preview(ids[0], shape, ids[1])
		var vp := SubViewport.new()
		vp.size = Vector2i(THUMB_SIDE, THUMB_SIDE)
		vp.disable_3d = true
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		vp.add_child(piece)
		piece.shadow_anchor.hide()
		# Leave room for the cape outside Cream's single cell before cropping.
		var cape := ids[0] == "cream_1x1" and ids[1] == "superhero_squad"
		_fit_cat_in_box(piece, Vector2(vp.size), 0.54 if cape else 0.71, 0.55)
		await RenderingServer.frame_post_draw
		var image := vp.get_texture().get_image()
		vp.queue_free()
		_thumb_queue.erase(key)
		if image == null or image.is_empty():
			continue
		var bounds := image.get_used_rect()
		if not bounds.has_area():
			continue
		var tex := ImageTexture.create_from_image(image.get_region(bounds))
		if _thumb_cache.size() >= THUMB_LIMIT:
			_thumb_cache.erase(_thumb_cache.keys()[0])
		_thumb_cache[key] = tex
		for pic in targets:
			if _needs_thumbnail(pic):
				pic.texture = tex
	_thumb_busy = false


func _needs_thumbnail(pic: Variant) -> bool:
	return is_instance_valid(pic) and pic.is_visible_in_tree() and not pic.is_queued_for_deletion()


func _spawn_static_cat_preview(cat_id: String, shape_id: String, preset_id: String, animated: bool = false) -> CatPiece:
	var piece := CAT_PIECE_SCRIPT.new() as CatPiece
	piece.setup({"id": cat_id + "_prev", "shape_id": shape_id, "skin_id": cat_id}, 80.0, false)
	piece.apply_skin_preset(preset_id if preset_id != "" else "default")
	if piece.overlay_ui != null:
		piece.overlay_ui.visible = false
	if piece.status_bubble != null:
		piece.status_bubble.visible = false
	if not animated:
		piece.set_process(false)
	return piece


func _fit_cat_in_box(piece: CatPiece, box_sz: Vector2, pad_ratio: float = 0.72, y_anchor: float = 0.54) -> void:
	if piece == null or not is_instance_valid(piece) or box_sz.x <= 4.0 or box_sz.y <= 4.0:
		return
	var p_sz := piece.get_pixel_size()
	var s := minf((box_sz.x * pad_ratio) / maxf(1.0, p_sz.x), (box_sz.y * pad_ratio) / maxf(1.0, p_sz.y))
	piece.scale = Vector2(s, s)
	piece.position = Vector2(box_sz.x * 0.5, box_sz.y * y_anchor) - piece.get_local_center() * s


func _get_cat_roster_entry(cat_id: String) -> Dictionary:
	for r in CAT_ROSTER:
		if str(r["id"]) == cat_id:
			return r
	return CAT_ROSTER[0]


func _get_skin_catalog_entry(preset_id: String) -> Dictionary:
	for s in SKIN_CATALOG:
		if str(s["id"]) == preset_id:
			return s
	return SKIN_CATALOG[0]


func _get_effective_equipped_preset(cat_id: String) -> String:
	var eq := SaveManager.get_equipped_preset(cat_id) if has_node("/root/SaveManager") else ""
	return eq if eq != "" else "default"


func _build_skins_view() -> void:
	_skins_root = Control.new()
	_skins_root.name = "SkinsRoot"
	_skins_root.visible = false
	_skins_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_album_holder.add_child(_skins_root)

	# 1. Top 5-cat selector strip
	_skins_cat_strip = HBoxContainer.new()
	_skins_cat_strip.name = "CatStrip"
	_skins_cat_strip.alignment = BoxContainer.ALIGNMENT_CENTER
	_skins_cat_strip.add_theme_constant_override("separation", 8)
	_skins_root.add_child(_skins_cat_strip)

	# 2. Large interactive Preview stage
	_skins_preview_card = Panel.new()
	_skins_preview_card.name = "PreviewCard"
	_skins_preview_card.clip_contents = true
	var pv_sb := StyleBoxFlat.new()
	pv_sb.bg_color = Color("#FFFBF4")
	pv_sb.border_color = Color("#C29E80")
	pv_sb.border_width_left = 3
	pv_sb.border_width_top = 3
	pv_sb.border_width_right = 3
	pv_sb.border_width_bottom = 6
	pv_sb.set_corner_radius_all(20)
	pv_sb.shadow_color = Color("#5C403B", 0.12)
	pv_sb.shadow_size = 4
	pv_sb.shadow_offset = Vector2(0, 2)
	_skins_preview_card.add_theme_stylebox_override("panel", pv_sb)
	_skins_root.add_child(_skins_preview_card)

	_skins_preview_stage = Control.new()
	_skins_preview_stage.name = "PreviewStage"
	_skins_preview_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_skins_preview_stage.offset_top = 34
	_skins_preview_stage.offset_bottom = -8
	_skins_preview_stage.clip_contents = true
	_skins_preview_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_skins_preview_stage.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skins_preview_stage.gui_input.connect(func(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			_trigger_preview_cat_react()
	)
	_skins_preview_card.add_child(_skins_preview_stage)

	_skins_preview_title = Label.new()
	_skins_preview_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_skins_preview_title.offset_left = 14
	_skins_preview_title.offset_top = 8
	_skins_preview_title.offset_right = -132
	_skins_preview_title.offset_bottom = 36
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		_skins_preview_title.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	_skins_preview_title.add_theme_font_size_override("font_size", 18)
	_skins_preview_title.add_theme_color_override("font_color", Color("#5C403B"))
	_skins_preview_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skins_preview_card.add_child(_skins_preview_title)

	_skins_preview_pill = PanelContainer.new()
	_skins_preview_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_skins_preview_pill.offset_left = -126
	_skins_preview_pill.offset_top = 7
	_skins_preview_pill.offset_right = -10
	_skins_preview_pill.offset_bottom = 35
	_skins_preview_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skins_preview_card.add_child(_skins_preview_pill)

	_skins_preview_pill_lbl = Label.new()
	_skins_preview_pill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skins_preview_pill_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		_skins_preview_pill_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	_skins_preview_pill_lbl.add_theme_font_size_override("font_size", 13)
	_skins_preview_pill_lbl.add_theme_color_override("font_color", Color.WHITE)
	_skins_preview_pill.add_child(_skins_preview_pill_lbl)

	_skins_preview_dashed = _DashedPreviewBorder.new()
	_skins_preview_dashed.set_anchors_preset(Control.PRESET_FULL_RECT)
	_skins_preview_dashed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skins_preview_dashed.visible = false
	_skins_preview_card.add_child(_skins_preview_dashed)

	_skins_equip_burst = CPUParticles2D.new()
	_skins_equip_burst.one_shot = true
	_skins_equip_burst.emitting = false
	_skins_equip_burst.amount = 14
	_skins_equip_burst.lifetime = 0.65
	_skins_equip_burst.explosiveness = 0.90
	_skins_equip_burst.spread = 180.0
	_skins_equip_burst.initial_velocity_min = 60.0
	_skins_equip_burst.initial_velocity_max = 135.0
	_skins_equip_burst.gravity = Vector2(0, 160)
	_skins_equip_burst.scale_amount_min = 4.0
	_skins_equip_burst.scale_amount_max = 8.0
	_skins_equip_burst.color = Color("#FFD166")
	_skins_preview_stage.add_child(_skins_equip_burst)

	# 3. Scrollable 2-column skin cards grid
	_skins_cards_scroll = ScrollContainer.new()
	_skins_cards_scroll.name = "SkinsCardsScroll"
	_skins_cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_skins_root.add_child(_skins_cards_scroll)

	_skins_cards_grid = GridContainer.new()
	_skins_cards_grid.columns = 2
	_skins_cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skins_cards_grid.add_theme_constant_override("h_separation", 12)
	_skins_cards_grid.add_theme_constant_override("v_separation", 12)
	_skins_cards_scroll.add_child(_skins_cards_grid)

	# Equip toast pill
	_skins_toast_pill = PanelContainer.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#FFF9EE", 0.98)
	tsb.border_color = Color("#5C403B")
	tsb.border_width_left = 2
	tsb.border_width_top = 2
	tsb.border_width_right = 2
	tsb.border_width_bottom = 4
	tsb.set_corner_radius_all(16)
	tsb.content_margin_left = 14
	tsb.content_margin_right = 14
	tsb.content_margin_top = 5
	tsb.content_margin_bottom = 6
	_skins_toast_pill.add_theme_stylebox_override("panel", tsb)
	_skins_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skins_toast_pill.visible = false
	_skins_toast_pill.z_index = 10
	_skins_root.add_child(_skins_toast_pill)

	_skins_toast_lbl = Label.new()
	_skins_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		_skins_toast_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	_skins_toast_lbl.add_theme_font_size_override("font_size", 16)
	_skins_toast_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	_skins_toast_pill.add_child(_skins_toast_lbl)


func _relayout_skins_view() -> void:
	if _skins_root == null:
		return
	var sz := _skins_root.size
	if sz.x <= 10.0 or sz.y <= 10.0:
		return
	var strip_h := 74.0
	_skins_cat_strip.position = Vector2(0, 0)
	_skins_cat_strip.size = Vector2(sz.x, strip_h)

	var pv_y := strip_h + 10.0
	var pv_h := clampf(sz.y * 0.34, 148.0, 178.0)
	_skins_preview_card.position = Vector2(0, pv_y)
	_skins_preview_card.size = Vector2(sz.x, pv_h)
	if _skins_preview_cat != null and is_instance_valid(_skins_preview_cat):
		# Wings and capes extend beyond the long cat's single row of cells.
		var wide := _skins_preview_preset in ["christmas_cozy", "superhero_squad"] and _skins_selected_cat == "white_1x3"
		var scarf := _skins_preview_preset == "superhero_squad" and _skins_selected_cat == "calico_1x2"
		_fit_cat_in_box(_skins_preview_cat, _skins_preview_stage.size, 0.50 if wide else 0.72, 0.50 if wide or scarf else 0.56)
	if _skins_equip_burst != null:
		_skins_equip_burst.position = _skins_preview_stage.size * 0.5

	var grid_y := pv_y + pv_h + 10.0
	_skins_cards_scroll.position = Vector2(0, grid_y)
	_skins_cards_scroll.size = Vector2(sz.x, maxf(120.0, sz.y - grid_y))

	if _skins_toast_pill != null:
		_skins_toast_pill.position = Vector2(24, pv_y + pv_h - 34)
		_skins_toast_pill.size = Vector2(sz.x - 48, 36)


func _sync_preview_motion() -> void:
	if is_instance_valid(_skins_preview_cat):
		_skins_preview_cat.set_process(_skins_preview_cat.is_visible_in_tree())


func _trigger_preview_cat_react() -> void:
	if _skins_preview_cat != null and is_instance_valid(_skins_preview_cat):
		_skins_preview_cat.set_anim_state(CatPiece.AnimState.DROP_INVALID)
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("sfx_cat_purr_happy")


func _show_skins_toast(msg: String) -> void:
	if _skins_toast_pill == null or _skins_toast_lbl == null:
		return
	if _skins_toast_tween != null and _skins_toast_tween.is_valid():
		_skins_toast_tween.kill()
	_skins_toast_lbl.text = msg
	_skins_toast_pill.visible = true
	_skins_toast_pill.modulate.a = 0.0
	_skins_toast_tween = create_tween()
	_skins_toast_tween.tween_property(_skins_toast_pill, "modulate:a", 1.0, 0.16)
	_skins_toast_tween.tween_interval(2.0)
	_skins_toast_tween.tween_property(_skins_toast_pill, "modulate:a", 0.0, 0.25)
	_skins_toast_tween.tween_callback(func() -> void:
		if _skins_toast_pill != null:
			_skins_toast_pill.visible = false
	)


func _refresh_skins_view() -> void:
	if _skins_root == null:
		return
	var equipped_cur := _get_effective_equipped_preset(_skins_selected_cat)
	if _skins_preview_preset == "":
		_skins_preview_preset = equipped_cur

	# 1. Rebuild 5-cat selector strip with live equipped skins + dressed dot badge
	for ch in _skins_cat_strip.get_children():
		ch.queue_free()
	for r in CAT_ROSTER:
		var cid := str(r["id"])
		var eq_pr := _get_effective_equipped_preset(cid)
		var is_sel := (cid == _skins_selected_cat)
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 72)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#FFF4D4") if is_sel else Color("#FFFBF4")
		sb.border_color = Color("#E09428") if is_sel else Color("#C29E80")
		sb.border_width_left = 3
		sb.border_width_top = 3
		sb.border_width_right = 3
		sb.border_width_bottom = 6 if is_sel else 4
		sb.set_corner_radius_all(16)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		var cid_copy := cid
		btn.pressed.connect(func() -> void:
			_skins_selected_cat = cid_copy
			_skins_preview_preset = _get_effective_equipped_preset(cid_copy)
			if has_node("/root/SoundManager"): SoundManager.play_sfx("sfx_ui_click")
			_refresh_skins_view()
		)
		_skins_cat_strip.add_child(btn)

		var clip_c := Control.new()
		clip_c.set_anchors_preset(Control.PRESET_FULL_RECT)
		clip_c.offset_left = 4
		clip_c.offset_top = 4
		clip_c.offset_right = -4
		clip_c.offset_bottom = -6
		clip_c.clip_contents = true
		clip_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(clip_c)

		_add_thumbnail(clip_c, cid, eq_pr)

		# Mini colored dot badge at top-right if cat wears a non-default skin
		if eq_pr != "default":
			var dot := Panel.new()
			var dsb := StyleBoxFlat.new()
			dsb.bg_color = Color("#4BB574")
			dsb.border_color = Color.WHITE
			dsb.set_border_width_all(2)
			dsb.set_corner_radius_all(8)
			dot.add_theme_stylebox_override("panel", dsb)
			dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			dot.offset_left = -16
			dot.offset_top = 4
			dot.offset_right = -4
			dot.offset_bottom = 16
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(dot)

	# 2. Rebuild Large Animated Preview Cat
	for ch in _skins_preview_stage.get_children():
		if ch != _skins_equip_burst:
			ch.queue_free()
	var cat_info := _get_cat_roster_entry(_skins_selected_cat)
	var skin_info := _get_skin_catalog_entry(_skins_preview_preset)
	_skins_preview_cat = _spawn_static_cat_preview(_skins_selected_cat, str(cat_info["shape_id"]), _skins_preview_preset, true)
	_skins_preview_stage.add_child(_skins_preview_cat)
	_skins_preview_cat.visibility_changed.connect(_sync_preview_motion)
	_skins_preview_stage.move_child(_skins_preview_cat, 0)

	var cat_name := SaveManager.tr_text(str(cat_info["name_vi"]), str(cat_info["name_en"]))
	var skin_name := SaveManager.tr_text(str(skin_info["name_vi"]), str(skin_info["name_en"]))
	_skins_preview_title.text = "%s · %s" % [cat_name, skin_name]

	var is_eq_now := (_skins_preview_preset == equipped_cur)
	var is_locked_pv := not bool(skin_info.get("owned", true))
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#4BB574") if is_eq_now else (Color("#9B82C4") if is_locked_pv else Color("#E89D38"))
	psb.set_corner_radius_all(12)
	psb.content_margin_left = 10
	psb.content_margin_right = 10
	psb.content_margin_top = 3
	psb.content_margin_bottom = 3
	_skins_preview_pill.add_theme_stylebox_override("panel", psb)
	_skins_preview_pill_lbl.text = SaveManager.tr_text("ĐANG MẶC", "EQUIPPED") if is_eq_now else SaveManager.tr_text("XEM THỬ", "PREVIEW")
	_skins_preview_dashed.visible = is_locked_pv

	# 3. Rebuild 2-column Skin Cards Grid (3 states: Equipped / Owned / Locked)
	for ch in _skins_cards_grid.get_children():
		ch.queue_free()
	for s in SKIN_CATALOG:
		var sid := str(s["id"])
		var owned := bool(s.get("owned", true))
		var is_eq := (sid == equipped_cur)
		var is_pv := (sid == _skins_preview_preset)
		var card := Panel.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 128)
		var csb := StyleBoxFlat.new()
		if is_eq:
			csb.bg_color = Color("#FFF6DF")
			csb.border_color = Color("#4BB574")
		elif not owned:
			csb.bg_color = Color("#CFC0E6")
			csb.border_color = Color("#7D65A6")
		else:
			csb.bg_color = Color("#FFFBF4")
			csb.border_color = Color("#E09428") if is_pv else Color("#5C403B")
		csb.border_width_left = 3
		csb.border_width_top = 3
		csb.border_width_right = 3
		csb.border_width_bottom = 6
		csb.set_corner_radius_all(18)
		csb.shadow_color = Color("#5C403B", 0.14)
		csb.shadow_size = 4
		csb.shadow_offset = Vector2(0, 2)
		card.add_theme_stylebox_override("panel", csb)
		_skins_cards_grid.add_child(card)

		# Click card body to preview
		var hit_btn := Button.new()
		hit_btn.flat = true
		hit_btn.focus_mode = Control.FOCUS_NONE
		hit_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sid_copy := sid
		hit_btn.pressed.connect(func() -> void:
			_skins_preview_preset = sid_copy
			if has_node("/root/SoundManager"): SoundManager.play_sfx("sfx_ui_click")
			_refresh_skins_view()
		)
		card.add_child(hit_btn)

		# Clipped mini cat preview on left of card
		var thumb_box := Control.new()
		thumb_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
		thumb_box.offset_left = 8
		thumb_box.offset_top = 12
		thumb_box.offset_right = 92
		thumb_box.offset_bottom = 86
		thumb_box.clip_contents = true
		thumb_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(thumb_box)

		var thumb := _add_thumbnail(thumb_box, _skins_selected_cat, sid)
		if not owned:
			thumb.modulate = Color(0.91, 0.87, 0.96, 0.9)

		# Rarity badge (R / SR / SSR) top-left
		var rar := str(s["rarity"])
		var r_badge := PanelContainer.new()
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color("#F06C9B") if rar == "R" else (Color("#9B6FE8") if rar == "SR" else Color("#F5A623"))
		rsb.border_color = Color("#5C403B")
		rsb.set_border_width_all(2)
		rsb.set_corner_radius_all(9)
		rsb.content_margin_left = 6
		rsb.content_margin_right = 6
		rsb.content_margin_top = 1
		rsb.content_margin_bottom = 1
		r_badge.add_theme_stylebox_override("panel", rsb)
		r_badge.position = Vector2(6, 6)
		r_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(r_badge)
		var r_lbl := Label.new()
		r_lbl.text = rar
		if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
			r_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
		r_lbl.add_theme_font_size_override("font_size", 11)
		r_lbl.add_theme_color_override("font_color", Color.WHITE)
		r_lbl.add_theme_color_override("font_outline_color", Color("#5C403B"))
		r_lbl.add_theme_constant_override("outline_size", 3)
		r_badge.add_child(r_lbl)

		# Equipped green checkmark badge top-right
		if is_eq:
			var chk := PanelContainer.new()
			var ch_sb := StyleBoxFlat.new()
			ch_sb.bg_color = Color("#4BB574")
			ch_sb.border_color = Color.WHITE
			ch_sb.set_border_width_all(2)
			ch_sb.set_corner_radius_all(12)
			ch_sb.content_margin_left = 6
			ch_sb.content_margin_right = 6
			chk.add_theme_stylebox_override("panel", ch_sb)
			chk.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			chk.offset_left = -30
			chk.offset_top = 6
			chk.offset_right = -6
			chk.offset_bottom = 28
			chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(chk)
			var cl := Label.new()
			cl.text = "✓"
			if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
				cl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
			cl.add_theme_font_size_override("font_size", 13)
			cl.add_theme_color_override("font_color", Color.WHITE)
			chk.add_child(cl)
		elif not owned:
			var lk := _PurpleLockIcon.new()
			lk.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			lk.offset_left = -32
			lk.offset_top = 6
			lk.offset_right = -8
			lk.offset_bottom = 32
			lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(lk)

		# Skin name on right
		var s_lbl := Label.new()
		s_lbl.text = SaveManager.tr_text(str(s["name_vi"]), str(s["name_en"]))
		s_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
		s_lbl.offset_left = 96
		s_lbl.offset_top = 28
		s_lbl.offset_right = -8
		s_lbl.offset_bottom = 58
		if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
			s_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
		s_lbl.add_theme_font_size_override("font_size", 16)
		s_lbl.add_theme_color_override("font_color", Color("#5C403B") if owned else Color("#513E70"))
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(s_lbl)

		# Bottom action button / source label
		var act := Button.new()
		act.focus_mode = Control.FOCUS_NONE
		act.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		act.offset_left = 10
		act.offset_top = -42
		act.offset_right = -10
		act.offset_bottom = -10
		if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
			act.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
		act.add_theme_font_size_override("font_size", 14)
		var asb := StyleBoxFlat.new()
		asb.border_color = Color("#5C403B")
		asb.border_width_left = 2
		asb.border_width_top = 2
		asb.border_width_right = 2
		asb.border_width_bottom = 4
		asb.set_corner_radius_all(12)
		if is_eq:
			asb.bg_color = Color("#D7ECE0")
			asb.border_color = Color("#4BB574")
			act.text = SaveManager.tr_text("ĐANG MẶC", "EQUIPPED")
			act.disabled = true
			act.add_theme_color_override("font_disabled_color", Color("#3A8A59"))
		elif owned:
			asb.bg_color = Color("#FFD166")
			act.text = SaveManager.tr_text("MẶC", "EQUIP")
			act.add_theme_color_override("font_color", Color("#5C403B"))
			act.pressed.connect(func() -> void:
				_on_equip_skin_card(str(cat_info["shape_id"]), _skins_selected_cat, sid_copy)
			)
		else:
			asb.bg_color = Color("#B5A2D4")
			asb.border_color = Color("#7D65A6")
			act.text = SaveManager.tr_text(str(s["source_vi"]), str(s["source_en"]))
			act.disabled = true
			act.add_theme_color_override("font_disabled_color", Color("#F5EEFF"))
		act.add_theme_stylebox_override("normal", asb)
		act.add_theme_stylebox_override("hover", asb)
		act.add_theme_stylebox_override("pressed", asb)
		act.add_theme_stylebox_override("disabled", asb)
		card.add_child(act)

	_relayout_skins_view()


func _on_equip_skin_card(shape_id: String, cat_id: String, preset_id: String) -> void:
	_skins_preview_preset = preset_id
	if has_node("/root/SaveManager"):
		SaveManager.equip_skin(shape_id, cat_id, preset_id)
	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("sfx_coin_collect")
	_refresh_skins_view()
	_trigger_preview_cat_react()
	if _skins_equip_burst != null:
		_skins_equip_burst.restart()
		_skins_equip_burst.emitting = true
	var cat_info := _get_cat_roster_entry(cat_id)
	var cname := SaveManager.tr_text(str(cat_info["name_vi"]), str(cat_info["name_en"]))
	_show_skins_toast(SaveManager.tr_text("Đã mặc cho %s!" % cname, "Equipped on %s!" % cname))


# ==============================================================================
# 3. RANK PAGE
# ==============================================================================
func _build_rank_page() -> void:
	_rank_page = Control.new()
	_rank_page.name = "RankPage"
	_rank_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rank_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rank_page)

	var pq := _make_plaque(_rank_page, "RANK")
	_rank_plaque_sh = pq["shadow"]
	_rank_plaque = pq["plaque"]
	_rank_plaque_lbl = pq["label"]

	_rank_tabs_row = HBoxContainer.new()
	_rank_tabs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_rank_tabs_row.add_theme_constant_override("separation", 18)
	_rank_page.add_child(_rank_tabs_row)

	for pair in [["global", "GLOBAL"], ["week", "WEEK"]]:
		var b := Button.new()
		b.text = pair[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(184, 50)
		b.add_theme_font_size_override("font_size", 22)
		var key: String = pair[0]
		b.pressed.connect(func() -> void:
			_rank_sub = key
			if has_node("/root/SoundManager"): SoundManager.play_ui("ui_tab")
			_refresh_rank()
		)
		_rank_tabs_row.add_child(b)
		_rank_tab_btns[key] = b

	_rank_podium_holder = Control.new()
	_rank_podium_holder.name = "PodiumHolder"
	_rank_podium_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_page.add_child(_rank_podium_holder)

	_rank_podium_img = TextureRect.new()
	_rank_podium_img.texture = _tex(HUB_DIR + "icons/podium_wood.webp")
	_rank_podium_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rank_podium_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rank_podium_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_podium_holder.add_child(_rank_podium_img)

	# Warm golden radial halo behind trophy body (keeps trophy base cleanly seated on #1 wood)
	var trophy_halo := _TrophyHalo.new()
	trophy_halo.name = "TrophyHalo"
	trophy_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_podium_holder.add_child(trophy_halo)

	# Flat warm brown contact shadow right under trophy base on #1 wood surface
	var trophy_shadow := _TrophyContactShadow.new()
	trophy_shadow.name = "TrophyShadow"
	trophy_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_podium_holder.add_child(trophy_shadow)

	# Trophy seated firmly atop #1 podium center
	var trophy := TextureRect.new()
	trophy.name = "Trophy"
	trophy.texture = _tex(HUB_DIR + "icons/icon_trophy.webp")
	trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_podium_holder.add_child(trophy)

	# 6 crisp pastel 4-pt sparkles twinkling gently around trophy & Top 3 (never blocking faces)
	_rank_fx_items.clear()
	var fx_defs := [
		[Color("#FFD166"), Vector2(-88, -144), 22.0, 0.0],
		[Color("#FF9EC4"), Vector2(82, -138), 18.0, 1.3],
		[Color("#C5A3FF"), Vector2(-128, -96), 16.0, 2.4],
		[Color("#FFD166"), Vector2(126, -90), 17.0, 0.7],
		[Color("#FF9EC4"), Vector2(-238, -28), 16.0, 2.9],
		[Color("#C5A3FF"), Vector2(236, -22), 18.0, 1.8],
	]
	for fd in fx_defs:
		var sp := _PastelSparkle.new()
		sp.sparkle_color = fd[0]
		var sz_f := float(fd[2])
		sp.custom_minimum_size = Vector2(sz_f, sz_f)
		sp.size = Vector2(sz_f, sz_f)
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rank_podium_holder.add_child(sp)
		_rank_fx_items.append({"node": sp, "offset": fd[1], "phase": float(fd[3]), "sz": sz_f})

	# 3 Podium circular clipped close-up avatar + opaque 2.5D medal + thick 2.5D score pill slots
	_rank_podium_slots.clear()
	for i in range(3):
		var slot := Control.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rank_podium_holder.add_child(slot)

		var ring := Panel.new()
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color("#E6F2FA") if i == 1 else Color("#FFF8EE")
		rsb.border_color = Color("#D99B38") if i == 0 else (Color("#8EA4BD") if i == 1 else Color("#B87648"))
		rsb.set_border_width_all(4)
		rsb.set_corner_radius_all(999)
		rsb.shadow_color = Color("#5C403B", 0.20)
		rsb.shadow_size = 5
		rsb.shadow_offset = Vector2(0, 3)
		ring.add_theme_stylebox_override("panel", rsb)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(ring)

		# Strict circular clip mask so NO tail/ears/paws ever protrude outside the ring
		var clip_c := Panel.new()
		var cl_sb := StyleBoxFlat.new()
		cl_sb.bg_color = Color.WHITE
		cl_sb.set_corner_radius_all(999)
		clip_c.add_theme_stylebox_override("panel", cl_sb)
		clip_c.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		clip_c.set_anchors_preset(Control.PRESET_FULL_RECT)
		clip_c.offset_left = 4
		clip_c.offset_top = 4
		clip_c.offset_right = -4
		clip_c.offset_bottom = -4
		clip_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.add_child(clip_c)

		var av := TextureRect.new()
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_c.add_child(av)

		# Opaque crisp 2.5D medal (alpha = 1.0, bold #5C403B outline, ribbon tails on #1)
		var medal := _RankMedalBadge.new()
		medal.rank_idx = i
		medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(medal)

		var pill := PanelContainer.new()
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color("#FFF9EF")
		psb.border_color = Color("#5C403B")
		psb.border_width_left = 2
		psb.border_width_top = 2
		psb.border_width_right = 2
		psb.border_width_bottom = 5
		psb.set_corner_radius_all(16)
		psb.content_margin_left = 10
		psb.content_margin_right = 10
		psb.content_margin_top = 3
		psb.content_margin_bottom = 4
		psb.shadow_color = Color("#5C403B", 0.18)
		psb.shadow_size = 4
		psb.shadow_offset = Vector2(0, 2)
		pill.add_theme_stylebox_override("panel", psb)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(pill)

		var sc_lbl := Label.new()
		sc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
			sc_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
		sc_lbl.add_theme_font_size_override("font_size", 22)
		sc_lbl.add_theme_color_override("font_color", Color("#5C403B"))
		pill.add_child(sc_lbl)

		_rank_podium_slots.append({"slot": slot, "ring": ring, "clip": clip_c, "av": av, "medal": medal, "pill": pill, "score": sc_lbl})

	# Leaderboard warm oak wood frame (full-height docked cleanly above bottom nav)
	_rank_list_frame = PanelContainer.new()
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color("#DFB086")
	lsb.border_color = Color("#5C403B")
	lsb.border_width_left = 4
	lsb.border_width_top = 4
	lsb.border_width_right = 4
	lsb.border_width_bottom = 8
	lsb.set_corner_radius_all(26)
	lsb.set_content_margin_all(14)
	lsb.shadow_color = Color("#5C403B", 0.20)
	lsb.shadow_size = 6
	lsb.shadow_offset = Vector2(0, 4)
	_rank_list_frame.add_theme_stylebox_override("panel", lsb)
	_rank_page.add_child(_rank_list_frame)

	var inner_tray := PanelContainer.new()
	var itsb := StyleBoxFlat.new()
	itsb.bg_color = Color("#C29169")
	itsb.border_color = Color("#7A4F36")
	itsb.set_border_width_all(3)
	itsb.set_corner_radius_all(18)
	itsb.set_content_margin_all(10)
	inner_tray.add_theme_stylebox_override("panel", itsb)
	_rank_list_frame.add_child(inner_tray)

	_rank_list_vbox = VBoxContainer.new()
	_rank_list_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rank_list_vbox.add_theme_constant_override("separation", 10)
	inner_tray.add_child(_rank_list_vbox)

	_refresh_rank()


func _refresh_rank() -> void:
	for k in _rank_tab_btns.keys():
		_style_sub_tab(_rank_tab_btns[k], str(k) == _rank_sub)
	var rd: Dictionary = RANK_DATA.get(_rank_sub, RANK_DATA["global"])
	var top_arr: Array = rd["top"]
	for i in range(3):
		var d: Dictionary = top_arr[i]
		var s: Dictionary = _rank_podium_slots[i]
		(s["av"] as TextureRect).texture = _tex(str(d["av"]))
		(s["score"] as Label).text = str(d["score"])

	for ch in _rank_list_vbox.get_children():
		_rank_list_vbox.remove_child(ch)
		ch.queue_free()

	for r in (rd["rows"] as Array):
		_add_rank_row(int(r["rank"]), str(r["name"]), int(r["score"]), str(r["av"]), false)

	var you_score := int(rd["you_base"])
	if has_node("/root/SaveManager"):
		you_score += SaveManager.get_total_stars() * 60
	_add_rank_row(int(rd["you_rank"]), "YOU", you_score, HUB_DIR + "avatars/av_calico.webp", true)


func _add_rank_row(rank_num: int, pname: String, score: int, av_path: String, is_you: bool) -> void:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 68)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color("#C2ECD0") if is_you else Color("#FFFBF4")
	rsb.border_color = Color("#4E9A6B") if is_you else Color("#8C644B")
	rsb.border_width_left = 3
	rsb.border_width_top = 3
	rsb.border_width_right = 3
	rsb.border_width_bottom = 6
	rsb.set_corner_radius_all(20)
	rsb.content_margin_left = 14
	rsb.content_margin_right = 14
	rsb.content_margin_top = 6
	rsb.content_margin_bottom = 8
	rsb.shadow_color = Color("#5C403B", 0.14)
	rsb.shadow_size = 4
	rsb.shadow_offset = Vector2(0, 2)
	row.add_theme_stylebox_override("panel", rsb)
	_rank_list_vbox.add_child(row)

	var row_wrap := Control.new()
	row_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(row_wrap)

	if is_you:
		var r_gloss := Panel.new()
		var rg_sb := StyleBoxFlat.new()
		rg_sb.bg_color = Color(1.0, 1.0, 1.0, 0.36)
		rg_sb.set_corner_radius_all(5)
		r_gloss.add_theme_stylebox_override("panel", rg_sb)
		r_gloss.set_anchors_preset(Control.PRESET_TOP_WIDE)
		r_gloss.offset_left = 4
		r_gloss.offset_top = -1
		r_gloss.offset_right = -4
		r_gloss.offset_bottom = 5
		r_gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_wrap.add_child(r_gloss)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_wrap.add_child(hb)

	var num_lbl := Label.new()
	num_lbl.text = "#%d" % rank_num
	num_lbl.custom_minimum_size = Vector2(58, 0)
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		num_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	num_lbl.add_theme_font_size_override("font_size", 24)
	num_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	hb.add_child(num_lbl)

	# Circular clipped close-up avatar (zoomed on face)
	var av_bg := Panel.new()
	av_bg.custom_minimum_size = Vector2(52, 52)
	av_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var asb := StyleBoxFlat.new()
	asb.bg_color = Color("#E8F7EC") if is_you else Color("#F6ECE2")
	asb.border_color = Color("#5FA87A") if is_you else Color("#9E7A60")
	asb.set_border_width_all(3)
	asb.set_corner_radius_all(999)
	av_bg.add_theme_stylebox_override("panel", asb)
	hb.add_child(av_bg)

	var av_clip := Panel.new()
	var ac_sb := StyleBoxFlat.new()
	ac_sb.bg_color = Color.WHITE
	ac_sb.set_corner_radius_all(999)
	av_clip.add_theme_stylebox_override("panel", ac_sb)
	av_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	av_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	av_clip.offset_left = 3
	av_clip.offset_top = 3
	av_clip.offset_right = -3
	av_clip.offset_bottom = -3
	av_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av_bg.add_child(av_clip)

	var av := TextureRect.new()
	av.texture = _tex(av_path)
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	av.position = Vector2(-10, -8)
	av.size = Vector2(66, 66)
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av_clip.add_child(av)

	var nm_lbl := Label.new()
	nm_lbl.text = pname
	nm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres"):
		nm_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoExtraBold.tres"))
	nm_lbl.add_theme_font_size_override("font_size", 25)
	nm_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	hb.add_child(nm_lbl)

	var star_ic := TextureRect.new()
	star_ic.texture = _tex(HUB_DIR + "icons/icon_star_gold.webp")
	star_ic.custom_minimum_size = Vector2(34, 34)
	star_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(star_ic)

	var sc_lbl := Label.new()
	sc_lbl.text = str(score)
	if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
		sc_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
	sc_lbl.add_theme_font_size_override("font_size", 25)
	sc_lbl.add_theme_color_override("font_color", Color("#5C403B"))
	hb.add_child(sc_lbl)


# ==============================================================================
# LAYOUT & ANIMATION
# ==============================================================================
func _relayout() -> void:
	if get_viewport() == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var cx := vp.x * 0.5
	var nav_h := 138.0

	# Shared plaque helper
	var place_plaque := func(sh: TextureRect, p: TextureRect, lbl: Label, y_frac: float) -> void:
		var pw := minf(vp.x * 0.54, 380.0)
		var ph := pw * (172.0 / 360.0)
		p.size = Vector2(pw, ph)
		p.position = Vector2(cx - pw * 0.5, vp.y * y_frac)
		sh.size = p.size
		sh.position = p.position + Vector2(3, 6)
		lbl.position = Vector2(0, ph * 0.25)
		lbl.size = Vector2(pw, ph * 0.58)

	# --- SHOP (5% more compact bookcase; plaque & tabs aligned identically with RANK/CATS straddling wall line) ---
	place_plaque.call(_shop_plaque_sh, _shop_plaque, _shop_plaque_lbl, 0.088)
	_shop_tabs_row.position = Vector2(0, vp.y * 0.228)
	_shop_tabs_row.size = Vector2(vp.x, 54)

	var sw := minf(vp.x * 0.89, 642.0)
	var sh_top := vp.y * 0.308
	var bottom_clearance := nav_h + 14.0
	var sh_h := maxf(456.0, (vp.y - bottom_clearance - sh_top) * 0.96)
	var shelf_y := vp.y - bottom_clearance - sh_h
	_shop_shelf_holder.position = Vector2(cx - sw * 0.5, shelf_y)
	_shop_shelf_holder.size = Vector2(sw, sh_h)

	if _shop_shelf_art != null:
		_shop_shelf_art.position = Vector2.ZERO
		_shop_shelf_art.size = Vector2(sw, sh_h)
		var pad_x := sw * 0.104
		var grid_top := sh_h * 0.200
		var card_h := sh_h * 0.190
		var v_sep := sh_h * 0.058
		_shop_grid.add_theme_constant_override("h_separation", 16)
		_shop_grid.add_theme_constant_override("v_separation", int(roundf(v_sep)))
		_shop_grid.position = Vector2(pad_x, grid_top)
		_shop_grid.size = Vector2(sw - pad_x * 2.0, sh_h * 0.71)
		var card_w := (_shop_grid.size.x - 16.0) * 0.5
		for ch in _shop_grid.get_children():
			(ch as Control).custom_minimum_size = Vector2(card_w, card_h)
	else:
		var shelf_sh: Panel = _shop_shelf_holder.get_node("ShelfShadow")
		shelf_sh.position = Vector2(20, 62)
		shelf_sh.size = Vector2(sw - 32, sh_h - 54)

		_shop_shelf_frame.position = Vector2(22, 56)
		_shop_shelf_frame.size = Vector2(sw - 44, sh_h - 56)

		var inner_wood: Panel = _shop_shelf_frame.get_node("InnerWood")
		inner_wood.position = Vector2(18, 22)
		inner_wood.size = Vector2(_shop_shelf_frame.size.x - 36, _shop_shelf_frame.size.y - 34)

		var awn_h := sw * 0.21
		_shop_awning.position = Vector2(-12, -2)
		_shop_awning.size = Vector2(sw + 24, awn_h)
		var awn_sh: ColorRect = _shop_shelf_holder.get_node("AwningShadow")
		awn_sh.position = Vector2(24, awn_h - 14)
		awn_sh.size = Vector2(sw - 48, 16)

		var grid_top := awn_h - 36.0
		var v_sep := 42.0
		var avail_grid_h := maxf(360.0, _shop_shelf_frame.size.y - grid_top - 42.0)
		var card_h := clampf((avail_grid_h - 2.0 * v_sep) / 3.0, 118.0, 146.0)
		_shop_grid.add_theme_constant_override("v_separation", int(roundf(v_sep)))
		_shop_grid.position = Vector2(34, grid_top)
		_shop_grid.size = Vector2(_shop_shelf_frame.size.x - 68, avail_grid_h)
		var card_w := (_shop_grid.size.x - 22.0) * 0.5
		for ch in _shop_grid.get_children():
			(ch as Control).custom_minimum_size = Vector2(card_w, card_h)

		for i in range(3):
			var plank: Panel = _shop_shelf_frame.get_node("Plank%d" % i)
			plank.position = Vector2(14, grid_top + card_h - 2.0 + float(i) * (card_h + v_sep))
			plank.size = Vector2(_shop_shelf_frame.size.x - 28, 22)

	# --- CATS / ALBUM (flush-left NinePatchRect scrapbook filling down cleanly above bottom dock) ---
	place_plaque.call(_cats_plaque_sh, _cats_plaque, _cats_plaque_lbl, 0.088)
	_cats_tabs_row.position = Vector2(0, vp.y * 0.228)
	_cats_tabs_row.size = Vector2(vp.x, 54)

	var book_x := -4.0
	var right_margin := 18.0
	var bw := vp.x - book_x - right_margin
	var by := vp.y * 0.288
	var bottom_gap := nav_h + 10.0
	var bh := maxf(520.0, vp.y - bottom_gap - by)
	_album_holder.position = Vector2(book_x, by)
	_album_holder.size = Vector2(bw, bh)
	_album_book.position = Vector2.ZERO
	_album_book.size = Vector2(bw, bh)

	# Content framed cleanly inside NinePatchRect's unstretched margins (below rings, above bottom spine)
	var c_left := 104.0
	var c_right := 48.0
	var c_top := 102.0
	var c_bot := 64.0
	_album_content.position = Vector2(c_left, c_top)
	_album_content.size = Vector2(bw - c_left - c_right, bh - c_top - c_bot)

	var hdr: HBoxContainer = _album_content.get_node("AlbumHeader")
	hdr.position = Vector2(0, 6)
	hdr.size = Vector2(_album_content.size.x, 74)

	var nav_h_row := 50.0
	var grid_y := 96.0
	var grid_h := maxf(260.0, _album_content.size.y - grid_y - nav_h_row - 10.0)
	_album_grid.add_theme_constant_override("h_separation", 16)
	_album_grid.add_theme_constant_override("v_separation", 18)
	_album_grid.position = Vector2(0, grid_y)
	_album_grid.size = Vector2(_album_content.size.x, grid_h)
	var cw := (_album_grid.size.x - 32.0) / 3.0
	var ch_card := minf(cw * 1.04, (grid_h - 18.0) * 0.5)
	for ch in _album_grid.get_children():
		(ch as Control).custom_minimum_size = Vector2(cw, ch_card)

	_album_nav_row.position = Vector2(0, _album_content.size.y - nav_h_row)
	_album_nav_row.size = Vector2(_album_content.size.x, nav_h_row)

	if _album_toast_pill != null:
		_album_toast_pill.position = Vector2(12, 82)
		_album_toast_pill.size = Vector2(_album_content.size.x - 24, 42)

	if _skins_root != null:
		_skins_root.position = Vector2(c_left, c_top)
		_skins_root.size = Vector2(bw - c_left - c_right, bh - c_top - c_bot)
		_relayout_skins_view()

	# --- RANK (trophy seated firmly on #1 wood + contact shadow + close-up circular avatars + full oak list) ---
	place_plaque.call(_rank_plaque_sh, _rank_plaque, _rank_plaque_lbl, 0.088)
	_rank_tabs_row.position = Vector2(0, vp.y * 0.228)
	_rank_tabs_row.size = Vector2(vp.x, 54)

	var pod_w := minf(vp.x * 0.85, 594.0)
	var pod_h := pod_w * (180.0 / 380.0)
	var pod_y := vp.y * 0.354
	_rank_podium_holder.position = Vector2(cx, pod_y + pod_h * 0.5)
	_rank_podium_img.size = Vector2(pod_w, pod_h)
	_rank_podium_img.position = Vector2(-pod_w * 0.5, -pod_h * 0.5)

	# Seat trophy base flush on top wooden surface of #1 column (y_norm ~0.08 of podium_wood)
	var trophy_sz := 122.0
	var surface_y := -pod_h * 0.5 + pod_h * 0.082
	var trophy_halo: Control = _rank_podium_holder.get_node("TrophyHalo")
	trophy_halo.size = Vector2(180, 160)
	trophy_halo.position = Vector2(-90, surface_y - 140.0)

	var trophy_sh: Control = _rank_podium_holder.get_node("TrophyShadow")
	trophy_sh.size = Vector2(92, 22)
	trophy_sh.position = Vector2(-46, surface_y - 11.0)

	var trophy: TextureRect = _rank_podium_holder.get_node("Trophy")
	trophy.size = Vector2(trophy_sz, trophy_sz)
	trophy.position = Vector2(-trophy_sz * 0.5, surface_y - trophy_sz * 0.968)

	var slot_defs := [
		{"pos": Vector2(0, pod_h * 0.05), "ring_sz": 114.0, "medal_off": Vector2(-24, -84), "medal_sz": Vector2(48, 52), "pill_y": 54.0},
		{"pos": Vector2(-pod_w * 0.33, -pod_h * 0.28), "ring_sz": 102.0, "medal_off": Vector2(-22, 34), "medal_sz": Vector2(44, 44), "pill_y": 78.0},
		{"pos": Vector2(pod_w * 0.33, -pod_h * 0.22), "ring_sz": 102.0, "medal_off": Vector2(-22, 34), "medal_sz": Vector2(44, 44), "pill_y": 78.0},
	]
	for i in range(3):
		var sd: Dictionary = slot_defs[i]
		var s: Dictionary = _rank_podium_slots[i]
		var slot: Control = s["slot"]
		slot.position = sd["pos"]
		var rsz: float = float(sd["ring_sz"])
		var ring: Panel = s["ring"]
		ring.size = Vector2(rsz, rsz)
		ring.position = Vector2(-rsz * 0.5, -rsz * 0.5)
		# Zoom close-up on face inside circular clip mask
		var inner_sz := rsz - 8.0
		var zoom_sz := inner_sz * 1.38
		var av: TextureRect = s["av"]
		av.size = Vector2(zoom_sz, zoom_sz)
		av.position = Vector2((inner_sz - zoom_sz) * 0.5, (inner_sz - zoom_sz) * 0.42)
		var medal: Control = s["medal"]
		var msz: Vector2 = sd["medal_sz"]
		medal.custom_minimum_size = msz
		medal.size = msz
		medal.position = sd["medal_off"]
		var pill: PanelContainer = s["pill"]
		pill.size = Vector2(108, 40)
		pill.position = Vector2(-54, float(sd["pill_y"]))

	var lf_w := minf(vp.x * 0.92, 662.0)
	var lf_y := pod_y + pod_h + 18.0
	var lf_h := maxf(300.0, vp.y - nav_h - 10.0 - lf_y)
	_rank_list_frame.custom_minimum_size = Vector2(lf_w, lf_h)
	_rank_list_frame.position = Vector2(cx - lf_w * 0.5, lf_y)
	_rank_list_frame.size = Vector2(lf_w, lf_h)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _active_tab == "cats" and _cats_sub == "album" and _album_claim_btn != null and _album_claim_state == "ready":
		if _album_claim_btn.has_meta("sunburst"):
			var sb_node: Control = _album_claim_btn.get_meta("sunburst")
			sb_node.rotation = _time * 0.55
			sb_node.pivot_offset = sb_node.size * 0.5
		if _album_claim_btn.has_meta("ready_fx"):
			var rfx: _ChestReadyFX = _album_claim_btn.get_meta("ready_fx")
			rfx.t = _time
			rfx.queue_redraw()
		if _album_claim_btn.has_meta("chest"):
			var ch_ic: Control = _album_claim_btn.get_meta("chest")
			_album_claim_wiggle_t += delta
			var cycle := fmod(_album_claim_wiggle_t, 2.2)
			if cycle < 0.42:
				var p := cycle / 0.42
				ch_ic.rotation_degrees = sin(p * TAU * 2.0) * 10.0 * (1.0 - p)
			else:
				ch_ic.rotation_degrees = 0.0
	if _active_tab != "rank":
		return
	for fx in _rank_fx_items:
		var sp: Control = fx["node"]
		var off: Vector2 = fx["offset"]
		var ph: float = float(fx["phase"])
		sp.position = off + Vector2(sin(_time * 1.9 + ph) * 2.5, cos(_time * 2.2 + ph) * 3.0)
		sp.modulate.a = 0.55 + 0.45 * sin(_time * 3.2 + ph)


func _apply_album_claim_visual(state: String) -> void:
	_album_claim_state = state
	if _album_claim_btn == null:
		return
	var sb_n := StyleBoxFlat.new()
	sb_n.border_width_left = 3
	sb_n.border_width_top = 3
	sb_n.border_width_right = 3
	sb_n.border_width_bottom = 6
	sb_n.set_corner_radius_all(18)
	sb_n.shadow_color = Color("#5C403B", 0.20)
	sb_n.shadow_size = 5
	sb_n.shadow_offset = Vector2(0, 3)

	var lbl: Label = _album_claim_btn.get_meta("txt_lbl")
	var sunburst: Control = _album_claim_btn.get_meta("sunburst")
	var chest: TextureRect = _album_claim_btn.get_meta("chest")
	var ready_fx: Control = _album_claim_btn.get_meta("ready_fx")
	var gloss: Control = _album_claim_btn.get_meta("gloss")

	match state:
		"ready":
			sb_n.bg_color = Color("#FFB838")
			sb_n.border_color = Color("#5C403B")
			_album_claim_btn.disabled = false
			lbl.text = SaveManager.tr_text("NHẬN", "CLAIM")
			lbl.add_theme_color_override("font_color", Color.WHITE)
			lbl.add_theme_color_override("font_outline_color", Color("#5C403B"))
			chest.texture = _tex(HUB_DIR + "map/chest_closed.webp")
			chest.modulate = Color.WHITE
			sunburst.visible = true
			ready_fx.visible = true
			gloss.modulate.a = 1.0
		"claimed":
			sb_n.bg_color = Color("#E5DDD5")
			sb_n.border_color = Color("#8D7A70")
			sb_n.border_width_bottom = 4
			sb_n.shadow_size = 2
			_album_claim_btn.disabled = true
			lbl.text = SaveManager.tr_text("✓ ĐÃ NHẬN", "✓ CLAIMED")
			lbl.add_theme_color_override("font_color", Color("#5B8E64"))
			lbl.add_theme_color_override("font_outline_color", Color("#FFF8EE"))
			chest.texture = _tex(HUB_DIR + "map/chest_open.webp")
			chest.modulate = Color(1.0, 1.0, 1.0, 0.82)
			chest.rotation_degrees = 0.0
			sunburst.visible = false
			ready_fx.visible = false
			gloss.modulate.a = 0.40
		_: # "locked" (chưa đủ bộ -> bấm vào xem trước thưởng, không cho nhận sớm)
			sb_n.bg_color = Color("#EAE1D7")
			sb_n.border_color = Color("#8E7A6E")
			sb_n.border_width_bottom = 5
			sb_n.shadow_size = 3
			_album_claim_btn.disabled = false
			lbl.text = SaveManager.tr_text("NHẬN", "CLAIM")
			lbl.add_theme_color_override("font_color", Color("#8A7468"))
			lbl.add_theme_color_override("font_outline_color", Color("#FFF8EE"))
			chest.texture = _tex(HUB_DIR + "map/chest_closed.webp")
			chest.modulate = Color(1.0, 1.0, 1.0, 0.78)
			chest.rotation_degrees = 0.0
			sunburst.visible = false
			ready_fx.visible = false
			gloss.modulate.a = 0.45

	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = sb_n.bg_color.lightened(0.06)
	var sb_p := sb_n.duplicate() as StyleBoxFlat
	sb_p.bg_color = sb_n.bg_color.darkened(0.08)
	sb_p.border_width_bottom = 3
	sb_p.shadow_size = 2
	sb_p.shadow_offset = Vector2(0, 1)
	_album_claim_btn.add_theme_stylebox_override("normal", sb_n)
	_album_claim_btn.add_theme_stylebox_override("hover", sb_h)
	_album_claim_btn.add_theme_stylebox_override("pressed", sb_p)
	_album_claim_btn.add_theme_stylebox_override("disabled", sb_n)


func _show_album_toast(msg: String) -> void:
	if _album_toast_pill == null or _album_toast_lbl == null:
		return
	if _album_toast_tween != null and _album_toast_tween.is_valid():
		_album_toast_tween.kill()
	_album_toast_lbl.text = msg
	_album_toast_pill.visible = true
	_album_toast_pill.modulate.a = 0.0
	_album_toast_tween = create_tween()
	_album_toast_tween.tween_property(_album_toast_pill, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE)
	_album_toast_tween.tween_interval(2.6)
	_album_toast_tween.tween_property(_album_toast_pill, "modulate:a", 0.0, 0.30).set_trans(Tween.TRANS_SINE)
	_album_toast_tween.tween_callback(func() -> void:
		if _album_toast_pill != null:
			_album_toast_pill.visible = false
	)


func _on_album_claim_pressed() -> void:
	var set_info: Dictionary = ALBUM_SETS[_album_page_idx]
	if set_info.get("preview_only", false):
		var skin := _get_skin_catalog_entry(str(set_info["items"][0]["skin_preset_id"]))
		var title := SaveManager.tr_text(str(skin["name_vi"]), str(skin["name_en"]))
		_show_album_toast(SaveManager.tr_text("Xem thử bộ %s trong SKINS", "Preview %s in SKINS") % title)
		return
	var tkt := int(set_info.get("reward_tickets", 2))
	var fish := int(set_info.get("reward_fish", 150))
	var total := (set_info["items"] as Array).size()
	if _album_claim_state == "locked":
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("sfx_ui_click")
		_show_album_toast(SaveManager.tr_text(
			"Đủ %d/%d để nhận +%d Vé & +%d Cá" % [total, total, tkt, fish],
			"Collect %d/%d for +%d Tickets & +%d Fish" % [total, total, tkt, fish]
		))
		return
	if _album_claim_state != "ready":
		return
	var set_name := str(set_info["name"])
	_album_claimed_sets[_album_page_idx] = true
	if has_node("/root/SaveManager"):
		SaveManager.mark_album_set_claimed(set_name)
		SaveManager.add_tickets(tkt, "album_claim")
		SaveManager.add_fish(fish, "album_claim")
	if has_node("/root/SoundManager"):
		SoundManager.play_sfx("sfx_coin_collect")
	if _album_claim_btn.has_meta("burst"):
		var b: CPUParticles2D = _album_claim_btn.get_meta("burst")
		b.restart()
		b.emitting = true
	_show_album_toast(SaveManager.tr_text(
		"Đã nhận +%d Vé & +%d Cá!" % [tkt, fish],
		"Claimed +%d Tickets & +%d Fish!" % [tkt, fish]
	))
	currency_updated.emit()
	_apply_album_claim_visual("claimed")


func _make_album_arrow_btn(is_left: bool) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(44, 38)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFF4E0")
	sb.border_color = Color("#5C403B")
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 5
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color("#5C403B", 0.16)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = Color("#FFE6B8")
	var sbp := sb.duplicate() as StyleBoxFlat
	sbp.bg_color = Color("#F0D3A0")
	sbp.border_width_bottom = 2
	var sbd := sb.duplicate() as StyleBoxFlat
	sbd.bg_color = Color("#ECE4DA")
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sbh)
	btn.add_theme_stylebox_override("pressed", sbp)
	btn.add_theme_stylebox_override("disabled", sbd)

	var ic := _ArrowIcon.new()
	ic.is_left = is_left
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.offset_bottom = -3
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(ic)
	return btn


class _ArrowIcon extends Control:
	var is_left := true
	func _draw() -> void:
		var c := size * 0.5
		var dx := -6.0 if is_left else 6.0
		var pts := PackedVector2Array([
			c + Vector2(dx, 0.0),
			c + Vector2(-dx * 0.75, -7.0),
			c + Vector2(-dx * 0.75, 7.0),
		])
		draw_colored_polygon(pts, Color("#5C403B"))


class _SwallowtailRibbon extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 8.0 or h <= 8.0:
			return
		var notch := 14.0
		var fold := 8.0
		var top_y := 2.0
		var bot_y := h - 6.0
		# Soft warm drop shadow
		var sh_pts := PackedVector2Array([
			Vector2(2.0, top_y + 4.0),
			Vector2(w + 1.0, top_y + 4.0),
			Vector2(w - notch + 1.0, (top_y + bot_y) * 0.5 + 4.0),
			Vector2(w + 1.0, bot_y + 4.0),
			Vector2(2.0, bot_y + 4.0),
		])
		draw_colored_polygon(sh_pts, Color("#5C403B", 0.18))
		# Small dark-gold folded corner under bottom-left
		var fold_pts := PackedVector2Array([
			Vector2(2.0, bot_y - 1.0),
			Vector2(2.0 + fold + 4.0, bot_y - 1.0),
			Vector2(2.0 + fold + 4.0, bot_y + fold),
		])
		draw_colored_polygon(fold_pts, Color("#C48A30"))
		# Main golden swallowtail ribbon body
		var body_pts := PackedVector2Array([
			Vector2(2.0, top_y),
			Vector2(w - 1.0, top_y),
			Vector2(w - notch, (top_y + bot_y) * 0.5),
			Vector2(w - 1.0, bot_y),
			Vector2(2.0, bot_y),
		])
		draw_colored_polygon(body_pts, Color("#FFE08E"))
		# Subtle top highlight strip
		draw_line(Vector2(6.0, top_y + 4.0), Vector2(w - 10.0, top_y + 4.0), Color(1.0, 0.99, 0.94, 0.58), 3.0)
		# Crisp brown outline
		var outline_pts := PackedVector2Array([
			Vector2(2.0, top_y),
			Vector2(w - 1.0, top_y),
			Vector2(w - notch, (top_y + bot_y) * 0.5),
			Vector2(w - 1.0, bot_y),
			Vector2(2.0, bot_y),
			Vector2(2.0, top_y),
		])
		draw_polyline(outline_pts, Color("#5C403B"), 2.8, true)


class _PurpleLockIcon extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 8.0 or h <= 8.0:
			return
		var cx := w * 0.5
		var body_top := h * 0.42
		var body_r := Rect2(Vector2(3.0, body_top), Vector2(w - 6.0, h - body_top - 2.0))
		# Shackle (lavender-white arch with purple-brown outline)
		var arc_r := w * 0.27
		var arc_c := Vector2(cx, body_top + 1.0)
		draw_arc(arc_c, arc_r, PI, TAU, 16, Color("#685291"), 5.5, true)
		draw_arc(arc_c, arc_r, PI, TAU, 16, Color("#F6F0FF"), 2.8, true)
		# Lock body rounded box (lavender-white with purple outline)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#EDE4FF")
		sb.border_color = Color("#685291")
		sb.border_width_left = 2
		sb.border_width_top = 2
		sb.border_width_right = 2
		sb.border_width_bottom = 4
		sb.set_corner_radius_all(6)
		draw_style_box(sb, body_r)
		# Cute keyhole
		var kc := Vector2(cx, body_r.position.y + body_r.size.y * 0.44)
		draw_circle(kc, 2.8, Color("#685291"))
		draw_line(kc, kc + Vector2(0.0, 5.2), Color("#685291"), 2.4, true)


class _SunburstHalo extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r_out := minf(size.x, size.y) * 0.48
		var r_in := r_out * 0.24
		# Soft warm radial core glow
		draw_circle(c, r_out * 0.72, Color(1.0, 0.88, 0.36, 0.24))
		# 10 soft rotating sunburst rays
		var rays := 10
		var half_a := TAU / float(rays) * 0.24
		for i in range(rays):
			var a := TAU * float(i) / float(rays)
			var pts := PackedVector2Array([
				c + Vector2(cos(a - half_a * 0.5), sin(a - half_a * 0.5)) * r_in,
				c + Vector2(cos(a - half_a), sin(a - half_a)) * r_out,
				c + Vector2(cos(a + half_a), sin(a + half_a)) * r_out,
				c + Vector2(cos(a + half_a * 0.5), sin(a + half_a * 0.5)) * r_in,
			])
			draw_colored_polygon(pts, Color(1.0, 0.90, 0.42, 0.34))


class _ChestReadyFX extends Control:
	var t := 0.0
	func _draw_star4(c: Vector2, r: float, col: Color) -> void:
		var ir := r * 0.28
		var pts := PackedVector2Array([
			c + Vector2(0, -r), c + Vector2(ir, -ir),
			c + Vector2(r, 0), c + Vector2(ir, ir),
			c + Vector2(0, r), c + Vector2(-ir, ir),
			c + Vector2(-r, 0), c + Vector2(-ir, -ir),
		])
		draw_colored_polygon(pts, col)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		# Subtle diagonal shine sweep across button face
		var sweep := fmod(t * 0.55, 1.8)
		if sweep < 1.0:
			var sx := lerpf(-24.0, w + 24.0, sweep)
			var pts := PackedVector2Array([
				Vector2(sx - 10.0, 4.0),
				Vector2(sx + 8.0, 4.0),
				Vector2(sx - 6.0, h - 8.0),
				Vector2(sx - 24.0, h - 8.0),
			])
			draw_colored_polygon(pts, Color(1.0, 0.99, 0.92, 0.28 * sin(sweep * PI)))
		# 3 twinkling 4-pt gold stars around chest
		var spots := [
			Vector2(14.0, -10.0),
			Vector2(w - 12.0, -6.0),
			Vector2(w - 8.0, 22.0),
		]
		for i in range(spots.size()):
			var tw := 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 4.8 + float(i) * 2.1))
			_draw_star4(spots[i], 4.5 + tw * 4.5, Color(1.0, 0.94, 0.56, tw * 0.95))


class _DashedPreviewBorder extends Control:
	func _draw() -> void:
		var r := Rect2(Vector2(6, 6), size - Vector2(12, 14))
		var col := Color("#7D65A6", 0.72)
		var step := 14.0
		var dash := 8.0
		var x := r.position.x
		while x < r.end.x - 4.0:
			var x2 := minf(x + dash, r.end.x)
			draw_line(Vector2(x, r.position.y), Vector2(x2, r.position.y), col, 2.5)
			draw_line(Vector2(x, r.end.y), Vector2(x2, r.end.y), col, 2.5)
			x += step
		var y := r.position.y
		while y < r.end.y - 4.0:
			var y2 := minf(y + dash, r.end.y)
			draw_line(Vector2(r.position.x, y), Vector2(r.position.x, y2), col, 2.5)
			draw_line(Vector2(r.end.x, y), Vector2(r.end.x, y2), col, 2.5)
			y += step


class _TrophyHalo extends Control:
	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.52)
		var r := minf(size.x, size.y) * 0.48
		draw_circle(c, r, Color(1.0, 0.90, 0.50, 0.14))
		draw_circle(c, r * 0.74, Color(1.0, 0.93, 0.62, 0.20))
		draw_circle(c, r * 0.48, Color(1.0, 0.97, 0.78, 0.24))


class _TrophyContactShadow extends Control:
	func _draw() -> void:
		var c := size * 0.5
		draw_set_transform(c, 0.0, Vector2(1.0, 0.30))
		draw_circle(Vector2.ZERO, size.x * 0.48, Color("#5C403B", 0.22))
		draw_circle(Vector2.ZERO, size.x * 0.34, Color("#5C403B", 0.32))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


class _PastelSparkle extends Control:
	var sparkle_color := Color("#FFD166")
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		var ir := r * 0.28
		var pts := PackedVector2Array([
			c + Vector2(0, -r), c + Vector2(ir, -ir),
			c + Vector2(r, 0), c + Vector2(ir, ir),
			c + Vector2(0, r), c + Vector2(-ir, ir),
			c + Vector2(-r, 0), c + Vector2(-ir, -ir),
		])
		draw_colored_polygon(pts, sparkle_color)
		draw_circle(c, ir * 0.85, Color(1.0, 1.0, 1.0, 0.75))


class _RankMedalBadge extends Control:
	var rank_idx := 0
	var _lbl: Label = null

	func _ready() -> void:
		_lbl = Label.new()
		_lbl.text = str(rank_idx + 1)
		_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		_lbl.offset_bottom = -8 if rank_idx == 0 else -1
		_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres"):
			_lbl.add_theme_font_override("font", load("res://assets/fonts/NunitoBlack.tres"))
		_lbl.add_theme_font_size_override("font_size", 21 if rank_idx == 0 else 19)
		_lbl.add_theme_color_override("font_color", Color.WHITE)
		_lbl.add_theme_color_override("font_outline_color", Color("#5C403B"))
		_lbl.add_theme_constant_override("outline_size", 5)
		_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lbl)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var cy := (h - 8.0) * 0.5 if rank_idx == 0 else h * 0.5
		var r := minf(w * 0.44, cy - 2.0)
		# Two crisp little ribbon tails underneath gold medal #1
		if rank_idx == 0:
			var left_rib := PackedVector2Array([
				Vector2(cx - r * 0.55, cy + r * 0.45),
				Vector2(cx - r * 0.95, h - 1.0),
				Vector2(cx - r * 0.35, h - 5.0),
				Vector2(cx - r * 0.05, cy + r * 0.65),
			])
			var right_rib := PackedVector2Array([
				Vector2(cx + r * 0.55, cy + r * 0.45),
				Vector2(cx + r * 0.95, h - 1.0),
				Vector2(cx + r * 0.35, h - 5.0),
				Vector2(cx + r * 0.05, cy + r * 0.65),
			])
			draw_colored_polygon(left_rib, Color("#E86A7A"))
			draw_colored_polygon(right_rib, Color("#E86A7A"))
			draw_polyline(left_rib, Color("#5C403B"), 2.0, true)
			draw_polyline(right_rib, Color("#5C403B"), 2.0, true)

		var fill := Color("#FFD154") if rank_idx == 0 else (Color("#D6E4F0") if rank_idx == 1 else Color("#E59B6B"))
		var rim := Color("#FFF3C2") if rank_idx == 0 else (Color("#F4F9FF") if rank_idx == 1 else Color("#F8C8A2"))
		# Solid 100% opaque medal disc with crisp #5C403B border
		draw_circle(Vector2(cx, cy + 2.0), r + 2.5, Color("#5C403B", 0.22))
		draw_circle(Vector2(cx, cy), r + 2.5, Color("#5C403B"))
		draw_circle(Vector2(cx, cy), r, fill)
		draw_arc(Vector2(cx, cy), r * 0.78, 0.0, TAU, 24, rim, 2.0, true)
