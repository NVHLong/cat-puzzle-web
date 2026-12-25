extends Node

const SFX_POOL_SIZE := 8
const COOLDOWN_MS := 55
const SFX_DIR := "res://assets/audio/sfx/"
const BGM_DIR := "res://assets/audio/bgm/"
const BGM_BASE_DB := -4.0
const BGM_DUCK_OFFSET_DB := -6.0
const SFX_BASE_DB := -1.0
const DEFAULT_FADE_SEC := 0.65

const SHAPE_MEOW_PITCH := {
	"1x1": 1.24,
	"1x2": 1.08,
	"1x3": 0.96,
	"2x2": 0.82,
	"L-3": 1.02,
}

# Maps room theme IDs, screen names, legacy biome BGM IDs, and direct track stems
# to the 4 real OGG BGM tracks under assets/audio/bgm/.
const BGM_MAP := {
	"hub": "bgm_hub_cozy",
	"home": "bgm_hub_cozy",
	"map": "bgm_hub_cozy",
	"cozy_lavender": "bgm_hub_cozy",
	"Cozy Lavender": "bgm_hub_cozy",
	"bgm_hub_cozy": "bgm_hub_cozy",
	"bgm_bakery": "bgm_hub_cozy",

	"gameplay": "bgm_gameplay_sunny",
	"sunny_cream": "bgm_gameplay_sunny",
	"Sunny Cream": "bgm_gameplay_sunny",
	"matcha_balcony": "bgm_gameplay_sunny",
	"Matcha Balcony": "bgm_gameplay_sunny",
	"bgm_gameplay_sunny": "bgm_gameplay_sunny",
	"bgm_living_room": "bgm_gameplay_sunny",
	"bgm_garden": "bgm_gameplay_sunny",

	"starry_room": "bgm_gameplay_night",
	"Starry Room": "bgm_gameplay_night",
	"night": "bgm_gameplay_night",
	"bgm_gameplay_night": "bgm_gameplay_night",
	"bgm_neon_arcade": "bgm_gameplay_night",
	"bgm_space_station": "bgm_gameplay_night",

	"gacha": "bgm_gacha_excited",
	"bgm_gacha_excited": "bgm_gacha_excited",
}

# Maps both canonical sfx_* IDs and legacy gameplay/UI call names to the 10 OGG SFX tracks.
const SFX_ALIAS_MAP := {
	"sfx_ui_click": "sfx_ui_click",
	"ui_click": "sfx_ui_click",
	"ui_tab": "sfx_ui_click",
	"ui_popup_open": "sfx_ui_click",

	"sfx_cat_pickup": "sfx_cat_pickup",
	"cat_pickup": "sfx_cat_pickup",

	"sfx_cat_rotate": "sfx_cat_rotate",
	"cat_rotate": "sfx_cat_rotate",

	"sfx_cat_drop_ok": "sfx_cat_drop_ok",
	"cat_drop_ok": "sfx_cat_drop_ok",

	"sfx_cat_drop_bad": "sfx_cat_drop_bad",
	"cat_drop_bad": "sfx_cat_drop_bad",
	"cat_locked": "sfx_cat_drop_bad",

	"sfx_cat_purr_happy": "sfx_cat_purr_happy",
	"cat_purr": "sfx_cat_purr_happy",
	"cat_satisfy": "sfx_cat_purr_happy",
	"fav_heart": "sfx_cat_purr_happy",

	"sfx_cat_unhappy": "sfx_cat_unhappy",
	"fail_soft": "sfx_cat_unhappy",

	"sfx_coin_collect": "sfx_coin_collect",
	"fish_collect": "sfx_coin_collect",
	"star_pop": "sfx_coin_collect",
	"gacha_pop": "sfx_coin_collect",

	"sfx_gacha_dial_turn": "sfx_gacha_dial_turn",
	"gacha_shake": "sfx_gacha_dial_turn",

	"sfx_victory_fanfare": "sfx_victory_fanfare",
	"victory_jingle": "sfx_victory_fanfare",
	"gacha_rare": "sfx_victory_fanfare",
	"gacha_epic": "sfx_victory_fanfare",
}

var _audio_unlocked: bool = false
var _pending_bgm_id: String = ""
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _stream_cache: Dictionary = {}
var _last_play_ms: Dictionary = {}

var _bgm_a: AudioStreamPlayer = null
var _bgm_b: AudioStreamPlayer = null
var _bgm_active_is_a: bool = true
var _bgm_tween: Tween = null
var _current_bgm_id: String = ""

var _bgm_muted: bool = false
var _sfx_muted: bool = false
var _bgm_volume: float = 0.85
var _sfx_volume: float = 0.90
var _is_ducked: bool = false
var _is_urgent: bool = false
var _focus_muted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Browsers block Web Audio autoplay until the first user gesture; desktop/headless can start immediately.
	_audio_unlocked = not OS.has_feature("web")

	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXChannel%d" % i
		p.bus = _safe_bus("SFX")
		add_child(p)
		_sfx_players.append(p)

	_bgm_a = AudioStreamPlayer.new()
	_bgm_a.name = "BGMA"
	_bgm_a.bus = _safe_bus("BGM")
	add_child(_bgm_a)

	_bgm_b = AudioStreamPlayer.new()
	_bgm_b.name = "BGMB"
	_bgm_b.bus = _safe_bus("BGM")
	add_child(_bgm_b)

	if has_node("/root/SaveManager"):
		SaveManager.settings_changed.connect(_sync_from_save)
	_sync_from_save()


