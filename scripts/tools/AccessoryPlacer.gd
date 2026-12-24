extends Control

const PRESETS_PATH := "res://data/skin_presets.json"
const CAT_LIST := [
	{"shape": "1x1", "skin": "cream_1x1"},
	{"shape": "1x2", "skin": "calico_1x2"},
	{"shape": "1x3", "skin": "white_1x3"},
	{"shape": "2x2", "skin": "black_2x2"},
	{"shape": "L-3", "skin": "orange_l3"},
]
const STAGE_CELL_SIZE := 130.0

var _raw_json: Dictionary = {}
var _preset_ids: Array[String] = []
var _cur_preset: String = "cozy_pajama"
var _cur_cat_idx: int = 0
var _cur_slot: int = 0
var _cur_state: String = "IDLE"
var _lock_scale_xy: bool = false
var _rot_90: bool = false
var _syncing_ui: bool = false

# Zoom & Pan state
var _stage_zoom: float = 1.35
var _stage_pan: Vector2 = Vector2.ZERO
var _panning: bool = false

# Eraser tool state (per texture path -> Image + undo stack)
var _eraser_active: bool = false
var _eraser_radius: float = 10.0
var _erasing_stroke: bool = false
var _last_mouse_stage: Vector2 = Vector2.ZERO
var _edited_images: Dictionary = {}      # tex_path -> Image (RGBA8)
var _edited_textures: Dictionary = {}    # tex_path -> ImageTexture
var _eraser_undo: Dictionary = {}        # tex_path -> Array[Image]
var _dirty_textures: Dictionary = {}     # tex_path -> true

var _dragging_pos: bool = false
var _dragging_rot: bool = false
var _drag_last_mouse: Vector2 = Vector2.ZERO

var _stage_panel: Control = null
var _stage_world: Node2D = null
var _stage_drawer: _StageDrawer = null
var _piece: CatPiece = null

# Shared Accessory Library
var _lib_all_items: Array[Dictionary] = []  # {id, path, folder, is_anim, icon}
var _lib_filtered: Array[Dictionary] = []
var _lib_search: LineEdit = null
var _lib_folder_opt: OptionButton = null
var _lib_list: ItemList = null
var _btn_add_state_only: Button = null

# UI widgets
var _opt_preset: OptionButton = null
var _ed_new_preset: LineEdit = null
var _cat_buttons: Array[Button] = []
var _slot_bar: HBoxContainer = null
var _slot_buttons: Array[Button] = []
var _state_buttons: Dictionary = {}
var _lbl_state_badge: Label = null
var _chk_rot90: CheckBox = null
var _chk_shadow: CheckBox = null
var _btn_flip_h: Button = null
var _btn_flip_v: Button = null
var _chk_enabled: CheckBox = null
var _chk_lock_xy: CheckBox = null
var _btn_eraser: Button = null
var _sl_brush: HSlider = null
var _lbl_brush: Label = null
var _sl_zoom: HSlider = null
var _lbl_zoom: Label = null
var _lbl_acc_name: Label = null
var _lbl_status: Label = null

var _sp_u: SpinBox = null
var _sp_v: SpinBox = null
var _sp_sx: SpinBox = null
var _sp_sy: SpinBox = null
var _sp_rot: SpinBox = null
var _sl_rot: HSlider = null
var _sp_skew: SpinBox = null
var _sl_skew: HSlider = null
var _sp_pu: SpinBox = null
var _sp_pv: SpinBox = null
var _sp_shx: SpinBox = null
var _sp_shy: SpinBox = null
var _sp_sha: SpinBox = null


class _StageDrawer extends Node2D:
	var owner_tool: Control = null
	func _draw() -> void:
		if owner_tool == null or owner_tool._piece == null:
			return
		var p: CatPiece = owner_tool._piece
		var cs := p.cell_size
		var cells := p.get_cells()
		var max_x := 0
		var max_y := 0
		for c in cells:
			max_x = maxi(max_x, c.x)
			max_y = maxi(max_y, c.y)
		for gx in range(max_x + 1):
			for gy in range(max_y + 1):
				var r := Rect2(p.position + Vector2(gx * cs, gy * cs), Vector2(cs, cs))
				var occ := cells.has(Vector2i(gx, gy))
				if p.shape_id == "L-3" and not occ:
					draw_rect(r.grow(-2.0), Color(0.98, 0.84, 0.87, 0.72), true)
				else:
					draw_rect(r.grow(-2.0), Color(0.94, 0.89, 0.82, 0.65), true)
				draw_rect(r.grow(-2.0), Color(0.55, 0.45, 0.38, 0.45), false, 1.5)

		# Pivot crosshair (when not erasing)
		var slot: int = owner_tool._cur_slot
		if not owner_tool._eraser_active and slot >= 0 and slot < p.accessory_slots.size():
			var sp := p.accessory_slots[slot]
			if is_instance_valid(sp) and sp.visible:
				var pt := p.position + p.motion_rig.position + p.visual_root.position + sp.position
				draw_line(pt - Vector2(9, 0), pt + Vector2(9, 0), Color(0.95, 0.20, 0.45, 0.85), 1.6)
				draw_line(pt - Vector2(0, 9), pt + Vector2(0, 9), Color(0.95, 0.20, 0.45, 0.85), 1.6)
				draw_arc(pt, 4.5, 0.0, TAU, 16, Color(0.95, 0.20, 0.45, 0.90), 1.4)

		# Live eraser circle cursor
		if owner_tool._eraser_active and slot >= 0 and slot < p.accessory_slots.size():
			var sp_e := p.accessory_slots[slot]
			if is_instance_valid(sp_e) and sp_e.visible:
				var local_mouse := to_local(owner_tool._stage_panel.get_global_transform() * owner_tool._last_mouse_stage)
				var avg_sc := (absf(sp_e.scale.x) + absf(sp_e.scale.y)) * 0.5
				var world_r: float = maxf(2.0, owner_tool._eraser_radius * avg_sc)
				draw_arc(local_mouse, world_r, 0.0, TAU, 24, Color(0.95, 0.15, 0.25, 0.92), 1.5)
				draw_circle(local_mouse, world_r, Color(0.95, 0.15, 0.25, 0.12))


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_expand_tool_window()
	_load_presets_json()
	_scan_accessory_library()
	_build_ui()
	_refresh_library_list()
	_spawn_current_cat()
	get_viewport().size_changed.connect(_update_stage_transform)
	call_deferred("_update_stage_transform")


func _expand_tool_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var scr := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(scr)
	var target_w := mini(1440, int(usable.size.x * 0.92))
	var target_h := mini(920, int(usable.size.y * 0.90))
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(target_w, target_h))
	var pos := usable.position + (usable.size - Vector2i(target_w, target_h)) / 2
	DisplayServer.window_set_position(pos)
	DisplayServer.window_set_title("Accessory Studio — Cat Puzzle Tool (F6)")


func _scan_accessory_library() -> void:
	_lib_all_items.clear()
	_scan_acc_dir("res://assets/accessories", "")
	_lib_all_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["folder"] != b["folder"]:
			return str(a["folder"]) < str(b["folder"])
		return str(a["id"]) < str(b["id"])
	)


func _scan_acc_dir(dir_path: String, rel_folder: String) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fname := da.get_next()
	while fname != "":
		if not fname.begins_with("."):
			var full := dir_path + "/" + fname
			if da.current_is_dir():
				var sub := fname if rel_folder == "" else (rel_folder + "/" + fname)
				_scan_acc_dir(full, sub)
			elif fname.ends_with(".webp") or fname.ends_with(".png"):
				# Skip per-state erased copies so library stays clean
				if not (fname.ends_with("_sleep.webp") or fname.ends_with("_react_hold.webp") or fname.ends_with("_catnip.webp") or fname.ends_with("_idle.webp")):
					var stem := fname.get_basename()
					var is_anim := fname.ends_with("_sheet.webp") or fname.ends_with("_sheet.png")
					var icon := _make_lib_icon(full, is_anim)
					_lib_all_items.append({
						"id": stem,
						"path": full,
						"folder": rel_folder if rel_folder != "" else "root",
						"is_anim": is_anim,
						"icon": icon,
					})
		fname = da.get_next()
	da.list_dir_end()


