extends Node2D
## Port (condensed) of funkin.play.PlayState for GDScript.
## params: {"song": id, "difficulty": "normal", "variation": "default", "story": bool,
##          "playlist": [ids], "level_id": String, "campaign_score": int}

# ---- V-Slice constants (funkin.util.Constants / Scoring PBOT1) ----
const HEALTH_MAX := 2.0
const HEALTH_STARTING := 1.0
const HEALTH_SICK_BONUS := 1.5 / 100.0 * HEALTH_MAX
const HEALTH_GOOD_BONUS := 0.75 / 100.0 * HEALTH_MAX
const HEALTH_BAD_BONUS := 0.0
const HEALTH_SHIT_BONUS := -1.0 / 100.0 * HEALTH_MAX
const HEALTH_HOLD_BONUS_PER_SECOND := 6.0 / 100.0 * HEALTH_MAX
const HEALTH_MISS_PENALTY := -4.0 / 100.0 * HEALTH_MAX
const HEALTH_GHOST_MISS_PENALTY := -4.0 / 100.0 * HEALTH_MAX
const SCORE_HOLD_BONUS_PER_SECOND := 250.0
const PBOT1_MAX_SCORE := 500
const PBOT1_SCORING_OFFSET := 54.99
const PBOT1_SCORING_SLOPE := 0.080
const PBOT1_MIN_SCORE := 9.0
const PBOT1_MISS_SCORE := -100
const PBOT1_PERFECT_THRESHOLD := 5.0
const PBOT1_MISS_THRESHOLD := 160.0
const PBOT1_SICK_THRESHOLD := 45.0
const PBOT1_GOOD_THRESHOLD := 90.0
const PBOT1_BAD_THRESHOLD := 135.0
const PBOT1_SHIT_THRESHOLD := 160.0
const DEFAULT_BOP_INTENSITY := 1.015
const DEFAULT_ZOOM_RATE := 4
const DEFAULT_CAMERA_FOLLOW_RATE := 0.04
const STRUMLINE_X_OFFSET := 48.0
const STRUMLINE_Y_OFFSET := 24.0
const COLOR_HEALTH_BAR_RED := Color("#FF0000")
const COLOR_HEALTH_BAR_GREEN := Color("#66FF33")
const NOTE_ACTIONS := ["note_left", "note_down", "note_up", "note_right"]

static var death_counter := 0

var params := {}
var song: Song
var song_id := ""
var difficulty := "normal"
var variation := "default"
var metadata: SongMetadata
var chart: SongChartData
var conductor := Conductor.new()
var note_style: NoteStyle

# nodes
var world: Node2D
var stage: Stage
var bf: Character
var dad: Character
var gf: Character
var hud_layer: CanvasLayer
var hud: Node2D
var controls_layer: CanvasLayer
var hitbox: Hitbox
var player_strumline: Strumline
var opponent_strumline: Strumline
var health_bar_bg: FunkinSprite
var health_bar_fill: Node2D
var icon_p1: HealthIcon
var icon_p2: HealthIcon
var score_label: Label
var botplay_label: Label
var _botplay_sine := 0.0
var coolhud: CoolHUD = null   # CoolHUD 2 (Options → CoolHUD), null when switched off
var song_subtitles: SongSubtitles = null
var subtitles_layer: CanvasLayer = null
var pause_button: FunkinSprite
var pause_layer: CanvasLayer
var pause_menu: PauseMenu
var popup_root: Node2D

# audio
var inst: AudioStreamPlayer
var player_voices: Array = []
var opponent_voices: Array = []
const OPPONENT_VOCAL_PRE_MS := 150.0
const OPPONENT_VOCAL_POST_MS := 250.0
const OPPONENT_VOCAL_MERGE_MS := 150.0
var _opponent_vocal_starts := PackedFloat64Array()
var _opponent_vocal_ends := PackedFloat64Array()
var _has_shared_vocals := false
var _missed_player_vocals := false
var _auto_vocal_state := -1   # last applied state: 0 outside opponent window, 1 inside
var _auto_vocal_mode := ""

# state
var song_time := -5000.0
var song_started := false
var song_ended := false
var starting := true
var paused := false
var game_over := false
var last_beat := -999
var countdown_step := -1          # last countdown step whose SOUND was played (0..3)
var countdown_visual_step := -1   # last countdown step whose SPRITE was shown (0..3)
var _countdown_hook_done := false
var _cd_log := OS.get_cmdline_user_args().has("--cdlog")
var events: Array = []
var event_index := 0
var player_notes: Array = []
var opponent_notes: Array = []
var health := HEALTH_STARTING
var song_score := 0
var combo := 0
var max_combo := 0
var tallies := {"sick": 0, "good": 0, "bad": 0, "shit": 0, "missed": 0, "total": 0}
var key_held := [false, false, false, false]
var opp_hold_until := [-INF, -INF, -INF, -INF]  # song time (ms) until which each opponent lane is holding a sustain
var scroll_speed := 1.0
var use_touch := false
var botplay := false
var _bot_release := [0.0, 0.0, 0.0, 0.0]
var arrows_layout := false

# camera
var cam_follow := Vector2.ZERO     # cameraFollowPoint
var cam_pos := Vector2.ZERO        # actual camera center
var cam_locked_tween := false
var cam_follow_tween: Tween
var stage_zoom := 1.0
var current_camera_zoom := 1.0
var camera_bop_multiplier := 1.0
var camera_bop_intensity := DEFAULT_BOP_INTENSITY
var hud_zoom_intensity := 0.015 * 2.0
var camera_zoom_rate := DEFAULT_ZOOM_RATE
var hud_zoom := 1.0
var zoom_tween: Tween
var hx_zoom_tween_handle = null  # HxApi.TweenHandle for the current zoom_tween (PlayState.cameraZoomTween)
var hx_cam_follow_disabled := false  # FlxG.camera.target == null (script disabled camera following)

# game over
var go_state := ""
# HScript (.hxc) scripts active in this song: stage, song, character scripts.
var hx_scripts: Array = []
var stage_host: HxApi.StageHost
var _last_step := -999999
var _shake_time := 0.0
var _shake_intensity := 0.0
var _flash_rect: ColorRect
var go_music: AudioStreamPlayer
# Round 8: script-driven cutscenes
var hx_in_cutscene := false
var hx_disable_keys := false
var hx_may_pause := true
var countdown_held := false          # onCountdownStart was cancelled by a script (cutscene / dialogue / video)
var cutscene_layer: CanvasLayer      # camCutscene (above the HUD)
var cutscene_root: Node2D
var hx_screen_objects: Array = []    # script sprites on camHUD / camCutscene (screen space)
var _overlays := {}
var dialogue: Node = null

## Song loading screen: true from _ready until every loading stage is done and the overlay is gone.
## While true, _process / input / pause are held so the countdown, music and scripts never start early.
var _loading_song := true
var _song_load_screen: CanvasLayer = null
const SongLoadingScreenScript = preload("res://scripts/play/SongLoadingScreen.gd")

## Solid black cover kept over the scene from the moment the song loading screen goes away until every
## stage prop / character / script object is placed and the camera is snapped (see _show_startup_cover).
var _startup_cover: CanvasLayer = null

func setup(p: Dictionary) -> void:
	params = p

func _ready() -> void:
	DebugConsole.mark_song_entered()
	GlobalAudio.stop_music()
	song_id = params.get("song", "tutorial")
	difficulty = params.get("difficulty", "normal")
	_loading_song = true
	_show_song_load_screen()
	# Let the overlay render before any heavy work (the transition fade, if any, reveals it).
	if not await _song_load_step("Loading chart...", 0.04):
		return
	song = SongRegistry.fetch(song_id)
	if song == null:
		push_error("PlayState: song not found " + song_id)
		_loading_song = false
		if _song_load_screen and is_instance_valid(_song_load_screen):
			_song_load_screen.queue_free()
			_song_load_screen = null
		return
	variation = song.variation_for_difficulty(difficulty, params.get("variation", "default"))
	metadata = song.get_metadata(variation)
	chart = song.get_chart(variation)
	var player_id := str(params.get("player", ""))
	var stage_player := metadata.char_player if metadata != null else ""
	Paths.set_active_mod_priority(Paths.song_mod_priority(song_id, variation, player_id, stage_player))
	conductor.map_time_changes(metadata.time_changes)
	conductor.instrumental_offset = metadata.offset_instrumental
	note_style = NoteStyle.fetch(metadata.note_style)
	scroll_speed = chart.get_scroll_speed(difficulty)
	use_touch = Save.use_touch()
	botplay = params.get("botplay", false) or load("res://scripts/core/Main.gd").botplay
	arrows_layout = use_touch and Save.controls_scheme == "Arrows"

	for a in OS.get_cmdline_user_args():
		if a.begins_with("--end-at="): _debug_end_at = float(a.substr(9)) * 1000.0
	Paths.crumb("PlayState build: %s/%s %s%s" % [song_id, variation, difficulty, " (retry)" if params.get("hx_retry", false) else ""])
	_update_song_load_title()
	if not await _song_load_step("Loading chart...", 0.12, _song_load_detail()):
		return
	_init_world_base()
	if not await _song_load_step("Loading stage...", 0.28):
		return
	_init_world_characters()
	if not await _song_load_step("Loading characters...", 0.44):
		return
	_init_scripts()
	Paths.crumb("world built " + _crumb_chars())
	if not await _song_load_step("Loading scripts...", 0.58):
		return
	var _precache_stages := _collect_precache_stage_ids()
	for _psi in _precache_stages.size():
		var _psid: String = _precache_stages[_psi]
		var _ratio := 0.58 + 0.08 * float(_psi + 1) / float(_precache_stages.size())
		if not await _song_load_step("Preloading stage: %s..." % _psid, _ratio):
			return
		Stage.precache(_psid)
	_init_hud()
	# V-Slice places the health icons when the HUD is created; scripts read iconP1.y in onSongLoaded
	# (Tricky places its health clown relative to it). Before this, the icons were still at (0, 0).
	_update_hud()
	if not await _song_load_step("Loading HUD...", 0.70):
		return
	_init_audio()
	if not await _song_load_step("Loading audio...", 0.84):
		return
	_init_notes()
	if not await _song_load_step("Loading notes...", 0.94):
		return
	if not await _song_load_step("Preparing song...", 1.0):
		return
	# The loading screen used to fade out here, before onCreate / onSongLoaded ran and before the camera was
	# snapped, so the half-placed scene (and script sprites such as overhead pico's PicoFourthWall on
	# camCutscene, drawn above the loading screen) flashed for a few frames. Put an opaque black cover over
	# everything instead and drop the loading screen behind it.
	_show_startup_cover()
	_drop_song_load_screen()
	if not is_inside_tree():
		return
	for pn in _pending_hud:
		if is_instance_valid(pn): hx_add_object(pn)
	_pending_hud.clear()
	_hx_create_except_characters()
	# Stage.onCreate / initCharacters end with refresh() (sort by zIndex). Objects a script adds to the stage
	# after this point are appended on top in Flixel until the next refresh (StageHost.hx_m_add).
	if stage_host != null:
		stage_host._sorted = true
	if params.get("hx_retry", false):
		# a restarted song does not replay its intro cutscene (V-Slice onSongRetry)
		for c in [bf, dad, gf]:
			if c: c.can_play_other_anims = true
		_hx("onSongRetry")
	# ModuleHandler: modules see the state change into PlayState once it is created
	if _hx_module_count > 0:
		HxBridge.dispatch(hx_scripts.slice(0, _hx_module_count), "onStateChangeEnd", {"targetState": HxBridge.globals.get("PlayState", null)})
	_hx("onSongLoaded", {"song": song_id, "difficulty": difficulty, "variation": variation})
	GdModLoader.attach_play_scripts(self, song_id)
	_init_controls()
	Paths.crumb("hud/audio/notes/controls built")
	if not await _song_load_step("Preparing song...", 1.0):
		return
	get_viewport().size_changed.connect(_on_viewport_resized)
	HxShims.SongSequenceShim.ran_before_song = false
	# Events at/below t=0 are applied immediately so the camera starts in the right place.
	events = []
	for ev in chart.events:
		events.append((ev as SongEventData).clone())
	# Camera starts on the girlfriend (like V-Slice) unless an event at t<=0 already focused someone.
	var start_focus: Character = gf if gf else (dad if dad else bf)
	if start_focus:
		cam_follow = start_focus.camera_focus_point
	# Snap the camera there BEFORE t<=0 events run: a tweened FocusCamera at t=0 starts its tween from cam_pos,
	# which was still (0, 0) here, so the camera swept in from the stage's top-left corner (vs wamp 'vamp' intro).
	cam_pos = cam_follow
	_process_events(0.0)
	# V-Slice activates time-0 events when the song reaches 0. Keep the early initial camera,
	# but remember these so a countdown SongSequence does not leave the camera where it moved it.
	for i in range(events.size()):
		var initial: SongEventData = events[i]
		if initial.time == 0.0 and initial.activated and initial.event_kind in ["FocusCamera", "ZoomCamera"]:
			_initial_camera_events.append(initial)
	cam_pos = cam_follow
	current_camera_zoom = stage_zoom if not _zoom_set_by_event else current_camera_zoom
	preload("res://scripts/play/SongScriptPreload.gd").run(self, _preloaded_script_assets)
	# With a negative audio offset the countdown visuals run on a later clock than the sounds: start a bit earlier
	# so the first visual step (beat -4) still happens. With offset >= 0 this is the same as before.
	song_time = -conductor.beat_length_ms * 5.0 - maxf(0.0, -GlobalAudio.latency_ms())
	conductor.update(song_time)
	last_beat = conductor.current_beat
	_update_camera(0.0)
	# Let one frame pass so layout / transforms of everything placed above settle while still covered and held.
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_loading_song = false
	_begin_countdown()
	# Scripts may start cutscenes / dialogues / videos from onCountdownStart: uncover right after it returns,
	# before the next frame is drawn, so a cutscene is never hidden by the cover.
	_hide_startup_cover()

var _zoom_set_by_event := false
var _initial_camera_events: Array = []
var _preloaded_script_assets: Array = []

## Countdown.performCountdown: scripts may cancel onCountdownStart to play a cutscene first, then call
## PlayState.startCountdown() / Countdown.performCountdown() when it is over.
func _begin_countdown() -> void:
	Paths.crumb("begin countdown " + _crumb_chars())
	_countdown_hook_done = true
	_countdown_skipped = false
	var ev := _hx("onCountdownStart", {"step": 0})
	countdown_held = ev.get("eventCanceled", false) and not _countdown_skipped
	if countdown_held:
		print("[PlayState] countdown held by a script (cutscene)")
	else:
		DebugConsole.notify_event("songcdstart")

## PlayState.isInCountdown setter: V-Slice scripts that cancel onCountdownStart to skip 3-2-1-Go
## (e.g. TrickyExpurgationEvents) later set PlayState.instance.isInCountdown = true so the countdown
## clock advances silently to song_time >= 0 and calls _start_song().
func hx_set_is_in_countdown(v: bool) -> void:
	if song_started:
		return
	if v:
		_countdown_skipped = true
		if countdown_held or countdown_step < 0:
			countdown_held = false
			countdown_step = 3
			countdown_visual_step = 3
			var hud = hx_camera_node("hud")
			if hud: hud.visible = true
	else:
		countdown_held = true

## Countdown.skipCountdown(): stopCountdown + Conductor.update(0) -> the song starts right away, no countdown.
var _countdown_skipped := false
func hx_skip_countdown() -> void:
	if song_started:
		return
	_countdown_skipped = true
	countdown_held = false
	hx_in_cutscene = false
	countdown_step = 3
	countdown_visual_step = 3
	song_time = 0.0
	conductor.update(song_time)
	last_beat = conductor.current_beat
	var hud = hx_camera_node("hud")
	if hud: hud.visible = true

func hx_start_countdown() -> void:
	if song_started or (not countdown_held and countdown_step >= 0):
		return
	countdown_held = false
	hx_in_cutscene = false
	countdown_step = -1
	countdown_visual_step = -1
	song_time = -conductor.beat_length_ms * 5.0 - maxf(0.0, -GlobalAudio.latency_ms())
	conductor.update(song_time)
	last_beat = conductor.current_beat
	_countdown_skipped = false
	var ev := _hx("onCountdownStart", {"step": 0})
	countdown_held = ev.get("eventCanceled", false) and not _countdown_skipped
	if not countdown_held:
		DebugConsole.notify_event("songcdstart")
		# PlayState.startCountdown(): `isInCutscene = false; camHUD.visible = true;` -- cutscene scripts
		# (darnell, thorns) hide camHUD and rely on this to bring the HUD/arrows back.
		var hud = hx_camera_node("hud")
		if hud: hud.visible = true
		for ch in [bf, dad, gf]:
			if ch != null and is_instance_valid(ch):
				ch.anim_locked = false
				var cn: String = ch.cur_anim_name
				var is_idle := cn == "idle" or cn == "danceLeft" or cn == "danceRight" or cn.begins_with("idle-") or cn.begins_with("danceLeft-") or cn.begins_with("danceRight-")
				if not is_idle and (ch.finished or bool(ch.cur_anim.get("loop", false))):
					ch.dance(true)

