extends SceneTree
## The live menu and village use in-memory profiles under --migration-test.
## The separate workshop demo button intentionally uses a disk-backed profile.
const COTTAGE := preload("res://scripts/cottage_interior.gd")
const SALT := "sk_thunder_salt"
const VILLAGE := "res://scenes/levels/village_greyford.tscn"

func _initialize() -> void:
	_run.call_deferred()

func _require(value: bool, message: String) -> bool:
	if not value:
		push_error("WORKSHOP_MENU_FURNACE: " + message)
		quit(1)
	return value

func _tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test") or args.has("--workshop-demo"):
		push_error("Use -- --migration-test without --workshop-demo")
		quit(2)
		return
	if not _require(change_scene_to_file("res://scenes/menu.tscn") == OK, "load main menu"):
		return
	await scene_changed
	var menu = current_scene
	if not _require(menu.profile_path().is_empty(), "menu save path is isolated"):
		return
	menu.get_node("Actions/Start").pressed.emit()
	if not _require(is_instance_valid(menu.prologue), "new game opens the prologue"):
		return
	menu.prologue.finish_prologue()
	# Cold import and first GPU frame may stall wall-clock time. Keep the game's
	# own prefetch timeout intact, then wait for the actual handoff to finish.
	var deadline := Time.get_ticks_msec() + 180_000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == VILLAGE and current_scene.startup_complete and not root.has_node("StoryBookHandoff"):
			break
		await process_frame
	var village = current_scene
	if not _require(is_instance_valid(village) and village.scene_file_path == VILLAGE
			and village.startup_complete and not root.has_node("StoryBookHandoff"), "prologue enters Greyford"):
		return
	var store: ProfileStore = village.profile_store
	if not _require(store.save_path.is_empty(), "village save path is isolated"):
		return
	var ui = village.workbench_ui
	var before := store.snapshot()
	_tap(KEY_Q)
	if not _require(ui.visible and ui.stage == "idle" and village.player.locked
			and not village.get_node("Interface").visible, "Q opens the furnace without village HUD bleed-through"):
		return
	var shade := ui.get_node("Shade") as ColorRect
	if not _require(shade != null and shade.material == preload("res://ui/workshop_veil.tres")
			and shade.material.get_shader_parameter("seals") is Texture2D
			and is_equal_approx(shade.self_modulate.a * shade.color.a, 0.87),
			"workshop keeps the live village visible under the animated seals"):
		return
	_tap(KEY_ESCAPE)
	village.update_town(0.3)
	if not _require(not ui.visible and village.get_node("Interface").visible and not village.player.locked
			and store.snapshot() == before, "Esc restores village HUD and leaves the inventory untouched"):
		return
	# Supply four attempts via the normal settlement API. Pity guarantees a real
	# discovery without forcing any story, tutorial, RNG or bonus flags.
	if not _require(store.commit_run_materials("furnace_fixture", {"fire_powder":4, "dew":4}), "stock test materials"):
		return
	var story: Dictionary = store.save.get_value("story_workbench", "progress", {}).duplicate(true)
	village.player.position = COTTAGE.DOOR - Vector2(0, 35)
	village.update_town(0.3)
	village.player.position = COTTAGE.WORKBENCH
	village.update_town(0.2)
	if not _require(village.town_candidate == &"V04", "physical workbench is reachable"):
		return
	_tap(KEY_F)
	if not _require(ui.visible and ui.stage == "idle" and village.active_dialogue == null, "F opens the same furnace before V04"):
		return
	ui.material_rows.fire_powder.button.pressed.emit()
	ui.material_rows.dew.button.pressed.emit()
	ui.get_node("%Maximum").pressed.emit()
	if not _require(ui.batch_count == 4 and ui.selected_skill == SALT and not ui.get_node("%Brew").disabled, "four ordinary attempts"):
		return
	_tap(KEY_ENTER)
	ui._process(1.0)
	if not _require(ui.stage == "play" and store.material_count("fire_powder") == 4, "reveal an anomaly without spending"):
		return
	_tap(KEY_SPACE)
	if not _require(ui.stage == "brew" and ui.receipt.get("buff") == 0, "skip bonus, start chant"):
		return
	ui._process(2.5)
	ui._process(2.0)
	var made := int(store.quality_skill_stock().get(SALT, 0))
	if not _require(ui.stage == "receipt" and made > 0 and ui.receipt.produced == made and store.has_crafted_skill(SALT)
			and store.material_count("fire_powder") == 0 and store.material_count("dew") == 4 - made, "receipt, inventory and codex agree"):
		return
	var committed := store.snapshot()
	_tap(KEY_ENTER)
	_tap(KEY_ESCAPE)
	village.update_town(0.3)
	if not _require(not ui.visible and not village.player.locked and store.snapshot() == committed
			and store.save.get_value("story_workbench", "progress", {}) == story, "leave without recharging or advancing a quest"):
		return
	print("WORKSHOP_MENU_FURNACE_PASS menu prologue village Q Esc F batch=4 made=", made)
	quit(0)
