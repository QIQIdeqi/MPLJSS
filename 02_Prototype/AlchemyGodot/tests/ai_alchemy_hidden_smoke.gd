extends SceneTree
## Run with -- --migration-test --ai-alchemy. No model or network is needed.
const ACCESS := preload("res://scripts/ai_alchemy/access.gd")
const ROUTE := preload("res://scripts/ai_alchemy/combat/route.gd")
const MENU := "res://scenes/menu.tscn"
var failures := 0
var checks := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--migration-test" not in args or "--ai-alchemy" not in args:
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func check_menu() -> void:
	var menu := current_scene
	check(menu != null and menu.scene_file_path == MENU, "return to the original campaign")
	if menu == null or menu.scene_file_path != MENU:
		return
	check(not menu.has_node("AlchemyModes") and not menu.has_node("Spellbook"), "no mode selector or book")
	check(root.gui_get_focus_owner() == menu.get_node("Actions/Start"), "keyboard focus on Start")
	for id in ["SkillTest", "Workshop"]:
		check(not menu.has_node("Actions/" + id), "No standalone test: " + id)
	for id in ["Start", "Continue", "Settings", "Quit"]:
		check(menu.get_node("Actions/" + id).is_visible_in_tree(), "ordinary action " + id)

func run() -> void:
	check(not ACCESS.allowed(self), "default player build")
	var menu := (load(MENU) as PackedScene).instantiate()
	menu.set_meta("ai_return", {"page":1})
	root.add_child(menu)
	current_scene = menu
	for i in 4:
		await process_frame
	check_menu()
	check(not ROUTE.start(self, [], {}, false), "no AI expedition")
	check(not ROUTE.start(self, [], {}, true), "no AI combat trial")
	for scene in ["book", "trial", "wilds"]:
		check(change_scene_to_file("res://scenes/ai_alchemy/" + scene + ".tscn") == OK, "load preserved " + scene)
		for i in 8:
			await process_frame
		check_menu()
	unload_current_scene()
	for i in 4:
		await process_frame
	print("AI_HIDDEN checks=", checks, " failures=", failures)
	quit(int(failures > 0))