var _pending_hud: Array = []

## PlayState.startSong(): skip what is left of the countdown and start the music now.
func hx_start_song_now() -> void:
	if song_started:
		return
	hx_skip_countdown()
	if not starting:
		starting = true
	_start_song()

## PlayState.endSong(true) from a script (after an ending cutscene) or a finished ENDING video.
func hx_end_song_now(force := true) -> void:
	if game_over or _end_done:
		return
	song_ended = true
	_end_song(force)

## Where a script object goes: game world (stage) or the camHUD / camCutscene screen layers.
func hx_add_object(n: Node) -> void:
	if n.get_parent():
		n.get_parent().remove_child(n)
	var cam := str(n.get_meta("hx_cam", "game"))
	if cam == "custom":
		# a script-made new FlxCamera() (e.g. Vs. Vamp's bloodCam, inserted above camHUD): screen-space, no
		# game-camera scroll/zoom, drawn over the HUD -> the screen overlay layer
		cam = "cutscene"
	if cam == "hud" and hud == null:
		# scripts' onCreate runs before the HUD exists: attach it when _init_hud has built the HUD
		_pending_hud.append(n)
		return
	if cam == "cutscene" or cam == "hud":
		(cutscene_root if cam == "cutscene" else hud).add_child(n)
		if not hx_screen_objects.has(n): hx_screen_objects.append(n)
		if n is FunkinSprite: n.position = n.world_pos
		elif n is HxGroupNode: _sync_screen_group(n)
	else:
		# PlayState.add(): a member after the stage group, so drawn over every stage prop / character
		# (unless its zIndex is negative and refresh() sorts it below the stage).
		if n.get_meta("hx_state_member", false) and n.z_index >= 0:
			_world_over().add_child(n)
		else:
			stage.add_child(n)
		if not stage.world_objects.has(n): stage.world_objects.append(n)

# FlxSpriteGroup members store absolute coordinates. On screen cameras (camHUD / camCutscene)
# Stage.apply_scroll() never runs, so copy each member's script position to its drawn node here.
func _sync_screen_group(g: Node) -> void:
	for c in g.get_children():
		if c is FunkinSprite:
			c.position = c.world_pos
		elif c is HxGroupNode:
			_sync_screen_group(c)

var _over: Node2D = null
func _world_over() -> Node2D:
	if _over == null or not is_instance_valid(_over):
		_over = Node2D.new()
		_over.name = "StateMembers"
		_over.z_index = 3000
		stage.add_child(_over)
	return _over

func hx_remove_object(n: Node) -> void:
	hx_screen_objects.erase(n)
	stage.world_objects.erase(n)
	if n.get_parent():
		n.get_parent().remove_child(n)

func hx_place_object(n: Node) -> void:
	if n.get_parent() == null:
		return
	hx_remove_object(n)
	hx_add_object(n)

func hx_camera_node(which: String):
	match which:
		"hud": return hud
		"cutscene": return cutscene_root
		"custom": return null  # script-made FlxCamera: no layer of its own (visible/alpha are no-ops)
	return world

## FlxG.camera.filters with the rain shader: a full-screen rect after the world that samples the screen.
var _post_bb: BackBufferCopy = null
var _post_rect: ColorRect = null
func hx_set_post_shader(shim) -> void:
	if shim == null:
		if _post_bb and is_instance_valid(_post_bb): _post_bb.visible = false
		if _post_rect and is_instance_valid(_post_rect): _post_rect.visible = false
		return
	if _post_bb == null or not is_instance_valid(_post_bb):
		_post_bb = BackBufferCopy.new()
		_post_bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		_post_bb.z_index = 4000
		add_child(_post_bb)
	if _post_rect == null or not is_instance_valid(_post_rect):
		_post_rect = ColorRect.new()
		_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_post_rect.z_index = 4000
		add_child(_post_rect)
	_post_bb.visible = true
	_post_rect.visible = true
	_post_rect.size = get_viewport_rect().size
	_post_rect.position = Vector2.ZERO
	_post_rect.material = shim.material
	shim.updateViewInfo()

## camGame.filters with translated runtime shaders: [BackBufferCopy, full-screen rect] per filter, drawn after
## the world and below the HUD layer (camHUD filters are not applied).
var _filter_nodes: Array = []
func hx_set_camera_filters(mats: Array) -> void:
	for n in _filter_nodes:
		if is_instance_valid(n): n.queue_free()
	_filter_nodes.clear()
	var vs := get_viewport_rect().size
	for m in mats:
		var bb := BackBufferCopy.new()
		bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		bb.z_index = 3990
		add_child(bb)
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.z_index = 3990
		r.size = vs
		r.material = m
		(m as ShaderMaterial).set_shader_parameter("_ofl_size", vs)
		add_child(r)
		_filter_nodes.append_array([bb, r])

## Full-screen colour rectangle in front of one camera (fades / RetroCameraFade).
func hx_overlay(which: String) -> ColorRect:
	if _overlays.has(which) and is_instance_valid(_overlays[which]):
		return _overlays[which]
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := get_viewport_rect().size
	r.position = -vs
	r.size = vs * 3.0
	r.color = Color(0, 0, 0, 0)
	match which:
		"hud":
			hud.add_child(r)
		"cutscene":
			r.z_index = 4000
			cutscene_root.add_child(r)
		_:
			hud_layer.add_child(r)
			hud_layer.move_child(r, 0)
	_overlays[which] = r
	return r

func hx_tween_camera_to(pos: Vector2, duration: float, ease) -> void:
	if OS.get_cmdline_user_args().has("--camlog"):
		print("[cam] tweenCameraToPosition %s dur=%.2f cam_pos=%s follow=%s gf=%s dad=%s" % [str(pos), duration, str(cam_pos), str(cam_follow), str(gf.camera_focus_point if gf else null), str(dad.camera_focus_point if dad else null)])
	if cam_follow_tween: cam_follow_tween.kill()
	if duration <= 0.0:
		cam_locked_tween = false
		cam_follow = pos
		cam_pos = pos
		return
	cam_locked_tween = true
	cam_follow = cam_pos
	cam_follow_tween = _apply_ease(create_tween(), str(ease) if ease is String else "linear", "")
	cam_follow_tween.tween_property(self, "cam_follow", pos, duration)
	cam_follow_tween.finished.connect(func(): cam_locked_tween = false)

func hx_tween_camera_zoom(zoom: float, duration: float, direct: bool, ease) -> void:
	var target := zoom * (1.0 if direct else stage_zoom)
	if zoom_tween: zoom_tween.kill()
	if duration <= 0.0:
		current_camera_zoom = target
		return
	zoom_tween = _apply_ease(create_tween(), str(ease) if ease is String else "linear", "")
	zoom_tween.tween_property(self, "current_camera_zoom", target, duration)

func hx_cancel_camera_tweens(follow: bool, zoom: bool) -> void:
	if follow and cam_follow_tween:
		cam_follow_tween.kill()
		cam_locked_tween = false
	if zoom and zoom_tween:
		zoom_tween.kill()

## PlayState.startConversation(id): Week 6 dialogue (data/dialogue/conversations/<id>.json).
func hx_start_conversation(id: String) -> void:
	if dialogue and is_instance_valid(dialogue):
		return
	var d := DialogueBox.create(id)
	if d == null:
		push_warning("PlayState: no conversation " + id)
		_hx_conversation_complete()
		return
	dialogue = d
	hx_in_cutscene = true  # PlayState.startConversation(): isInCutscene = true
	cutscene_layer.add_child(d)
	d.finished.connect(func():
		dialogue = null
		_hx_conversation_complete())

## PlayState.onConversationComplete(): scripts may resume the countdown themselves from onDialogueEnd
## (Week 6 senpai / thorns call Countdown.performCountdown()), but mods that only call startConversation()
## (HAZIER RIVER headache / nerves) rely on the engine to start the countdown once the dialogue is over.
func _hx_conversation_complete() -> void:
	hx_in_cutscene = false
	_hx("onDialogueEnd")
	# startingSong && !isInCountdown -> startCountdown()
	if starting and not song_started and countdown_held and not (dialogue and is_instance_valid(dialogue)):
		print("[PlayState] dialogue over: starting the countdown")
		hx_start_countdown()


# ================================================================== init
func _init_world() -> void:
	_init_world_base()
	_init_world_characters()
	_init_scripts()

## World, cutscene layer and stage (song loading stage 1).
func _init_world_base() -> void:
	world = Node2D.new()
	add_child(world)
	cutscene_layer = CanvasLayer.new()
	cutscene_layer.layer = 3
	add_child(cutscene_layer)
	cutscene_root = Node2D.new()
	cutscene_layer.add_child(cutscene_root)
	stage = Stage.new()
	world.add_child(stage)
	if not stage.build(metadata.stage):
		stage.build("mainStage")
	# Stage library ("directory", e.g. week2) is searched for sounds/images used by scripts.
	Paths.current_library = str(stage.data.get("directory", ""))
	HxApi.play_state = self
	stage_host = HxApi.StageHost.new()
	stage_host._stg = stage
	stage_zoom = stage.data.get("cameraZoom", 1.0)
	current_camera_zoom = stage_zoom

## Girlfriend / opponent / player characters (song loading stage 2).
func _init_world_characters() -> void:
	if metadata.char_girlfriend != "":
		gf = Character.new()
		if gf.setup_character(metadata.char_girlfriend, "gf"):
			gf.hx_dispatch_create()
			stage.add_character(gf, "gf")
		else:
			gf = null
	if metadata.char_opponent != "":
		dad = Character.new()
		if dad.setup_character(metadata.char_opponent, "dad"):
			dad.hx_dispatch_create()
			stage.add_character(dad, "dad")
		else:
			dad = null
	bf = Character.new()
	if bf.setup_character(metadata.char_player, "bf"):
		bf.hx_dispatch_create()
		stage.add_character(bf, "bf")
	else:
		bf = null

# ================================================================== song loading screen
func _show_song_load_screen() -> void:
	_song_load_screen = SongLoadingScreenScript.new()
	add_child(_song_load_screen)
	var diff_name := difficulty.capitalize()
	_song_load_screen.set_title("%s  —  %s" % [song_id.capitalize(), diff_name])
	_song_load_screen.set_status("Loading chart...", 0.0)

func _update_song_load_title() -> void:
	if _song_load_screen == null or not is_instance_valid(_song_load_screen):
		return
	var nm := song_id
	if metadata != null and str(metadata.song_name) != "":
		nm = str(metadata.song_name)
	elif song != null:
		nm = song.get_song_name()
	_song_load_screen.set_title("%s  —  %s" % [nm, difficulty.capitalize()])

func _song_load_detail() -> String:
	var parts: Array = []
	if variation != "" and variation != "default":
		parts.append("Variation: " + variation.capitalize())
	if params.get("story", false):
		parts.append("Story Mode")
	if params.get("hx_retry", false):
		parts.append("Restart")
	return "   ".join(parts)

## Updates the loading screen and yields one frame so it is drawn. Returns false if PlayState left the tree.
func _song_load_step(status: String, ratio: float, detail := "") -> bool:
	if not is_inside_tree():
		return false
	if _song_load_screen and is_instance_valid(_song_load_screen):
		_song_load_screen.set_status(status, ratio, detail if detail != "" else _song_load_detail())
	await get_tree().process_frame
	return is_inside_tree()

## Removes the loading screen at once (the black startup cover is already on top of it).
func _drop_song_load_screen() -> void:
	if _song_load_screen and is_instance_valid(_song_load_screen):
		_song_load_screen.queue_free()
	_song_load_screen = null

## Black cover above the stage (0), HUD (1), loading screen / touch controls (2), camCutscene (3),
## subtitles (4), below videos (95) so a video is never covered, the pause menu (98), the transition (100)
## and the debug console.
func _show_startup_cover() -> void:
	if _startup_cover != null and is_instance_valid(_startup_cover):
		return
	var cl := CanvasLayer.new()
	cl.name = "StartupCover"
	cl.layer = 94
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(r)
	add_child(cl)
	_startup_cover = cl

func _hide_startup_cover() -> void:
	if _startup_cover != null and is_instance_valid(_startup_cover):
		_startup_cover.queue_free()
	_startup_cover = null

## Stage.addCharacter(char, BF/DAD/GF) from scripts (ChangeCharacter events): the new character takes the slot
## of the old one (position from the stage data), the old one (destroyed by the script) is freed.
func replace_character(type: String, ch: Character) -> void:
	if stage == null or not is_instance_valid(stage):
		return
	var old: Character = stage.get_character(type)
	ch.set_type(type)
	if ch.get_parent() != null:
		ch.get_parent().remove_child(ch)
	stage.extra_characters.erase(ch)
	stage.world_objects.erase(ch)
	stage.add_character(ch, type)
	if old != null and old != ch:
		stage.world_objects.erase(old)
		if old.hx_script != null:
			hx_scripts.erase(old.hx_script)
			HxBridge.dispatch([old.hx_script], "onDestroy", {})
		old.queue_free()
	match type:
		"bf": bf = ch
		"dad": dad = ch
		"gf": gf = ch
	if ch.hx_script != null:
		if not hx_scripts.has(ch.hx_script):
			hx_scripts.append(ch.hx_script)
		if not ch.hx_created:
			ch.hx_created = true
			HxBridge.dispatch([ch.hx_script], "onCreate", {})
	ch.dance(true)


## Scan chart events and the current song script for stage-switch targets so their assets are
## precached during SongLoadingScreen instead of stalling mid-song.
func _collect_precache_stage_ids() -> Array[String]:
	var valid := {}
	for sid in HxShims.StageRegistryShim.list_all_stage_ids():
		valid[str(sid)] = true
	var found: Array[String] = []
	var seen := {}
	if metadata != null and metadata.stage != "":
		seen[metadata.stage] = true
	var try_add := func(cand: String):
		if cand != "" and valid.has(cand) and not seen.has(cand):
			seen[cand] = true
			found.append(cand)
	if chart != null:
		for ev in chart.events:
			var kind := str(ev.event_kind).to_lower().replace(" ", "").replace("_", "").replace("-", "")
			if kind in ["changestage", "setstage", "swapstage", "stagechange", "loadstage"]:
				var v = ev.value
				if v is String:
					try_add.call(v)
				elif v is Dictionary:
					for k in ["stageid", "stageId", "stage", "stage_id", "id", "target"]:
						if v.has(k) and v[k] != null:
							try_add.call(str(v[k]))
							break
	# Also scan the current song script (if any) for literal stage IDs passed to stage-switching calls.
	var song_key := (song_id + ":" + variation) if (variation != "default" and HxBridge.has_script("song", song_id + ":" + variation)) else song_id
	var entry = HxBridge.scripts.get("song", {}).get(song_key)
	if entry is Dictionary:
		var spath := str(entry.get("path", ""))
		if spath != "" and Paths.exists(spath):
			var src := Paths.read_text(spath)
			var rx := RegEx.new()
			if rx.compile("(?:fetchEntry|changeStage|setStage|swapStage|loadStage)\\s*\\(\\s*['\"]([^'\"]+)['\"]") == OK:
				for m in rx.search_all(src):
					try_add.call(m.get_string(1))
	return found

## PlayState.instance.resetCameraZoom(): reset camera zoom back to the active stage's default cameraZoom.
func hx_reset_camera_zoom() -> void:
	hx_cancel_camera_tweens(false, true)
	if stage != null and is_instance_valid(stage):
		stage_zoom = float(stage.data.get("cameraZoom", 1.0))
	current_camera_zoom = stage_zoom