func _make_lib_icon(res_path: String, is_anim: bool) -> Texture2D:
	if not ResourceLoader.exists(res_path):
		return null
	var tex := load(res_path) as Texture2D
	if tex == null:
		return null
	if is_anim:
		var meta := CatPiece._load_acc_anim_meta(res_path)
		if not meta.is_empty():
			var at := AtlasTexture.new()
			at.atlas = tex
			var pad := int(meta.get("padding", 2))
			at.region = Rect2(float(pad), float(pad), float(meta.get("frame_w", 128)), float(meta.get("frame_h", 128)))
			return at
	return tex


func _load_presets_json() -> void:
	_raw_json.clear()
	_preset_ids.clear()
	if FileAccess.file_exists(PRESETS_PATH):
		var f := FileAccess.open(PRESETS_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				_raw_json = parsed
	var presets: Dictionary = _raw_json.get("presets", {})
	for k in presets.keys():
		var ks := str(k)
		if ks == "default":
			continue
		if presets[k] is Dictionary:
			_preset_ids.append(ks)
	if _preset_ids.is_empty():
		_preset_ids.append("cozy_pajama")
	if not _preset_ids.has(_cur_preset):
		_cur_preset = _preset_ids[0]


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#FFF6E8")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 0)
	add_child(hbox)

	# Far-Left Shared Accessory Library Panel
	var lib_panel := PanelContainer.new()
	lib_panel.custom_minimum_size = Vector2(255, 0)
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color("#EFE3D3")
	lsb.border_width_right = 2
	lsb.border_color = Color("#D3BEAA")
	lsb.content_margin_left = 10
	lsb.content_margin_right = 10
	lsb.content_margin_top = 10
	lsb.content_margin_bottom = 10
	lib_panel.add_theme_stylebox_override("panel", lsb)
	hbox.add_child(lib_panel)

	var lib_vb := VBoxContainer.new()
	lib_vb.add_theme_constant_override("separation", 6)
	lib_panel.add_child(lib_vb)

	var lib_hdr := HBoxContainer.new()
	lib_vb.add_child(lib_hdr)
	var lib_title := Label.new()
	lib_title.text = "Kho Phụ Kiện"
	lib_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lib_title.add_theme_color_override("font_color", Color("#3D2B22"))
	lib_title.add_theme_font_size_override("font_size", 16)
	lib_hdr.add_child(lib_title)

	var btn_rescan := Button.new()
	btn_rescan.text = "↻"
	btn_rescan.tooltip_text = "Quét lại res://assets/accessories/"
	btn_rescan.pressed.connect(func() -> void:
		_scan_accessory_library()
		_rebuild_folder_filter()
		_refresh_library_list()
		_set_status("Đã quét lại %d phụ kiện trong kho" % _lib_all_items.size(), Color("#2B5B84"))
	)
	lib_hdr.add_child(btn_rescan)

	_lib_folder_opt = OptionButton.new()
	_rebuild_folder_filter()
	_lib_folder_opt.item_selected.connect(func(_i: int) -> void: _refresh_library_list())
	lib_vb.add_child(_lib_folder_opt)

	_lib_search = LineEdit.new()
	_lib_search.placeholder_text = "Tìm tên phụ kiện..."
	_lib_search.text_changed.connect(func(_t: String) -> void: _refresh_library_list())
	lib_vb.add_child(_lib_search)

	_lib_list = ItemList.new()
	_lib_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lib_list.fixed_icon_size = Vector2i(44, 44)
	_lib_list.item_activated.connect(func(idx: int) -> void: _add_library_item(idx, false))
	lib_vb.add_child(_lib_list)

	var btn_add_all := Button.new()
	btn_add_all.text = "+ Thêm (tất cả trạng thái)"
	btn_add_all.custom_minimum_size = Vector2(0, 34)
	btn_add_all.pressed.connect(func() -> void:
		var sel := _lib_list.get_selected_items()
		if sel.size() > 0:
			_add_library_item(sel[0], false)
	)
	lib_vb.add_child(btn_add_all)

	_btn_add_state_only = Button.new()
	_btn_add_state_only.text = "+ Chỉ thêm ở IDLE"
	_btn_add_state_only.custom_minimum_size = Vector2(0, 32)
	_btn_add_state_only.pressed.connect(func() -> void:
		var sel := _lib_list.get_selected_items()
		if sel.size() > 0:
			_add_library_item(sel[0], true)
	)
	lib_vb.add_child(_btn_add_state_only)

	# Center Interactive Stage (clipped so zoom never overflows side panel)
	_stage_panel = Control.new()
	_stage_panel.clip_contents = true
	_stage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage_panel.gui_input.connect(_on_stage_gui_input)
	hbox.add_child(_stage_panel)

	_stage_world = Node2D.new()
	_stage_world.name = "StageWorld"
	_stage_panel.add_child(_stage_world)

	_stage_drawer = _StageDrawer.new()
	_stage_drawer.owner_tool = self
	_stage_drawer.z_index = 20
	_stage_world.add_child(_stage_drawer)

	# Top floating hint bar + Zoom bar
	var top_bar := VBoxContainer.new()
	top_bar.position = Vector2(14, 10)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_panel.add_child(top_bar)

	var hint := Label.new()
	hint.text = "Left-Drag: Di chuyển (hoặc Tẩy) | Right-Drag / Q,E: Xoay | Middle-Drag: Kéo khung | Ctrl+Wheel: Zoom | Wheel: Scale"
	hint.add_theme_color_override("font_color", Color("#5B473D"))
	hint.add_theme_font_size_override("font_size", 12)
	top_bar.add_child(hint)

	var zoom_row := HBoxContainer.new()
	zoom_row.add_theme_constant_override("separation", 6)
	top_bar.add_child(zoom_row)

	var btn_zm := Button.new()
	btn_zm.text = " - "
	btn_zm.pressed.connect(func() -> void: _set_zoom(_stage_zoom - 0.25))
	zoom_row.add_child(btn_zm)

	_sl_zoom = HSlider.new()
	_sl_zoom.min_value = 0.5
	_sl_zoom.max_value = 4.0
	_sl_zoom.step = 0.05
	_sl_zoom.value = _stage_zoom
	_sl_zoom.custom_minimum_size = Vector2(130, 22)
	_sl_zoom.value_changed.connect(func(v: float) -> void: _set_zoom(v))
	zoom_row.add_child(_sl_zoom)

	var btn_zp := Button.new()
	btn_zp.text = " + "
	btn_zp.pressed.connect(func() -> void: _set_zoom(_stage_zoom + 0.25))
	zoom_row.add_child(btn_zp)

	_lbl_zoom = Label.new()
	_lbl_zoom.text = "135%"
	_lbl_zoom.add_theme_color_override("font_color", Color("#4A362C"))
	_lbl_zoom.add_theme_font_size_override("font_size", 13)
	zoom_row.add_child(_lbl_zoom)

	var btn_z100 := Button.new()
	btn_z100.text = "100%"
	btn_z100.pressed.connect(func() -> void:
		_stage_pan = Vector2.ZERO
		_set_zoom(1.0)
	)
	zoom_row.add_child(btn_z100)

	var btn_z250 := Button.new()
	btn_z250.text = "250%"
	btn_z250.pressed.connect(func() -> void: _set_zoom(2.5))
	zoom_row.add_child(btn_z250)

	var btn_toggle_lib := Button.new()
	btn_toggle_lib.text = "Ẩn/Hiện Kho"
	btn_toggle_lib.pressed.connect(func() -> void:
		lib_panel.visible = not lib_panel.visible
		call_deferred("_update_stage_transform")
	)
	zoom_row.add_child(btn_toggle_lib)

	# Right Inspector Panel
	var side_bg := PanelContainer.new()
	side_bg.custom_minimum_size = Vector2(360, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#F2E6D6")
	sb.border_width_left = 2
	sb.border_color = Color("#D3BEAA")
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	side_bg.add_theme_stylebox_override("panel", sb)
	hbox.add_child(side_bg)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_bg.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 7)
	scroll.add_child(vbox)

	var title := Label.new()
	title.text = "Accessory Studio (F6)"
	title.add_theme_color_override("font_color", Color("#3D2B22"))
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	# Preset dropdown
	var pr_row := HBoxContainer.new()
	vbox.add_child(pr_row)
	var pr_lbl := Label.new()
	pr_lbl.text = "Preset:"
	pr_lbl.add_theme_color_override("font_color", Color("#4A362C"))
	pr_row.add_child(pr_lbl)
	_opt_preset = OptionButton.new()
	_opt_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for pid in _preset_ids:
		_opt_preset.add_item(pid)
	_opt_preset.selected = maxi(0, _preset_ids.find(_cur_preset))
	_opt_preset.item_selected.connect(func(idx: int) -> void:
		_cur_preset = _preset_ids[idx]
		_cur_slot = 0
		_spawn_current_cat()
	)
	pr_row.add_child(_opt_preset)

	# Create new preset row
	var new_pr_row := HBoxContainer.new()
	new_pr_row.add_theme_constant_override("separation", 4)
	vbox.add_child(new_pr_row)
	_ed_new_preset = LineEdit.new()
	_ed_new_preset.placeholder_text = "Tên preset mới (vd: summer)..."
	_ed_new_preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_pr_row.add_child(_ed_new_preset)
	var btn_new_pr := Button.new()
	btn_new_pr.text = "+ Tạo"
	btn_new_pr.pressed.connect(_create_new_preset)
	new_pr_row.add_child(btn_new_pr)

	# Cat selector grid
	vbox.add_child(_make_section_label("Chọn mèo"))
	var cat_grid := GridContainer.new()
	cat_grid.columns = 3
	cat_grid.add_theme_constant_override("h_separation", 4)
	cat_grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(cat_grid)
	for i in range(CAT_LIST.size()):
		var btn := Button.new()
		btn.text = CAT_LIST[i]["skin"].replace("_1x1", "").replace("_1x2", "").replace("_1x3", "").replace("_2x2", "")
		btn.toggle_mode = true
		btn.pressed.connect(func() -> void:
			_cur_cat_idx = i
			_cur_slot = 0
			_rot_90 = false
			_chk_rot90.set_pressed_no_signal(false)
			_spawn_current_cat()
		)
		cat_grid.add_child(btn)
		_cat_buttons.append(btn)

	var btn_del_cat_skin := Button.new()
	btn_del_cat_skin.text = "Xóa skin của mèo này (về mặc định)"
	btn_del_cat_skin.add_theme_color_override("font_color", Color("#B02A2A"))
	btn_del_cat_skin.pressed.connect(_delete_current_cat_skin)
	vbox.add_child(btn_del_cat_skin)

	# Per-state selector (each state saves independently!)
	vbox.add_child(_make_section_label("Trạng thái (mỗi trạng thái lưu riêng!)"))
	var st_row := HBoxContainer.new()
	vbox.add_child(st_row)
	for st_name in ["IDLE", "SLEEP", "REACT_HOLD", "CATNIP"]:
		var b := Button.new()
		b.text = "REACT" if st_name == "REACT_HOLD" else st_name
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_cur_state = st_name
			_apply_preview_state()
			_sync_ui_from_def()
		)
		st_row.add_child(b)
		_state_buttons[st_name] = b

	var st_info_row := HBoxContainer.new()
	vbox.add_child(st_info_row)
	_lbl_state_badge = Label.new()
	_lbl_state_badge.text = "Đang chỉnh: IDLE (gốc)"
	_lbl_state_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_state_badge.add_theme_color_override("font_color", Color("#2B5B84"))
	_lbl_state_badge.add_theme_font_size_override("font_size", 12)
	st_info_row.add_child(_lbl_state_badge)

	var btn_copy_idle := Button.new()
	btn_copy_idle.text = "Copy từ IDLE"
	btn_copy_idle.pressed.connect(_copy_state_from_idle)
	st_info_row.add_child(btn_copy_idle)

	var tog_row := HBoxContainer.new()
	vbox.add_child(tog_row)
	_chk_rot90 = _make_checkbox("Xoay mèo 90°", false)
	_chk_rot90.toggled.connect(func(v: bool) -> void:
		_rot_90 = v
		if _piece != null:
			_piece.set_rotation_deg(90 if v else 0)
			_update_stage_transform()
	)
	tog_row.add_child(_chk_rot90)

	_chk_shadow = _make_checkbox("Bóng phụ kiện", true)
	_chk_shadow.toggled.connect(func(v: bool) -> void:
		if _piece != null:
			_piece.set_accessory_shadows_visible(v)
	)
	tog_row.add_child(_chk_shadow)

	# Dynamic Slot selector
	vbox.add_child(_make_section_label("Phụ kiện đang gắn trên mèo"))
	_slot_bar = HBoxContainer.new()
	_slot_bar.add_theme_constant_override("separation", 4)
	vbox.add_child(_slot_bar)

	_lbl_acc_name = Label.new()
	_lbl_acc_name.text = "—"
	_lbl_acc_name.add_theme_color_override("font_color", Color("#7A3E52"))
	_lbl_acc_name.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_lbl_acc_name)

	# Enable / Delete row
	var del_row := HBoxContainer.new()
	del_row.add_theme_constant_override("separation", 4)
	vbox.add_child(del_row)
	_chk_enabled = _make_checkbox("Hiện", true)
	_chk_enabled.toggled.connect(func(_v: bool) -> void:
		if not _syncing_ui:
			_apply_ui_to_def()
	)
	del_row.add_child(_chk_enabled)

	var btn_del := Button.new()
	btn_del.text = "Tắt ở state này"
	btn_del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_del.add_theme_color_override("font_color", Color("#B05A20"))
	btn_del.pressed.connect(_delete_current_accessory_for_state)
	del_row.add_child(btn_del)

	var btn_del_perm := Button.new()
	btn_del_perm.text = "Gỡ hẳn"
	btn_del_perm.add_theme_color_override("font_color", Color("#B02A2A"))
	btn_del_perm.pressed.connect(_delete_current_accessory_permanently)
	del_row.add_child(btn_del_perm)

	# Eraser Brush Box
	vbox.add_child(_make_section_label("Tẩy xóa chi tiết phụ kiện"))
	var er_row := HBoxContainer.new()
	er_row.add_theme_constant_override("separation", 6)
	vbox.add_child(er_row)
	_btn_eraser = Button.new()
	_btn_eraser.text = "Tẩy: TẮT (E)"
	_btn_eraser.toggle_mode = true
	_btn_eraser.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_eraser.toggled.connect(func(v: bool) -> void:
		_eraser_active = v
		_btn_eraser.text = "Tẩy: ĐANG BẬT (E)" if v else "Tẩy: TẮT (E)"
		_stage_drawer.queue_redraw()
	)
	er_row.add_child(_btn_eraser)

	var btn_undo_er := Button.new()
	btn_undo_er.text = "Undo Tẩy"
	btn_undo_er.pressed.connect(_undo_eraser)
	er_row.add_child(btn_undo_er)

	var br_row := HBoxContainer.new()
	vbox.add_child(br_row)
	_lbl_brush = Label.new()
	_lbl_brush.text = "Cỡ tẩy: 10px"
	_lbl_brush.custom_minimum_size = Vector2(95, 0)
	_lbl_brush.add_theme_color_override("font_color", Color("#4A362C"))
	_lbl_brush.add_theme_font_size_override("font_size", 12)
	br_row.add_child(_lbl_brush)

	_sl_brush = HSlider.new()
	_sl_brush.min_value = 2.0
	_sl_brush.max_value = 32.0
	_sl_brush.step = 1.0
	_sl_brush.value = _eraser_radius
	_sl_brush.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sl_brush.value_changed.connect(func(v: float) -> void:
		_eraser_radius = v
		_lbl_brush.text = "Cỡ tẩy: %dpx" % int(v)
		_stage_drawer.queue_redraw()
	)
	br_row.add_child(_sl_brush)

	# Transform SpinBoxes
	_sp_u = _add_spin(vbox, "pos_norm U", -0.5, 1.5, 0.005)
	_sp_v = _add_spin(vbox, "pos_norm V", -0.5, 1.5, 0.005)

	_chk_lock_xy = _make_checkbox("Lock scale_x = scale_y", false)
	_chk_lock_xy.toggled.connect(func(v: bool) -> void: _lock_scale_xy = v)
	vbox.add_child(_chk_lock_xy)

	_sp_sx = _add_spin(vbox, "scale_x", 0.1, 2.5, 0.01)
	_sp_sy = _add_spin(vbox, "scale_y", 0.1, 2.5, 0.01)

	_sp_rot = _add_spin(vbox, "rot_deg (Xoay)", -180.0, 180.0, 1.0)
	_sl_rot = HSlider.new()
	_sl_rot.min_value = -180.0
	_sl_rot.max_value = 180.0
	_sl_rot.step = 1.0
	_sl_rot.value_changed.connect(func(val: float) -> void:
		if not _syncing_ui:
			_sp_rot.value = val
	)
	vbox.add_child(_sl_rot)
	var rot_btns := HBoxContainer.new()
	rot_btns.add_theme_constant_override("separation", 4)
	vbox.add_child(rot_btns)
	for delta_r in [-15.0, -5.0, 0.0, 5.0, 15.0]:
		var rb := Button.new()
		rb.text = "0°" if delta_r == 0.0 else ("%+d°" % int(delta_r))
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.pressed.connect(func() -> void:
			_sp_rot.value = 0.0 if delta_r == 0.0 else clampf(_sp_rot.value + delta_r, -180.0, 180.0)
		)
		rot_btns.add_child(rb)

	_sp_skew = _add_spin(vbox, "skew_deg (Nghiêng)", -35.0, 35.0, 1.0)
	_sl_skew = HSlider.new()
	_sl_skew.min_value = -35.0
	_sl_skew.max_value = 35.0
	_sl_skew.step = 1.0
	_sl_skew.value_changed.connect(func(val: float) -> void:
		if not _syncing_ui:
			_sp_skew.value = val
	)
	vbox.add_child(_sl_skew)

	var flip_row := HBoxContainer.new()
	flip_row.add_theme_constant_override("separation", 6)
	vbox.add_child(flip_row)
	_btn_flip_h = Button.new()
	_btn_flip_h.text = "Lật Ngang (Flip H)"
	_btn_flip_h.toggle_mode = true
	_btn_flip_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_flip_h.toggled.connect(func(_v: bool) -> void:
		if not _syncing_ui:
			_apply_ui_to_def()
	)
	flip_row.add_child(_btn_flip_h)

	_btn_flip_v = Button.new()
	_btn_flip_v.text = "Lật Dọc (Flip V)"
	_btn_flip_v.toggle_mode = true
	_btn_flip_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_flip_v.toggled.connect(func(_v: bool) -> void:
		if not _syncing_ui:
			_apply_ui_to_def()
	)
	flip_row.add_child(_btn_flip_v)

	_sp_pu = _add_spin(vbox, "pivot U", 0.0, 1.0, 0.02)
	_sp_pv = _add_spin(vbox, "pivot V", 0.0, 1.0, 0.02)
	_sp_shx = _add_spin(vbox, "shadow_off X", -12.0, 12.0, 0.5)
	_sp_shy = _add_spin(vbox, "shadow_off Y", -12.0, 12.0, 0.5)
	_sp_sha = _add_spin(vbox, "shadow_alpha", 0.0, 0.8, 0.02)

	# Save / Reload
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	vbox.add_child(act_row)

	var btn_save := Button.new()
	btn_save.text = "SAVE (JSON + Ảnh tẩy)"
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.custom_minimum_size = Vector2(0, 42)
	btn_save.pressed.connect(_save_all)
	act_row.add_child(btn_save)

	var btn_reset := Button.new()
	btn_reset.text = "Reload"
	btn_reset.custom_minimum_size = Vector2(70, 42)
	btn_reset.pressed.connect(func() -> void:
		_edited_images.clear()
		_edited_textures.clear()
		_eraser_undo.clear()
		_dirty_textures.clear()
		_load_presets_json()
		CatPiece.reload_skin_presets()
		_spawn_current_cat()
		_set_status("Đã tải lại từ ổ đĩa", Color("#5B473D"))
	)
	act_row.add_child(btn_reset)

	_lbl_status = Label.new()
	_lbl_status.text = "Sẵn sàng — mỗi trạng thái tự lưu riêng khi bạn chỉnh!"
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_status.add_theme_color_override("font_color", Color("#5B473D"))
	_lbl_status.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_lbl_status)


