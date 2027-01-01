extends SceneTree
## Prove sync-path demotion: latch present ⇒ no load_threaded_request; enter clears latch.

const PATH := "res://scenes/levels/village_greyford.tscn"
const DEMOTE := "user://village_load_demote.cfg"

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait_until(pred: Callable, limit: int) -> bool:
	for i in limit:
		if pred.call():
			return true
		await process_frame
	return false

func _write_latch(attempts: int = 1) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("demote", "version", 1)
	cfg.set_value("demote", "attempts", attempts)
	cfg.save(DEMOTE)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("needs --migration-test")
		quit(2)
		return
	create_timer(120.0).timeout.connect(func(): push_error("timeout"); quit(1))
	_write_latch(1)
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(4)
	if not menu._village_demote_active():
		push_error("latch not active after seed")
		quit(1)
		return
	menu.get_node("Actions/Start").pressed.emit()
	var ok := await wait_until(func(): return is_instance_valid(menu.prologue), 120)
	if not ok:
		push_error("no prologue")
		quit(1)
		return
	await frames(90)
	if not menu._village_prefetch_path.is_empty():
		push_error("demote path still tracked prefetch path")
		quit(1)
		return
	menu.prologue.get_node("QuickSkip").pressed.emit()
	await frames(2)
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	var origin: int = menu.get_instance_id()
	ok = await wait_until(func(): return not is_instance_id_valid(origin) or (current_scene and current_scene.get_instance_id() != origin), 1200)
	if not ok:
		push_error("village never replaced menu")
		quit(1)
		return
	var village = current_scene
	ok = await wait_until(func(): return is_instance_valid(village) and village.startup_complete, 300)
	if not ok or not await preload("res://tests/support/release_fixture.gd").finish_opening(self, village):
		push_error("demote sync enter failed")
		quit(1)
		return
	if FileAccess.file_exists(DEMOTE):
		push_error("latch not cleared on success")
		quit(1)
		return
	print("demote_latch_smoke_ok")
	await preload("res://tests/support/release_fixture.gd").finish(self)
	quit(0)