## PlayState.instance.currentStage = newStage (or null): swap active stage safely (e.g. SC_StageChanger).
func hx_set_current_stage(val) -> void:
	if val == null:
		if stage_host != null and stage_host.inst != null:
			hx_scripts.erase(stage_host.inst)
			HxBridge.dispatch([stage_host.inst], "onDestroy", {})
		if stage != null and is_instance_valid(stage):
			if stage.get_parent():
				stage.get_parent().remove_child(stage)
			stage.queue_free()
		stage = null
		stage_host = null
		return
	var host = val if val is HxApi.StageHost else (val.host if val is HxInterp.HxInstance and val.host is HxApi.StageHost else null)
	if host == null or host._stg == null or not is_instance_valid(host._stg):
		return
	if stage != null and is_instance_valid(stage) and stage != host._stg:
		if stage_host != null and stage_host.inst != null:
			hx_scripts.erase(stage_host.inst)
			HxBridge.dispatch([stage_host.inst], "onDestroy", {})
		if stage.get_parent():
			stage.get_parent().remove_child(stage)
		stage.queue_free()
	stage_host = host
	stage = host._stg
	if stage.get_parent() == null and world != null and is_instance_valid(world):
		world.add_child(stage)
		world.move_child(stage, 0)
	stage_zoom = float(stage.data.get("cameraZoom", 1.0))
	Paths.current_library = str(stage.data.get("directory", ""))
	if host.inst != null:
		if not hx_scripts.has(host.inst):
			hx_scripts.append(host.inst)
		if not host._created:
			host._created = true
			HxBridge.dispatch([host.inst], "onCreate", {})

## Creates the stage/song/character script instances (preload/scripts/**.hxc) and calls onCreate.
func _init_scripts() -> void:
	if stage_host == null:
		stage_host = HxApi.StageHost.new()
		stage_host._stg = stage
	var stage_id := str(stage.data.get("id", metadata.stage))
	var st = HxBridge.create("stage", stage_id, stage_host)
	stage_host._created = true
	var song_host := HxApi.SongHost.new()
	song_host.id = song_id
	# SongRegistry.fetchEntry: the scripted variation ("id:variation") wins over the song's own script.
	var sg = null
	if variation != "default" and HxBridge.has_script("song", song_id + ":" + variation):
		sg = HxBridge.create("song", song_id + ":" + variation, song_host)
	else:
		sg = HxBridge.create("song", song_id, song_host)
	# Module scripts (mods' scripts/modules/*.hxc, `extends Module`): persistent singletons (V-Slice ModuleHandler)
	# so state like CharacterResetHandler.currentCharacterData survives song restarts.
	var mods_list := HxBridge.get_all_modules("PlayState")
	# PlayState.dispatchEvent order: Module, Song, (Events), NoteKinds, Stage, Conversation, Characters.
	for mi in mods_list:
		hx_scripts.append(mi)
	_hx_module_count = mods_list.size()
	if sg: hx_scripts.append(sg)
	_hx_kinds_at = hx_scripts.size()
	# NoteKindManager: every scripted note kind (scripts/notetypes, `extends ScriptedNoteKind`)
	note_kinds = {}
	for kid in HxBridge.list_ids("notekind"):
		var kh := HxApi.NoteKindHost.new()
		var ki = HxBridge.create("notekind", kid, kh)
		if ki:
			kh.inst = ki
			note_kinds[kh.noteKind if kh.noteKind != "" else kid] = kh
	# SongEventRegistry: scripted song events (`extends SongEvent`, e.g. ChangeCharacter, FlashEffect)
	song_event_scripts = {}
	for eid in HxBridge.list_ids("event"):
		var ei = HxBridge.create("event", eid, HxShims.QuietShim.new("SongEvent"))
		if ei: song_event_scripts[eid] = ei
	if st: hx_scripts.append(st)
	for c in [gf, dad, bf]:
		if c and c.hx_script:
			hx_scripts.append(c.hx_script)
	HxBridge.globals["GameOverSubState"].reset_state()
	HxBridge.globals["PauseSubState"].musicSuffix = ""
	# onCreate is dispatched from _ready once the HUD/strumlines exist (V-Slice PlayState.create order)

## Breadcrumb helper: whether BF / opponent / GF exist and are drawn (diagnoses 'characters vanish after restart').
func _crumb_chars() -> String:
	var out := ""
	for pair in [["bf", bf], ["dad", dad], ["gf", gf]]:
		var c = pair[1]
		if c == null or not is_instance_valid(c):
			out += "%s=NONE " % pair[0]
		else:
			out += "%s=%s%s/a%.1f " % [pair[0], "V" if c.is_visible_in_tree() else "h", "" if c.get_parent() else "(orphan)", c.modulate.a * c.self_modulate.a]
	return out.strip_edges()

var _crumb_hb := 0.0
var _crumb_age := 0.0
var note_kinds := {}      # kind id -> HxApi.NoteKindHost
var song_event_scripts := {}  # event kind -> HxInstance of a scripted SongEvent
var _hx_kinds_at := 0
var _hx_module_count := 0
## PlayState onCreate (modules, song, stage, ...). Character scripts already got CREATE when they were
## built (CharacterDataParser.fetchCharacter, before Stage.addCharacter placed them), so they are skipped
## here; a character whose CREATE was not dispatched yet still gets it.
func _hx_create_except_characters() -> void:
	var chars: Array = (stage.characters.values() + stage.extra_characters) if stage != null and is_instance_valid(stage) else []
	var skip: Array = []
	for c in chars:
		if c != null and is_instance_valid(c) and c.hx_script != null and c.hx_created:
			skip.append(c.hx_script)
	for c in chars:
		if c != null and is_instance_valid(c):
			c.hx_dispatch_create()
	var saved: Array = hx_scripts
	hx_scripts = saved.filter(func(i): return not skip.has(i))
	_hx("onCreate")
	hx_scripts = saved

func _hx(callback: String, ev := {}) -> Dictionary:
	# SongEventRegistry.callEvent: scripted song events receive the same lifecycle callbacks
	# (CameraPanel creates its camera in onCountdownStart).
	var evs: Array = []
	for e in song_event_scripts.values():
		if e != null: evs.append(e)
	if hx_scripts.is_empty() and note_kinds.is_empty() and evs.is_empty():
		return ev
	# note events go only to the note's own kind script (NoteKindManager.callEvent)
	var kinds: Array = []
	if ev.has("note") and ev["note"] is Dictionary:
		var k = note_kinds.get(str(ev["note"].get("kind", "")), null)
		if k: kinds.append(k.inst)
	else:
		for k in note_kinds.values(): kinds.append(k.inst)
	var lst := hx_scripts.slice(0, _hx_kinds_at) + evs + kinds + hx_scripts.slice(_hx_kinds_at)
	return HxBridge.dispatch(lst, callback, ev)

func _no_anim(n: SongNoteData) -> bool:
	if n.kind == "noAnimation" or n.kind == "noanim":
		return true
	var k = note_kinds.get(n.kind, null)
	return k != null and bool(k.noanim)

## NoteKind.scoreable (false: hell notes / death notes, the bot leaves them alone)
## Botplay leaves "hazard" note kinds alone (hell / death / hurt notes whose script cancels the miss),
## like a player would; vanilla marks those lowPriority from onNoteIncoming.
func _bot_avoids(n: SongNoteData) -> bool:
	var k = note_kinds.get(n.kind, null)
	if k == null or k.inst == null:
		return false
	var kid := str(n.kind).to_lower()
	for w in ["hell", "death", "hurt", "mine", "burn", "danger", "poison", "static"]:
		if kid.contains(w):
			return k.inst.has_method_hx("onNoteMiss")
	return false

func note_scoreable(n: SongNoteData) -> bool:
	var k = note_kinds.get(n.kind, null)
	return k == null or bool(k.scoreable)

func _exit_tree() -> void:
	_clear_panel_cameras()
	if HxApi.play_state == self:
		if hx_scripts.size() > _hx_module_count:
			HxBridge.dispatch(hx_scripts.slice(_hx_module_count), "onDestroy", {})
		HxApi.cleanup_playstate()
		HxApi.play_state = null
		Paths.current_library = ""
		Paths.clear_active_mod_priority()

## FlxG.camera.flash (game camera: drawn under the HUD)
var _flash_tween: Tween = null
var cam_angle := 0.0
var hud_angle := 0.0
var cam_offset_x := 0.0
var cam_offset_y := 0.0
var hud_offset_x := 0.0
var hud_offset_y := 0.0
var cam_bg_color: int = 0xFF000000
var hx_persistent_update := true
var hx_persistent_draw := true
var hx_death_counter := 0

func hx_camera_flash(color: Color, duration: float) -> void:
	if _flash_rect == null:
		_flash_rect = ColorRect.new()
		_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud_layer.add_child(_flash_rect)
		hud_layer.move_child(_flash_rect, 0)
	if _flash_tween and _flash_tween.is_valid(): _flash_tween.kill()
	var vs := get_viewport_rect().size
	_flash_rect.position = -vs
	_flash_rect.size = vs * 3.0
	_flash_rect.color = color
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, maxf(0.01, duration))

func hx_camera_stop_flash() -> void:
	if _flash_tween and _flash_tween.is_valid(): _flash_tween.kill()
	_flash_tween = null
	if _flash_rect and is_instance_valid(_flash_rect):
		_flash_rect.color.a = 0.0

func hx_camera_shake(intensity: float, duration: float) -> void:
	_shake_intensity = intensity
	_shake_time = duration

func hx_camera_stop_shake() -> void:
	_shake_intensity = 0.0
	_shake_time = 0.0

func hx_camera_stop_fade(which: String) -> void:
	var prev = _fade_tweens.get(which, null)
	if prev is Tween and prev.is_valid(): prev.kill()
	_fade_tweens.erase(which)
	var r = _overlays.get(which, null)
	if r is ColorRect and is_instance_valid(r):
		r.color.a = 0.0

var _fade_tweens: Dictionary = {}
## FlxCamera.fade(color, duration, fadeIn, onComplete): fadeIn = from the colour to clear, else to the colour.
func hx_camera_fade(which: String, color: Color, duration: float, fade_in: bool, cb = null) -> void:
	var r := hx_overlay(which)
	var prev = _fade_tweens.get(which, null)
	if prev is Tween and prev.is_valid(): prev.kill()
	if duration <= 0.0:
		r.color = Color(color.r, color.g, color.b, 0.0 if fade_in else 1.0)
		if cb != null:
			HxApi.call_any(cb, [])
		return
	r.color = Color(color.r, color.g, color.b, 1.0 if fade_in else 0.0)
	var tw := create_tween()
	_fade_tweens[which] = tw
	tw.tween_property(r, "color:a", 0.0 if fade_in else 1.0, maxf(0.01, duration))
	if cb != null:
		tw.tween_callback(func(): HxApi.call_any(cb, []))

func _init_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 1
	add_child(hud_layer)
	hud = Node2D.new()
	hud_layer.add_child(hud)

	player_strumline = Strumline.new()
	opponent_strumline = Strumline.new()
	player_strumline.setup(true, note_style)
	opponent_strumline.setup(false, note_style)
	player_strumline.scroll_speed = scroll_speed
	opponent_strumline.scroll_speed = scroll_speed
	opponent_strumline.z_index = 1000
	player_strumline.z_index = 1001
	hud.add_child(opponent_strumline)
	hud.add_child(player_strumline)
	health_bar_bg = FunkinSprite.image(Paths.image("healthBar"))
	health_bar_bg.z_index = 800
	_layout_hud()
	health_bar_fill = Node2D.new()
	health_bar_fill.z_index = 801
	health_bar_fill.draw.connect(_draw_health_fill)
	hud.add_child(health_bar_bg)
	hud.add_child(health_bar_fill)
	icon_p2 = HealthIcon.new()
	icon_p1 = HealthIcon.new()
	icon_p2.z_index = 850
	icon_p1.z_index = 850
	icon_p2.setup(dad.data["healthIcon"]["id"] if dad else "face", false, bool(dad.data["healthIcon"].get("isPixel", false)) if dad else false)
	icon_p1.setup(bf.data["healthIcon"]["id"] if bf else "face", true, bool(bf.data["healthIcon"].get("isPixel", false)) if bf else false)
	hud.add_child(icon_p2)
	hud.add_child(icon_p1)

	score_label = Label.new()
	score_label.add_theme_font_override("font", Paths.font())
	score_label.add_theme_font_size_override("font_size", 16)
	score_label.add_theme_color_override("font_outline_color", Color.BLACK)
	score_label.add_theme_constant_override("outline_size", 4)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_label.size = Vector2(400, 24)
	score_label.z_index = 850
	hud.add_child(score_label)
	botplay_label = Label.new()
	botplay_label.name = "BotplayLabel"
	botplay_label.text = "BOTPLAY"
	botplay_label.add_theme_font_override("font", Paths.font())
	botplay_label.add_theme_font_size_override("font_size", 64)
	botplay_label.add_theme_color_override("font_color", Color.WHITE)
	botplay_label.add_theme_color_override("font_outline_color", Color.BLACK)
	botplay_label.add_theme_constant_override("outline_size", 8)
	botplay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	botplay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	botplay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	botplay_label.z_index = 870
	hud.add_child(botplay_label)
	_layout_hud()
	refresh_botplay_label()

	popup_root = Node2D.new()
	popup_root.z_index = 900
	hud.add_child(popup_root)
	_update_score_text()
	if Save.coolhud:
		coolhud = CoolHUD.new()
		coolhud.z_index = 860
		hud.add_child(coolhud)
		if coolhud.setup(self):
			score_label.visible = false  # vanilla scoreText hidden while CoolHUD runs
		else:
			coolhud.queue_free()
			coolhud = null
	# Own screen layer above camHUD and camCutscene: subtitles stay visible while cutscenes hide camHUD
	# (V-Slice cutscene voice lines assign subtitles during intros) and do not bump/zoom with the HUD.
	subtitles_layer = CanvasLayer.new()
	subtitles_layer.layer = 4
	add_child(subtitles_layer)
	song_subtitles = SongSubtitles.new()
	song_subtitles.z_index = 920
	subtitles_layer.add_child(song_subtitles)
	song_subtitles.load_for_song(song_id, variation)
	_layout_subtitles()

## Positions every HUD element from the current viewport size. Called on init and again
## whenever the window size changes (Android may rotate / enter immersive mode after start).
func _layout_hud() -> void:
	var vs := get_viewport_rect().size
	var downscroll := Save.downscroll
	# split strumline gap (Options), set before any width-based placement
	player_strumline.set_split_gap(0.0)
	if Save.split_strumline:
		var g := Save.split_gap
		if arrows_layout:
			var amp := (vs.x / vs.y) / (1280.0 / 720.0)
			player_strumline.set_strum_scale(((vs.y / vs.x) * 1.95) * amp, ((vs.y / vs.x) * 2.8) * amp)
		g = clampf(g, 0.0, maxf(0.0, vs.x - 16.0 - player_strumline.get_width()))
		player_strumline.set_split_gap(g)
	if arrows_layout:
		# PlayState.initNoteHitbox (V-Slice mobile "Arrows" scheme)
		var amplification := (vs.x / vs.y) / (1280.0 / 720.0)
		var p_scale := ((vs.y / vs.x) * 1.95) * amplification
		var p_spacing := ((vs.y / vs.x) * 2.8) * amplification
		player_strumline.set_strum_scale(p_scale, p_spacing)
		player_strumline.downscroll = true
		player_strumline.position = Vector2((vs.x - player_strumline.get_width()) / 2.0,
			(vs.y - player_strumline.get_height()) * 0.95 - STRUMLINE_Y_OFFSET + (10 if OS.get_name() == "Android" else 0))
		opponent_strumline.set_strum_scale(0.4 * amplification)
		opponent_strumline.mini_mode = true
		opponent_strumline.downscroll = false
		opponent_strumline.position = Vector2(STRUMLINE_X_OFFSET, STRUMLINE_Y_OFFSET)
	else:
		player_strumline.downscroll = downscroll
		opponent_strumline.downscroll = downscroll
		var y := (vs.y - player_strumline.get_height() - STRUMLINE_Y_OFFSET) if downscroll else STRUMLINE_Y_OFFSET
		player_strumline.position = Vector2(vs.x / 2.0 + STRUMLINE_X_OFFSET, y)
		opponent_strumline.position = Vector2(STRUMLINE_X_OFFSET, y)
		if Save.is_pc():
			# PC: keep the opponent at its v27 position and mirror that left margin for the player.
			# Split strumline and centered notes override the player's x in _apply_strumline_options().
			player_strumline.position.x = vs.x - STRUMLINE_X_OFFSET - player_strumline.get_width()
	_apply_strumline_options(vs)
	var health_down := downscroll or arrows_layout
	var bar_size := health_bar_bg.frame_size()
	health_bar_bg.position = Vector2((vs.x - bar_size.x) / 2.0, vs.y * (0.1 if health_down else 0.9))
	health_bar_bg.world_pos = health_bar_bg.position  # scripts read/move healthBarBG through world_pos
	if health_bar_fill: health_bar_fill.queue_redraw()
	if score_label:
		score_label.position = health_bar_bg.position + Vector2(bar_size.x - 400, 30)
	if coolhud:
		coolhud.layout_lines()
	if botplay_label:
		botplay_label.size = Vector2(vs.x, 80.0)
		# Below the center, between the strumlines and the health bar in both scroll directions.
		# Notes are drawn above the label, including in centered mobile layouts.
		botplay_label.position = Vector2(0.0, vs.y * 0.6 - botplay_label.size.y * 0.5)
	_layout_subtitles()
	if pause_button and hitbox:
		var ps := pause_button.get_size()
		pause_button.position = Vector2(vs.x - ps.x - 35, 35)
		hitbox.blocked_rects = [Rect2(pause_button.position - Vector2(20, 20), ps + Vector2(40, 40))]
	if hitbox: hitbox.queue_redraw()