func _exit_tree() -> void:
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
		_bgm_tween = null
	for p in _sfx_players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	if is_instance_valid(_bgm_a):
		_bgm_a.stop()
		_bgm_a.stream = null
	if is_instance_valid(_bgm_b):
		_bgm_b.stop()
		_bgm_b.stream = null
	_stream_cache.clear()


func _input(event: InputEvent) -> void:
	if _audio_unlocked:
		return
	var is_gesture := false
	if event is InputEventMouseButton and event.pressed:
		is_gesture = true
	elif event is InputEventScreenTouch and event.pressed:
		is_gesture = true
	elif event is InputEventKey and event.pressed:
		is_gesture = true
	if is_gesture:
		_unlock_web_audio()


func _unlock_web_audio() -> void:
	if _audio_unlocked:
		return
	_audio_unlocked = true
	_apply_bus_settings()
	var target := _pending_bgm_id if _pending_bgm_id != "" else _current_bgm_id
	_pending_bgm_id = ""
	if target != "" and not _is_any_bgm_playing():
		var resume_id := target
		_current_bgm_id = ""
		play_bgm(resume_id, 0.5)


func _is_any_bgm_playing() -> bool:
	return (_bgm_a != null and _bgm_a.playing) or (_bgm_b != null and _bgm_b.playing)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_focus_muted = true
		_set_master_mute(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_focus_muted = false
		_set_master_mute(false)


func _safe_bus(bus_name: String) -> String:
	var target := "SFX" if bus_name == "UI" else bus_name
	var idx := AudioServer.get_bus_index(target)
	return target if idx >= 0 else "Master"


func _set_master_mute(muted: bool) -> void:
	var idx := AudioServer.get_bus_index("Master")
	if idx >= 0:
		AudioServer.set_bus_mute(idx, muted)


func _sync_from_save() -> void:
	if has_node("/root/SaveManager"):
		_bgm_muted = not SaveManager.is_bgm_enabled()
		_sfx_muted = not SaveManager.is_sfx_enabled()
		_bgm_volume = SaveManager.get_bgm_volume()
		_sfx_volume = SaveManager.get_sfx_volume()
	_apply_bus_settings()


func _apply_bus_settings() -> void:
	var bgm_idx := AudioServer.get_bus_index("BGM")
	if bgm_idx >= 0:
		var eff_bgm_mute := _bgm_muted or _bgm_volume <= 0.001
		AudioServer.set_bus_mute(bgm_idx, eff_bgm_mute)
		if not eff_bgm_mute:
			var db := BGM_BASE_DB + linear_to_db(_bgm_volume) + (BGM_DUCK_OFFSET_DB if _is_ducked else 0.0)
			AudioServer.set_bus_volume_db(bgm_idx, db)

	var sfx_idx := AudioServer.get_bus_index("SFX")
	if sfx_idx >= 0:
		var eff_sfx_mute := _sfx_muted or _sfx_volume <= 0.001
		AudioServer.set_bus_mute(sfx_idx, eff_sfx_mute)
		if not eff_sfx_mute:
			AudioServer.set_bus_volume_db(sfx_idx, SFX_BASE_DB + linear_to_db(_sfx_volume))


func _load_stream(base_dir: String, file_stem: String) -> AudioStream:
	var key := base_dir + file_stem
	if _stream_cache.has(key):
		return _stream_cache[key]
	# Prefer newly packed OGG Vorbis assets, with safe fallback to legacy WAV if needed.
	for ext: String in [".ogg", ".wav", ".mp3"]:
		var path: String = base_dir + file_stem + ext
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is AudioStream:
				_stream_cache[key] = res
				return res
	_stream_cache[key] = null
	return null


func resolve_bgm_id(theme_or_bgm_id: String) -> String:
	if theme_or_bgm_id == "":
		return ""
	if BGM_MAP.has(theme_or_bgm_id):
		return str(BGM_MAP[theme_or_bgm_id])
	var lower := theme_or_bgm_id.strip_edges().to_lower().replace(" ", "_")
	if BGM_MAP.has(lower):
		return str(BGM_MAP[lower])
	return theme_or_bgm_id


func resolve_sfx_id(sfx_id: String) -> String:
	if SFX_ALIAS_MAP.has(sfx_id):
		return str(SFX_ALIAS_MAP[sfx_id])
	return sfx_id


func _acquire_sfx_player() -> AudioStreamPlayer:
	for p in _sfx_players:
		if not p.playing:
			return p
	var player := _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	return player


func play_sfx(sfx_name: String, pitch_override: float = -1.0, bus_name: String = "SFX") -> void:
	if _focus_muted or _sfx_muted or _sfx_volume <= 0.001:
		return
	if not _audio_unlocked:
		return
	var resolved := resolve_sfx_id(sfx_name)
	var now_ms := Time.get_ticks_msec()
	var prev_ms := int(_last_play_ms.get(resolved, -9999))
	if now_ms - prev_ms < COOLDOWN_MS:
		return
	_last_play_ms[resolved] = now_ms

	var stream := _load_stream(SFX_DIR, resolved)
	if stream == null and resolved != sfx_name:
		stream = _load_stream(SFX_DIR, sfx_name)
	if stream == null:
		return

	var player := _acquire_sfx_player()
	player.stream = stream
	player.bus = _safe_bus(bus_name)
	player.pitch_scale = pitch_override if pitch_override > 0.0 else randf_range(0.94, 1.06)
	player.volume_db = 0.0
	if DisplayServer.get_name() != "headless":
		player.play()


func play_ui(sfx_name: String, pitch_override: float = -1.0) -> void:
	play_sfx(sfx_name, pitch_override, "SFX")


func play_meow(shape_id: String) -> void:
	var base_pitch: float = float(SHAPE_MEOW_PITCH.get(shape_id, 1.0))
	var jitter := randf_range(0.95, 1.05)
	var clip := "cat_meow_01" if randf() < 0.5 else "cat_meow_02"
	play_sfx(clip, base_pitch * jitter, "SFX")


func play_bgm(theme_or_bgm_id: String, fade_sec: float = DEFAULT_FADE_SEC) -> void:
	var resolved := resolve_bgm_id(theme_or_bgm_id)
	if resolved == "":
		return
	if resolved == _current_bgm_id and _is_any_bgm_playing():
		return

	_current_bgm_id = resolved
	if not _audio_unlocked:
		_pending_bgm_id = resolved
		return

	var stream := _load_stream(BGM_DIR, resolved)
	if stream == null:
		return

	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
		_bgm_tween = null

	var outgoing := _bgm_a if _bgm_active_is_a else _bgm_b
	var incoming := _bgm_b if _bgm_active_is_a else _bgm_a
	_bgm_active_is_a = not _bgm_active_is_a

	incoming.stop()
	incoming.stream = stream
	incoming.bus = _safe_bus("BGM")
	incoming.pitch_scale = 1.06 if _is_urgent else 1.0

	var dur := maxf(0.05, fade_sec)
	incoming.volume_db = -36.0
	if DisplayServer.get_name() == "headless":
		return
	incoming.play()

	_bgm_tween = create_tween().set_parallel(true)
	_bgm_tween.tween_property(incoming, "volume_db", 0.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if outgoing.playing:
		_bgm_tween.tween_property(outgoing, "volume_db", -36.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_bgm_tween.chain().tween_callback(outgoing.stop)


func stop_bgm(fade_sec: float = 0.5) -> void:
	_current_bgm_id = ""
	_pending_bgm_id = ""
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
		_bgm_tween = null
	var dur := maxf(0.05, fade_sec)
	var tw := create_tween().set_parallel(true)
	var any_playing := false
	for p in [_bgm_a, _bgm_b]:
		if p != null and p.playing:
			any_playing = true
			tw.tween_property(p, "volume_db", -36.0, dur)
	if any_playing:
		_bgm_tween = tw
		tw.chain().tween_callback(func() -> void:
			if _bgm_a: _bgm_a.stop()
			if _bgm_b: _bgm_b.stop()
		)
	else:
		tw.kill()


func set_bgm_muted(muted: bool) -> void:
	_bgm_muted = muted
	if has_node("/root/SaveManager"):
		SaveManager.set_setting("bgm_enabled", not muted)
	else:
		_apply_bus_settings()


func is_bgm_muted() -> bool:
	return _bgm_muted


func set_sfx_muted(muted: bool) -> void:
	_sfx_muted = muted
	if has_node("/root/SaveManager"):
		SaveManager.set_setting("sfx_enabled", not muted)
	else:
		_apply_bus_settings()


func is_sfx_muted() -> bool:
	return _sfx_muted


func set_bgm_volume(linear: float) -> void:
	_bgm_volume = clampf(linear, 0.0, 1.0)
	if has_node("/root/SaveManager"):
		SaveManager.set_bgm_volume(_bgm_volume)
	else:
		_apply_bus_settings()


func get_bgm_volume() -> float:
	return _bgm_volume


func set_sfx_volume(linear: float) -> void:
	_sfx_volume = clampf(linear, 0.0, 1.0)
	if has_node("/root/SaveManager"):
		SaveManager.set_sfx_volume(_sfx_volume)
	else:
		_apply_bus_settings()


func get_sfx_volume() -> float:
	return _sfx_volume


func set_ducked(ducked: bool) -> void:
	_is_ducked = ducked
	_apply_bus_settings()


func set_hard_urgency(urgent: bool) -> void:
	_is_urgent = urgent
	var target_pitch := 1.06 if _is_urgent else 1.0
	if _bgm_a:
		_bgm_a.pitch_scale = target_pitch
	if _bgm_b:
		_bgm_b.pitch_scale = target_pitch
