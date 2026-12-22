extends Control
class_name DevInspector

signal jump_to_level(level_id: int)
signal auto_solve_requested
signal debug_overlay_toggled(enabled: bool)
signal banner_reserve_toggled(enabled: bool)

var _panel: PanelContainer = null
var _tabs: TabContainer = null
var _debug_check: CheckButton = null
var _banner_check: CheckButton = null
var _telemetry_text: RichTextLabel = null
var _status_label: Label = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.analytics_updated.connect(_refresh_telemetry)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.06, 0.04, 0.14, 0.72)
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)

	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1F1938")
	sb.border_color = Color("#9B7BFF")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", sb)
	margin.add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(root_vbox)

	# Header
	var header := HBoxContainer.new()
	root_vbox.add_child(header)
	var title := Label.new()
	title.text = "DEV / AI INFO DRAWER"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("#FFD166"))
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = " X "
	close_btn.pressed.connect(close_drawer)
	header.add_child(close_btn)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_tabs)

	_build_debug_tab()
	_build_telemetry_tab()
	_build_pipeline_tab()

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color("#7EE8FA"))
	root_vbox.add_child(_status_label)


func _build_debug_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "Debug"
	_tabs.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	_debug_check = CheckButton.new()
	_debug_check.text = "Hiện tọa độ (x,y) & cờ TRUE/FALSE từng mèo"
	_debug_check.toggled.connect(func(on: bool) -> void:
		debug_overlay_toggled.emit(on)
	)
	vbox.add_child(_debug_check)

	_banner_check = CheckButton.new()
	_banner_check.text = "Hiện khung Banner Reserve (50px)"
	_banner_check.toggled.connect(func(on: bool) -> void:
		banner_reserve_toggled.emit(on)
	)
	vbox.add_child(_banner_check)

	var solve_btn := Button.new()
	solve_btn.text = "Auto-Solve màn hiện tại"
	solve_btn.pressed.connect(func() -> void:
		auto_solve_requested.emit()
		close_drawer()
	)
	vbox.add_child(solve_btn)

	var boost_btn := Button.new()
	boost_btn.text = "+5 tất cả Boosters & +200 Cá (Test)"
	boost_btn.pressed.connect(func() -> void:
		if has_node("/root/SaveManager"):
			SaveManager.add_booster("hint", 5)
			SaveManager.add_booster("wand", 5)
			SaveManager.add_booster("catnip", 5)
			SaveManager.add_fish(200, "dev_grant")
			_set_status("Đã cộng +5 boosters & +200 Cá.")
	)
	vbox.add_child(boost_btn)

	var lbl := Label.new()
	lbl.text = "Nhảy nhanh tới màn chơi (LVL 1..10):"
	vbox.add_child(lbl)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	for lv_id in range(1, 11):
		var b := Button.new()
		b.text = "LVL %d" % lv_id
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			jump_to_level.emit(lv_id)
			close_drawer()
		)
		grid.add_child(b)


func _build_telemetry_tab() -> void:
	var vbox := VBoxContainer.new()
	vbox.name = "Telemetry"
	vbox.add_theme_constant_override("separation", 8)
	_tabs.add_child(vbox)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(btn_row)

	var copy_btn := Button.new()
	copy_btn.text = "Copy JSON"
	copy_btn.pressed.connect(func() -> void:
		if has_node("/root/AnalyticsManager"):
			DisplayServer.clipboard_set(AnalyticsManager.export_json())
			_set_status("Đã copy JSON Telemetry vào clipboard.")
	)
	btn_row.add_child(copy_btn)

	var csv_btn := Button.new()
	csv_btn.text = "Tải CSV"
	csv_btn.pressed.connect(func() -> void:
		if has_node("/root/AnalyticsManager"):
			var res := AnalyticsManager.download_file("cat_puzzle_events.csv", AnalyticsManager.export_csv())
			_set_status("Xuất CSV: " + res)
	)
	btn_row.add_child(csv_btn)

	var skin_csv_btn := Button.new()
	skin_csv_btn.text = "Tải CSV Skin"
	skin_csv_btn.pressed.connect(func() -> void:
		if has_node("/root/AnalyticsManager"):
			var res := AnalyticsManager.download_file("cat_puzzle_skin_affinity.csv", AnalyticsManager.export_skin_affinity_csv())
			_set_status("Xuất CSV Skin: " + res)
	)
	btn_row.add_child(skin_csv_btn)

	var clear_btn := Button.new()
	clear_btn.text = "Xóa dữ liệu"
	clear_btn.pressed.connect(func() -> void:
		if has_node("/root/AnalyticsManager"):
			AnalyticsManager.clear_all()
			_refresh_telemetry()
			_set_status("Đã xóa sạch events & skin_stats.")
	)
	btn_row.add_child(clear_btn)

	_telemetry_text = RichTextLabel.new()
	_telemetry_text.bbcode_enabled = true
	_telemetry_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_telemetry_text.scroll_active = true
	vbox.add_child(_telemetry_text)


