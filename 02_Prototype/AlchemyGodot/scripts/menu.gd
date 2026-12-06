extends Control

const VILLAGE_FALLBACK := "res://scenes/levels/village_greyford.tscn"
const BOOK_HANDOFF := preload("res://scripts/story_workbench/book_handoff.gd")
const BOOK_PRESENTATION := preload("res://scripts/story_workbench/book_presentation.gd")
const STORY_ACTIONS := preload("res://scripts/story_workbench/action_executor.gd")
const STORY_PROFILE_ACTIONS := preload("res://scripts/story_workbench/profile_actions.gd")
const STORY_PLAN := preload("res://scripts/story_workbench/plan.gd")
const STORY_QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const TRIAL_SUFFIX := ".workshop-demo.cfg"
const TALENTS := preload("res://scripts/talents/talent_service.gd")
@export var save_path := "user://progress.cfg"
@export_file("*.tres") var story_plan_path := "res://stories/town_quest_plan.tres"
var message: Label
var prologue: Control
var pending_prologue: ConfigFile
var pending_story_progress: RefCounted

func _ready() -> void:
	if save_path.ends_with(TRIAL_SUFFIX):
		save_path = save_path.trim_suffix(TRIAL_SUFFIX) + ".cfg"
	$Actions/Start.pressed.connect(start_new)
	$Actions/Continue.pressed.connect(continue_game)
	$Actions/Workshop.pressed.connect(open_workshop_trial)
	$Actions/SkillTest.pressed.connect(open_skill_test)
	$Actions/Quit.pressed.connect(get_tree().quit)
	refresh_continue()
	$Actions/Start.grab_focus()
	var music := AudioStreamPlayer.new()
	add_child(music)
	music.stream = preload("res://audio/Music_Menu.wav")
	var loop := music.stream.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	music.stream = loop
	music.volume_db = -14
	music.play()
	if OS.get_cmdline_user_args().has("--workshop-demo") and not get_tree().has_meta("workshop_demo_started"):
		get_tree().set_meta("workshop_demo_started", true)
		open_workshop_trial.call_deferred()

func open_skill_test() -> void:
	var scene := load("res://scenes/skill_test_stage.tscn") as PackedScene
	if scene == null:
		show_message("技能测试场加载失败。")
		return
	var stage := scene.instantiate()
	if stage.get_script() == null:
		stage.free()
		show_message("技能测试场加载失败。")
		return
	stage.save_path = save_path
	if get_tree().change_scene_to_node(stage) != OK:
		stage.free()
		show_message("技能测试场加载失败。")

func start_new() -> void:
	if is_instance_valid(prologue):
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
	var progress := STORY_QUEST.new()
	progress.setup(plan, data)
	progress.reset_progress()
	if ProfileStore.write_save(data, path) != OK:
		show_message("新剧情存档保存失败，未开始序章，请检查存储空间后重试。")
		return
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
	if is_instance_valid(prologue):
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
	$Actions.hide()
	if is_instance_valid(message):
		message.hide()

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
	if not is_instance_valid(prologue):
		return
	remove_child(prologue)
	prologue.queue_free()
	prologue = null
	$Actions.show()
	refresh_continue()
	$Actions/Continue.grab_focus()
	show_message("序章尚未看完，点击“继续游戏”可重新观看。")

func open_workshop_trial() -> void:
	var path := save_path.get_basename() + TRIAL_SUFFIX
	var data := ConfigFile.new()
	var err := ProfileStore.load_save(data, path)
	if err == ERR_FILE_NOT_FOUND:
		var supplies := {"fire_powder": 16, "dew": 12, "earth_core": 12, "wind_crystal": 12,
			"magic_shard": 8, "poison_sac": 6, "ember_core": 4, "slag": 6}
		for id in supplies:
			data.set_value("material_inventory", id, supplies[id])
		var ranks := {}
		for node in TALENTS.WORKSHOP_ROUTE:
			ranks[String(node.id)] = node.prices.size()
			if node.id == &"workshop_input_capacity":
				break
		data.set_value("talents", "ranks", ranks)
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
	enter_village(path, true)

func enter_village(profile_override := "", open_workshop := false) -> bool:
	var catalog = load("res://levels/catalog.tres")
	var definition = catalog.find_level(&"village_greyford") if catalog else null
	var path: String = definition.scene_path if definition and definition.enabled and definition.kind == 0 else VILLAGE_FALLBACK
	if not ResourceLoader.exists(path, "PackedScene"):
		show_message("村庄场景配置无效，请在关卡总表检查村庄场景。")
		return false
	var packed := load(path) as PackedScene
	var next = packed.instantiate() if packed else null
	if next == null or not "save_path" in next:
		if next != null:
			next.free()
		show_message("村庄资源加载失败。请重新打开游戏后选择「继续游戏」。")
		return false
	next.save_path = save_path if profile_override.is_empty() else profile_override
	var tree := get_tree()
	var handoff := BOOK_HANDOFF.cover(tree) if is_instance_valid(prologue) and prologue.completion_requested else null
	RunConfig.reset()
	tree.root.remove_child(self)
	tree.root.add_child(next)
	tree.current_scene = next
	BOOK_HANDOFF.reveal(handoff, next)
	if open_workshop and next.startup_complete:
		next.workbench_ui.open()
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
		message.offset_top = -30
		message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		message.add_theme_color_override("font_color", Color("ffb49d"))
	message.text = text
	message.show()