func _layout_subtitles() -> void:
	if song_subtitles == null:
		return
	var vs := get_viewport_rect().size
	var health_down := Save.downscroll or arrows_layout
	var hb_y := health_bar_bg.position.y if health_bar_bg else vs.y * (0.1 if health_down else 0.9)
	song_subtitles.layout(vs, health_down, coolhud != null, hb_y)

## Split strumline (Options) + CoolHUD "Centered Strumline" / "MiddleScroll" / "Classic Holds".
## Vanilla middlescroll (blazin.hxc centerPlayerStrumline / hideOpponentStrumline):
## playerStrumline.x = FlxG.width / 2 - playerStrumline.width / 2, opponent arrows hidden.
func _apply_strumline_options(vs: Vector2) -> void:
	var ch := Save.coolhud
	var centered := ch and Save.ch("centeredNotes")
	var mid := ch and Save.ch("tgtScroll")
	var classic := ch and Save.ch("classicHolds")
	player_strumline.classic_holds = classic
	opponent_strumline.classic_holds = classic
	if Save.split_strumline or centered:
		player_strumline.position.x = (vs.x - player_strumline.get_width()) / 2.0
		if centered or not arrows_layout:
			opponent_strumline.visible = false
	if mid:
		# coolhud.hxc applyStrumlineOptions: y = (FlxG.height - height) / 2 -/+ STRUMLINE_Y_OFFSET
		var lines := [player_strumline] if arrows_layout else [player_strumline, opponent_strumline]
		for sl in lines:
			sl.position.y = (vs.y - player_strumline.get_height()) / 2.0 + (-STRUMLINE_Y_OFFSET if sl.downscroll else STRUMLINE_Y_OFFSET)

func _on_viewport_resized() -> void:
	if player_strumline and health_bar_bg:
		_layout_hud()

func _init_audio() -> void:
	inst = AudioStreamPlayer.new()
	inst.bus = GlobalAudio.ensure_music_bus()
	inst.stream = Paths.audio(song.instrumental_path(variation))
	add_child(inst)
	inst.finished.connect(_on_song_finished)
	for id in metadata.get_player_vocal_ids():
		var p := song.vocal_path(id, variation)
		if p != "":
			var a := AudioStreamPlayer.new()
			a.stream = Paths.audio(p)
			a.set_meta("vocal_path", Paths.real_path(p))
			add_child(a)
			player_voices.append(a)
	for id in metadata.get_opponent_vocal_ids():
		var p := song.vocal_path(id, variation)
		if p != "":
			var a := AudioStreamPlayer.new()
			a.stream = Paths.audio(p)
			a.set_meta("vocal_path", Paths.real_path(p))
			add_child(a)
			opponent_voices.append(a)
	if OS.get_cmdline_user_args().has("--vocallog"):
		print("[vocals] ", song_id, " player=", player_voices.map(func(v): return v.stream.resource_path.get_file()), " opp=", opponent_voices.map(func(v): return v.stream.resource_path.get_file()))

func _init_notes() -> void:
	# NoteKindManager.getNoteStyle: kinds with their own note style (Tricky's hellNote -> NOTE_fire)
	var ks := {}
	for kid in note_kinds.keys():
		var sid = note_kinds[kid].noteStyleId
		if sid != null and str(sid) != "" and Paths.exists(Paths.data("notestyles/" + str(sid) + ".json")):
			ks[kid] = NoteStyle.fetch(str(sid))
	player_strumline.kind_styles = ks
	opponent_strumline.kind_styles = ks
	var all: Array = chart.get_notes(difficulty)
	for n in all:
		var c: SongNoteData = n.clone()
		if c.get_must_hit_note():
			player_notes.append(c)
		else:
			opponent_notes.append(c)
	player_strumline.set_notes(player_notes)
	opponent_strumline.set_notes(opponent_notes)
	tallies["total"] = player_notes.size()
	_init_auto_vocals()

func _init_controls() -> void:
	controls_layer = CanvasLayer.new()
	controls_layer.layer = 2
	add_child(controls_layer)
	var vs := get_viewport_rect().size
	if use_touch:
		hitbox = Hitbox.new()
		hitbox.scheme = Save.controls_scheme
		hitbox.strumline = player_strumline
		hitbox.show_hints = Save.show_hitbox_hints
		controls_layer.add_child(hitbox)
		hitbox.lane_down.connect(_on_lane_down)
		hitbox.lane_up.connect(_on_lane_up)
		# Pause button (PlayState.initPauseSprites)
		pause_button = FunkinSprite.new()
		pause_button.load_sparrow("pauseButton")
		pause_button.add_by_prefix("idle", "pause", 24, false, [0])
		pause_button.add_by_prefix("hold", "pause", 24, false, [5])
		pause_button.play("idle")
		pause_button.scale = Vector2(0.8, 0.8)
		var ps := pause_button.get_size()
		pause_button.position = Vector2(vs.x - ps.x - 35, 35)
		controls_layer.add_child(pause_button)
		hitbox.blocked_rects = [Rect2(pause_button.position - Vector2(20, 20), ps + Vector2(40, 40))]
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 98  # above every cutscene layer (camCutscene 3, video 95), below the transition (100)
	add_child(pause_layer)

# ================================================================== main loop
func _process(delta: float) -> void:
	if _loading_song:
		return
	if not paused and botplay and botplay_label != null:
		_botplay_sine = fmod(_botplay_sine + 180.0 * delta, 360.0)
	refresh_botplay_label()
	_crumb_age += delta
	if _crumb_age < 20.0:
		_crumb_hb += delta
		if _crumb_hb >= 1.0:
			_crumb_hb = 0.0
			Paths.crumb("tick t=%.1f song_time=%.0f %s" % [_crumb_age, song_time, _crumb_chars()])
	if game_over:
		_process_game_over(delta)
		_update_camera(delta)
		if bf:
			bf.update_character(0.0, conductor.step_length_ms)
		_queue_script_input_end_frame()
		return
	if paused or song == null:
		if paused and hx_substate != null and song != null:
			hx_substate.tick(delta)
		_queue_script_input_end_frame()
		return
	if HxApi.flxg != null:
		HxApi.flxg.signals.preUpdate.dispatch()
	for o in hx_screen_objects:
		if is_instance_valid(o) and o is FunkinSprite:
			o.position = o.world_pos
		elif is_instance_valid(o) and o is HxGroupNode:
			_sync_screen_group(o)
	if countdown_held:
		# a script cutscene runs before the countdown: the song clock stays put
		_hx("onUpdate", {"elapsed": delta})
		if song_subtitles: song_subtitles.tick(-1.0, false)
		if bf: bf.update_character(delta, conductor.step_length_ms, false)
		if dad: dad.update_character(delta, conductor.step_length_ms, false)
		if gf: gf.update_character(delta, conductor.step_length_ms, false)
		_update_camera(delta)
		_update_hud()
		if HxApi.flxg != null:
			HxApi.flxg.signals.postUpdate.dispatch()
		_queue_script_input_end_frame()
		return
	_update_song_time(delta)
	# song_time = mixed audio position; subtract output latency + user audio offset so notes match
	# what is heard, and the chart's instrumental offset (SongOffsets.instrumental).
	conductor.update(song_time - conductor.instrumental_offset - GlobalAudio.latency_ms())
	_frame_usec = Time.get_ticks_usec()
	_sync_log()
	var pos := conductor.song_position
	HxShims.SongSequenceShim.tick(pos)
	player_strumline.song_position = pos
	opponent_strumline.song_position = pos
	if song_subtitles:
		song_subtitles.tick(pos, true)

	# Countdown (funkin.play.Countdown): beats -4..-1 before the song.
	# The countdown is predictable, so its two halves run on different clocks:
	#  * SOUND on the uncompensated clock (song_time = what is being mixed right now, same clock that starts the
	#    music at 0) -> it is heard latency_ms later, i.e. exactly when...
	#  * ...the SPRITE / beat visuals appear on the compensated clock (song_time - latency_ms), the clock the
	#    conductor, notes and character dances use. So "Go" is heard together with its sprite and the music
	#    start is heard one beat after "Go", like with zero latency. With offset 0 both clocks are the same.
	if countdown_step < 3 or countdown_visual_step < 3:
		var bl := conductor.beat_length_ms
		var sound_beat := int(floor(song_time / bl))
		if starting and sound_beat >= -4 and sound_beat < 0 and sound_beat + 4 > countdown_step:
			countdown_step = sound_beat + 4
			_countdown_sound(countdown_step)
		var vis_beat := int(floor((song_time - GlobalAudio.latency_ms()) / bl))
		if vis_beat >= -4 and vis_beat < 0 and vis_beat + 4 > countdown_visual_step:
			countdown_visual_step = vis_beat + 4
			_countdown_visual(countdown_visual_step)
		elif vis_beat >= 0:
			countdown_visual_step = 3  # past the countdown (e.g. after a long hitch): nothing left to show
	if starting and song_time >= 0.0:
		_start_song()

	if conductor.current_beat != last_beat:
		for b in range(last_beat + 1, conductor.current_beat + 1):
			_on_beat(b)
		last_beat = conductor.current_beat

	if not hx_scripts.is_empty():
		if conductor.current_step != _last_step:
			if _last_step > -999999:
				for st in range(_last_step + 1, conductor.current_step + 1):
					_hx("onStepHit", {"step": st, "beat": int(floor(st / 4.0))})
			_last_step = conductor.current_step
		_hx("onUpdate", {"elapsed": delta})
		HxShims.MiddleNoteAlign.apply(self)

	_process_events(pos)
	_update_auto_vocals(pos)
	if botplay:
		_process_botplay(pos)
	_process_opponent_notes(pos)
	_process_player_notes(pos, delta)

	var holding := false
	for i in 4:
		holding = holding or _lane_held(i)
	if bf: bf.update_character(delta, conductor.step_length_ms, holding)
	if dad: dad.update_character(delta, conductor.step_length_ms, holding)
	if gf: gf.update_character(delta, conductor.step_length_ms, holding)

	# Opponent strums go back to static after the confirm animation
	for i in 4:
		# "confirm-hold" loops (finished never becomes true), so once the sustain is over
		# it must be reset explicitly, otherwise the arrow stays lit until the next note.
		if opponent_strumline.is_confirm(i) and pos >= opp_hold_until[i]:
			var st: FunkinSprite = opponent_strumline.strums[i]
			if st.finished or st.cur_anim_name == "confirm-hold":
				opponent_strumline.play_static(i)

	# Camera bop decay (PlayState.update)
	var dt := delta * 60.0
	camera_bop_multiplier = lerpf(1.0, camera_bop_multiplier, pow(0.95, dt))
	hud_zoom = lerpf(1.0, hud_zoom, pow(0.95, dt))
	_update_camera(delta)
	_update_hud()

	health = clampf(health, 0.0, HEALTH_MAX)
	if health <= 0.0 and not game_over:
		_start_game_over()

	if song_started and not song_ended and inst.stream and song_time > inst.stream.get_length() * 1000.0 + 200.0:
		_on_song_finished()
	if song_ended and _debug_end_at > 0.0 and Engine.get_process_frames() % 60 == 0:
		print("[end-dbg] cam_follow=", cam_follow, " cam_pos=", cam_pos, " zoom=", current_camera_zoom, " world_children=", world.get_child_count())
	if song_started and not song_ended and _debug_end_at > 0.0 and song_time > _debug_end_at:
		inst.stop()  # test harness: --end-at=<seconds> ends the song early (ending cutscenes)
		for v in player_voices + opponent_voices: v.stop()
		_on_song_finished()
	if HxApi.flxg != null:
		HxApi.flxg.signals.postUpdate.dispatch()
	_queue_script_input_end_frame()

## Song clock: advances with the frame delta (smooth, monotonic) and is steered toward the audio
## position; snaps only when it drifts more than SYNC_SNAP_MS (seek, hitch, underrun).
const SYNC_SNAP_MS := 60.0
const SYNC_STEER := 0.05
func _update_song_time(delta: float) -> void:
	if not song_started:
		song_time += delta * 1000.0
		return
	if not inst.playing:
		return
	var audio_ms := GlobalAudio.raw_position_ms(inst)
	var prev := song_time
	song_time += delta * 1000.0
	var drift := audio_ms - song_time
	if absf(drift) > SYNC_SNAP_MS:
		song_time = audio_ms
	else:
		song_time += drift * SYNC_STEER
	song_time = maxf(song_time, prev)  # never run backwards
	# Resync vocals (V-Slice resyncVocals) only when they really drift (seeking causes a hiccup)
	var inst_t := inst.get_playback_position()
	for v in player_voices + opponent_voices:
		if v.playing and absf(v.get_playback_position() - inst_t) > 0.06:
			v.seek(inst_t)

var _frame_usec := 0
var _sync_log_next := 0.0
var _sync_log_on := OS.get_cmdline_user_args().has("--synclog")
var _sync_wall_start := -1

## Debug (--synclog): chart clock vs audio position vs wall clock every 2 s.
func _sync_log() -> void:
	if not _sync_log_on or not song_started or not inst.playing:
		return
	if _sync_wall_start < 0:
		_sync_wall_start = Time.get_ticks_usec()
	if song_time < _sync_log_next:
		return
	_sync_log_next = song_time + 2000.0
	var wall := (Time.get_ticks_usec() - _sync_wall_start) / 1000.0
	var audio_ms := GlobalAudio.raw_position_ms(inst)
	var voc := ""
	for v in player_voices + opponent_voices:
		voc += " %.0f" % (v.get_playback_position() * 1000.0)
	print("[sync] wall=%.0f song=%.1f audio=%.1f song-audio=%.1f audio-wall=%.1f conductor=%.1f voices=%s" % [
		wall, song_time, audio_ms, song_time - audio_ms, audio_ms - wall, conductor.song_position, voc])

## Song position at this exact moment (sub-frame) for judging a key/touch press.
func _input_song_position() -> float:
	return conductor.song_position + (Time.get_ticks_usec() - _frame_usec) / 1000.0

func _start_song() -> void:
	Paths.crumb("start song " + _crumb_chars())
	starting = false
	song_started = true
	song_time = 0.0
	_auto_vocal_state = -1
	inst.play()
	for v in player_voices + opponent_voices:
		v.play()
	_hx("onCountdownEnd", {"step": 4})  # Countdown: step after "Go" -> onCountdownEnd, then the song starts
	DebugConsole.notify_event("songcdend")
	_hx("onSongStart")
	DebugConsole.notify_event("songstart")

func _on_song_finished() -> void:
	if song_ended or game_over:
		return
	song_ended = true
	_end_song(false)

# ================================================================== countdown
const COUNTDOWN_KEYS := ["countdownThree", "countdownTwo", "countdownOne", "countdownGo"]

func _countdown_started() -> void:
	pass  # onCountdownStart is dispatched by _begin_countdown / hx_start_countdown

## Countdown sound (intro3/2/1/Go), played on the uncompensated clock (see _process).
func _countdown_sound(step: int) -> void:
	Paths.crumb("countdown sound %d" % step)
	_countdown_started()
	var audio := note_style.audio_path(COUNTDOWN_KEYS[step])
	if _cd_log:
		print("[countdown] sound  step=%d wall=%d song_time=%.1f latency=%.1f" % [step, Time.get_ticks_msec(), song_time, GlobalAudio.latency_ms()])
	if audio != "":
		GlobalAudio.play_sound(Paths.sound(audio), 0.6)

