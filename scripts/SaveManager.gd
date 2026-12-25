extends Node

signal save_changed
signal settings_changed
signal currency_changed

const SAVE_PATH := "user://save.json"

var data: Dictionary = {}
var _session_only := false


func _ready() -> void:
	load_save()


func _default_data() -> Dictionary:
	return {
		"stars": {},
		"highest_unlocked": 1,
		"ftue_completed": false,
		"booster_onboarding_seen": false,
		"album_claimed_sets": [],
		"claimed_map_chests": [],
		"fish": 120,
		"tickets": 1,
		"ticket_ads": {"date": "", "used": 0},
		"daily_login": {"last_date": "", "day_index": 1},
		"yarn": 45,
		"gacha_pity": 12,
		"boosters": {
			"hint": 3,
			"wand": 2,
			"catnip": 2,
		},
		"owned_skins": [
			"cream_1x1",
			"calico_1x2",
			"white_1x3",
			"black_2x2",
			"orange_l3",
		],
		"equipped_skins": {
			"1x1": "cream_1x1",
			"1x2": "calico_1x2",
			"1x3": "white_1x3",
			"2x2": "black_2x2",
			"L-3": "orange_l3",
		},
		"equipped_presets": {},
		"favorites": [],
		"wishlist": [],
		"bgm_enabled": true,
		"sfx_enabled": true,
		"bgm_volume": 0.85,
		"sfx_volume": 0.90,
		"fx_enabled": true,
		"telemetry_remote_enabled": false,
		"telemetry_remote_url": "",
		"locale": "vi",
	}


func load_save() -> void:
	# Keep the in-memory game playable when the browser blocks persistent storage.
	if _session_only:
		return
	data = _default_data()
	_session_only = OS.has_feature("web") and not OS.is_userfs_persistent()
	if _session_only:
		return
	if not FileAccess.file_exists(SAVE_PATH):
		save_data()
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		_session_only = true
		return
	var text := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(text) == OK and parser.data is Dictionary:
		_merge_dict(data, parser.data)


func _merge_dict(target: Dictionary, src: Dictionary) -> void:
	for k in src.keys():
		if target.has(k) and target[k] is Dictionary and src[k] is Dictionary:
			_merge_dict(target[k], src[k])
		else:
			target[k] = src[k]


func save_data() -> void:
	if not _session_only:
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if file == null:
			_session_only = true
		else:
			file.store_string(JSON.stringify(data, "\t"))
			file.flush()
			_session_only = file.get_error() != OK
			file.close()
	save_changed.emit()


func get_stars(level_id: int) -> int:
	var stars_dict: Dictionary = data.get("stars", {})
	return int(stars_dict.get(str(level_id), 0))


func get_total_stars() -> int:
	var total := 0
	for id in LevelData.get_level_ids():
		total += clampi(get_stars(id), 0, 3)
	return total


func record_level_win(level_id: int, stars_earned: int) -> void:
	var stars_dict: Dictionary = data.get("stars", {})
	var key := str(level_id)
	var prev := int(stars_dict.get(key, 0))
	if stars_earned > prev:
		stars_dict[key] = stars_earned
	data["stars"] = stars_dict
	var next_lv := LevelData.get_next_level_id(level_id)
	if next_lv > int(data.get("highest_unlocked", 1)):
		data["highest_unlocked"] = next_lv
	if level_id == 1:
		data["ftue_completed"] = true
	save_data()


func is_level_unlocked(level_id: int) -> bool:
	return LevelData.levels_by_id.has(level_id) and level_id <= int(data.get("highest_unlocked", 1))


func get_highest_unlocked_id() -> int:
	var highest := 0
	for id in LevelData.get_level_ids():
		if is_level_unlocked(id):
			highest = id
	return highest


func is_ftue_completed() -> bool:
	return bool(data.get("ftue_completed", false))


func is_booster_onboarding_seen() -> bool:
	return bool(data.get("booster_onboarding_seen", false))


func mark_booster_onboarding_seen() -> void:
	if bool(data.get("booster_onboarding_seen", false)):
		return
	data["booster_onboarding_seen"] = true
	save_data()


