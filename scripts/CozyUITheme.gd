extends RefCounted
class_name CozyUITheme

const THEME_PATH := "res://assets/ui/cozy_25d_theme.tres"
static var _cached_theme: Theme = null


static func get_theme() -> Theme:
	if _cached_theme == null and ResourceLoader.exists(THEME_PATH):
		_cached_theme = load(THEME_PATH) as Theme
	return _cached_theme


static func make_popup_card_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFF8F0")
	sb.border_color = Color("#7A564D")
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 8
	sb.set_corner_radius_all(26)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 22
	sb.shadow_color = Color("#4E3961", 0.30)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 8)
	return sb


static func make_header_ribbon_style(bg_col: Color = Color("#FBE0AF")) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = Color("#7A564D")
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 5
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	sb.shadow_color = Color("#4E3961", 0.22)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func make_badge_25d_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFF8EC")
	sb.border_color = Color("#785247")
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(16)
	sb.set_content_margin_all(0)
	sb.shadow_color = Color("#5A426E", 0.30)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(1, 3)
	return sb


static func make_timer_pill_style(urgent: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFF0EE") if urgent else Color("#FFF8EC")
	sb.border_color = Color("#D9534F") if urgent else Color("#785247")
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 12
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 7
	sb.shadow_color = Color("#5A426E", 0.28)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(1, 3)
	return sb


static func apply_25d_button(btn: Button, variant: String = "secondary", min_h: float = 48.0) -> void:
	var bg := Color("#F2E4D2")
	var border := Color("#6F4B43")
	var font_col := Color("#5C403B")
	var outline_col := Color(0, 0, 0, 0)
	var outline_sz := 0

	match variant:
		"primary":
			bg = Color("#6EC48F")
			border = Color("#4E6F4E")
			font_col = Color.WHITE
			outline_col = Color("#3D5944")
			outline_sz = 3
		"gold":
			bg = Color("#F7B955")
			border = Color("#785247")
			font_col = Color("#5C403B")
			outline_col = Color("#FFF8EC")
			outline_sz = 2
		"reward":
			bg = Color("#A98AE0")
			border = Color("#5E4686")
			font_col = Color.WHITE
			outline_col = Color("#4B346E")
			outline_sz = 3
		_:
			bg = Color("#F2E4D2")
			border = Color("#6F4B43")
			font_col = Color("#5C403B")

	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = bg
	sb_norm.border_color = border
	sb_norm.border_width_left = 2
	sb_norm.border_width_top = 2
	sb_norm.border_width_right = 2
	sb_norm.border_width_bottom = 6
	sb_norm.set_corner_radius_all(16)
	sb_norm.content_margin_left = 16
	sb_norm.content_margin_right = 16
	sb_norm.content_margin_top = 9
	sb_norm.content_margin_bottom = 11
	sb_norm.shadow_color = Color("#4E3961", 0.22)
	sb_norm.shadow_size = 4
	sb_norm.shadow_offset = Vector2(0, 3)

	var sb_hover := sb_norm.duplicate() as StyleBoxFlat
	sb_hover.bg_color = bg.lightened(0.07)

	var sb_press := sb_norm.duplicate() as StyleBoxFlat
	sb_press.bg_color = bg.darkened(0.08)
	sb_press.border_width_bottom = 2
	sb_press.content_margin_top = 12
	sb_press.content_margin_bottom = 8
	sb_press.shadow_size = 2
	sb_press.shadow_offset = Vector2(0, 1)

	var sb_dis := sb_norm.duplicate() as StyleBoxFlat
	sb_dis.bg_color = Color("#DDD5CC")
	sb_dis.border_color = Color("#9B8C84")
	sb_dis.shadow_color = Color("#4E3961", 0.10)

	btn.custom_minimum_size = Vector2(0, min_h)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("pressed", sb_press)
	btn.add_theme_stylebox_override("disabled", sb_dis)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_color_override("font_disabled_color", Color("#9B8C84"))
	btn.add_theme_font_size_override("font_size", 17)
	if outline_sz > 0:
		btn.add_theme_color_override("font_outline_color", outline_col)
		btn.add_theme_constant_override("outline_size", outline_sz)
