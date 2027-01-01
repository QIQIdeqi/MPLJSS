extends Control

const VILLAGE_FALLBACK := "res://scenes/levels/village_greyford.tscn"
# Every playable destination uses Field. Load this shared script while the
# boot emblem is still visible. Its nested preloads on a ResourceLoader
# worker otherwise leave orphaned RefCounteds in Godot 4.7.2. The actual
# PackedScene and the V2 build still run on their original async paths.
const FIELD := preload("res://scripts/field.gd")
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const BOOK_HANDOFF := preload("res://scripts/story_workbench/book_handoff.gd")
const GREYFORD_OPENING := preload("res://scripts/story/greyford_opening.gd")
const BOOK_PRESENTATION := preload("res://scripts/story_workbench/book_presentation.gd")
const STORY_ACTIONS := preload("res://scripts/story_workbench/action_executor.gd")
const STORY_PROFILE_ACTIONS := preload("res://scripts/story_workbench/profile_actions.gd")
const STORY_PLAN := preload("res://scripts/story_workbench/plan.gd")
const STORY_QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const TRIAL_SUFFIX := ".workshop-demo.cfg"
const MATERIALS := preload("res://data/materials/material_data.gd")
const MUSIC_MIX := preload("res://scripts/audio/chip_arrangement.gd")
const TITLE_DB := -14.0
const MUSIC_OUT_SECONDS := 0.24
const MUSIC_IN_SECONDS := 0.32
@export var save_path := "user://progress.cfg"
@export_file("*.tres") var story_plan_path := "res://stories/town_quest_plan.tres"
var message: Label
var prologue: Control
var pending_prologue: ConfigFile
var new_game_dialog: ConfirmationDialog
var pending_story_progress: RefCounted
## Village PackedScene threaded prefetch (T-5). gen bumps on cancel_prologue to ignore late results.
var _village_prefetch_path := ""
var _village_prefetch_gen := 0
var _village_prefetch_packed: PackedScene  # claimed via load_threaded_get when LOADED
## Bound the threaded wait under cover independently from the layout worker.
const _VILLAGE_THREADED_WAIT_MS := 5000
const _VILLAGE_NO_COVER_WAIT_MS := 5000
## Durable demotion latch: after ResourceLoader threaded wedge, next boot uses sync load only.
const _VILLAGE_DEMOTE_PATH := "user://village_load_demote.cfg"
const _VILLAGE_DEMOTE_MAX_ATTEMPTS := 1  # one auto-relaunch; attempts>=2 → fail message, no storm
const HD_WORLD_PATH := "res://scripts/hd_village.gd"
var _hd_prebuild_busy := false
var _hd_prebuild_task := -1
var _retire_build: Semaphore
var _hd_prebuild_gen := -1
var _hd_prebuild_scenery: Node3D
# Holds the scene's placement textures until its worker has finished, even
# when Cancel immediately drops the pending scene to start another book.
var _hd_prebuild_source: PackedScene
var _entering_village := false
var _menu_loading := false
var _owns_close := false
var _quitting := false
var _pending_load := ""
var _music: AudioStreamPlayer
var _title_fade: Tween
var _title_audible := true
var _resume_position := 0.0

func _ready() -> void:
	if save_path.ends_with(TRIAL_SUFFIX):
		save_path = save_path.trim_suffix(TRIAL_SUFFIX) + ".cfg"
	$Actions/Start.pressed.connect(request_start_new)
	$Actions/Continue.pressed.connect(continue_game)
	$Actions/Workshop.pressed.connect(open_workshop_trial)
	$Actions/SkillTest.pressed.connect(open_skill_test)
	$Actions/Settings.pressed.connect(GameSettings.open_panel.bind(false))
	$Actions/Quit.pressed.connect(_quit_menu)
	refresh_continue()
	preload("res://scripts/hd2d/title.gd").new().install(self, $Actions)
	if preload("res://scripts/ai_alchemy/access.gd").allowed(get_tree()):
		preload("res://scripts/ai_alchemy/book/modes.gd").new().install(self, $Actions)
	var first: Button = $Actions/Start if $Actions/Continue.disabled else $Actions/Continue
	first.grab_focus()
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	add_child(_music)
	_music.stream = MUSIC_MIX.looped(preload("res://audio/Music_Menu.wav"))
	_music.volume_db = TITLE_DB
	_music.play()
	if OS.get_cmdline_user_args().has("--workshop-demo") and not get_tree().has_meta("workshop_demo_started"):
		get_tree().set_meta("workshop_demo_started", true)
		open_workshop_trial.call_deferred()