func is_album_set_claimed(set_name: String) -> bool:
	var claimed: Array = data.get("album_claimed_sets", [])
	return claimed.has(set_name)


func mark_album_set_claimed(set_name: String) -> void:
	var claimed: Array = data.get("album_claimed_sets", [])
	if claimed.has(set_name):
		return
	claimed.append(set_name)
	data["album_claimed_sets"] = claimed
	save_data()


func get_fish() -> int:
	return int(data.get("fish", 0))


func add_fish(amount: int, reason: String = "reward") -> void:
	if amount == 0:
		return
	data["fish"] = maxi(0, get_fish() + amount)
	save_data()
	currency_changed.emit()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("currency_change", {
			"currency": "fish",
			"delta": amount,
			"balance": data["fish"],
			"reason": reason,
		})


const DAILY_TICKET_ADS := 2


func ticket_ads_left() -> int:
	var claims: Dictionary = data.get("ticket_ads", {})
	if claims.get("date", "") != Time.get_date_string_from_system():
		return DAILY_TICKET_ADS
	return clampi(DAILY_TICKET_ADS - int(claims.get("used", 0)), 0, DAILY_TICKET_ADS)


func claim_ad_ticket() -> bool:
	var left := ticket_ads_left()
	if left == 0:
		return false
	data["ticket_ads"] = {"date": Time.get_date_string_from_system(), "used": DAILY_TICKET_ADS - left + 1}
	add_tickets(1, "gacha_rewarded_ad")
	return true


func is_daily_login_claimed_today() -> bool:
	var dl: Dictionary = data.get("daily_login", {})
	return str(dl.get("last_date", "")) == Time.get_date_string_from_system()


func get_daily_login_day() -> int:
	var dl: Dictionary = data.get("daily_login", {})
	return clampi(int(dl.get("day_index", 1)), 0, 6)


func mark_daily_login_claimed() -> void:
	var cur_day := get_daily_login_day()
	data["daily_login"] = {
		"last_date": Time.get_date_string_from_system(),
		"day_index": cur_day,
	}
	save_data()
	currency_changed.emit()


# --- World Map 3-Star Milestone Chests ---
func is_map_chest_claimed(chest_id: String) -> bool:
	var arr: Array = data.get("claimed_map_chests", [])
	return arr.has(chest_id)


func claim_map_chest(chest_id: String, reward: Dictionary) -> bool:
	if chest_id == "" or is_map_chest_claimed(chest_id):
		return false
	var arr: Array = data.get("claimed_map_chests", [])
	arr.append(chest_id)
	data["claimed_map_chests"] = arr
	var fish_amt := int(reward.get("fish", 0))
	var ticket_amt := int(reward.get("tickets", 0))
	if fish_amt > 0:
		data["fish"] = maxi(0, get_fish() + fish_amt)
	if ticket_amt > 0:
		data["tickets"] = maxi(0, get_tickets() + ticket_amt)
	var boosters_dict: Dictionary = reward.get("boosters", {})
	if not boosters_dict.is_empty():
		var b: Dictionary = data.get("boosters", {})
		for bk in boosters_dict.keys():
			var mapped_k := "catnip" if str(bk) == "nip" else str(bk)
			b[mapped_k] = maxi(0, int(b.get(mapped_k, 0)) + int(boosters_dict[bk]))
		data["boosters"] = b
	save_data()
	currency_changed.emit()
	return true


func get_tickets() -> int:
	return int(data.get("tickets", 0))


func get_yarn() -> int:
	return int(data.get("yarn", 45))


func add_yarn(amount: int) -> void:
	if amount == 0:
		return
	data["yarn"] = maxi(0, get_yarn() + amount)
	save_data()
	currency_changed.emit()


func get_pity() -> int:
	return int(data.get("gacha_pity", 0))


func set_pity(val: int) -> void:
	data["gacha_pity"] = clampi(val, 0, 40)
	save_data()


func add_tickets(amount: int, reason: String = "reward") -> void:
	if amount == 0:
		return
	data["tickets"] = maxi(0, get_tickets() + amount)
	save_data()
	currency_changed.emit()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("currency_change", {
			"currency": "tickets",
			"delta": amount,
			"balance": data["tickets"],
			"reason": reason,
		})