## Countdown sprite (ready/set/go), shown on the compensated clock (same as notes and beat animations).
func _countdown_visual(step: int) -> void:
	Paths.crumb("countdown visual %d %s" % [step, _crumb_chars()])
	_countdown_started()
	var key: String = COUNTDOWN_KEYS[step]
	if _cd_log:
		print("[countdown] visual step=%d wall=%d song_time=%.1f latency=%.1f" % [step, Time.get_ticks_msec(), song_time, GlobalAudio.latency_ms()])
	var img := note_style.asset_path(key)
	if img != "":
		var s := FunkinSprite.image(Paths.image(img))
		var sc := note_style.asset_scale(key, 1.0)
		s.scale = Vector2(sc, sc)
		if note_style.is_pixel(key): s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.centered = true
		s.position = get_viewport_rect().size / 2.0
		hud.add_child(s)
		var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(s, "modulate:a", 0.0, conductor.beat_length_ms / 1000.0)
		tw.tween_callback(s.queue_free)

# ================================================================== beats
func _on_beat(beat: int) -> void:
	if bf: bf.on_beat(beat)
	if dad: dad.on_beat(beat)
	if gf: gf.on_beat(beat)
	for ec in (stage.extra_characters if stage != null and is_instance_valid(stage) else []):
		if is_instance_valid(ec): ec.on_beat(beat)
	if stage != null and is_instance_valid(stage):
		stage.on_beat(beat)
	_hx("onBeatHit", {"beat": beat, "step": beat * 4})
	var _cond_cls = HxBridge.globals.get("Conductor", null)
	if _cond_cls != null and _cond_cls._beat_hit != null: _cond_cls._beat_hit.dispatch([])
	if icon_p1: icon_p1.bop()
	if icon_p2: icon_p2.bop()
	if song_started and Save.camera_zoom_bop and camera_zoom_rate > 0 and beat % camera_zoom_rate == 0 \
			and current_camera_zoom * camera_bop_multiplier < 1.35 * stage_zoom:
		camera_bop_multiplier = camera_bop_intensity
		hud_zoom += hud_zoom_intensity

# ================================================================== events
func _process_events(pos: float) -> void:
	if pos >= 0.0 and not _initial_camera_events.is_empty():
		if HxShims.SongSequenceShim.ran_before_song:
			for initial in _initial_camera_events:
				_handle_event(initial)
		_initial_camera_events.clear()
	while event_index < events.size() and (events[event_index] as SongEventData).time <= pos:
		var e: SongEventData = events[event_index]
		event_index += 1
		if not e.activated:
			e.activated = true
			_handle_event(e)

func _handle_event(e: SongEventData) -> void:
	# PlayState.handleEvents: SongEventScriptEvent goes to the scripts first; cancelling skips the built-in handler
	if not hx_scripts.is_empty():
		var sev := _hx("onSongEvent", {"eventData": e})
		if sev.get("eventCanceled", false):
			return
	if song_event_scripts.has(e.event_kind):
		var sei = song_event_scripts[e.event_kind]
		if sei.has_method_hx("handleEvent"):
			sei.call_hx("handleEvent", [e])
			return
	match e.event_kind:
		"SetHealthIcon", "setHealthIcon":
			# SetHealthIconSongEvent: char/target 0/bf/player = player icon, 1/dad/opponent = opponent icon
			var raw_ch = e.value.get("char", e.value.get("target", 0)) if e.value is Dictionary else 0
			var which: int = 0
			if raw_ch is String:
				var s: String = str(raw_ch).to_lower().strip_edges()
				if s in ["1", "dad", "opponent", "p2", "iconp2"]:
					which = 1
				else:
					which = 0
			else:
				which = int(raw_ch)
			var icon: HealthIcon = icon_p1 if which == 0 else icon_p2
			if icon:
				var icon_id := str(e.get_string("id", e.get_string("icon", "face")))
				var is_px: bool = e.get_bool("isPixel", false)
				var sc: float = e.get_float("scale", 1.0)
				var sb: bool = e.get_bool("shouldBop", true)
				var fx: Variant = e.value["flipX"] if (e.value is Dictionary and e.value.has("flipX") and e.value["flipX"] != null) else (which == 0)
				var off := Vector2(e.get_float("offsetX", 0.0), e.get_float("offsetY", 0.0))
				if e.value is Dictionary and e.value.get("offsets") is Array and e.value["offsets"].size() >= 2:
					off = Vector2(float(e.value["offsets"][0]), float(e.value["offsets"][1]))
				icon.setup(icon_id, which == 0, is_px, sc, fx, off, sb)
				icon.update_health(health / HEALTH_MAX if which == 0 else 1.0 - health / HEALTH_MAX)
		"playSound", "PlaySound":
			var sf := str(e.get_string("fileName", e.get_string("sound", "")))
			if sf != "":
				GlobalAudio.play_sound(Paths.sound(sf), e.get_float("volume", 1.0))
		"FocusCamera":
			_event_focus_camera(e)
		"ZoomCamera":
			_event_zoom_camera(e)
		"PlayAnimation":
			var target := str(e.get_string("target", "bf"))
			var anim := str(e.get_string("anim", "idle"))
			var force: bool = e.get_bool("force", false)
			var ch: Character = null
			match target:
				"bf", "boyfriend", "player": ch = bf
				"dad", "opponent": ch = dad
				"gf", "girlfriend": ch = gf
			if ch:
				# PlayAnimationSongEvent: target.playAnimation(anim, force, force)
				ch.play_script_animation(anim, force, force)
			elif stage != null and is_instance_valid(stage) and stage.props.has(target):
				stage.props[target].play(anim, force)
		"SetCameraBop":
			var rate = e.get_int("rate", DEFAULT_ZOOM_RATE)
			var intensity = e.get_float("intensity", 1.0)
			camera_bop_intensity = (DEFAULT_BOP_INTENSITY - 1.0) * intensity + 1.0
			hud_zoom_intensity = (DEFAULT_BOP_INTENSITY - 1.0) * intensity * 2.0
			camera_zoom_rate = rate
		"ScrollSpeed":
			var sc: float = e.get_float("scroll", 1.0)
			var absolute: bool = e.get_bool("absolute", false)
			var target_speed := sc if absolute else chart.get_scroll_speed(difficulty) * sc
			var dur: float = e.get_float("duration", 4.0) * conductor.step_length_ms / 1000.0
			var which := str(e.get_string("strumline", "both"))
			for sl in [player_strumline, opponent_strumline]:
				if which == "both" or (which == "player" and sl == player_strumline) or (which == "opponent" and sl == opponent_strumline):
					if dur <= 0 or str(e.get_string("ease", "linear")) == "INSTANT":
						sl.scroll_speed = target_speed
					else:
						_apply_ease(create_tween(), str(e.get_string("ease", "linear")), str(e.get_string("easeDir", ""))).tween_property(sl, "scroll_speed", target_speed, dur)
		"SetTargetBopSpeed":
			# SetTargetBopSpeedSongEvent: target.danceEvery = rate, unclamped. rate 0 stops the beat dance
			# (Bopper.onStepHit: danceEvery > 0), e.g. Whitty X-PANSION overhead pico stops nene-standing
			# before raiseKnife / knifeThrow, which are played with force = false.
			var tgt := str(e.get_string("target", "girlfriend")).to_lower()
			var rate: float = e.get_float("rate", 1.0)
			if tgt == "girlfriend" or tgt == "gf" or tgt == "all":
				if gf: gf.dance_every = rate
			if tgt == "boyfriend" or tgt == "bf" or tgt == "all":
				if bf: bf.dance_every = rate
			if tgt == "dad" or tgt == "opponent" or tgt == "all":
				if dad: dad.dance_every = rate
		_:
			print("[PlayState] Unhandled song event: ", e.event_kind, " ", e.value)

func _event_focus_camera(e: SongEventData) -> void:
	if OS.is_debug_build() and OS.has_feature("editor") or OS.get_cmdline_user_args().has("--camlog"):
		print("[cam] focus event t=%.0f value=%s cam_pos=%s follow=%s" % [e.time, str(e.value), str(cam_pos), str(cam_follow)])
	var pos_x: float = e.get_float("x", 0.0)
	var pos_y: float = e.get_float("y", 0.0)
	var ch = e.get_int("char", null)
	if ch == null:
		ch = int(e.value) if (e.value is int or e.value is float) else 0
	var duration: float = e.get_float("duration", 4.0)
	var ease := str(e.get_string("ease", "CLASSIC"))
	var ease_dir := str(e.get_string("easeDir", "In"))
	var target := Vector2(pos_x, pos_y)
	match int(ch):
		-1: pass
		0:
			if bf == null: return
			target += bf.camera_focus_point
		1:
			if dad == null: return
			target += dad.camera_focus_point
		2:
			if gf == null: return
			target += gf.camera_focus_point
	if cam_follow_tween:
		cam_follow_tween.kill()
	match ease:
		"CLASSIC":
			cam_locked_tween = false
			hx_cam_follow_disabled = false
			cam_follow = target
		"INSTANT":
			cam_locked_tween = false
			hx_cam_follow_disabled = false
			cam_follow = target
			cam_pos = target
		_:
			var secs := conductor.step_length_ms * duration / 1000.0
			cam_locked_tween = true
			cam_follow = cam_pos
			cam_follow_tween = _apply_ease(create_tween(), ease, ease_dir)
			cam_follow_tween.tween_property(self, "cam_follow", target, secs)
			cam_follow_tween.finished.connect(func(): cam_locked_tween = false)

func _event_zoom_camera(e: SongEventData) -> void:
	var zoom: float = e.get_float("zoom", 1.0)
	var duration: float = e.get_float("duration", 4.0)
	var mode := str(e.get_string("mode", "direct"))
	var ease := str(e.get_string("ease", "linear"))
	var ease_dir := str(e.get_string("easeDir", ""))
	var target_zoom := zoom * (1.0 if mode == "direct" else stage_zoom)
	_zoom_set_by_event = true
	if zoom_tween:
		zoom_tween.kill()
	if ease == "INSTANT" or duration <= 0.0:
		current_camera_zoom = target_zoom
	else:
		zoom_tween = _apply_ease(create_tween(), ease, ease_dir)
		zoom_tween.tween_property(self, "current_camera_zoom", target_zoom, conductor.step_length_ms * duration / 1000.0)

## Maps FlxEase names ("elasticInOut", or ease="quad" + easeDir="Out") onto Godot tweens.
func _apply_ease(tw: Tween, ease: String, ease_dir: String) -> Tween:
	var name := ease
	var dir := ease_dir
	for suffix in ["InOut", "In", "Out"]:
		if name.ends_with(suffix) and name != suffix:
			dir = suffix
			name = name.substr(0, name.length() - suffix.length())
			break
	var trans := Tween.TRANS_LINEAR
	match name.to_lower():
		"linear": trans = Tween.TRANS_LINEAR
		"sine", "smoothstep", "smootherstep": trans = Tween.TRANS_SINE
		"quad": trans = Tween.TRANS_QUAD
		"cube", "cubic": trans = Tween.TRANS_CUBIC
		"quart": trans = Tween.TRANS_QUART
		"quint": trans = Tween.TRANS_QUINT
		"expo": trans = Tween.TRANS_EXPO
		"circ": trans = Tween.TRANS_CIRC
		"elastic": trans = Tween.TRANS_ELASTIC
		"back": trans = Tween.TRANS_BACK
		"bounce": trans = Tween.TRANS_BOUNCE
	var e := Tween.EASE_IN_OUT
	match dir:
		"In": e = Tween.EASE_IN
		"Out": e = Tween.EASE_OUT
		"InOut": e = Tween.EASE_IN_OUT
	return tw.set_trans(trans).set_ease(e)

# ================================================================== camera
func _update_camera(delta: float) -> void:
	var vs := get_viewport_rect().size
	if cam_locked_tween:
		cam_pos = cam_follow
	elif hx_cam_follow_disabled:
		pass  # FlxG.camera.target == null: the camera stays where it is
	else:
		var lerp_amt := 1.0 - pow(1.0 - DEFAULT_CAMERA_FOLLOW_RATE, delta * 60.0)
		cam_pos = cam_pos.lerp(cam_follow, lerp_amt)
	var z := current_camera_zoom * camera_bop_multiplier
	var scroll := cam_pos - vs / 2.0
	if stage != null and is_instance_valid(stage):
		stage.apply_scroll(scroll)
	world.scale = Vector2(z, z)
	var w_rad := deg_to_rad(cam_angle)
	world.rotation = w_rad
	var w_base := vs / 2.0 * (1.0 - z) - z * scroll
	if absf(cam_angle) > 0.0001:
		world.position = vs / 2.0 + (w_base - vs / 2.0).rotated(w_rad)
	else:
		world.position = w_base
	world.position += Vector2(cam_offset_x, cam_offset_y)
	if _shake_time > 0.0:
		_shake_time -= delta
		world.position += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake_intensity * vs
	_update_panel_cameras(delta)
	# HUD zoom & rotation around the screen center (camHUD.zoom / camHUD.angle)
	if hud_layer:
		var h_rad := deg_to_rad(hud_angle)
		hud_layer.rotation = h_rad
		hud_layer.scale = Vector2(hud_zoom, hud_zoom)
		var h_base := vs / 2.0 * (1.0 - hud_zoom)
		if absf(hud_angle) > 0.0001:
			hud_layer.offset = vs / 2.0 + (h_base - vs / 2.0).rotated(h_rad)
		else:
			hud_layer.offset = h_base
		hud_layer.offset += Vector2(hud_offset_x, hud_offset_y)

# ================================================================== HUD
func _update_hud() -> void:
	if health_bar_bg.position != health_bar_bg.world_pos:
		health_bar_bg.position = health_bar_bg.world_pos
		if score_label: score_label.position = health_bar_bg.position + Vector2(health_bar_bg.frame_size().x - 400, 30)
	health_bar_fill.queue_redraw()
	var bar_size := health_bar_bg.frame_size()
	var inner_x := health_bar_bg.position.x + 4
	var inner_w := bar_size.x - 8
	var divider := inner_x + inner_w * (1.0 - health / HEALTH_MAX)
	var cy := health_bar_bg.position.y + bar_size.y / 2.0
	var icon_y := maxf(68.0, cy)
	if icon_p1.auto_update:
		icon_p1.position = Vector2(divider + 60.0, icon_y)
		icon_p1.update_health(health / HEALTH_MAX)
	if icon_p2.auto_update:
		icon_p2.position = Vector2(divider - 60.0, icon_y)
		icon_p2.update_health(1.0 - health / HEALTH_MAX)

var hb_colors: Array = [COLOR_HEALTH_BAR_RED, COLOR_HEALTH_BAR_GREEN]   # healthBar.createFilledBar(left, right)
var hb_fill_scale := Vector2.ONE

func _draw_health_fill() -> void:
	var bar_size := health_bar_bg.frame_size()
	var r := Rect2(health_bar_bg.position + Vector2(4, 4), bar_size - Vector2(8, 8))
	var split := r.size.x * (1.0 - health / HEALTH_MAX)
	r = Rect2(r.get_center() - r.size * hb_fill_scale / 2.0, r.size * hb_fill_scale)
	split = r.size.x * (1.0 - health / HEALTH_MAX)
	health_bar_fill.draw_rect(Rect2(r.position, Vector2(split, r.size.y)), hb_colors[0])
	health_bar_fill.draw_rect(Rect2(r.position + Vector2(split, 0), Vector2(r.size.x - split, r.size.y)), hb_colors[1])

func _update_score_text() -> void:
	score_label.text = "Score: " + str(song_score)

# ================================================================== notes
## NoteScriptEvent.note as seen by scripts (NoteSprite: kind, direction, noteData.getDirection()...).
## noteData.getMustHitNote(strumline.keyCount) / getDirection(strumline.keyCount) may be called WITH the key count
## (Sky Reborn AnimationSuffixEventHandler): accept that optional argument, otherwise the call fails and returns null.
func _note_event(n: SongNoteData, must_hit: bool) -> Dictionary:
	var dir := n.get_direction()
	var get_param := func(param_name = ""): return n.get_param(str(param_name))
	var nd := {"time": n.time, "data": n.data, "length": n.length, "kind": n.kind, "params": n.params,
		"getDirection": func(_key_count = null): return dir, "getMustHitNote": func(_key_count = null): return must_hit, "getParam": get_param}
	# NoteSprite fields read by mod scripts (Vs. Vamp MiddleNote.onNoteHit checks note.scoreable before
	# applyScore() and then cancels the event; hold covers use isHoldNote / holdNoteSprite.noteDirection).
	var hold_sprite = {"noteDirection": dir, "direction": dir, "__raw": n} if n.length > 0.0 else null
	return {"kind": n.kind, "direction": dir, "time": n.time, "mustHitNote": must_hit, "mustPress": must_hit, "noteData": nd, "strumTime": n.time, "params": n.params, "getParam": get_param, "__raw": n,
		"scoreable": note_scoreable(n), "isHoldNote": n.length > 0.0, "holdNoteSprite": hold_sprite,
		"sustainLength": n.length, "lowPriority": false, "alive": not n.has_missed, "visible": not n.has_been_hit,
		"hasBeenHit": n.has_been_hit, "hitNote": n.has_been_hit, "hasMissed": n.has_missed, "missedNote": n.has_missed, "noteDirection": dir}

