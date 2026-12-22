extends Node

signal analytics_updated

const ANALYTICS_PATH := "user://analytics.json"
const MAX_EVENTS := 600
const REMOTE_BATCH_SIZE := 12

var session_id: String = ""
var session_start_unix: int = 0
var events: Array[Dictionary] = []
var skin_stats: Dictionary = {}
var _remote_queue: Array[Dictionary] = []
var _http: HTTPRequest = null


func _ready() -> void:
	session_start_unix = int(Time.get_unix_time_from_system())
	session_id = "sess_%d_%04d" % [session_start_unix, randi() % 10000]
	_http = HTTPRequest.new()
	add_child(_http)
	_load_local()
	track("session_start", {
		"platform": OS.get_name(),
		"locale": SaveManager.get_locale() if has_node("/root/SaveManager") else "vi",
	})


func _load_local() -> void:
	events.clear()
	skin_stats.clear()
	if not FileAccess.file_exists(ANALYTICS_PATH):
		return
	var file := FileAccess.open(ANALYTICS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		var ev_arr: Variant = parsed.get("events", [])
		if ev_arr is Array:
			for e in ev_arr:
				if e is Dictionary:
					events.append(e)
		var ss: Variant = parsed.get("skin_stats", {})
		if ss is Dictionary:
			skin_stats = ss


func _save_local() -> void:
	var file := FileAccess.open(ANALYTICS_PATH, FileAccess.WRITE)
	if file == null:
		return
	var payload := {
		"session_id": session_id,
		"events": events,
		"skin_stats": skin_stats,
	}
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()


func track(event_name: String, props: Dictionary = {}) -> void:
	var ev := {
		"ts": int(Time.get_unix_time_from_system()),
		"session_id": session_id,
		"event": event_name,
		"props": props.duplicate(true),
	}
	events.append(ev)
	if events.size() > MAX_EVENTS:
		events = events.slice(events.size() - MAX_EVENTS, events.size())

	_update_skin_stats_from_event(event_name, props)
	_save_local()
	_enqueue_remote(ev)
	analytics_updated.emit()


func _ensure_skin_stat(skin_id: String) -> Dictionary:
	if not skin_stats.has(skin_id):
		var meta := LevelData.get_skin(skin_id) if has_node("/root/LevelData") else {}
		skin_stats[skin_id] = {
			"skin_id": skin_id,
			"shape_id": str(meta.get("shape_id", "")),
			"biome_theme": str(meta.get("biome_theme", "")),
			"rarity": str(meta.get("rarity", "common")),
			"equips": 0,
			"levels_played": 0,
			"levels_won": 0,
			"pet_taps": 0,
			"favorite_toggles": 0,
			"wishlist_toggles": 0,
			"album_views": 0,
			"preview_taps": 0,
			"gacha_actions": 0,
		}
	return skin_stats[skin_id]


func _update_skin_stats_from_event(event_name: String, props: Dictionary) -> void:
	var skin_id := str(props.get("skin_id", ""))
	if skin_id == "":
		return
	var st := _ensure_skin_stat(skin_id)
	match event_name:
		"skin_equip":
			st["equips"] = int(st.get("equips", 0)) + 1
		"skin_favorite_toggle":
			if bool(props.get("value", false)):
				st["favorite_toggles"] = int(st.get("favorite_toggles", 0)) + 1
		"skin_wishlist_toggle":
			if bool(props.get("value", false)):
				st["wishlist_toggles"] = int(st.get("wishlist_toggles", 0)) + 1
		"album_skin_view":
			st["album_views"] = int(st.get("album_views", 0)) + 1
		"skin_preview_tap":
			st["preview_taps"] = int(st.get("preview_taps", 0)) + 1
		"gacha_quick_action":
			st["gacha_actions"] = int(st.get("gacha_actions", 0)) + 1


func record_level_skin_usage(
	level_id: int,
	equipped_skins: Dictionary,
	pet_taps: Dictionary,
	won: bool
) -> void:
	for k in equipped_skins.keys():
		var skin_id := str(equipped_skins[k])
		if skin_id == "":
			continue
		var st := _ensure_skin_stat(skin_id)
		st["levels_played"] = int(st.get("levels_played", 0)) + 1
		if won:
			st["levels_won"] = int(st.get("levels_won", 0)) + 1
	for skin_id_key in pet_taps.keys():
		var sid := str(skin_id_key)
		var taps := int(pet_taps[skin_id_key])
		if sid != "" and taps > 0:
			var st2 := _ensure_skin_stat(sid)
			st2["pet_taps"] = int(st2.get("pet_taps", 0)) + taps

	track("level_skin_usage", {
		"level_id": level_id,
		"won": won,
		"equipped_count": equipped_skins.size(),
		"pet_taps": pet_taps.duplicate(true),
	})


func _enqueue_remote(ev: Dictionary) -> void:
	if not has_node("/root/SaveManager"):
		return
	if not SaveManager.is_telemetry_remote_enabled():
		return
	var url := SaveManager.get_telemetry_remote_url().strip_edges()
	if url == "":
		return
	_remote_queue.append(ev)
	if _remote_queue.size() >= REMOTE_BATCH_SIZE:
		flush_remote()


func flush_remote() -> void:
	if _remote_queue.is_empty() or _http == null:
		return
	if not has_node("/root/SaveManager") or not SaveManager.is_telemetry_remote_enabled():
		return
	var url := SaveManager.get_telemetry_remote_url().strip_edges()
	if url == "":
		return
	var batch := _remote_queue.duplicate(true)
	_remote_queue.clear()
	var body := JSON.stringify({"session_id": session_id, "events": batch})
	var headers := PackedStringArray(["Content-Type: application/json"])
	_http.request(url, headers, HTTPClient.METHOD_POST, body)


func get_level_summary() -> Array[Dictionary]:
	var by_lv: Dictionary = {}
	for lv_id in range(1, 11):
		by_lv[lv_id] = {
			"level_id": lv_id,
			"starts": 0,
			"wins": 0,
			"fails": 0,
			"abandons": 0,
			"boosters": 0,
			"total_duration": 0.0,
			"win_rate": 0.0,
			"avg_time": 0.0,
		}

	for ev in events:
		var ename := str(ev.get("event", ""))
		var p: Dictionary = ev.get("props", {})
		var lv_id := int(p.get("level_id", 0))
		if not by_lv.has(lv_id):
			continue
		var row: Dictionary = by_lv[lv_id]
		match ename:
			"level_start":
				row["starts"] = int(row["starts"]) + 1
			"level_complete":
				row["wins"] = int(row["wins"]) + 1
				row["total_duration"] = float(row["total_duration"]) + float(p.get("duration_sec", 0.0))
			"level_fail":
				row["fails"] = int(row["fails"]) + 1
			"level_abandon":
				row["abandons"] = int(row["abandons"]) + 1
			"booster_use":
				row["boosters"] = int(row["boosters"]) + 1

	var result: Array[Dictionary] = []
	for lv_id in range(1, 11):
		var row: Dictionary = by_lv[lv_id]
		var attempts := int(row["wins"]) + int(row["fails"]) + int(row["abandons"])
		row["win_rate"] = (float(row["wins"]) / float(attempts) * 100.0) if attempts > 0 else -1.0
		row["avg_time"] = (float(row["total_duration"]) / float(row["wins"])) if int(row["wins"]) > 0 else 0.0
		result.append(row)
	return result


func get_skin_popularity_ranking() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for sid in skin_stats.keys():
		var st: Dictionary = skin_stats[sid].duplicate(true)
		var score: float = (
			float(st.get("equips", 0)) * 3.0
			+ float(st.get("levels_won", 0)) * 2.0
			+ float(st.get("pet_taps", 0)) * 1.5
			+ float(st.get("favorite_toggles", 0)) * 5.0
			+ float(st.get("wishlist_toggles", 0)) * 4.0
			+ float(st.get("album_views", 0)) * 0.5
		)
		st["affinity_score"] = snappedf(score, 0.1)
		rows.append(st)

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("affinity_score", 0.0)) > float(b.get("affinity_score", 0.0))
	)
	return rows