func get_booster_count(booster_id: String) -> int:
	var b: Dictionary = data.get("boosters", {})
	return int(b.get(booster_id, 0))


func consume_booster(booster_id: String) -> bool:
	var cur := get_booster_count(booster_id)
	if cur <= 0:
		return false
	var b: Dictionary = data.get("boosters", {})
	b[booster_id] = cur - 1
	data["boosters"] = b
	save_data()
	return true


func add_booster(booster_id: String, amount: int) -> void:
	var b: Dictionary = data.get("boosters", {})
	b[booster_id] = maxi(0, int(b.get(booster_id, 0)) + amount)
	data["boosters"] = b
	save_data()


func get_equipped_skin(shape_id: String, fallback_skin: String = "") -> String:
	var eq: Dictionary = data.get("equipped_skins", {})
	if eq.has(shape_id) and str(eq[shape_id]) != "":
		return str(eq[shape_id])
	return fallback_skin


func get_equipped_preset(skin_id: String) -> String:
	var presets: Dictionary = data.get("equipped_presets", {})
	return str(presets.get(skin_id, ""))


func equip_skin(shape_id: String, skin_id: String, preset_id: String = "default") -> void:
	var eq: Dictionary = data.get("equipped_skins", {})
	eq[shape_id] = skin_id
	data["equipped_skins"] = eq
	var presets: Dictionary = data.get("equipped_presets", {})
	if preset_id == "":
		presets.erase(skin_id)
	else:
		presets[skin_id] = preset_id
	data["equipped_presets"] = presets
	save_data()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("skin_equip", {"shape_id": shape_id, "skin_id": skin_id, "preset_id": preset_id})


func is_favorite(skin_id: String) -> bool:
	return (data.get("favorites", []) as Array).has(skin_id)


func toggle_favorite(skin_id: String) -> bool:
	var favs: Array = data.get("favorites", [])
	var now_fav := false
	if favs.has(skin_id):
		favs.erase(skin_id)
	else:
		favs.append(skin_id)
		now_fav = true
	data["favorites"] = favs
	save_data()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("skin_favorite_toggle", {"skin_id": skin_id, "value": now_fav})
	return now_fav


func is_wishlisted(skin_id: String) -> bool:
	return (data.get("wishlist", []) as Array).has(skin_id)


func toggle_wishlist(skin_id: String) -> bool:
	var wl: Array = data.get("wishlist", [])
	var now_wl := false
	if wl.has(skin_id):
		wl.erase(skin_id)
	else:
		wl.append(skin_id)
		now_wl = true
	data["wishlist"] = wl
	save_data()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("skin_wishlist_toggle", {"skin_id": skin_id, "value": now_wl})
	return now_wl


func set_setting(key: String, value: Variant) -> void:
	data[key] = value
	save_data()
	settings_changed.emit()
	if has_node("/root/AnalyticsManager"):
		AnalyticsManager.track("settings_toggle", {"key": key, "value": value})


func is_bgm_enabled() -> bool:
	return bool(data.get("bgm_enabled", true))


func is_sfx_enabled() -> bool:
	return bool(data.get("sfx_enabled", true))


func get_bgm_volume() -> float:
	return clampf(float(data.get("bgm_volume", 0.85)), 0.0, 1.0)


func get_sfx_volume() -> float:
	return clampf(float(data.get("sfx_volume", 0.90)), 0.0, 1.0)


func set_bgm_volume(vol: float) -> void:
	data["bgm_volume"] = clampf(vol, 0.0, 1.0)
	save_data()
	settings_changed.emit()


func set_sfx_volume(vol: float) -> void:
	data["sfx_volume"] = clampf(vol, 0.0, 1.0)
	save_data()
	settings_changed.emit()


func is_fx_enabled() -> bool:
	return bool(data.get("fx_enabled", true))


func is_telemetry_remote_enabled() -> bool:
	return bool(data.get("telemetry_remote_enabled", false))


func get_telemetry_remote_url() -> String:
	return str(data.get("telemetry_remote_url", ""))


func get_locale() -> String:
	return str(data.get("locale", "vi"))


func tr_text(vi_text: String, en_text: String) -> String:
	return en_text if get_locale() == "en" else vi_text