## A character script that overrides onNoteHit without calling super.onNoteHit() replaces the sing animation.
static var _singlog := OS.get_cmdline_user_args().has("--singlog")
func _char_sings(ch: Character, ev: Dictionary) -> bool:
	if ch.hx_script == null or HxInterp.find_method(ch.hx_script.cls, "onNoteHit") == null:
		return true
	if _singlog: print("[sing] ", ch.char_id, " ", ch.char_type, " keys=", ev.keys(), " kind=", ev.get("note", {}).get("kind", "?"))
	return ev.get("__sing_" + ch.char_type, false)

func _process_opponent_notes(pos: float) -> void:
	for n in opponent_notes:
		if n.time > pos:
			break
		if n.has_been_hit:
			continue
		n.has_been_hit = true
		var dir: int = n.get_direction()
		opponent_strumline.play_confirm(dir)
		if n.length > 0:
			opp_hold_until[dir] = n.get_end_time()
			n.hold_active = true
		var dad_seq := dad._script_play_seq if dad else 0
		var oev := _hx("onNoteHit", {"note": _note_event(n, false), "isComboBreak": false, "__no_anim": _no_anim(n)})
		if dad and not _no_anim(n) and not oev.get("eventCanceled", false) and oev.get("shouldPropagate", true) != false and not oev.get("__sang_dad", false) and _char_sings(dad, oev):
			if dad._script_play_seq == dad_seq:
				dad.play_sing_animation(dir, false, "alt" if n.kind == "alt" else "")
			elif not dad.can_play_other_anims:
				# A module (AnimationSuffixEventHandler) already played the pose via animation.play and locked
				# canPlayOtherAnims; V-Slice still runs the character's playAnimation override afterwards.
				dad.hx_notify_sing_animation(dir, false, "alt" if n.kind == "alt" else "")
		for v in opponent_voices:
			v.volume_db = 0.0
	# Sustains of the opponent keep the character singing
	for i in 4:
		if pos < opp_hold_until[i]:
			if dad: dad.hold_timer = 0.0
			if opponent_strumline.strums[i].finished:
				opponent_strumline.play_confirm_hold(i)
	for n in opponent_notes:
		if n.time > pos:
			break
		if n.hold_active and pos >= n.get_end_time():
			n.hold_active = false
			n.hold_done = true

func _process_player_notes(pos: float, delta: float) -> void:
	for n in player_notes:
		if n.time > pos + PBOT1_MISS_THRESHOLD:
			break
		if not n.has_been_hit and not n.has_missed and pos > n.time + PBOT1_MISS_THRESHOLD:
			_note_miss(n)
		elif n.has_been_hit and n.length > 0 and not n.hold_done and not n.hold_dropped:
			var dir: int = n.get_direction()
			var remaining: float = n.get_end_time() - pos
			if remaining <= 0.0:
				n.hold_done = true
				player_strumline.stop_cover(dir, true)
				if _lane_held(dir):
					player_strumline.play_press(dir)
				else:
					player_strumline.play_static(dir)
			elif _lane_held(dir):
				n.hold_remaining = remaining
				song_score += int(round(SCORE_HOLD_BONUS_PER_SECOND * delta))
				health += HEALTH_HOLD_BONUS_PER_SECOND * delta
				if bf: bf.hold_timer = 0.0
				player_strumline.play_confirm_hold(dir)
				_update_score_text()
			elif remaining > 100.0:
				# Hold dropped (onNoteHoldDrop)
				n.hold_dropped = true
				player_strumline.stop_cover(dir, false)
				_set_player_vocals(false)
				if combo >= 10:
					_combo_break()
				combo = 0
			else:
				n.hold_done = true
				player_strumline.stop_cover(dir, true)

## Botplay: hits every player note perfectly (debug / showcase).
func _process_botplay(pos: float) -> void:
	for n in player_notes:
		if n.time > pos:
			break
		if not n.has_been_hit and not n.has_missed:
			if not note_scoreable(n) or _bot_avoids(n):
				continue
			key_held[n.get_direction()] = true
			_bot_release[n.get_direction()] = n.get_end_time() + 60.0
			_good_note_hit(n, n.time - pos)
	for i in 4:
		if key_held[i] and pos > _bot_release[i]:
			key_held[i] = false
			_release(i)

func _lane_held(dir: int) -> bool:
	return key_held[dir] or (hitbox != null and hitbox.is_held(dir))

func _on_lane_down(dir: int) -> void:
	_press(dir)

func _on_lane_up(dir: int) -> void:
	_release(dir)

func _press(dir: int) -> void:
	if paused or game_over or song_ended or hx_disable_keys or countdown_held:
		return
	var pos := _input_song_position()
	var best: SongNoteData = null
	for n in player_notes:
		if n.time > pos + PBOT1_MISS_THRESHOLD:
			break
		if n.has_been_hit or n.has_missed or n.get_direction() != dir:
			continue
		if absf(n.time - pos) <= PBOT1_MISS_THRESHOLD:
			best = n
			break
	if best != null:
		_good_note_hit(best, best.time - pos)
	else:
		player_strumline.play_press(dir)
		if not Save.ghost_tapping:
			_ghost_miss(dir)

func _release(dir: int) -> void:
	if paused or game_over:
		return
	if not _lane_held(dir):
		player_strumline.play_static(dir)
		player_strumline.stop_cover(dir, false)

static func score_note_pbot1(ms_timing: float) -> int:
	var abs_t := absf(ms_timing)
	if abs_t > PBOT1_MISS_THRESHOLD:
		return PBOT1_MISS_SCORE
	if abs_t < PBOT1_PERFECT_THRESHOLD:
		return PBOT1_MAX_SCORE
	var factor := 1.0 - (1.0 / (1.0 + exp(-PBOT1_SCORING_SLOPE * (abs_t - PBOT1_SCORING_OFFSET))))
	return int(PBOT1_MAX_SCORE * factor + PBOT1_MIN_SCORE)

static func judge_note_pbot1(ms_timing: float) -> String:
	var abs_t := absf(ms_timing)
	if abs_t <= PBOT1_SICK_THRESHOLD: return "sick"
	if abs_t <= PBOT1_GOOD_THRESHOLD: return "good"
	if abs_t <= PBOT1_BAD_THRESHOLD: return "bad"
	if abs_t <= PBOT1_SHIT_THRESHOLD: return "shit"
	return "miss"

func _good_note_hit(n: SongNoteData, diff: float) -> void:
	var dir := n.get_direction()
	var judgement := judge_note_pbot1(diff)
	var health_change := 0.0
	match judgement:
		"sick": health_change = HEALTH_SICK_BONUS
		"good": health_change = HEALTH_GOOD_BONUS
		"bad": health_change = HEALTH_BAD_BONUS
		"shit": health_change = HEALTH_SHIT_BONUS
	var scoreable := note_scoreable(n)
	# PlayState.goodNoteHit: HitNoteScriptEvent first; a cancelled event leaves the note untouched.
	var bf_seq := bf._script_play_seq if bf else 0
	var pev := _hx("onNoteHit", {"note": _note_event(n, true), "judgement": judgement, "score": score_note_pbot1(diff),
		"healthChange": health_change, "isComboBreak": judgement == "bad" or judgement == "shit",
		"comboCount": combo + 1 if scoreable else combo, "hitDiff": diff, "noteDiff": diff, "doesNotesplash": judgement == "sick", "__no_anim": _no_anim(n)})
	if pev.get("eventCanceled", false):
		return
	judgement = str(pev.get("judgement", judgement))
	if coolhud: coolhud.on_note_hit(judgement)
	n.has_been_hit = true
	n.judgement = judgement
	player_strumline.play_confirm(dir)
	if pev.get("doesNotesplash", false):
		player_strumline.play_splash(dir)
	if n.length > 0:
		n.hold_remaining = n.length
		player_strumline.play_cover(dir)
	if bf and not _no_anim(n) and pev.get("shouldPropagate", true) != false and not pev.get("__sang_bf", false) and _char_sings(bf, pev):
		if bf._script_play_seq == bf_seq:
			bf.play_sing_animation(dir, false, "alt" if n.kind == "alt" else "")
		elif not bf.can_play_other_anims:
			bf.hx_notify_sing_animation(dir, false, "alt" if n.kind == "alt" else "")
	_set_player_vocals(true)
	if scoreable:
		song_score += int(HxApi.num(pev.get("score", 0)))
		health += HxApi.num(pev.get("healthChange", health_change))
		tallies[judgement] = tallies.get(judgement, 0) + 1
		if pev.get("isComboBreak", false):
			if combo >= 10:
				_combo_break()
			combo = 0
		else:
			combo += 1
			max_combo = maxi(max_combo, combo)
			if gf and gf.anims.has("combo" + str(combo)):
				gf.play_special("combo" + str(combo))
		_popup_rating(judgement)
	_update_score_text()

func _note_miss(n: SongNoteData) -> void:
	n.has_missed = true
	var bf_seq := bf._script_play_seq if bf else 0
	var mev := _hx("onNoteMiss", {"note": _note_event(n, true), "healthChange": HEALTH_MISS_PENALTY, "playSound": true})
	if mev.get("eventCanceled", false):
		return
	if coolhud: coolhud.on_note_miss()
	health += HxApi.num(mev.get("healthChange", HEALTH_MISS_PENALTY))
	if not note_scoreable(n):
		return
	song_score += PBOT1_MISS_SCORE
	tallies["missed"] += 1
	if combo >= 10:
		_combo_break()
	combo = 0
	if bf and not _no_anim(n) and mev.get("shouldPropagate", true) != false and bf._script_play_seq == bf_seq:
		bf.play_sing_animation(n.get_direction(), true)
	_set_player_vocals(false)
	if mev.get("playSound", true):
		GlobalAudio.play_sound(Paths.sound("missnote%d" % randi_range(1, 3)), randf_range(0.5, 0.6))
	_update_score_text()

func _ghost_miss(dir: int) -> void:
	if coolhud: coolhud.on_ghost_miss()
	health += HEALTH_GHOST_MISS_PENALTY
	song_score -= 10
	if bf:
		bf.play_sing_animation(dir, true)
	_set_player_vocals(false)
	GlobalAudio.play_sound(Paths.sound("missnote%d" % randi_range(1, 3)), randf_range(0.5, 0.6))
	_update_score_text()

func _combo_break() -> void:
	_display_combo(0)  # PlayState.applyScore: "000" when a 10+ combo breaks
	# GF "drop<N>" animations (BaseCharacter.playComboDropAnimation)
	if gf == null:
		return
	var best := -1
	for a in gf.anims.keys():
		var s := str(a)
		if s.begins_with("drop") and s.substr(4).is_valid_int():
			var v := int(s.substr(4))
			if combo >= v and v > best:
				best = v
	if best >= 0:
		gf.play_special("drop" + str(best))

func _vocal_file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return -1
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	return f.get_length()

func _same_vocal_file(a: AudioStreamPlayer, b: AudioStreamPlayer) -> bool:
	if a.stream == b.stream:
		return true
	var pa := str(a.get_meta("vocal_path", ""))
	var pb := str(b.get_meta("vocal_path", ""))
	if pa == "" or pb == "":
		return false
	if pa.simplify_path() == pb.simplify_path():
		return true
	# Mods may copy the same mixed track under both characters' file names.
	if not is_equal_approx(a.stream.get_length(), b.stream.get_length()):
		return false
	var size := _vocal_file_size(pa)
	if size > 0 and size == _vocal_file_size(pb):
		var hash := FileAccess.get_md5(pa)
		return hash != "" and hash == FileAccess.get_md5(pb)
	return false

func _init_auto_vocals() -> void:
	var opponents: Array = []
	for o in opponent_voices:
		if is_instance_valid(o) and o.stream != null:
			opponents.append(o)
	_has_shared_vocals = false
	for v in player_voices:
		var shared := false
		if is_instance_valid(v) and v.stream != null:
			if opponents.is_empty():
				shared = true
			else:
				for o in opponents:
					if _same_vocal_file(v, o):
						shared = true
						break
		v.set_meta("shared_vocal", shared)
		_has_shared_vocals = _has_shared_vocals or shared

	_opponent_vocal_starts.clear()
	_opponent_vocal_ends.clear()
	if _has_shared_vocals:
		# Chart notes are already in song milliseconds; BPM and scroll speed do not change these times.
		var windows: Array = []
		for n in opponent_notes:
			windows.append([n.time - OPPONENT_VOCAL_PRE_MS, n.time + maxf(0.0, n.length) + OPPONENT_VOCAL_POST_MS])
		windows.sort_custom(func(a, b): return a[0] < b[0])
		for w in windows:
			var last := _opponent_vocal_ends.size() - 1
			if last >= 0 and float(w[0]) <= _opponent_vocal_ends[last] + OPPONENT_VOCAL_MERGE_MS:
				_opponent_vocal_ends[last] = maxf(_opponent_vocal_ends[last], float(w[1]))
			else:
				_opponent_vocal_starts.append(float(w[0]))
				_opponent_vocal_ends.append(float(w[1]))
	if OS.get_cmdline_user_args().has("--vocallog"):
		print("[vocals] ", song_id, " mode=", Save.mute_vocals_on_miss, " shared=", _has_shared_vocals,
			" opponent windows=", _opponent_vocal_starts.size())

func _in_opponent_vocal_window(pos: float) -> bool:
	var i := _opponent_vocal_starts.bsearch(pos, false) - 1
	return i >= 0 and pos <= _opponent_vocal_ends[i]

func mark_script_vocal_volume(v: AudioStreamPlayer) -> void:
	if is_instance_valid(v) and player_voices.has(v):
		v.set_meta("vocal_script_override", true)

func _vocal_script_controlled(v: AudioStreamPlayer) -> bool:
	if bool(v.get_meta("vocal_script_override", false)):
		return true
	var expected := float(v.get_meta("vocal_engine_db", 0.0))
	return not is_equal_approx(v.volume_db, expected)

func _apply_vocal_volume(v: AudioStreamPlayer, db: float) -> void:
	v.volume_db = db
	if _has_shared_vocals:
		v.set_meta("vocal_engine_db", v.volume_db)
	if v.has_meta("vocal_script_override"):
		v.set_meta("vocal_script_override", false)

func _update_auto_vocals(pos: float) -> void:
	var mode := str(Save.mute_vocals_on_miss)
	if mode != _auto_vocal_mode:
		_auto_vocal_mode = mode
		_auto_vocal_state = -1
	if mode != "auto" or not _has_shared_vocals or song_ended or game_over:
		return
	# Binary search on absolute song time also handles forward and backward seeks.
	var singing := _in_opponent_vocal_window(pos)
	var state := 1 if singing else 0
	if state == _auto_vocal_state:
		return
	_auto_vocal_state = state
	if not _missed_player_vocals:
		return
	for v in player_voices:
		if is_instance_valid(v) and bool(v.get_meta("shared_vocal", false)) and not _vocal_script_controlled(v):
			_apply_vocal_volume(v, 0.0 if singing else -80.0)

func _set_player_vocals(on: bool) -> void:
	var mode := str(Save.mute_vocals_on_miss)
	# Mutes come only from misses. Leave the current volume (including script changes) untouched when disabled.
	_missed_player_vocals = not on
	if not on and mode == "off":
		return
	var singing := mode == "auto" and _has_shared_vocals and _in_opponent_vocal_window(conductor.song_position)
	if mode == "auto" and _has_shared_vocals:
		_auto_vocal_mode = mode
		_auto_vocal_state = 1 if singing else 0
	for v in player_voices:
		if not on and mode == "auto" and bool(v.get_meta("shared_vocal", false)) and _vocal_script_controlled(v):
			# Do not override an explicit script volume on a shared track in Auto.
			continue
		if on:
			_apply_vocal_volume(v, 0.0)
		else:
			_apply_vocal_volume(v, 0.0 if singing and bool(v.get_meta("shared_vocal", false)) else -80.0)

