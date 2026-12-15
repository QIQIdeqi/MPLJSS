extends SceneTree
## Inject stuck → write latch in dry_run (never true relaunch). Default is dry.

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

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("needs --migration-test")
		quit(2)
		return
	if FileAccess.file_exists(DEMOTE):
		DirAccess.open("user://").remove("village_load_demote.cfg")
	create_timer(90.0).timeout.connect(func(): push_error("timeout"); quit(1))
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(4)
	# dry_run=true: tests must not spawn real processes by default.
	var relaunching: bool = menu._try_demote_relaunch_on_stuck(true)
	if relaunching:
		push_error("dry-run must not quit/relaunch")
		quit(1)
		return
	if menu._village_demote_attempts() != 1:
		push_error("expected attempts=1")
		quit(1)
		return
	# Storm cap: second write without clear → attempts=2 → no relaunch
	relaunching = menu._try_demote_relaunch_on_stuck(true)
	if relaunching or menu._village_demote_attempts() != 2:
		push_error("storm cap failed")
		quit(1)
		return
	# cancel_prologue must not clear latch
	menu.get_node("Actions/Start").pressed.emit()
	var ok := await wait_until(func(): return is_instance_valid(menu.prologue), 120)
	if ok:
		menu.cancel_prologue()
		await frames(4)
	if menu._village_demote_attempts() != 2:
		push_error("cancel cleared latch")
		quit(1)
		return
	print("demote_inject_dry_ok")
	menu._village_demote_clear()
	await preload("res://tests/support/release_fixture.gd").finish(self)
	quit(0)
