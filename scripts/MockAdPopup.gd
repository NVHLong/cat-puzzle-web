extends CanvasLayer
class_name MockAdPopup

static var _active_popup: MockAdPopup = null


static func is_open() -> bool:
	return _active_popup != null and is_instance_valid(_active_popup)


static func show_ad(host: Node, reward_hint: String, on_closed: Callable) -> bool:
	if is_open() or host == null or host.get_tree() == null:
		return false
	var root := host.get_tree().root
	if root == null:
		return false
	var popup := MockAdPopup.new()
	popup.name = "MockAdPopupLayer"
	popup.layer = 120
	popup.process_mode = Node.PROCESS_MODE_ALWAYS
	_active_popup = popup
	root.add_child(popup)
	popup._build_ui(reward_hint, on_closed)
	return true


func _build_ui(reward_hint: String, on_closed: Callable) -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.10, 0.08, 0.14, 0.62)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var card := Panel.new()
	card.name = "AdCard"
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -280
	card.offset_top = -360
	card.offset_right = 280
	card.offset_bottom = 360
	card.pivot_offset = Vector2(280, 360)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.border_color = Color("#D8D2CC")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(26)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 8)
	card.add_theme_stylebox_override("panel", sb)
	backdrop.add_child(card)

	var font_black: Font = load("res://assets/fonts/NunitoBlack.tres") if ResourceLoader.exists("res://assets/fonts/NunitoBlack.tres") else ThemeDB.fallback_font
	var font_bold: Font = load("res://assets/fonts/NunitoExtraBold.tres") if ResourceLoader.exists("res://assets/fonts/NunitoExtraBold.tres") else ThemeDB.fallback_font

	# Close button (×) at top-right of the white popup
	var close_btn := Button.new()
	close_btn.name = "CloseAdBtn"
	close_btn.text = "×"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_btn.offset_left = -66
	close_btn.offset_top = 16
	close_btn.offset_right = -16
	close_btn.offset_bottom = 66
	close_btn.add_theme_font_override("font", font_black)
	close_btn.add_theme_font_size_override("font_size", 32)
	close_btn.add_theme_color_override("font_color", Color.WHITE)
	close_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	close_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("#5C403B")
	csb.set_corner_radius_all(999)
	var csbh := csb.duplicate() as StyleBoxFlat
	csbh.bg_color = Color("#7A5851")
	var csbp := csb.duplicate() as StyleBoxFlat
	csbp.bg_color = Color("#3F2A26")
	close_btn.add_theme_stylebox_override("normal", csb)
	close_btn.add_theme_stylebox_override("hover", csbh)
	close_btn.add_theme_stylebox_override("pressed", csbp)
	card.add_child(close_btn)

	# Centered minimal ad placeholder content
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.offset_left = -230
	vbox.offset_top = -120
	vbox.offset_right = 230
	vbox.offset_bottom = 120
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	var badge := Label.new()
	badge.text = SaveManager.tr_text("QUẢNG CÁO", "ADVERTISEMENT") if has_node("/root/SaveManager") else "ADVERTISEMENT"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_override("font", font_black)
	badge.add_theme_font_size_override("font_size", 34)
	badge.add_theme_color_override("font_color", Color("#3E322E"))
	vbox.add_child(badge)

	if reward_hint != "":
		var reward_lbl := Label.new()
		reward_lbl.text = reward_hint
		reward_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reward_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		reward_lbl.add_theme_font_override("font", font_bold)
		reward_lbl.add_theme_font_size_override("font_size", 24)
		reward_lbl.add_theme_color_override("font_color", Color("#E68012"))
		vbox.add_child(reward_lbl)

	var sub := Label.new()
	sub.text = SaveManager.tr_text("Bấm × ở góc trên để đóng và nhận quà", "Tap × at top-right to close and claim") if has_node("/root/SaveManager") else "Tap × to close and claim"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_override("font", font_bold)
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color("#8C7E77"))
	vbox.add_child(sub)

	if not has_node("/root/SaveManager") or SaveManager.is_fx_enabled():
		var tw := create_tween()
		tw.tween_property(card, "scale", Vector2.ONE, 0.18).from(Vector2.ONE * 0.92).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	close_btn.pressed.connect(func() -> void:
		if has_node("/root/SoundManager"):
			SoundManager.play_sfx("sfx_ui_click")
		if _active_popup == self:
			_active_popup = null
		queue_free()
		if on_closed.is_valid():
			on_closed.call()
	)