# ================================================================== popups
func _popup_rating(judgement: String) -> void:
	_display_rating(judgement)
	if combo >= 10:
		_display_combo(combo)

## PopUpStuff.displayRating. Flixel sprites scale around their centre and V-Slice never calls
## updateHitbox() here, so x/y are the top-left of the UNSCALED frame; our nodes scale from the
## top-left, hence the (1 - scale) * size / 2 correction.
## PopUpStuff.offsets (scripts set PlayState.instance.comboPopUps.offsets = [x, y])
func _popup_offsets() -> Vector2:
	var pcls = HxBridge.globals.get("PlayState", null)
	if pcls == null or pcls._shim == null or pcls._shim.ps != self:
		return Vector2.ZERO
	var o = pcls._shim._combo.props.get("offsets", null)
	if o is Array and o.size() >= 2:
		return Vector2(HxApi.num(o[0]), HxApi.num(o[1]))
	return Vector2.ZERO

func _display_rating(judgement: String) -> void:
	var vs := get_viewport_rect().size
	var key := "judgement" + judgement.capitalize()
	var path := note_style.asset_path(key)
	if path == "":
		return
	var r := FunkinPopup.new()
	r.load_image(Paths.image(path))
	var sc := note_style.asset_scale(key, 1.0)
	r.scale = Vector2(sc, sc)
	var fs := r.frame_size()
	var pos := Vector2(vs.x * 0.474 - fs.x / 2.0, vs.y * 0.45 - 60.0 - fs.y / 2.0) + note_style.asset_offsets(key) + _popup_offsets()
	r.position = pos + fs * (1.0 - sc) / 2.0
	if note_style.is_pixel(key):
		r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		r.fade_steps = 2
	r.acceleration = Vector2(0, 550)
	r.velocity = Vector2(-randi_range(0, 10), -randi_range(140, 175))
	r.fade_delay = conductor.beat_length_ms / 1000.0
	popup_root.add_child(r)

## PopUpStuff.displayCombo: digits right-to-left (ones first), fixed 36 px spacing, at least 3 digits.
func _display_combo(value: int) -> void:
	var vs := get_viewport_rect().size
	var digits: Array[int] = []
	var t := value
	while t != 0:
		digits.append(t % 10)
		t = int(t / 10)
	while digits.size() < 3:
		digits.append(0)
	var loop := 1
	for d in digits:
		var key_n := "comboNumber" + str(d)
		var npath := note_style.asset_path(key_n)
		if npath == "":
			continue
		var num := FunkinPopup.new()
		num.load_image(Paths.image(npath))
		var nsc := note_style.asset_scale(key_n, 1.0)
		num.scale = Vector2(nsc, nsc)
		var fs := num.frame_size()
		var pos := Vector2(vs.x * 0.507 - 36.0 * loop - 65.0, vs.y * 0.44) + note_style.asset_offsets(key_n) + _popup_offsets()
		num.position = pos + fs * (1.0 - nsc) / 2.0
		if note_style.is_pixel(key_n):
			num.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			num.fade_steps = 2
		num.acceleration = Vector2(0, randi_range(250, 300))
		num.velocity = Vector2(randf_range(-5, 5), -randi_range(130, 150))
		num.fade_delay = conductor.beat_length_ms * 2.0 / 1000.0
		popup_root.add_child(num)
		loop += 1


## Script objects (HxGroupNode / HxSpriteNode) run their update() in their own _process, which for
## children happens after PlayState._process. Clearing TouchUtil / FlxG.keys "just pressed" here
## immediately would hide this frame's tap / key from them, so the clear is deferred to idle time,
## after every node has processed this frame.
var _script_input_clear_queued := false
func _queue_script_input_end_frame() -> void:
	if _script_input_clear_queued:
		return
	_script_input_clear_queued = true
	_clear_script_input_frame.call_deferred()

func _clear_script_input_frame() -> void:
	_script_input_clear_queued = false
	HxShims.TouchUtilShim.end_frame()
	HxShims.FlxKeysShim.end_frame()

## During a script cutscene / custom dialogue (countdown held, isInCutscene) Enter advances the
## dialogue and Esc / Backspace skip it (WhittyDialogueSystem polls controls.CUTSCENE_ADVANCE /
## BACK_P). Enter and Esc are also bound to "pause", so pausing on them would swallow the press
## (the cutscene stops processing while paused). P and the touch pause button still pause.
func _cutscene_claims_pause_key(event: InputEvent) -> bool:
	if not (countdown_held or hx_in_cutscene):
		return false
	if not (event is InputEventKey):
		return false
	var k: int = event.keycode if event.keycode != 0 else event.physical_keycode
	return k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_ESCAPE or k == KEY_BACKSPACE

# ================================================================== input
func _unhandled_input(event: InputEvent) -> void:
	if _loading_song:
		return
	if game_over:
		_game_over_input(event)
		return
	if paused:
		return
	if event is InputEventKey and not event.echo:
		for i in 4:
			if event.is_action(NOTE_ACTIONS[i]):
				if event.pressed and not key_held[i]:
					key_held[i] = true
					_press(i)
				elif not event.pressed and key_held[i]:
					key_held[i] = false
					_release(i)
				get_viewport().set_input_as_handled()
				return
		if event.pressed and event.is_action("pause"):
			if _cutscene_claims_pause_key(event):
				return
			_pause()
			return
		if event.pressed and event.is_action("reset") and not song_ended:
			health = 0.0
	elif event is InputEventAction and event.pressed and event.is_action("pause"):
		# Simulated input (--keys=t:pause) arrives as an InputEventAction.
		_pause()
		return
	elif event is InputEventJoypadButton:
		for i in 4:
			if event.is_action(NOTE_ACTIONS[i]):
				if event.pressed and not key_held[i]:
					key_held[i] = true; _press(i)
				elif not event.pressed and key_held[i]:
					key_held[i] = false; _release(i)
				return
		if event.pressed and event.is_action("pause"):
			_pause()

func _input(event: InputEvent) -> void:
	if _loading_song or DebugConsole.is_open:
		return
	if event is InputEventScreenTouch:
		if DebugConsole.is_corner_hit(event.position):
			return
		HxShims.TouchUtilShim.notify_touch(event.pressed, event.position, event.index)
	elif event is InputEventScreenDrag:
		if DebugConsole.is_corner_hit(event.position):
			return
		HxShims.TouchUtilShim.notify_drag(event.position, event.index)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if DebugConsole.is_corner_hit(event.position):
			return
		HxShims.TouchUtilShim.notify_touch(event.pressed, event.position, -1)
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if DebugConsole.is_corner_hit(event.position):
			return
		HxShims.TouchUtilShim.notify_drag(event.position, -1)
	elif event is InputEventKey and not event.echo:
		HxShims.FlxKeysShim.notify_key(event.keycode, event.pressed)
	# Pause button tap (mobile)
	if pause_button and not paused and not game_over and event is InputEventScreenTouch and event.pressed:
		var r := Rect2(pause_button.position - Vector2(20, 20), pause_button.get_size() + Vector2(40, 40))
		if r.has_point(event.position):
			pause_button.play("hold")
			get_viewport().set_input_as_handled()
			_pause()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Android back button
		if _loading_song:
			return
		if game_over:
			_exit_to_menu()
		elif paused and pause_menu:
			if pause_menu.in_song_options:
				pause_menu.close_song_options()
			else:
				_resume()
		else:
			_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if not _loading_song and not paused and not game_over and song != null:
			_pause()

# ================================================================== scripted substates (mod pause menus)
var hx_substate = null            # HxShims.SubStateHost of the open scripted substate
var hx_substate_inst = null       # its script instance (PlayState.instance.subState)
var _hx_pause_substate_requested := false
var _pause_offer: ModMenuOffer = null

func hx_open_substate(sub) -> void:
	var inst = sub if sub is HxInterp.HxInstance else null
	var host = inst.host if inst != null else (sub if sub is HxShims.SubStateHost else null)
	if host == null or not (host is HxShims.SubStateHost):
		return
	_hx_pause_substate_requested = true
	if not Save.mod_pause_menu:
		return  # Options: "Mod Pause Menu" off -> the standard pause menu is used instead
	if hx_substate != null:
		hx_close_substate(null)
	hx_substate = host
	hx_substate_inst = inst if inst != null else host
	host.owner_ps = self
	if not paused:
		paused = true
	# Freeze gameplay like the vanilla pause, then let the substate build its own tweens/timers/sounds.
	inst_pause_audio()
	if hitbox:
		hitbox.release_all()
		hitbox.visible = false
	if pause_button:
		pause_button.visible = false
	_set_tweens_paused(true)
	host.open()

func inst_pause_audio() -> void:
	if inst: inst.stream_paused = true
	for v in player_voices + opponent_voices:
		v.stream_paused = true

func hx_close_substate(_which = null) -> void:
	if hx_substate == null:
		return
	var host = hx_substate
	hx_substate = null
	hx_substate_inst = null
	host.destroy()
	_resume_after_substate()

func _resume_after_substate() -> void:
	paused = false
	if pause_button:
		pause_button.visible = true
		pause_button.play("idle")
	if hitbox:
		hitbox.visible = true
	_set_tweens_paused(false)
	if song_started and inst:
		inst.stream_paused = false
		for v in player_voices + opponent_voices:
			v.stream_paused = false
			v.seek(inst.get_playback_position())
		song_time = inst.get_playback_position() * 1000.0

# ================================================================== pause
func _pause() -> void:
	if _loading_song or paused or song_ended or song == null or not hx_may_pause:
		return
	if hx_substate != null:
		return
	paused = true
	_hx_pause_substate_requested = false
	var ev := {"eventCanceled": false, "shouldPropagate": true, "cancelable": true}
	if not hx_scripts.is_empty():
		_hx("onPause", ev)
	var canceled := bool(ev.get("eventCanceled", false))
	if hx_substate != null:
		# A mod script opened its own pause substate (MCMPauseSubState).
		Paths.crumb("pause (mod substate)")
		return
	if canceled and not _hx_pause_substate_requested:
		# Cancelled without a replacement menu (e.g. pause blocked during a cutscene).
		paused = false
		return
	Paths.crumb("pause")
	inst.stream_paused = true
	for v in player_voices + opponent_voices:
		v.stream_paused = true
	HxShims.TouchUtilShim.reset_touches(); HxShims.FlxKeysShim.reset_keys()
	if hitbox:
		hitbox.release_all()
		hitbox.visible = false
	for i in 4:
		key_held[i] = false
	_set_tweens_paused(true)
	pause_menu = PauseMenu.new()
	pause_menu.play = self
	pause_layer.add_child(pause_menu)
	pause_menu.setup(metadata.song_name, difficulty, death_counter)
	pause_menu.resume_requested.connect(_resume)
	pause_menu.restart_requested.connect(_restart)
	pause_menu.exit_requested.connect(_exit_to_menu)
	if ModMenus.offer_pause_menu():
		_pause_offer = ModMenuOffer.new()
		_pause_offer.setup("A mod includes a custom Pause menu. Use it?", "Use Mod Pause")
		_pause_offer.accepted.connect(_on_pause_offer_accepted)
		_pause_offer.dismissed.connect(_on_pause_offer_dismissed)
		pause_layer.add_child(_pause_offer)

func _on_pause_offer_accepted() -> void:
	ModMenus.accept_pause_menu()
	if _pause_offer:
		_pause_offer.queue_free()
		_pause_offer = null
	if pause_menu:
		pause_menu.queue_free()
		pause_menu = null
	# Re-run the pause scripts with the mod pause menu enabled.
	paused = false
	_pause()

func _on_pause_offer_dismissed() -> void:
	ModMenus.dismiss_pause_menu()
	if _pause_offer:
		_pause_offer.queue_free()
		_pause_offer = null

func _resume() -> void:
	if _pause_offer:
		_pause_offer.queue_free()
		_pause_offer = null
	if pause_menu:
		pause_menu.queue_free()
		pause_menu = null
	paused = false
	if pause_button:
		pause_button.play("idle")
	if hitbox:
		hitbox.visible = true
	_set_tweens_paused(false)
	if song_started:
		inst.stream_paused = false
		for v in player_voices + opponent_voices:
			v.stream_paused = false
			v.seek(inst.get_playback_position())
		song_time = inst.get_playback_position() * 1000.0

func _set_tweens_paused(p: bool) -> void:
	for t in [cam_follow_tween, zoom_tween]:
		if t and t.is_valid():
			if p: t.pause()
			else: t.play()
	var pm := Node.PROCESS_MODE_DISABLED if p else Node.PROCESS_MODE_INHERIT
	if world and is_instance_valid(world): world.process_mode = pm
	if hud and is_instance_valid(hud): hud.process_mode = pm
	if cutscene_root and is_instance_valid(cutscene_root): cutscene_root.process_mode = pm
	HxApi.set_scripts_paused(p)
	# Also pause/resume any active VideoPlayerLayer
	for c in get_children():
		if c.has_method("set_video_paused"):
			c.set_video_paused(p)

func _restart() -> void:
	if song_subtitles: song_subtitles.clear()
	Paths.crumb("restart requested " + _crumb_chars())
	var p := params.duplicate()
	p["hx_retry"] = true
	Transition.switch_state("res://scripts/play/PlayState.gd", p)

## Difficulties for this song, including erect/nightmare, without switching playable-character mixes.
func song_difficulty_choices() -> Array:
	var choices: Array = []
	if song == null:
		return choices
	var vars: Array = [variation]
	var playable := song.playable_variations()
	if variation == "default" or variation == "erect":
		for v in ["default", "erect"]:
			if not vars.has(v) and playable.has(v):
				vars.append(v)
	for v in vars:
		for d in song.list_difficulties(v):
			var exists := false
			for c in choices:
				if str(c["difficulty"]) == str(d):
					exists = true
					break
			if not exists:
				choices.append({"difficulty": str(d), "variation": str(v)})
	var order := ["easy", "normal", "hard", "erect", "nightmare"]
	choices.sort_custom(func(a, b):
		var ia := order.find(a["difficulty"])
		var ib := order.find(b["difficulty"])
		if ia < 0: ia = order.size()
		if ib < 0: ib = order.size()
		if ia == ib:
			return str(a["difficulty"]) < str(b["difficulty"])
		return ia < ib)
	var has_current := false
	for c in choices:
		if str(c["difficulty"]) == difficulty:
			has_current = true
	if not has_current:
		choices.append({"difficulty": difficulty, "variation": variation})
	return choices

func change_difficulty(choice: Dictionary) -> void:
	if Transition.busy:
		return
	var next_diff := str(choice.get("difficulty", difficulty))
	var next_var := str(choice.get("variation", variation))
	if song_subtitles:
		song_subtitles.clear()
	var p := params.duplicate()
	p["difficulty"] = next_diff
	p["variation"] = next_var
	p["hx_retry"] = true
	# V-Slice resets the campaign score when the difficulty changes during a story week.
	if bool(p.get("story", false)) and next_diff != difficulty:
		p["campaign_score"] = 0
	if p.has("botplay") or botplay != load("res://scripts/core/Main.gd").botplay:
		p["botplay"] = botplay
	Paths.crumb("difficulty change " + difficulty + " -> " + next_diff)
	Transition.switch_state("res://scripts/play/PlayState.gd", p)

func set_botplay(on: bool) -> void:
	DebugConsole.set_botplay(self, on)

func refresh_botplay_label() -> void:
	if botplay_label == null or not is_instance_valid(botplay_label):
		return
	botplay_label.visible = botplay and not _end_done and not game_over
	if botplay_label.visible:
		# Psych: alpha = 1 - sin(PI * botplaySine / 180), which ranges from 0 to 2.
		# Normalize the wave and scale it so the label stays translucent.
		var psych_alpha := 1.0 - sin(PI * _botplay_sine / 180.0)
		botplay_label.modulate.a = 0.6 * clampf(psych_alpha, 0.0, 1.0)

func change_pause_vocal_mode(mode: String) -> void:
	Save.mute_vocals_on_miss = Save.normalize_mute_vocals(mode)
	Save.save_settings()
	if Save.mute_vocals_on_miss == "auto":
		_init_auto_vocals()
	var singing := _in_opponent_vocal_window(conductor.song_position)
	_auto_vocal_mode = Save.mute_vocals_on_miss
	_auto_vocal_state = 1 if singing else 0
	if not _missed_player_vocals or song_ended or game_over:
		return
	for v in player_voices:
		if not is_instance_valid(v):
			continue
		if bool(v.get_meta("vocal_script_override", false)):
			continue
		if _has_shared_vocals:
			if _vocal_script_controlled(v):
				continue
		elif not is_zero_approx(v.volume_db) and not is_equal_approx(v.volume_db, -80.0):
			continue
		var audible := Save.mute_vocals_on_miss == "off" or (Save.mute_vocals_on_miss == "auto" and singing and bool(v.get_meta("shared_vocal", false)))
		_apply_vocal_volume(v, 0.0 if audible else -80.0)