func get_affinity_by_group(group_key: String) -> Array[Dictionary]:
	var groups: Dictionary = {}
	for row in get_skin_popularity_ranking():
		var g := str(row.get(group_key, "unknown"))
		if g == "":
			g = "unknown"
		if not groups.has(g):
			groups[g] = {
				"group": g,
				"skin_count": 0,
				"total_score": 0.0,
				"pet_taps": 0,
				"levels_won": 0,
			}
		var entry: Dictionary = groups[g]
		entry["skin_count"] = int(entry["skin_count"]) + 1
		entry["total_score"] = snappedf(float(entry["total_score"]) + float(row.get("affinity_score", 0.0)), 0.1)
		entry["pet_taps"] = int(entry["pet_taps"]) + int(row.get("pet_taps", 0))
		entry["levels_won"] = int(entry["levels_won"]) + int(row.get("levels_won", 0))

	var out: Array[Dictionary] = []
	for v in groups.values():
		out.append(v)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("total_score", 0.0)) > float(b.get("total_score", 0.0))
	)
	return out


func export_json() -> String:
	return JSON.stringify({
		"session_id": session_id,
		"event_count": events.size(),
		"level_summary": get_level_summary(),
		"skin_ranking": get_skin_popularity_ranking(),
		"events": events,
	}, "\t")


func export_csv() -> String:
	var lines: PackedStringArray = ["ts,session_id,event,props_json"]
	for ev in events:
		var p_json := JSON.stringify(ev.get("props", {})).replace("\"", "\"\"")
		lines.append("%d,%s,%s,\"%s\"" % [
			int(ev.get("ts", 0)),
			str(ev.get("session_id", "")),
			str(ev.get("event", "")),
			p_json,
		])
	return "\n".join(lines)


func export_skin_affinity_csv() -> String:
	var lines: PackedStringArray = [
		"skin_id,shape_id,biome_theme,rarity,equips,levels_played,levels_won,pet_taps,favorites,wishlist,affinity_score"
	]
	for r in get_skin_popularity_ranking():
		lines.append("%s,%s,%s,%s,%d,%d,%d,%d,%d,%d,%.1f" % [
			str(r.get("skin_id", "")),
			str(r.get("shape_id", "")),
			str(r.get("biome_theme", "")),
			str(r.get("rarity", "")),
			int(r.get("equips", 0)),
			int(r.get("levels_played", 0)),
			int(r.get("levels_won", 0)),
			int(r.get("pet_taps", 0)),
			int(r.get("favorite_toggles", 0)),
			int(r.get("wishlist_toggles", 0)),
			float(r.get("affinity_score", 0.0)),
		])
	return "\n".join(lines)


func download_file(filename: String, content: String, mime: String = "text/csv") -> String:
	if OS.has_feature("web"):
		var bytes := content.to_utf8_buffer()
		JavaScriptBridge.download_buffer(bytes, filename, mime)
		return "web_download:" + filename
	DirAccess.make_dir_recursive_absolute("user://exports")
	var out_path := "user://exports/" + filename
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if file != null:
		file.store_string(content)
		file.close()
	return out_path


func clear_all() -> void:
	events.clear()
	skin_stats.clear()
	_remote_queue.clear()
	_save_local()
	analytics_updated.emit()