func _fade_title(audible: bool) -> void:
	if _quitting or _title_audible == audible or _music.stream == null:
		return
	_title_audible = audible
	if _title_fade and _title_fade.is_valid():
		_title_fade.kill()
	if audible and not _music.playing:
		_music.play(_resume_position)
	_title_fade = _music.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_title_fade.tween_property(_music, "volume_linear", db_to_linear(TITLE_DB) if audible else 0.0,
			MUSIC_IN_SECONDS if audible else MUSIC_OUT_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not audible:
		_title_fade.tween_callback(func() -> void:
			_resume_position = _music.get_playback_position()
			_music.stop())

static func _fade_in_village(tree: SceneTree, village: Node) -> void:
	# The village starts its player in _ready(). Set the initial gain before
	# add_child so the mixer never receives a full-volume first buffer.
	var voice := village.get_node_or_null("Music") as AudioStreamPlayer
	if voice == null:
		return
	var level := voice.volume_linear
	voice.volume_linear = 0.0
	# Match the cover's reveal. The first frame can include the entire cold
	# load, which would otherwise consume the fade before the village renders.
	await tree.process_frame
	await tree.process_frame
	if not is_instance_valid(voice) or not voice.is_inside_tree():
		return
	var fade := voice.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(voice, "volume_linear", level, MUSIC_IN_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func open_skill_test() -> void:
	if _hd_prebuild_busy:
		if not await wait_for_scenery() or _entering_village or not $Actions.is_visible_in_tree():
			return
	var scene := load("res://scenes/skill_test_stage.tscn") as PackedScene
	if scene == null:
		show_message("技能测试场加载失败。")
		return
	var stage := scene.instantiate()
	if not stage is FIELD:
		stage.free()
		show_message("技能测试场加载失败。")
		return
	stage.save_path = save_path
	if get_tree().change_scene_to_node(stage) != OK:
		stage.free()
		show_message("技能测试场加载失败。")

func request_start_new() -> void:
	if _entering_village or is_instance_valid(prologue):
		return
	var path := profile_path()
	if not path.is_empty() and (FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")):
		if new_game_dialog == null:
			new_game_dialog = ConfirmationDialog.new()
			new_game_dialog.title = "开始新游戏"
			new_game_dialog.dialog_text = "开始新游戏会覆盖当前进度"
			new_game_dialog.ok_button_text = "开始新游戏"
			new_game_dialog.cancel_button_text = "取消"
			new_game_dialog.exclusive = true
			new_game_dialog.confirmed.connect(start_new)
			add_child(new_game_dialog)
			FOLIO.attach_dialog(new_game_dialog)
		FOLIO.prepare_dialog(new_game_dialog)
		new_game_dialog.popup_centered()
		return
	start_new()

func start_new() -> void:
	if _entering_village or is_instance_valid(prologue):
		return
	var plan := load_story_plan()
	var book := load_prologue_book(plan)
	if book == null:
		return
	var old_data := ConfigFile.new()
	var path := profile_path()
	var has_profile := not path.is_empty() and (FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"))
	if has_profile and ProfileStore.load_save(old_data, path) != OK:
		show_message("旧进度无法读取，未覆盖现有存档。请先检查或备份文件。")
		return
	# The rolling .bak is replaced by later story/profile saves; keep the previous file separately.
	var previous_path := path if FileAccess.file_exists(path) else path + ".bak"
	if has_profile:
		var backup_path := path + ".before_new_game"
		var suffix := 2
		while FileAccess.file_exists(backup_path):
			backup_path = path + ".before_new_game.%d" % suffix
			suffix += 1
		var backup_error := DirAccess.copy_absolute(ProjectSettings.globalize_path(previous_path), ProjectSettings.globalize_path(backup_path))
		if backup_error != OK:
			show_message("旧进度备份失败，未开始新游戏，请检查存储空间后重试。")
			return
	# Explicit New Game deliberately creates a fresh profile after preserving the old file.
	var data := ConfigFile.new()
	data.set_value("village", "coins", 0)
	data.set_value("entry", "guided_start", true)
	# 新档由 V02 发放唯一一瓶防身药。旧版存档迁移仍保留原有的魂针。
	data.set_value("quality_skills", "version", ProfileStore.QUALITY_SAVE_VERSION)
	var progress := STORY_QUEST.new()
	progress.setup(plan, data)
	progress.reset_progress()
	if ProfileStore.write_save(data, path) != OK:
		show_message("新剧情存档保存失败，未开始序章，请检查存储空间后重试。")
		return
	TrialGuide.reset_notes()
	show_prologue(book, data, progress)

func profile_path() -> String:
	return "" if OS.get_cmdline_user_args().has("--migration-test") else save_path

func refresh_continue() -> void:
	if OS.get_cmdline_user_args().has("--migration-test"):
		$Actions/Continue.disabled = pending_prologue == null
		return
	var data := ConfigFile.new()
	var has_save := FileAccess.file_exists(save_path) or FileAccess.file_exists(save_path + ".bak")
	$Actions/Continue.disabled = not has_save or ProfileStore.load_save(data, save_path) != OK

func continue_game() -> void:
	if _entering_village or is_instance_valid(prologue):
		return
	var data := ConfigFile.new()
	if profile_path().is_empty():
		if pending_prologue == null:
			show_message("当前内存试玩没有可继续的进度，请开始新游戏。")
			return
		data = pending_prologue
	elif ProfileStore.load_save(data, save_path) != OK:
		show_message("存档读取失败，请保留存档并检查文件。")
		return
	var plan := load_story_plan()
	var progress := STORY_QUEST.new()
	progress.setup(plan, data)
	if progress.opening_completed():
		_menu_loading = true
		enter_village()
		return
	# Missing, old or unknown-version story progress starts at P00. Existing
	# gameplay data is retained, and this route writes only upon completion.
	var book := load_prologue_book(plan)
	if book != null:
		show_prologue(book, data, progress)

func load_story_plan() -> Resource:
	var plan := ResourceLoader.load(story_plan_path, "", ResourceLoader.CACHE_MODE_IGNORE) if ResourceLoader.exists(story_plan_path) else null
	return plan if plan is STORY_PLAN else null

func load_prologue_book(plan: Resource) -> Resource:
	if plan == null:
		show_message("序章配置无效，请在「剧情 → 绘本」检查正式计划。")
		return null
	var path: String = plan.book_path(STORY_PLAN.STARTUP_BOOK_ID)
	if not path.begins_with("res://") or not ResourceLoader.exists(path):
		show_message("P00 序章缺少有效绘本，请在「剧情 → 绘本」检查 P00 引用。")
		return null
	var book := BOOK_PRESENTATION.load_book(path, true)
	if book == null:
		show_message("P00 序章绘本内容无效，请在「剧情 → 绘本」检查 P00 内容。")
		return null
	return book

func show_prologue(book: Resource, data: ConfigFile, progress: RefCounted) -> void:
	RunConfig.reset()
	pending_prologue = data
	pending_story_progress = progress
	var result := STORY_ACTIONS.execute(
		{"kind":"play_book", "id":STORY_PLAN.STARTUP_BOOK_ID},
		{"source":"system", "host":self, "book":book,
			"on_completed":func(_overlay: Node) -> void: complete_prologue(),
			"on_back":func(_overlay: Node) -> void: cancel_prologue()},
		{"play_book":BOOK_PRESENTATION.present})
	if result.status != STORY_ACTIONS.WAITING:
		show_message("无法播放序章。请检查 P00 绘本配置。")
		return
	prologue = result.overlay
	_fade_title(false)
	$Actions.hide()
	if is_instance_valid(message):
		message.hide()
	# Prefetch village only after prologue is on screen (idle frames — do not contend with first page I/O).
	_prefetch_village_after_idle.call_deferred()

func complete_prologue() -> void:
	if not is_instance_valid(prologue) or pending_prologue == null:
		return
	var existed := pending_prologue.has_section_key(STORY_QUEST.SAVE_SECTION, STORY_QUEST.STATE_KEY)
	var previous: Variant = pending_prologue.get_value(STORY_QUEST.SAVE_SECTION, STORY_QUEST.STATE_KEY, {})
	pending_story_progress.set_opening_completed(true)
	if ProfileStore.write_save(pending_prologue, profile_path()) != OK:
		if existed:
			pending_prologue.set_value(STORY_QUEST.SAVE_SECTION, STORY_QUEST.STATE_KEY, previous)
		else:
			pending_prologue.erase_section_key(STORY_QUEST.SAVE_SECTION, STORY_QUEST.STATE_KEY)
		pending_story_progress.reload_from_save()
		prologue.show_error("进度保存失败。可重试进入村庄，或返回菜单保留未完成状态。")
		return
	enter_village()

func cancel_prologue() -> void:
	if _entering_village or not is_instance_valid(prologue):
		return
	# Drop prefetch tracking; in-flight ResourceLoader request is ignored if it finishes later.
	_village_prefetch_gen += 1
	_village_prefetch_path = ""
	_village_prefetch_packed = null
	# The generation owns the worker until it acknowledges cancellation.
	if _retire_build:
		_retire_build.post()
	_discard_scenery()
	remove_child(prologue)
	prologue.queue_free()
	prologue = null
	_fade_title(true)
	$Actions.show()
	refresh_continue()
	$Actions/Continue.grab_focus()
	show_message("序章尚未看完，点击“继续游戏”可重新观看。")

func open_workshop_trial() -> void:
	var path := save_path.get_basename() + TRIAL_SUFFIX
	var data := ConfigFile.new()
	var err := ProfileStore.load_save(data, path)
	var fresh := err == ERR_FILE_NOT_FOUND
	if fresh:
		err = OK
	if err == OK:
		var plan := load_story_plan()
		if plan == null:
			show_message("工房试玩需要有效的剧情计划。")
			return
		var store := ProfileStore.new()
		store.setup(data, path)
		# Demo stocks are seeded independently; do not pay past campaign rewards or
		# show past presentation while setting up the authored workshop trial.
		var past_effect := func(_action: Dictionary, _context: Dictionary) -> Dictionary:
			return STORY_ACTIONS.result(STORY_ACTIONS.DONE)
		var ports := {"grant_materials":past_effect, "unlock_recipe":STORY_PROFILE_ACTIONS.unlock_recipe,
			"notice":past_effect, "workshop":past_effect}
		var progress := STORY_QUEST.new()
		progress.setup(plan, data, ports, {"profile_store":store, "recipe_source_label":"工房试玩"})
		var changed: bool = progress.set_opening_completed(true)
		if not data.get_value("workshop_trial", "skill_supplies_seeded", false):
			# Older demo profiles already received the original eight supplies.
			for material in MATERIALS.MATERIALS:
				if fresh or material.get("skill_only", false):
					store.material_inventory[material.id] = maxi(store.material_count(material.id), 16)
			data.set_value("workshop_trial", "skill_supplies_seeded", true)
			changed = true
		if not progress.avg_step_done("V04"):
			progress.refresh()
			for step_id: String in ["V01", "V02"]:
				if not progress.avg_step_done(step_id):
					progress.complete_avg_step(step_id, "skip")
			progress.set_fact("c01_cleared")
			progress.refresh()
			for step_id: String in ["V03", "V04"]:
				if not progress.avg_step_done(step_id):
					progress.complete_avg_step(step_id, "skip")
			if not progress.avg_step_done("V04"):
				show_message("工房试玩准备失败，请检查剧情计划中 V01 至 V04 的顺序。")
				return
			changed = true
		if changed:
			err = OK if store.save_profile() else store.last_error
	if err != OK:
		show_message("工房试玩档无法读取或保存，请检查存储空间。")
		return
	_menu_loading = true
	enter_village(path, true)


## user://village_load_demote.cfg — hand-deletable. Cross-process; not tied to _village_prefetch_gen.
static func _village_demote_attempts() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(_VILLAGE_DEMOTE_PATH) != OK:
		return 0
	return int(cfg.get_value("demote", "attempts", 0))

static func _village_demote_active() -> bool:
	return _village_demote_attempts() > 0

static func _village_demote_write() -> int:
	var cfg := ConfigFile.new()
	cfg.load(_VILLAGE_DEMOTE_PATH)  # missing file ok
	var attempts := int(cfg.get_value("demote", "attempts", 0)) + 1
	cfg.set_value("demote", "version", 1)
	cfg.set_value("demote", "attempts", attempts)
	cfg.save(_VILLAGE_DEMOTE_PATH)
	return attempts

static func _village_demote_clear() -> void:
	if not FileAccess.file_exists(_VILLAGE_DEMOTE_PATH):
		return
	var err := DirAccess.open("user://").remove("village_load_demote.cfg")

func _village_relaunch_argv() -> PackedStringArray:
	var args := PackedStringArray()
	args.append("--path")
	args.append(ProjectSettings.globalize_path("res://"))
	# get_cmdline_args() often omits --rendering-driver/--path; forward live driver so child matches parent.
	var driver := RenderingServer.get_current_rendering_driver_name()
	if not driver.is_empty():
		args.append("--rendering-driver")
		args.append(driver)
	var method := RenderingServer.get_current_rendering_method()
	if not method.is_empty():
		args.append("--rendering-method")
		args.append(method)
	# Re-pass -s/--script so probe closed-loops survive relaunch.
	var cmdline := OS.get_cmdline_args()
	var i := 0
	while i < cmdline.size():
		if cmdline[i] in ["-s", "--script"] and i + 1 < cmdline.size():
			args.append(cmdline[i])
			args.append(cmdline[i + 1])
			break
		i += 1
	args.append("--")
	for a in OS.get_cmdline_user_args():
		# One-shot inject flags must not survive into the demoted child.
		if a in ["--force-village-stuck", "--village-demote-inject"]:
			continue
		args.append(a)
	return args

## Write latch + self-relaunch. Returns true if this process is quitting (caller must not sync-join).
## dry_run=true: write latch / storm-cap only — tests must not spawn real processes by default.
func _try_demote_relaunch_on_stuck(dry_run: bool = false) -> bool:
	var attempts := _village_demote_write()
	if attempts > _VILLAGE_DEMOTE_MAX_ATTEMPTS:
		return false
	if dry_run or OS.get_cmdline_user_args().has("--village-demote-dry-run"):
		return false  # observe latch without quitting
	var argv := _village_relaunch_argv()
	var pid := OS.create_instance(argv)
	if pid <= 0:
		return false
	get_tree().quit()
	return true

func _village_scene_path() -> String:
	var catalog = load("res://levels/catalog.tres")
	var definition = catalog.find_level(&"village_greyford") if catalog else null
	if definition and definition.enabled and definition.kind == 0 and String(definition.scene_path) != "":
		return String(definition.scene_path)
	return VILLAGE_FALLBACK

func _prefetch_village_after_idle() -> void:
	if not is_inside_tree() or _quitting:
		return
	var gen := _village_prefetch_gen
	var tree := get_tree()
	# Idle frames after prologue overlay is visible — do not contend with first-page I/O.
	await tree.process_frame
	if gen != _village_prefetch_gen or not is_inside_tree():
		return
	await tree.process_frame
	if gen != _village_prefetch_gen or not is_inside_tree():
		return
	# Sync-path demotion: latch present → never load_threaded_request (abandon-impossible after wedge).
	if _village_demote_active():
		return
	var path := _village_scene_path()
	if not ResourceLoader.exists(path, "PackedScene"):
		return
	# A close request must drain the V2 worker while the renderer is still
	# processing frames. Only take over the default window-close behaviour.
	if tree.auto_accept_quit:
		tree.auto_accept_quit = false
		_owns_close = true
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_village_prefetch_path = path
		_claim_village_threaded(path, gen)
		if gen == _village_prefetch_gen and not _entering_village and _village_prefetch_packed != null:
			_prebuild_hd_scenery(gen)
		return
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_village_prefetch_path = path
	else:
		# Field is already compiled. Keep the scene and its V2 texture list
		# on one loader worker. Nested jobs can race the same imported texture
		# and leave unclaimed RefCounteds on repeated cancellation in 4.7.2.
		var err := ResourceLoader.load_threaded_request(path, "PackedScene", false)
		if err != OK:
			push_warning("village prefetch request failed: %s (%s)" % [path, error_string(err)])
			return
		_pending_load = path
		_village_prefetch_path = path
	# Scenery prebuild starts once the scene is claimed, so it never contends with the load.
	var progress: Array = []
	var waited0 := Time.get_ticks_msec()
	status = ResourceLoader.load_threaded_get_status(path, progress)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		# Godot #92844 class: loader thread may need RenderingServer flush.
		RenderingServer.force_sync()
		await get_tree().process_frame
		if gen != _village_prefetch_gen:
			return
		# Cap: do not spin forever if ResourceLoader wedges at progress~0.125.
		if Time.get_ticks_msec() - waited0 > _VILLAGE_THREADED_WAIT_MS * 4:
			return
		progress.clear()
		status = ResourceLoader.load_threaded_get_status(path, progress)
	if gen == _village_prefetch_gen and not _entering_village and status == ResourceLoader.THREAD_LOAD_LOADED:
		_claim_village_threaded(path, gen)
		if _village_prefetch_packed != null:
			_prebuild_hd_scenery(gen)

func _claim_village_threaded(path: String, gen: int) -> void:
	if gen != _village_prefetch_gen:
		return
	if _village_prefetch_packed != null:
		return
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
		return
	_village_prefetch_packed = ResourceLoader.load_threaded_get(path) as PackedScene
	_pending_load = ""

func _sync_load_village(path: String) -> PackedScene:
	return ResourceLoader.load(path, "PackedScene") as PackedScene

func _await_village_packed(path: String, under_cover: bool) -> PackedScene:
	# Prefer a PackedScene already claimed by prologue prefetch (delta ~0).
	if _village_prefetch_packed != null and _village_prefetch_path == path:
		return _village_prefetch_packed
	# Sync-path demotion: durable latch → ResourceLoader.load only (old path). Never threaded.
	if _village_demote_active():
		return _sync_load_village(path)
	# Injected wedge for closed-loop tests (no real ResourceLoader hang required).
	if OS.get_cmdline_user_args().has("--force-village-stuck"):
		if _try_demote_relaunch_on_stuck():
			return null
		return null
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(path, progress)
	var wait_ms := _VILLAGE_THREADED_WAIT_MS if under_cover else _VILLAGE_NO_COVER_WAIT_MS
	# No in-flight threaded task: blocking load is safe (pre-T-5 path). Do not start a new threaded request here —
	# a wedged THREAD_LOAD_IN_PROGRESS cannot be abandoned, and sync load then deadlocks (box evidence).
	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE or status == ResourceLoader.THREAD_LOAD_FAILED:
		return _sync_load_village(path)
	var t0 := Time.get_ticks_msec()
	var deadline := t0 + wait_ms
	var progress_at_start: float = float(progress[0]) if not progress.is_empty() else -1.0
	var last_progress := progress_at_start
	var last_progress_ms := t0
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if Time.get_ticks_msec() > deadline:
			break
		RenderingServer.force_sync()
		await get_tree().process_frame
		if _quitting:
			return null
		progress.clear()
		status = ResourceLoader.load_threaded_get_status(path, progress)
		var pnow: float = float(progress[0]) if not progress.is_empty() else last_progress
		if pnow != last_progress:
			last_progress = pnow
			last_progress_ms = Time.get_ticks_msec()
	var waited := Time.get_ticks_msec() - t0
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_claim_village_threaded(path, _village_prefetch_gen)
		return _village_prefetch_packed if _village_prefetch_packed != null else ResourceLoader.load_threaded_get(path) as PackedScene
	# Timed out or FAILED. Sync load while IN_PROGRESS joins the same task: if the task is wedged
	# (progress stuck ~0.125 for the whole wait), that join deadlocks. Only sync-fallback when safe.
	var stuck := status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and (Time.get_ticks_msec() - last_progress_ms) >= 2000
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and stuck:
		# Fail-fast skip-sync + durable demotion latch + self-relaunch (abandon-impossible).
		if _try_demote_relaunch_on_stuck():
			return null
		return null
	return _sync_load_village(path)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _owns_close:
		_quit_menu()

func _discard_scenery() -> void:
	var world: GDScript = load(HD_WORLD_PATH)
	if is_instance_valid(world.prebuilt_scenery):
		world.prebuilt_scenery.free()
	world.prebuilt_scenery = null

func _quit_menu() -> void:
	if _quitting:
		return
	_quitting = true
	var tree := get_tree()
	# stop() hands off the loop to the mixer. Track only its instance ID so
	# we cannot keep the playback alive ourselves while waiting for the fade.
	var playback := _stop_title_music()
	var audio_deadline := Time.get_ticks_msec() + 250
	_village_prefetch_gen += 1
	if _retire_build:
		_retire_build.post()
	# A cancelled book may still own a resource request. A synchronous
	# get on a running load can deadlock while it awaits the renderer.
	var deadline := Time.get_ticks_msec() + _VILLAGE_THREADED_WAIT_MS
	while not _pending_load.is_empty():
		var status := ResourceLoader.load_threaded_get_status(_pending_load)
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				ResourceLoader.load_threaded_get(_pending_load)
			break
		if Time.get_ticks_msec() >= deadline:
			break
		RenderingServer.force_sync()
		await tree.process_frame
	# _finish_hd_prebuild owns the join and frees this retired generation.
	while _hd_prebuild_busy:
		await tree.process_frame
	if _village_prefetch_packed:
		_discard_scenery()
	await tree.process_frame
	# No delay if the build already outlasted the audio. On a stalled
	# output device, closing the window must still complete.
	while is_instance_id_valid(playback) and Time.get_ticks_msec() < audio_deadline:
		await tree.process_frame
	tree.quit()

func _stop_title_music() -> int:
	if _title_fade and _title_fade.is_valid():
		_title_fade.kill()
	var playback := _music.get_stream_playback().get_instance_id() if _music.has_stream_playback() else 0
	_music.stop()
	return playback

func _exit_tree() -> void:
	if _owns_close:
		get_tree().auto_accept_quit = true
		_owns_close = false
	if not _hd_prebuild_busy:
		return
	_retire_build.post()
	_retire_build = null
	_free_after_task(_hd_prebuild_task, _hd_prebuild_scenery, _hd_prebuild_source)
	_hd_prebuild_source = null
	_hd_prebuild_task = -1
	_hd_prebuild_busy = false
	_hd_prebuild_scenery = null

func _prebuild_hd_scenery(gen: int) -> void:
	# Only this scene declares the V2 placement dependencies. A catalog
	# mistake must reach the book's normal error / retry path without ever
	# publishing a layout for the wrong scene.
	if _hd_prebuild_busy or _village_prefetch_path != VILLAGE_FALLBACK or not _village_prefetch_packed:
		return
	var world: GDScript = load(HD_WORLD_PATH)
	_hd_prebuild_source = _village_prefetch_packed
	_hd_prebuild_scenery = world.V2_SCENERY.new()
	_hd_prebuild_scenery.name = "GreyfordV2"
	_hd_prebuild_gen = gen
	_hd_prebuild_busy = true
	# Mode B: off-tree build on a worker — no main-thread hitch while the prologue plays.
	_retire_build = Semaphore.new()
	_hd_prebuild_task = WorkerThreadPool.add_task(_hd_prebuild_scenery.build.bind(_retire_build), true, "GreyfordV2 prebuild")
	await _finish_hd_prebuild()

## Idempotent. Never block on the worker: build() posts work the main thread must service, so
## a blocking join deadlocks. Poll frame by frame instead, then hand the scenery over or free it.
func _finish_hd_prebuild() -> void:
	var task := _hd_prebuild_task
	while task == _hd_prebuild_task and task != -1 and not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	if not _hd_prebuild_busy or task != _hd_prebuild_task:
		return
	if _hd_prebuild_task != -1:
		WorkerThreadPool.wait_for_task_completion(_hd_prebuild_task)
		_hd_prebuild_task = -1
	_retire_build = null
	_hd_prebuild_busy = false
	_hd_prebuild_source = null
	var world: GDScript = load(HD_WORLD_PATH)
	if _hd_prebuild_gen == _village_prefetch_gen:
		world.prebuilt_scenery = _hd_prebuild_scenery
	else:
		_hd_prebuild_scenery.free()
	_hd_prebuild_scenery = null

## Static so it outlives the menu, which is freed once the village takes over.
static func _free_after_task(task: int, node: Node, _source: PackedScene) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	node.free()

## Retiring a V2 worker can still touch the mesh server. Do not rebuild or
## destroy a menu stage in parallel. Yield to the task owner between checks.
func wait_for_scenery() -> bool:
	# A rapid skip can reach the cover while the worker is waiting on a
	# cold renderer. Keep polling with the chapter mark up, then use the
	# existing retry UI. Catalog loading keeps its original limit.
	var wait_ms := _VILLAGE_THREADED_WAIT_MS * (6 if _entering_village else 1)
	var deadline := Time.get_ticks_msec() + wait_ms
	while _hd_prebuild_busy:
		if Time.get_ticks_msec() > deadline:
			show_message("村庄景物仍在准备。请稍后重试。")
			return false
		await get_tree().process_frame
		if not is_inside_tree():
			return false
	return not _quitting

func _abort_village_entry(handoff: CanvasLayer) -> void:
	_entering_village = false
	if is_instance_valid(handoff):
		handoff.queue_free()
	if is_inside_tree() and not is_instance_valid(prologue):
		_fade_title(true)

func enter_village(profile_override := "", open_workshop := false) -> bool:
	if _entering_village or _quitting:
		return false
	var path := _village_scene_path()
	if not ResourceLoader.exists(path, "PackedScene"):
		show_message("村庄场景配置无效，请在关卡总表检查村庄场景。")
		return false
	_entering_village = true
	var tree := get_tree()
	# Cover first when leaving prologue, so threaded wait stays under black (not a frozen last page).
	var from_book: bool = is_instance_valid(prologue) and prologue.completion_requested
	# 一次性交接，继续游戏、返村、工房试玩和不带新手标记的旧档不重播。
	var play_opening := from_book and not open_workshop and pending_prologue != null \
			and bool(pending_prologue.get_value("entry", "guided_start", false))
	var handoff := BOOK_HANDOFF.cover(tree)
	_fade_title(false)
	if play_opening:
		# 淡入期间已经有实景演出的 Skip，黑幕只负责过渡，不能截走点击。
		handoff.get_node("Black").mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Keep the plain fade in place before a cold Continue or workshop load can block drawing.
	if _menu_loading and DisplayServer.get_name() != "headless":
		_menu_loading = false
		await RenderingServer.frame_post_draw
		await tree.process_frame
		if not is_inside_tree():
			return false
	_menu_loading = false
	# A cold load can block the main thread. Finish the short envelope under
	# the existing cover first, including a Skip during the book's first frame.
	if DisplayServer.get_name() != "headless":
		while _music.playing and _title_fade and _title_fade.is_running() and not _quitting:
			await tree.process_frame
			if not is_inside_tree():
				return false
		if _quitting:
			_abort_village_entry(handoff)
			return false
	# Main path: no blocking load(path). Wait for threaded prefetch / request.
	var packed: PackedScene = await _await_village_packed(path, from_book)
	# A very fast Skip or Cancel → Continue can arrive during the off-tree
	# build. It reads the same textures as a fresh build. Avoid concurrent
	# image readbacks or retiring the worker while the renderer is shutting
	# down. Let the owner poll and publish/free its result as frames advance.
	if _quitting or (packed != null and not await wait_for_scenery()):
		_abort_village_entry(handoff)
		return false
	if packed == null:
		_abort_village_entry(handoff)
		# Self-relaunch may already be quitting; avoid a misleading "load failed" flash.
		if get_tree() == null or not is_inside_tree():
			return false
		show_message("村庄资源加载失败。游戏将尝试安全重启；若仍失败请手动重开后选「继续游戏」。")
		return false
	var next = packed.instantiate()
	if next == null or not "save_path" in next:
		if next != null:
			next.free()
		_abort_village_entry(handoff)
		show_message("村庄资源加载失败。请重新打开游戏后选择「继续游戏」。")
		return false
	next.save_path = save_path if profile_override.is_empty() else profile_override
	if next is FIELD:
		next.enter_at_pharmacy = not open_workshop
		_fade_in_village(tree, next)
	RunConfig.reset()
	tree.root.remove_child(self)
	tree.root.add_child(next)
	tree.current_scene = next
	# Latch clear-on-success before menu queue_free (menu is freed once village takes over).
	if "startup_complete" in next and next.startup_complete:
		_village_demote_clear()
		if play_opening and next.level_id == &"village_greyford" and not next.town_done(&"V01"):
			GREYFORD_OPENING.new().begin(next)
	BOOK_HANDOFF.reveal(handoff, next)
	if open_workshop and next.startup_complete:
		next.open_town_workbench()
	queue_free()
	return true

func show_message(text: String) -> void:
	if is_instance_valid(prologue):
		prologue.show_error(text)
		return
	if not is_instance_valid(message):
		message = Label.new()
		add_child(message)
		message.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		message.mouse_filter = Control.MOUSE_FILTER_IGNORE
		message.add_theme_stylebox_override("normal", FOLIO.plate(Color("#24150ff3"), FOLIO.LINE, 16))
		message.add_theme_font_size_override("font_size", 16)
		message.add_theme_color_override("font_color", FOLIO.PAPER)
		message.offset_top = -35
		message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.text = text
	message.show()