func _make_checkbox(txt: String, pressed_init: bool) -> CheckBox:
	var c := CheckBox.new()
	c.text = txt
	c.button_pressed = pressed_init
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		c.add_theme_color_override(k, Color("#3D2B22"))
	return c


func _make_section_label(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_color_override("font_color", Color("#5B473D"))
	l.add_theme_font_size_override("font_size", 13)
	return l


func _add_spin(parent: Control, label_text: String, lo: float, hi: float, step: float) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(125, 0)
	lbl.add_theme_color_override("font_color", Color("#4A362C"))
	lbl.add_theme_font_size_override("font_size", 12)
	row.add_child(lbl)
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.step = step
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.value_changed.connect(func(val: float) -> void:
		if _syncing_ui:
			return
		if _lock_scale_xy and (sp == _sp_sx or sp == _sp_sy):
			_syncing_ui = true
			_sp_sx.value = val
			_sp_sy.value = val
			_syncing_ui = false
		_apply_ui_to_def()
	)
	row.add_child(sp)
	return sp


func _set_zoom(z: float) -> void:
	_stage_zoom = clampf(z, 0.5, 4.0)
	if _sl_zoom != null:
		_sl_zoom.set_value_no_signal(_stage_zoom)
	if _lbl_zoom != null:
		_lbl_zoom.text = "%d%%" % int(roundf(_stage_zoom * 100.0))
	_update_stage_transform()


func _update_stage_transform() -> void:
	if not is_instance_valid(_piece) or _stage_panel == null or _stage_world == null:
		return
	var panel_center := _stage_panel.size * 0.5
	var psz := _piece.get_pixel_size()
	_piece.position = -psz * 0.5
	_stage_world.position = panel_center + _stage_pan
	_stage_world.scale = Vector2(_stage_zoom, _stage_zoom)
	if _stage_drawer != null:
		_stage_drawer.queue_redraw()


func _get_cur_skin_id() -> String:
	return CAT_LIST[_cur_cat_idx]["skin"]


func _get_cur_acc_list() -> Array:
	var presets: Dictionary = _raw_json.get("presets", {})
	if not presets.has(_cur_preset):
		return []
	var pdict: Dictionary = presets[_cur_preset]
	var sk := _get_cur_skin_id()
	if not pdict.has(sk):
		return []
	var cdict: Dictionary = pdict[sk]
	var arr: Variant = cdict.get("accessories", [])
	return arr if arr is Array else []


func _get_cur_acc_def() -> Dictionary:
	var arr := _get_cur_acc_list()
	if _cur_slot >= 0 and _cur_slot < arr.size() and arr[_cur_slot] is Dictionary:
		return arr[_cur_slot]
	return {}


func _get_state_target_dict(d: Dictionary, create_if_missing: bool) -> Dictionary:
	if _cur_state == "IDLE":
		return d
	if not d.has("state_transforms") or not (d["state_transforms"] is Dictionary):
		if not create_if_missing:
			return {}
		d["state_transforms"] = {}
	var st_map: Dictionary = d["state_transforms"]
	if not st_map.has(_cur_state) or not (st_map[_cur_state] is Dictionary):
		if not create_if_missing:
			return {}
		# Seed new state transform from base IDLE (plus any legacy state_offsets)
		var base_pn: Array = d.get("pos_norm", [0.5, 0.5])
		var seed_u := float(base_pn[0])
		var seed_v := float(base_pn[1])
		var seed_rot := float(d.get("rot_deg", 0.0))
		var leg: Variant = d.get("state_offsets", {})
		if leg is Dictionary and (leg as Dictionary).has(_cur_state):
			var oa: Array = (leg as Dictionary)[_cur_state]
			if oa.size() >= 2:
				seed_u += float(oa[0])
				seed_v += float(oa[1])
			if oa.size() >= 3:
				seed_rot += float(oa[2])
		var seed_d := {
			"pos_norm": [snappedf(seed_u, 0.001), snappedf(seed_v, 0.001)],
			"scale_rel": float(d.get("scale_rel", 0.5)),
			"rot_deg": snappedf(seed_rot, 0.5),
		}
		if d.has("scale_xy"):
			seed_d["scale_xy"] = (d["scale_xy"] as Array).duplicate()
		if d.has("skew_deg"):
			seed_d["skew_deg"] = float(d["skew_deg"])
		if d.has("pivot_norm"):
			seed_d["pivot_norm"] = (d["pivot_norm"] as Array).duplicate()
		if d.has("base_flip_h"):
			seed_d["base_flip_h"] = bool(d["base_flip_h"])
		if d.has("base_flip_v"):
			seed_d["base_flip_v"] = bool(d["base_flip_v"])
		st_map[_cur_state] = seed_d
	return st_map[_cur_state]


func _copy_state_from_idle() -> void:
	if _cur_state == "IDLE":
		_set_status("Đang ở IDLE (trạng thái gốc)", Color("#5B473D"))
		return
	var d := _get_cur_acc_def()
	if d.is_empty():
		return
	if d.has("state_transforms") and d["state_transforms"] is Dictionary:
		(d["state_transforms"] as Dictionary).erase(_cur_state)
	if d.has("state_offsets") and d["state_offsets"] is Dictionary:
		(d["state_offsets"] as Dictionary).erase(_cur_state)
	_push_live_defs_to_piece()
	_sync_ui_from_def()
	_set_status("Đã reset %s về giống IDLE" % _cur_state, Color("#2B5B84"))


func _spawn_current_cat() -> void:
	if is_instance_valid(_piece):
		_piece.queue_free()
	var cinfo: Dictionary = CAT_LIST[_cur_cat_idx]
	_piece = CatPiece.new()
	_stage_world.add_child(_piece)
	# Edit the preset without gameplay equipment or frame corrections.
	_piece.setup({"id": cinfo["skin"], "shape_id": cinfo["shape"], "skin_id": cinfo["skin"]}, STAGE_CELL_SIZE, false)
	_piece.is_placed = false
	_piece.set_rotation_deg(90 if _rot_90 else 0)
	_piece.apply_skin_preset(_cur_preset)
	_piece.set_accessory_shadows_visible(_chk_shadow.button_pressed)
	_apply_preview_state()
	_push_live_defs_to_piece()
	_update_stage_transform()
	_sync_ui_from_def()


func _apply_preview_state() -> void:
	if not is_instance_valid(_piece):
		return
	_piece.set_catnip(_cur_state == "CATNIP")
	if _cur_state == "IDLE":
		_piece.set_anim_state(CatPiece.AnimState.IDLE_TRAY)
		_piece._play_sheet_mode("IDLE")
	elif _cur_state == "SLEEP":
		_piece.set_anim_state(CatPiece.AnimState.IDLE_PLACED_SATISFIED)
		if _piece._sheet_clips.has("to_sleep"):
			var ms: Dictionary = _piece._sheet_clips["to_sleep"]["meta"]
			_piece._play_sheet_mode("SLEEP")
			_piece._sheet_frame = maxi(0, int(ms.get("frame_count", 1)) - 1)
			_piece._sheet_holding_last = true
			_piece._apply_sheet_frame()
			_piece._update_accessory_transforms()
	elif _cur_state == "REACT_HOLD":
		_piece.set_anim_state(CatPiece.AnimState.IDLE_TRAY)
		if _piece._sheet_clips.has("to_react"):
			var mr: Dictionary = _piece._sheet_clips["to_react"]["meta"]
			var fc := int(mr.get("frame_count", 1))
			var peak := clampi(int(mr.get("react_peak_frame", fc - 1)), 0, fc - 1)
			_piece._play_sheet_mode("REACT_HOLD")
			_piece._sheet_frame = peak
			_piece._sheet_holding_last = true
			_piece._apply_sheet_frame()
			_piece._update_accessory_transforms()
	if _stage_drawer != null:
		_stage_drawer.queue_redraw()


func _rebuild_folder_filter() -> void:
	if _lib_folder_opt == null:
		return
	var prev := _lib_folder_opt.get_item_text(_lib_folder_opt.selected) if _lib_folder_opt.selected >= 0 else "Tất cả thư mục"
	_lib_folder_opt.clear()
	_lib_folder_opt.add_item("Tất cả thư mục")
	var folders: Array[String] = []
	for it in _lib_all_items:
		var fl := str(it["folder"])
		if not folders.has(fl):
			folders.append(fl)
	for fl in folders:
		_lib_folder_opt.add_item(fl)
	var sel_i := 0
	for i in range(_lib_folder_opt.item_count):
		if _lib_folder_opt.get_item_text(i) == prev:
			sel_i = i
			break
	_lib_folder_opt.selected = sel_i


func _refresh_library_list() -> void:
	if _lib_list == null:
		return
	_lib_list.clear()
	_lib_filtered.clear()
	var want_folder := _lib_folder_opt.get_item_text(_lib_folder_opt.selected) if (_lib_folder_opt != null and _lib_folder_opt.selected > 0) else ""
	var query := _lib_search.text.strip_edges().to_lower() if _lib_search != null else ""
	for it in _lib_all_items:
		if want_folder != "" and str(it["folder"]) != want_folder:
			continue
		var nm := str(it["id"])
		if query != "" and not nm.to_lower().contains(query):
			continue
		_lib_filtered.append(it)
		var tag := " [ANIM]" if bool(it["is_anim"]) else ""
		_lib_list.add_item(nm + tag, it["icon"] as Texture2D)


func _create_new_preset() -> void:
	var raw_name := _ed_new_preset.text.strip_edges().to_lower().replace(" ", "_")
	if raw_name == "" or raw_name == "default":
		_set_status("Nhập tên preset hợp lệ (khác default)!", Color("#B02A2A"))
		return
	if not _raw_json.has("presets") or not (_raw_json["presets"] is Dictionary):
		_raw_json["presets"] = {}
	var presets: Dictionary = _raw_json["presets"]
	if not presets.has(raw_name):
		presets[raw_name] = {}
	if not _preset_ids.has(raw_name):
		_preset_ids.append(raw_name)
		_opt_preset.add_item(raw_name)
	_cur_preset = raw_name
	_opt_preset.selected = _preset_ids.find(raw_name)
	_ed_new_preset.text = ""
	_cur_slot = 0
	_spawn_current_cat()
	_set_status("Đã tạo preset '%s' — chọn đồ từ Kho để gắn!" % raw_name, Color("#2E7D32"))


func _add_library_item(filtered_idx: int, only_current_state: bool) -> void:
	if filtered_idx < 0 or filtered_idx >= _lib_filtered.size():
		return
	var item: Dictionary = _lib_filtered[filtered_idx]
	if not _raw_json.has("presets") or not (_raw_json["presets"] is Dictionary):
		_raw_json["presets"] = {}
	var presets: Dictionary = _raw_json["presets"]
	if not presets.has(_cur_preset) or not (presets[_cur_preset] is Dictionary):
		presets[_cur_preset] = {}
	var pdict: Dictionary = presets[_cur_preset]
	var sk := _get_cur_skin_id()
	if not pdict.has(sk) or not (pdict[sk] is Dictionary):
		pdict[sk] = {"label": _cur_preset + " " + sk, "recolor_enabled": false, "accessories": []}
	var cdict: Dictionary = pdict[sk]
	if not cdict.has("accessories") or not (cdict["accessories"] is Array):
		cdict["accessories"] = []
	var arr: Array = cdict["accessories"]
	if arr.size() >= 8:
		_set_status("Tối đa 8 phụ kiện/mèo!", Color("#B02A2A"))
		return

	var default_sh_col: String = str({
		"cream_1x1": "#6E4326",
		"calico_1x2": "#523845",
		"white_1x3": "#1B1B3E",
		"black_2x2": "#384A58",
		"orange_l3": "#7A2A2A",
	}.get(sk, "#5A4668"))

	var new_acc: Dictionary = {
		"id": str(item["id"]),
		"texture": str(item["path"]),
		"pos_norm": [0.5, 0.35],
		"scale_rel": 0.55,
		"rot_deg": 0.0,
		"z_offset": 2.0 + float(arr.size()),
		"flip_follow": true,
		"shadow_color": default_sh_col,
		"shadow_alpha": 0.24,
		"shadow_offset": [1.5, 3.0],
	}
	if only_current_state:
		if _cur_state == "IDLE":
			new_acc["state_transforms"] = {
				"SLEEP": {"enabled": false},
				"REACT_HOLD": {"enabled": false},
				"CATNIP": {"enabled": false},
			}
		else:
			new_acc["enabled"] = false
			var st_m: Dictionary = {}
			for st_k in ["SLEEP", "REACT_HOLD", "CATNIP"]:
				if st_k == _cur_state:
					st_m[st_k] = {
						"pos_norm": [0.5, 0.35],
						"scale_rel": 0.55,
						"rot_deg": 0.0,
						"enabled": true,
						"shadow_offset": [1.5, 3.0],
						"shadow_alpha": 0.24,
					}
				else:
					st_m[st_k] = {"enabled": false}
			new_acc["state_transforms"] = st_m

	arr.append(new_acc)
	_cur_slot = arr.size() - 1
	_push_live_defs_to_piece()
	_sync_ui_from_def()
	var scope_txt := ("chỉ ở %s" % _cur_state) if only_current_state else "tất cả trạng thái"
	_set_status("Đã thêm '%s' (%s)" % [str(item["id"]), scope_txt], Color("#2E7D32"))


func _rebuild_slot_buttons() -> void:
	if _slot_bar == null:
		return
	for ch in _slot_bar.get_children():
		ch.queue_free()
	_slot_buttons.clear()
	var arr := _get_cur_acc_list()
	if arr.is_empty():
		var empty_l := Label.new()
		empty_l.text = "(Chưa gắn phụ kiện — chọn ở Kho bên trái)"
		empty_l.add_theme_color_override("font_color", Color("#7A6558"))
		empty_l.add_theme_font_size_override("font_size", 12)
		_slot_bar.add_child(empty_l)
		return
	_cur_slot = clampi(_cur_slot, 0, arr.size() - 1)
	for si in range(arr.size()):
		var sb_btn := Button.new()
		sb_btn.text = "#%d" % (si + 1)
		sb_btn.tooltip_text = str((arr[si] as Dictionary).get("id", "Slot %d" % (si + 1)))
		sb_btn.toggle_mode = true
		sb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var slot_idx := si
		sb_btn.pressed.connect(func() -> void:
			_cur_slot = slot_idx
			_sync_ui_from_def()
			_stage_drawer.queue_redraw()
		)
		_slot_bar.add_child(sb_btn)
		_slot_buttons.append(sb_btn)


func _delete_current_accessory_permanently() -> void:
	var arr := _get_cur_acc_list()
	if _cur_slot < 0 or _cur_slot >= arr.size():
		return
	var removed_id := str((arr[_cur_slot] as Dictionary).get("id", "acc"))
	arr.remove_at(_cur_slot)
	_cur_slot = clampi(_cur_slot, 0, maxi(0, arr.size() - 1))
	_push_live_defs_to_piece()
	_sync_ui_from_def()
	_set_status("Đã gỡ hẳn '%s' khỏi mèo này (bấm SAVE để lưu)" % removed_id, Color("#B02A2A"))


func _sync_ui_from_def() -> void:
	_syncing_ui = true
	_rebuild_slot_buttons()
	if _btn_add_state_only != null:
		_btn_add_state_only.text = "+ Chỉ thêm ở %s" % ("REACT" if _cur_state == "REACT_HOLD" else _cur_state)
	for i in range(_cat_buttons.size()):
		_cat_buttons[i].set_pressed_no_signal(i == _cur_cat_idx)
	for i in range(_slot_buttons.size()):
		_slot_buttons[i].set_pressed_no_signal(i == _cur_slot)
	for st_k in _state_buttons.keys():
		(_state_buttons[st_k] as Button).set_pressed_no_signal(st_k == _cur_state)

	var d := _get_cur_acc_def()
	_lbl_acc_name.text = str(d.get("id", "(trống)"))
	var st_ov := _get_state_target_dict(d, false)
	var has_custom_st := (_cur_state != "IDLE" and not st_ov.is_empty())
	if _cur_state == "IDLE":
		_lbl_state_badge.text = "Đang chỉnh: IDLE (mặc định gốc)"
	else:
		_lbl_state_badge.text = "Đang chỉnh riêng: %s%s" % [_cur_state, " ★" if has_custom_st else " (theo IDLE)"]

	var pn: Array = st_ov.get("pos_norm", d.get("pos_norm", [0.5, 0.5]))
	var u := float(pn[0])
	var v := float(pn[1])
	var rot := float(st_ov.get("rot_deg", d.get("rot_deg", 0.0)))
	if _cur_state != "IDLE" and st_ov.is_empty():
		var leg: Variant = d.get("state_offsets", {})
		if leg is Dictionary and (leg as Dictionary).has(_cur_state):
			var oa: Array = (leg as Dictionary)[_cur_state]
			if oa.size() >= 2:
				u += float(oa[0])
				v += float(oa[1])
			if oa.size() >= 3:
				rot += float(oa[2])

	_sp_u.value = u
	_sp_v.value = v
	var srel := float(st_ov.get("scale_rel", d.get("scale_rel", 0.5)))
	var sxy: Variant = st_ov.get("scale_xy", d.get("scale_xy", null))
	_sp_sx.value = float(sxy[0]) if (sxy is Array and (sxy as Array).size() >= 2) else srel
	_sp_sy.value = float(sxy[1]) if (sxy is Array and (sxy as Array).size() >= 2) else srel
	_sp_rot.value = rot
	_sl_rot.value = rot
	var skw := float(st_ov.get("skew_deg", d.get("skew_deg", 0.0)))
	_sp_skew.value = skw
	_sl_skew.value = skw

	var piv: Variant = st_ov.get("pivot_norm", d.get("pivot_norm", [0.5, 0.5]))
	_sp_pu.value = float(piv[0]) if (piv is Array and (piv as Array).size() >= 2) else 0.5
	_sp_pv.value = float(piv[1]) if (piv is Array and (piv as Array).size() >= 2) else 0.5
	_btn_flip_h.set_pressed_no_signal(bool(st_ov.get("base_flip_h", d.get("base_flip_h", false))))
	_btn_flip_v.set_pressed_no_signal(bool(st_ov.get("base_flip_v", d.get("base_flip_v", false))))
	_chk_enabled.set_pressed_no_signal(bool(st_ov.get("enabled", d.get("enabled", true))))

	var sh_off: Variant = st_ov.get("shadow_offset", d.get("shadow_offset", [1.5, 3.0]))
	_sp_shx.value = float(sh_off[0]) if (sh_off is Array and (sh_off as Array).size() >= 2) else 1.5
	_sp_shy.value = float(sh_off[1]) if (sh_off is Array and (sh_off as Array).size() >= 2) else 3.0
	_sp_sha.value = float(st_ov.get("shadow_alpha", d.get("shadow_alpha", 0.24)))
	_syncing_ui = false


func _ensure_other_states_isolated(d: Dictionary) -> void:
	# Before editing IDLE, snapshot any other state that doesn't have its own state_transforms yet
	# so changing or deleting an accessory in IDLE NEVER alters SLEEP / REACT_HOLD / CATNIP!
	if _cur_state != "IDLE":
		return
	if not d.has("state_transforms") or not (d["state_transforms"] is Dictionary):
		d["state_transforms"] = {}
	var st_map: Dictionary = d["state_transforms"]
	for other_st in ["SLEEP", "REACT_HOLD", "CATNIP"]:
		if not st_map.has(other_st):
			var saved_state := _cur_state
			_cur_state = other_st
			_get_state_target_dict(d, true)
			_cur_state = saved_state


func _apply_ui_to_def() -> void:
	var d := _get_cur_acc_def()
	if d.is_empty():
		return
	_ensure_other_states_isolated(d)
	var target := _get_state_target_dict(d, true)
	target["pos_norm"] = [snappedf(_sp_u.value, 0.001), snappedf(_sp_v.value, 0.001)]
	target["rot_deg"] = snappedf(_sp_rot.value, 0.5)

	var sx := snappedf(_sp_sx.value, 0.005)
	var sy := snappedf(_sp_sy.value, 0.005)
	target["scale_rel"] = snappedf((sx + sy) * 0.5, 0.005)
	if absf(sx - sy) > 0.001:
		target["scale_xy"] = [sx, sy]
	else:
		target.erase("scale_xy")

	var skw := snappedf(_sp_skew.value, 0.5)
	if absf(skw) > 0.05:
		target["skew_deg"] = skw
	else:
		target.erase("skew_deg")

	var pu := snappedf(_sp_pu.value, 0.01)
	var pv := snappedf(_sp_pv.value, 0.01)
	if absf(pu - 0.5) > 0.005 or absf(pv - 0.5) > 0.005:
		target["pivot_norm"] = [pu, pv]
	else:
		target.erase("pivot_norm")

	if _btn_flip_h.button_pressed:
		target["base_flip_h"] = true
	else:
		target.erase("base_flip_h")

	if _btn_flip_v.button_pressed:
		target["base_flip_v"] = true
	else:
		target.erase("base_flip_v")

	if not _chk_enabled.button_pressed:
		target["enabled"] = false
	else:
		target.erase("enabled")

	target["shadow_offset"] = [snappedf(_sp_shx.value, 0.5), snappedf(_sp_shy.value, 0.5)]
	target["shadow_alpha"] = snappedf(_sp_sha.value, 0.01)

	_syncing_ui = true
	_sl_rot.value = _sp_rot.value
	_sl_skew.value = _sp_skew.value
	if _cur_state != "IDLE":
		_lbl_state_badge.text = "Đang chỉnh riêng: %s ★" % _cur_state
	_syncing_ui = false
	_push_live_defs_to_piece()


func _get_state_tex_path(d: Dictionary) -> String:
	var base_path := str(d.get("texture", ""))
	if _cur_state == "IDLE" or base_path == "":
		return base_path
	var st_ov := _get_state_target_dict(d, false)
	if st_ov.has("texture") and str(st_ov["texture"]) != "":
		return str(st_ov["texture"])
	# Derive dedicated per-state webp path so erasing in REACT/SLEEP/CATNIP NEVER alters IDLE!
	var suffix := "_" + _cur_state.to_lower()
	if base_path.ends_with(".webp"):
		return base_path.substr(0, base_path.length() - 5) + suffix + ".webp"
	return base_path + suffix + ".webp"


func _push_live_defs_to_piece() -> void:
	if not is_instance_valid(_piece):
		return
	var defs := _get_cur_acc_list()
	_piece._set_accessories(defs)
	_piece._update_accessory_transforms()
	# Re-apply any in-memory erased ImageTextures for the active state
	for i in range(mini(defs.size(), _piece.accessory_slots.size())):
		var d: Dictionary = defs[i]
		var st_ov := _get_state_target_dict(d, false)
		var eff_path := str(st_ov.get("texture", d.get("texture", "")))
		if _edited_textures.has(eff_path):
			var tex: Texture2D = _edited_textures[eff_path]
			_piece.accessory_slots[i].texture = tex
			if i < _piece.accessory_shadows.size():
				_piece.accessory_shadows[i].texture = tex
	if _stage_drawer != null:
		_stage_drawer.queue_redraw()


func _delete_current_cat_skin() -> void:
	var presets: Dictionary = _raw_json.get("presets", {})
	if not presets.has(_cur_preset) or not (presets[_cur_preset] is Dictionary):
		return
	var pdict: Dictionary = presets[_cur_preset]
	var sk := _get_cur_skin_id()
	if not pdict.has(sk):
		_set_status("Mèo '%s' đã ở mặc định trong preset '%s'" % [sk, _cur_preset], Color("#5B473D"))
		return
	pdict.erase(sk)
	if is_instance_valid(_piece):
		_piece.clear_recolor()
		_piece._clear_accessories()
	_sync_ui_from_def()
	if _stage_drawer != null:
		_stage_drawer.queue_redraw()
	_set_status("Đã xóa skin '%s' khỏi '%s' (bấm SAVE để lưu, Reload để hoàn tác)" % [sk, _cur_preset], Color("#B02A2A"))


func _delete_current_accessory_for_state() -> void:
	var d := _get_cur_acc_def()
	if d.is_empty():
		return
	_ensure_other_states_isolated(d)
	var target := _get_state_target_dict(d, true)
	target["enabled"] = false
	_push_live_defs_to_piece()
	_sync_ui_from_def()
	_set_status("Đã xóa '%s' RIÊNG ở %s (trạng thái khác giữ nguyên!)" % [str(d.get("id", "acc")), _cur_state], Color("#B02A2A"))


# --- Eraser Brush Implementation ---

func _ensure_editable_image(tex_path: String, sp: Sprite2D) -> Image:
	if _edited_images.has(tex_path):
		return _edited_images[tex_path]
	var img: Image = sp.texture.get_image().duplicate()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	_edited_images[tex_path] = img
	_edited_textures[tex_path] = ImageTexture.create_from_image(img)
	_eraser_undo[tex_path] = []
	return img


func _push_eraser_undo(tex_path: String, img: Image) -> void:
	if not _eraser_undo.has(tex_path):
		_eraser_undo[tex_path] = []
	var stack: Array = _eraser_undo[tex_path]
	stack.append(img.duplicate())
	if stack.size() > 15:
		stack.pop_front()


func _undo_eraser() -> void:
	var d := _get_cur_acc_def()
	var tex_path := _get_state_tex_path(d)
	if tex_path == "" or not _eraser_undo.has(tex_path):
		_set_status("Chưa có nét tẩy nào ở trạng thái %s để hoàn tác" % _cur_state, Color("#5B473D"))
		return
	var stack: Array = _eraser_undo[tex_path]
	if stack.is_empty():
		_set_status("Hết lịch sử Undo Tẩy", Color("#5B473D"))
		return
	var prev_img: Image = stack.pop_back()
	_edited_images[tex_path] = prev_img
	var tex := ImageTexture.create_from_image(prev_img)
	_edited_textures[tex_path] = tex
	_push_live_defs_to_piece()
	_set_status("Đã Undo 1 nét tẩy (%s)" % _cur_state, Color("#2B5B84"))


func _erase_at_stage_pos(stage_pos: Vector2, is_start: bool) -> void:
	if not is_instance_valid(_piece) or _cur_slot < 0 or _cur_slot >= _piece.accessory_slots.size():
		return
	var sp := _piece.accessory_slots[_cur_slot]
	if not is_instance_valid(sp) or not sp.visible or sp.texture == null:
		return
	var d := _get_cur_acc_def()
	if d.is_empty():
		return
	_ensure_other_states_isolated(d)
	var tex_path := _get_state_tex_path(d)
	if tex_path == "":
		return
	if _cur_state != "IDLE":
		var st_t := _get_state_target_dict(d, true)
		st_t["texture"] = tex_path

	var img := _ensure_editable_image(tex_path, sp)
	if is_start:
		_push_eraser_undo(tex_path, img)

	# Transform stage mouse position into exact Sprite2D texture pixel coordinates
	var global_pt := _stage_panel.get_global_transform() * stage_pos
	var local_sp := sp.get_global_transform().affine_inverse() * global_pt
	var tex_sz := Vector2(img.get_width(), img.get_height())
	var rel := local_sp - sp.offset
	if sp.flip_h:
		rel.x = -rel.x
	if sp.flip_v:
		rel.y = -rel.y
	var px_center := rel + tex_sz * 0.5

	var r := _eraser_radius
	var r_sq := r * r
	var x0 := maxi(0, int(floorf(px_center.x - r - 1.0)))
	var y0 := maxi(0, int(floorf(px_center.y - r - 1.0)))
	var x1 := mini(img.get_width() - 1, int(ceilf(px_center.x + r + 1.0)))
	var y1 := mini(img.get_height() - 1, int(ceilf(px_center.y + r + 1.0)))
	if x0 > x1 or y0 > y1:
		return

	var changed := false
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			var dx := float(px) - px_center.x
			var dy := float(py) - px_center.y
			var dist_sq := dx * dx + dy * dy
			if dist_sq <= r_sq:
				var col := img.get_pixel(px, py)
				if col.a > 0.001:
					var dist := sqrt(dist_sq)
					var feather := clampf((dist - (r - 1.5)) / 1.5, 0.0, 1.0)
					col.a = minf(col.a, col.a * feather)
					if col.a < 0.02:
						col.a = 0.0
					img.set_pixel(px, py, col)
					changed = true

	if changed:
		_dirty_textures[tex_path] = true
		var itex: ImageTexture = _edited_textures[tex_path]
		itex.update(img)
		sp.texture = itex
		if _cur_slot < _piece.accessory_shadows.size():
			_piece.accessory_shadows[_cur_slot].texture = itex


func _on_stage_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_last_mouse_stage = event.position
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = event.pressed
			_drag_last_mouse = event.position
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if Input.is_key_pressed(KEY_SPACE):
				_panning = event.pressed
				_drag_last_mouse = event.position
			elif _eraser_active:
				_erasing_stroke = event.pressed
				if event.pressed:
					_erase_at_stage_pos(event.position, true)
			else:
				_dragging_pos = event.pressed
				_drag_last_mouse = event.position
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_rot = event.pressed
			_drag_last_mouse = event.position
		elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var dir := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if Input.is_key_pressed(KEY_CTRL):
				_set_zoom(_stage_zoom + 0.18 * dir)
			elif _eraser_active:
				_sl_brush.value = clampf(_eraser_radius + 2.0 * dir, 2.0, 32.0)
			else:
				var step := 0.02 * dir
				if Input.is_key_pressed(KEY_SHIFT):
					_sp_sx.value += step
				elif Input.is_key_pressed(KEY_ALT):
					_sp_sy.value += step
				else:
					_syncing_ui = true
					_sp_sx.value += step
					_sp_sy.value += step
					_syncing_ui = false
					_apply_ui_to_def()
	elif event is InputEventMouseMotion:
		_last_mouse_stage = event.position
		var delta_px: Vector2 = event.position - _drag_last_mouse
		_drag_last_mouse = event.position
		if _panning:
			_stage_pan += delta_px
			_update_stage_transform()
		elif _erasing_stroke and _eraser_active:
			_erase_at_stage_pos(event.position, false)
		elif _dragging_pos and is_instance_valid(_piece):
			var world_delta := delta_px / maxf(0.1, _stage_zoom)
			var local_delta := world_delta.rotated(-deg_to_rad(_piece.body_sprite.rotation_degrees))
			var psz := _piece.get_pixel_size()
			var du := local_delta.x / maxf(1.0, psz.x)
			var dv := local_delta.y / maxf(1.0, psz.y)
			_syncing_ui = true
			_sp_u.value += du
			_sp_v.value += dv
			_syncing_ui = false
			_apply_ui_to_def()
		elif _dragging_rot:
			_sp_rot.value += delta_px.x * 0.35
		if _eraser_active and _stage_drawer != null:
			_stage_drawer.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var step := 0.002 if event.shift_pressed else 0.008
		match event.keycode:
			KEY_LEFT:  _sp_u.value -= step
			KEY_RIGHT: _sp_u.value += step
			KEY_UP:    _sp_v.value -= step
			KEY_DOWN:  _sp_v.value += step
			KEY_Q:     _sp_rot.value -= 1.0
			KEY_E:
				_btn_eraser.button_pressed = not _btn_eraser.button_pressed
			KEY_1:     _cur_slot = 0; _sync_ui_from_def(); _stage_drawer.queue_redraw()
			KEY_2:     _cur_slot = 1; _sync_ui_from_def(); _stage_drawer.queue_redraw()
			KEY_Z:
				if event.ctrl_pressed:
					_undo_eraser()
			KEY_S:
				if event.ctrl_pressed:
					_save_all()


func _save_all() -> void:
	var f := FileAccess.open(PRESETS_PATH, FileAccess.WRITE)
	if f == null:
		_set_status("LỖI: Không ghi được skin_presets.json!", Color("#C03030"))
		return
	f.store_string(JSON.stringify(_raw_json, "  ", false) + "\n")
	f.close()

	var saved_imgs := 0
	for tex_path in _dirty_textures.keys():
		if _edited_images.has(tex_path):
			var img: Image = _edited_images[tex_path]
			var abs_path := ProjectSettings.globalize_path(str(tex_path))
			var err := img.save_webp(abs_path, false, 1.0)
			if err == OK:
				saved_imgs += 1
	_dirty_textures.clear()
	CatPiece.reload_skin_presets()
	if saved_imgs > 0:
		_set_status("Đã lưu JSON + %d ảnh phụ kiện đã tẩy!" % saved_imgs, Color("#2E7D32"))
	else:
		_set_status("Đã lưu vào data/skin_presets.json!", Color("#2E7D32"))


func _set_status(msg: String, col: Color) -> void:
	if _lbl_status != null:
		_lbl_status.text = msg
		_lbl_status.add_theme_color_override("font_color", col)