func _exit_to_menu() -> void:
	death_counter = 0
	GlobalAudio.play_menu_music()
	if params.get("story", false):
		Transition.switch_state("res://scripts/ui/StoryMenuState.gd")
	else:
		Transition.switch_state("res://scripts/ui/FreeplayState.gd", {"song": song_id, "difficulty": difficulty})

# ================================================================== end song
var _end_done := false
var _debug_end_at := -1.0
var debug_unbind_zoom := false   # PlayState.debugUnbindCameraZoom: scripts own FlxG.camera.zoom
## PlayState.endSong(rightGoddamnNow): SongEnd goes to the scripts first; a cancelled event leaves the song
## ended but on screen (ending cutscene) until a script calls endSong(true).
func hx_pop_up_score(rating: String) -> void:
	_popup_rating(rating)

func hx_apply_score(score: int, rating: String, _combo_change: int, is_combo_break: bool) -> void:
	if coolhud: coolhud.on_note_hit(rating)
	song_score += score
	tallies[rating] = tallies.get(rating, 0) + 1
	if is_combo_break:
		combo = 0
	else:
		combo += 1
		max_combo = maxi(max_combo, combo)
	_update_score_text()

func _end_song(force := false) -> void:
	if _end_done:
		return
	if not force:
		var ev := _hx("onSongEnd")
		if ev.get("eventCanceled", false):
			Paths.crumb("song end held by a script (ending cutscene)")
			return
	_end_done = true
	refresh_botplay_label()
	DebugConsole.notify_event("songend")
	if song_subtitles: song_subtitles.clear()
	inst.stop()
	for v in player_voices + opponent_voices:
		v.stop()
	death_counter = 0
	var prev_best := Save.get_song_score(song_id, difficulty, variation)
	Save.set_song_score(song_id, difficulty, song_score, variation)
	if not botplay:
		Save.set_song_tallies(song_id, difficulty, tallies, variation)
	var player_id := bf.char_id if bf else "bf"
	if params.get("story", false):
		var playlist: Array = params.get("playlist", [])
		var idx := playlist.find(song_id)
		var campaign: int = params.get("campaign_score", 0) + song_score
		var ct: Dictionary = params.get("campaign_tallies", {"sick": 0, "good": 0, "bad": 0, "shit": 0, "missed": 0}).duplicate()
		for k in ["sick", "good", "bad", "shit", "missed"]:
			ct[k] = int(ct.get(k, 0)) + int(tallies.get(k, 0))
		var c_combo := maxi(int(params.get("campaign_max_combo", 0)), max_combo)
		if idx >= 0 and idx + 1 < playlist.size():
			var p := params.duplicate()
			p["song"] = playlist[idx + 1]
			p["campaign_score"] = campaign
			p["campaign_tallies"] = ct
			p["campaign_max_combo"] = c_combo
			Transition.switch_state("res://scripts/play/PlayState.gd", p)
		else:
			var prev_lvl := Save.get_level_score(params.get("level_id", ""), difficulty)
			Save.set_level_score(params.get("level_id", ""), difficulty, campaign)
			Transition.switch_state("res://scripts/ui/ResultsState.gd", {
				"story": true, "song": song_id, "song_name": str(params.get("level_name", metadata.song_name)),
				"difficulty": difficulty, "score": campaign, "tallies": ct, "max_combo": c_combo,
				"new_best": campaign > prev_lvl, "player_char": player_id,
			})
	else:
		Transition.switch_state("res://scripts/ui/ResultsState.gd", {
			"story": false, "song": song_id, "song_name": metadata.song_name,
			"difficulty": difficulty, "score": song_score, "tallies": tallies.duplicate(), "max_combo": max_combo,
			"new_best": song_score > prev_best, "player_char": player_id,
		})

# ================================================================== game over (GameOverSubState)
func _start_game_over() -> void:
	game_over = true
	refresh_botplay_label()
	DebugConsole.notify_event("songdeath")
	if song_subtitles: song_subtitles.clear()
	_hx("onGameOver")
	death_counter += 1
	inst.stop()
	for v in player_voices + opponent_voices:
		v.stop()
	hud_layer.visible = false
	HxShims.TouchUtilShim.reset_touches(); HxShims.FlxKeysShim.reset_keys()
	if hitbox: hitbox.visible = false
	if pause_button: pause_button.visible = false
	for o in stage.world_objects:
		if is_instance_valid(o) and o != bf:
			o.visible = false
	if zoom_tween: zoom_tween.kill()
	if cam_follow_tween: cam_follow_tween.kill()
	cam_locked_tween = false
	camera_bop_multiplier = 1.0
	if bf:
		bf.play_anim("firstDeath", true)
		var death: Dictionary = bf.data["death"]
		cam_follow = bf.camera_focus_point + (death["cameraOffsets"] as Vector2)
		current_camera_zoom = stage_zoom * float(death["cameraZoom"])
	GlobalAudio.play_sound(Paths.sound(_go_asset("sounds", "gameplay/gameover/fnf_loss_sfx", HxBridge.globals["GameOverSubState"].blueBallSuffix)))
	go_state = "intro"
	go_music = AudioStreamPlayer.new()
	add_child(go_music)
	_build_game_over_hint()

## GameOverSubState.musicSuffix / blueBallSuffix (pixel, pico): use the suffixed asset when it exists.
func _go_asset(kind: String, base: String, suffix: String) -> String:
	if suffix != "":
		var cand := base + suffix
		var path := Paths.sound(cand) if kind == "sounds" else Paths.music(cand)
		if Paths.audio(path) != null:
			return cand
	return base

func _build_game_over_hint() -> void:
	if not Save.use_touch():
		return
	var l := Label.new()
	l.text = "Tap to retry,  Back to exit"
	l.add_theme_font_override("font", Paths.font())
	l.add_theme_font_size_override("font_size", 22)
	l.position = Vector2(20, get_viewport_rect().size.y - 40)
	controls_layer.add_child(l)

func _process_game_over(_delta: float) -> void:
	if go_state == "intro" and bf and (bf.finished or not bf.anims.has("firstDeath")):
		go_state = "loop"
		bf.play_anim("deathLoop", true)
		var s := Paths.audio(Paths.music(_go_asset("music", "gameplay/gameover/gameOver", HxBridge.globals["GameOverSubState"].musicSuffix)))
		if s:
			s = s.duplicate(); s.loop = true
			go_music.stream = s
			go_music.play()

func _game_over_input(event: InputEvent) -> void:
	if go_state == "confirm":
		return
	var accept: bool = event.is_action_pressed("accept") or (event is InputEventScreenTouch and event.pressed)
	if accept:
		go_state = "confirm"
		go_music.stop()
		if bf: bf.play_anim("deathConfirm", true)
		GlobalAudio.play_music(Paths.music(_go_asset("music", "gameplay/gameover/gameOverEnd", HxBridge.globals["GameOverSubState"].musicSuffix)), 1.0, false)
		var tw := create_tween()
		tw.tween_interval(0.7)
		tw.tween_callback(func():
			GlobalAudio.stop_music()
			var p := params.duplicate()
			p["hx_retry"] = true
			Transition.switch_state("res://scripts/play/PlayState.gd", p))
	elif event.is_action_pressed("back"):
		go_music.stop()
		_exit_to_menu()

## PlayState.cameraFollowPoint as the object scripts compare against FlxG.camera.target.
var _hx_follow_point_shim = null
func hx_get_camera_follow_point_shim():
	if _hx_follow_point_shim == null:
		_hx_follow_point_shim = HxShims.VecShim.bind(self, "cam_follow")
	return _hx_follow_point_shim


# ================================================================== extra game cameras (FunkinCamera panels)
## X-Pansion CameraPanel: a FunkinCamera inserted above camGame. It is a screen rectangle that
## redraws the stage with its own scroll/zoom. The stage here is already offset by the main camera
## scroll, so the panel renders a visual copy of the stage, repositioned for the panel scroll.
var _panel_cams: Array = []  # [{cam, holder, vp, copy, bg}]

func hx_panel_camera_added(cam) -> void:
	for e in _panel_cams:
		if e.cam == cam:
			return
	var holder := Control.new()
	holder.name = "PanelCamera"
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	# Above the stage (default canvas), below the HUD (CanvasLayer 1).
	if hud_layer != null and is_instance_valid(hud_layer):
		move_child(holder, hud_layer.get_index())
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(bg)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	holder.add_child(vp)
	var tex := TextureRect.new()
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.texture = vp.get_texture()
	holder.add_child(tex)
	_panel_cams.append({"cam": cam, "holder": holder, "vp": vp, "copy": null, "bg": bg, "tex": tex})

func hx_panel_camera_removed(cam) -> void:
	for i in range(_panel_cams.size() - 1, -1, -1):
		var e = _panel_cams[i]
		if e.cam == cam:
			if is_instance_valid(e.holder): e.holder.queue_free()
			_panel_cams.remove_at(i)

func _clear_panel_cameras() -> void:
	for e in _panel_cams:
		if is_instance_valid(e.holder): e.holder.queue_free()
	_panel_cams.clear()
	var flxg = HxApi.flxg
	if flxg != null and flxg._cam_mgr != null:
		var lst: Array = flxg._cam_mgr.list
		for i in range(lst.size() - 1, -1, -1):
			if lst[i] is HxApi.PanelCameraShim:
				lst.remove_at(i)

func _panel_prepare_copy(n: Node) -> void:
	n.process_mode = Node.PROCESS_MODE_DISABLED
	if n.has_meta("hx_shim"):
		n.remove_meta("hx_shim")
	if n is FunkinSprite:
		n._injected_atlases.clear()
		n._attached_elements.clear()
	for c in n.get_children():
		_panel_prepare_copy(c)

func _panel_rebuild_copy(e: Dictionary) -> void:
	if e.copy != null and is_instance_valid(e.copy):
		e.copy.queue_free()
	e.copy = null
	if stage == null or not is_instance_valid(stage):
		return
	var copy: Node = stage.duplicate(Node.DUPLICATE_SCRIPTS | Node.DUPLICATE_GROUPS)
	_panel_prepare_copy(copy)
	e.vp.add_child(copy)
	e.copy = copy

func _panel_structure_matches(src: Node, dst: Node) -> bool:
	if src.get_child_count() != dst.get_child_count():
		return false
	for i in src.get_child_count():
		if not _panel_structure_matches(src.get_child(i), dst.get_child(i)):
			return false
	return true

func _panel_scrolled_nodes() -> Dictionary:
	var out := {}
	if stage == null: return out
	for o in stage.world_objects:
		if not is_instance_valid(o): continue
		if o is HxGroupNode:
			for c in o.get_children():
				if c is FunkinSprite: out[c] = true
		else:
			out[o] = true
	return out

const _PANEL_DRAW_PROPS := ["tile_size", "tile_scroll", "flx_graphic_size", "flx_hb_scale", "centered", "flip_width", "apply_stage_matrix", "stage_matrix", "content_shift", "flx_label_shift", "stage_prop_hitbox", "stage_prop_hitbox_scale", "script_hitbox", "script_hitbox_scale"]

func _panel_sync(src: Node, dst: Node, panel_scroll: Vector2, scrolled: Dictionary) -> void:
	if src is CanvasItem and dst is CanvasItem:
		dst.visible = src.visible
		dst.modulate = src.modulate
		dst.self_modulate = src.self_modulate
		dst.z_index = src.z_index
		dst.z_as_relative = src.z_as_relative
		dst.show_behind_parent = src.show_behind_parent
		if src.material != dst.material:
			dst.material = src.material
	if src is Node2D and dst is Node2D:
		dst.rotation = src.rotation
		dst.scale = src.scale
		dst.skew = src.skew
		dst.position = src.position
	if src is FunkinSprite and dst is FunkinSprite:
		if scrolled.has(src):
			dst.position = src.world_pos + panel_scroll * (Vector2.ONE - src.scroll_factor)
		var changed: bool = dst.frame_index != src.frame_index or dst.cur_anim_name != src.cur_anim_name or dst.flip_x != src.flip_x or dst.flip_y != src.flip_y or dst.offset != src.offset or dst.tint != src.tint
		dst.cur_anim = src.cur_anim
		dst.cur_anim_name = src.cur_anim_name
		dst.frame_index = src.frame_index
		dst.offset = src.offset
		dst.flip_x = src.flip_x
		dst.flip_y = src.flip_y
		dst.tint = src.tint
		dst.static_frame = src.static_frame
		dst.tex_override = src.tex_override
		dst.scroll_factor = src.scroll_factor
		dst.world_pos = src.world_pos
		# Godot's duplicate() does not copy all script variables. Without these, Animate atlas
		# characters lose content_shift and are drawn away from their position (Whitty floated).
		for prop in _PANEL_DRAW_PROPS:
			var value = src.get(prop)
			var old = dst.get(prop)
			if typeof(value) != typeof(old) or value != old:
				dst.set(prop, value)
				changed = true
		if src._animate != dst._animate:
			dst._animate = src._animate
			changed = true
		if src.clip_obj != dst.clip_obj:
			dst.clip_obj = src.clip_obj
			changed = true
		if src is Character and dst is Character:
			if dst.base_size != src.base_size:
				dst.base_size = src.base_size
				changed = true
		if src._cg != null and is_instance_valid(src._cg) and src._cg.visible:
			if dst._cg == null or not is_instance_valid(dst._cg) or not dst._cg.visible or dst._cg.material != src._cg.material:
				dst.set_canvas_group_material(src._cg.material)
				changed = true
		elif dst._cg != null and is_instance_valid(dst._cg) and dst._cg.visible:
			dst.set_canvas_group_material(null)
			dst.material = src.material
			changed = true
		if changed:
			dst.queue_redraw()
			if dst._cg_draw != null and is_instance_valid(dst._cg_draw):
				dst._cg_draw.queue_redraw()
	var n := mini(src.get_child_count(), dst.get_child_count())
	for i in n:
		_panel_sync(src.get_child(i), dst.get_child(i), panel_scroll, scrolled)

func _update_panel_cameras(delta: float = 0.0) -> void:
	if _panel_cams.is_empty():
		return
	var scrolled := _panel_scrolled_nodes()
	for e in _panel_cams:
		var cam = e.cam
		var holder: Control = e.holder
		if not is_instance_valid(holder):
			continue
		var w := maxf(1.0, float(cam.pw))
		var h := maxf(1.0, float(cam.ph))
		holder.position = Vector2(cam.px, cam.py)
		holder.size = Vector2(w, h)
		holder.visible = cam.pvisible and cam.px + w > 0.0 and cam.py + h > 0.0
		holder.modulate.a = cam.palpha
		holder.z_index = 3500
		var bg: ColorRect = e.bg
		bg.color = HxApi.color_from_argb(cam.pbg)
		var vp: SubViewport = e.vp
		var want := Vector2i(int(round(w)), int(round(h)))
		if vp.size != want:
			vp.size = want
		var tex: TextureRect = e.tex
		tex.position = Vector2.ZERO
		tex.size = Vector2(w, h)
		# Flixel cameras update their follow scroll even while off screen.
		cam.update_follow(delta)
		if not holder.visible:
			continue
		if e.copy == null or not is_instance_valid(e.copy) or stage == null or not _panel_structure_matches(stage, e.copy):
			_panel_rebuild_copy(e)
		if e.copy == null:
			continue
		var scroll: Vector2 = cam.pscroll
		var z := float(cam.pzoom)
		var vs := Vector2(w, h)
		var copy: Node2D = e.copy
		_panel_sync(stage, copy, scroll, scrolled)
		# Synchronising copies the stage's own transform onto the root, so apply the camera afterwards.
		# Flixel zooms and rotates around the centre of this camera's view.
		var angle := deg_to_rad(float(cam.pangle))
		var origin := vs / 2.0 * (1.0 - z) - z * scroll
		if absf(angle) > 0.0001:
			origin = vs / 2.0 + (origin - vs / 2.0).rotated(angle)
		var camera_xf := Transform2D(angle, Vector2(z, z), 0.0, origin)
		copy.transform = camera_xf * Transform2D(stage.rotation, stage.scale, stage.skew, stage.position)