func _build_pipeline_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "AI Pipeline"
	_tabs.add_child(scroll)

	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtl.text = """[b][color=#FFD166]Quy trình sản xuất AI Asset & Level[/color][/b]
1. [b]Google Flow[/b]: Sinh sprite mèo (awake/sleep) & đạo cụ nền trắng #FFFFFF.
2. [b]tools/process_assets.py[/b]: Flood-fill từ 4 mép ngoài tách nền trắng (giữ mắt/lông trắng), tách sheet connected-components, auto-crop, tùy chọn viền sticker trắng 3-4px, căn giữa bội số 128px/ô (lề 7%), xuất WebP q=88 vào [code]res://assets/[/code].
3. [b]tools/generate_levels.py[/b]: Tự kiểm chứng 10/10 màn (biên, đè nhau/vật cản, lấp kín 100%, wants & traits buddy/shy/loud) -> xuất [code]data/levels.json[/code].
4. [b]Godot 4.7.2 Web (Single-Threaded, GL Compatibility)[/b]: Nạp động texture thật nếu có, fallback cel-shaded placeholder khi thiếu.

[b][color=#7EE8FA]Kinh tế Gacha & Quảng cáo dự kiến (Đợt 2)[/color][/b]
• Tỷ lệ Gacha: [b]Common 65%[/b] | [b]Rare 28%[/b] | [b]Epic 7%[/b]
• Bảo hiểm Pity: [b]10 lượt[/b] đảm bảo >= Rare | [b]30 lượt[/b] đảm bảo Epic.
• Trùng skin hoàn Cá: Common 15 / Rare 40 / Epic 90.
• Interstitial dự kiến: không hiện ở LVL 1-2 (FTUE sạch), giãn cách >= 2 màn hoặc >= 120s.
• Banner Reserve: chừa 50px đáy màn gameplay (bật/tắt xem trước ở tab Debug)."""
	scroll.add_child(rtl)


func open_drawer() -> void:
	visible = true
	_refresh_telemetry()
	if has_node("/root/SoundManager"):
		SoundManager.play_ui("ui_popup_open")


func close_drawer() -> void:
	visible = false
	if has_node("/root/SoundManager"):
		SoundManager.play_ui("ui_click")


func _set_status(msg: String) -> void:
	if _status_label:
		_status_label.text = msg


func _refresh_telemetry() -> void:
	if not visible or _telemetry_text == null or not has_node("/root/AnalyticsManager"):
		return
	var lines: PackedStringArray = []
	lines.append("[b][color=#FFD166]Tổng quan phiên[/color][/b]")
	lines.append("Session: [code]%s[/code] | Events: [b]%d[/b] / 600 | Skin tracked: [b]%d[/b]" % [
		AnalyticsManager.session_id,
		AnalyticsManager.events.size(),
		AnalyticsManager.skin_stats.size(),
	])

	lines.append("\n[b][color=#7EE8FA]Bảng cân bằng 10 màn (tô cam nếu Win%% < 50%%)[/color][/b]")
	for r in AnalyticsManager.get_level_summary():
		var wr := float(r["win_rate"])
		var wr_str := ("%.0f%%" % wr) if wr >= 0.0 else "--"
		var row_str := "LVL %02d | Start:%d Win:%d Fail:%d | Win%%:%s | Avg:%.1fs | Boost:%d" % [
			int(r["level_id"]), int(r["starts"]), int(r["wins"]), int(r["fails"]),
			wr_str, float(r["avg_time"]), int(r["boosters"]),
		]
		if wr >= 0.0 and wr < 50.0:
			lines.append("[color=#FF9800]%s[/color]" % row_str)
		else:
			lines.append(row_str)

	lines.append("\n[b][color=#FF9EC4]Xếp hạng Mèo & Skin được yêu thích[/color][/b]")
	var ranking := AnalyticsManager.get_skin_popularity_ranking()
	if ranking.is_empty():
		lines.append("[i]Chưa có dữ liệu skin.[/i]")
	else:
		for i in range(mini(8, ranking.size())):
			var s := ranking[i]
			lines.append("%d. [b]%s[/b] (%s/%s) | Score:%.1f | Wins:%d | Taps:%d" % [
				i + 1, str(s["skin_id"]), str(s["shape_id"]), str(s["biome_theme"]),
				float(s["affinity_score"]), int(s["levels_won"]), int(s["pet_taps"]),
			])

	var by_shape := AnalyticsManager.get_affinity_by_group("shape_id")
	if not by_shape.is_empty():
		var parts: PackedStringArray = []
		for g in by_shape:
			parts.append("%s:%.1f" % [str(g["group"]), float(g["total_score"])])
		lines.append("Gom theo shape_id: " + ", ".join(parts))

	var by_biome := AnalyticsManager.get_affinity_by_group("biome_theme")
	if not by_biome.is_empty():
		var parts2: PackedStringArray = []
		for g in by_biome:
			parts2.append("%s:%.1f" % [str(g["group"]), float(g["total_score"])])
		lines.append("Gom theo biome_theme: " + ", ".join(parts2))

	lines.append("\n[b][color=#A6EDD0]15 Event Log gần nhất[/color][/b]")
	var evs := AnalyticsManager.events
	var start_idx := maxi(0, evs.size() - 15)
	for i in range(evs.size() - 1, start_idx - 1, -1):
		var ev := evs[i]
		lines.append("• [b]%s[/b] %s" % [str(ev.get("event", "")), JSON.stringify(ev.get("props", {}))])

	_telemetry_text.text = "\n".join(lines)
