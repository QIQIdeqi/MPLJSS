extends SceneTree
## Run with -- --migration-test. A rendering run can also pass --capture --out=<directory>.
## Use viewport events and the shipped scene, including the canvas scaling and button guards.

const VIEW := preload("res://scenes/workbench_ui.tscn")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const MAIN := "fire_powder"
const AUX := "ember_core"
const CENTER := Vector2(720, 300)

# Observe the actual SFX bus player only after calling the production playback.
class ObservedWorkbench extends "res://scripts/alchemy/workbench_ui.gd":
	var played: Array[String] = []
	func _play(stream: AudioStream) -> void:
		super._play(stream)
		if audio.playing and audio.bus == &"SFX":
			played.append(audio.stream.resource_path.get_file())

var ui
var profile: ProfileStore
var skill := FORGE.match_materials(MAIN, AUX)
var checks := 0
var failures := 0
var output := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("FURNACE: " + label)
	return ok

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test"):
		push_error("Run with -- --migration-test")
		quit(2)
		return
	if args.has("--capture"):
		for arg in args:
			if arg.begins_with("--out="):
				output = arg.trim_prefix("--out=")
		if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
			push_error("Captures require a renderer and an absolute --out=<directory>")
			quit(2)
			return
	# Find a regular miss without duplicating the production RNG. The same seed then
	# guarantees a mixed five-brew batch for twins and protection, thanks to pity.
	var seed_value := -1
	for candidate in 32:
		var probe := _stocked(candidate)
		var attempt := FORGE.brew(probe, skill, 0, 1)
		if attempt.ok and not attempt.learned:
			seed_value = candidate
			break
	if _check(seed_value >= 0, "fixture finds a failed first attempt"):
		for bonus in [1, 2, 3, 0]:
			await _batch(seed_value, bonus)
			ui.free()
		await _potion_controls()
		ui.audio.stop()
		ui.free()
		await _shortage()
		ui.free()
		await _drag_and_retry()
		ui.free()
		await _selection_flights()
		ui.audio.stop()
		ui.free()
		# Fixed FPS advances timers faster than the dummy audio mixer.
		for _tick in 8:
			OS.delay_msec(20)
			await process_frame
	print("WORKSHOP_FURNACE_SMOKE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _stocked(seed_value: int) -> ProfileStore:
	var store := ProfileStore.new()
	store.setup(ConfigFile.new())
	store.workshop.seed = seed_value
	for id in MATERIALS.ids():
		store.material_inventory[id] = 20 + int(id.hash() % 55)
	store.material_inventory[MAIN] = 96
	store.material_inventory[AUX] = 9
	return store

func _open() -> void:
	# Swap the root script before instantiation. Replacing it on a live node
	# would orphan the controls allocated by its original initializer.
	var instrumented := PackedScene.new()
	var bundle: Dictionary = VIEW._bundled.duplicate(true)
	var variants: Array = bundle["variants"]
	var index := variants.find(preload("res://scripts/alchemy/workbench_ui.gd"))
	assert(index >= 0)
	variants[index] = ObservedWorkbench
	instrumented._bundled = bundle
	ui = instrumented.instantiate()
	root.add_child(ui)
	ui.setup(null, profile)
	ui.open()
	# Advance presentation time explicitly. Frame capture and machine speed must
	# not change the gesture targets or accidentally expire a double-click lock.
	ui.set_process(false)
	await process_frame
	await process_frame

func _shot(label: String) -> void:
	if output.is_empty():
		return
	ui.set_process(false)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image != null and image.save_png(output.path_join(label + ".png")) == OK, "capture " + label)

func _mouse(at: Vector2, held: bool, motion: bool, which := MOUSE_BUTTON_LEFT) -> void:
	var event: InputEventMouse
	if motion:
		event = InputEventMouseMotion.new()
	else:
		var button := InputEventMouseButton.new()
		button.button_index = which
		button.pressed = held
		event = button
	var mask := MOUSE_BUTTON_MASK_RIGHT if which == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT
	event.button_mask = mask if held else 0
	event.position = at
	event.global_position = at
	root.push_input(event, true)

func _click(control: Control, which := MOUSE_BUTTON_LEFT) -> void:
	var at: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	_mouse(at, false, true)
	_mouse(at, true, false, which)
	_mouse(at, false, false, which)

func _gesture(bonus: int) -> void:
	var points := PackedVector2Array()
	match bonus:
		1:
			for i in 15:
				var angle := PI * i / 13.0
				points.append(CENTER + Vector2(cos(angle) * 155, sin(angle) * 57))
		2:
			points.append(CENTER + Vector2(40, 0))
			points.append(CENTER + Vector2(110, 0))
			points.append(CENTER + Vector2(195, 0))
		3:
			# A quick swipe also needs to catch bubbles between motion events.
			points.append(Vector2(550, 307))
			points.append(Vector2(720, 278))
			points.append(Vector2(885, 313))
	var mapping: Transform2D = ui.get_node("%Pot").get_global_transform_with_canvas()
	_mouse(mapping * points[0], false, true)
	_mouse(mapping * points[0], true, false)
	for i in range(1, points.size()):
		_mouse(mapping * points[i], true, true)
	_mouse(mapping * points[-1], false, false)

func _pick() -> void:
	_click(ui.material_rows[MAIN].button)
	_click(ui.material_rows[AUX].button)
	_check(ui.selected_skill == skill, "clicking both materials resolves the intended skill")

func _batch(seed_value: int, bonus: int) -> void:
	profile = _stocked(seed_value)
	if bonus == 1:
		profile.record_crafted_skill(skill)
	await _open()
	var before := profile.snapshot()
	_pick()
	if bonus == 1:
		_click(ui.get_node("%Maximum"))
		_check(ui.batch_count == 9, "the scarcer ingredient limits the batch")
		_click(ui.get_node("%Minus"))
		_check(ui.batch_count == 8, "decrease")
		_click(ui.get_node("%Plus"))
		_check(ui.batch_count == 9, "increase")
		_click(ui.get_node("%Count"))
		await process_frame
		await process_frame
		var presets: HBoxContainer = ui._choices.get_child(0)
		_check(ui._choices.is_visible_in_tree() and presets.get_child(2).disabled, "ten-brew preset disabled at capacity nine")
		_click(presets.get_child(1))
		_check(not ui._choices.visible and ui.batch_count == 5, "five-brew preset applies and closes")
	var count := 5 if bonus else 1
	if bonus != 1:
		ui._set_batch(count)
	ui._process(0.6)
	if bonus == 1:
		await _shot("01-selection")
	_click(ui.get_node("%Brew"))
	if not _check(ui.stage == "pour" and ui.kind in [1, 2, 3], "batch starts with an anomaly"):
		return
	var skip := ui.get_node("%Skip") as Button
	_check(skip.get_script() == preload("res://scripts/ui/skip_button.gd") and skip.text == "Skip" and skip.tooltip_text.contains("演出"), "pour uses the shared skip button")
	_check(ui.played == ["pharmacy_furnace_open.wav"], "accepted batch physically starts the furnace SFX once")
	# Force coverage of each gesture after observing the actual draw.
	if bonus:
		ui.kind = bonus
		ui._process(0.32)
		if bonus == 1:
			await _shot("01b-pour")
		ui._process(0.68)
	else:
		ui._process(0.4)
		_click(ui.get_node("%Skip"))
		_click(ui.get_node("%Skip"))
	if not _check(ui.stage == "play" and profile.snapshot() == before, "pour skips cannot spend or bypass play"):
		return
	_check(skip.text == "Skip" and skip.tooltip_text.contains("加成"), "play explains that skipping forfeits the bonus")
	ui._process(0.5)
	if bonus:
		await _shot(["", "02-swirl", "03-twins", "04-protect"][bonus])
		_gesture(bonus)
	else:
		_click(ui.get_node("%Skip"))
	if not _check(ui.stage == "brew" and ui.receipt.get("ok", false), "gesture or skip enters chant, bonus %d" % bonus):
		return
	var expected_sounds := ["pharmacy_furnace_open.wav"]
	if ui.receipt.produced > 0:
		expected_sounds.append("pharmacy_bottle_shelved.wav")
	_check(ui.played == expected_sounds, "only an actual stock increase plays the bottle")
	var committed := profile.snapshot()
	var r: Dictionary = ui.receipt.duplicate(true)
	_check(r.buff == bonus and r.count == count and r.successes + r.failures == count, "one bonus per batch")
	_check(r.produced == profile.quality_skill_stock().get(skill, 0), "receipt matches stock")
	_check(profile.material_count(MAIN) == 96 - r.spent_main and profile.material_count(AUX) == 9 - r.spent_aux, "actual costs")
	_check(profile.has_crafted_skill(skill) == (bonus > 0), "discovery follows successful crafting")
	if bonus == 2:
		_check(r.successes > 0 and r.produced == 2 * r.successes and r.failures > 0, "twins double only successes")
	if bonus == 3:
		_check(r.failures > 0 and r.spent_main == r.successes, "misses protected")
	if bonus == 0:
		_check(r.failures == 1 and r.spent_main == 1 and r.spent_aux == 0, "skipped bonus has ordinary failure costs")
	ui._process(1.1)
	if bonus == 1:
		await _shot("05-chant")
	if bonus == 3:
		_click(ui.get_node("%Skip"))
	else:
		ui._process(1.4)
		_check(ui.stage == "result", "reveal follows the chant")
		ui._process(0.74)
		await _shot(["08-failure", "06-success", "07-double", ""][bonus])
		if bonus == 2:
			_click(ui.get_node("%Skip"))
	ui._process(2.0)
	if not _check(ui.stage == "receipt", "a single receipt remains for inspection"):
		return
	if bonus != 1:
		await _shot("09-receipt-" + str(bonus))
	_click(ui.get_node("%Return"))
	_click(ui.get_node("%Brew"))
	_check(ui.stage == "idle" and ui.selected_skill == skill, "return keeps the recipe and blocks an immediate rebrew")
	_check(ui.played == expected_sounds, "skip, failure reveal and repeated buttons do not duplicate SFX")
	_check(profile.snapshot() == committed, "skips, receipt and double clicks do not settle twice")
	if bonus == 2:
		await _codex()

func _codex() -> void:
	_check(not ui.get_node("%Codex").is_visible_in_tree(), "no codex shortcut on the wheel")
	ui._show_codex()
	var page = ui.skill_page
	var listed:Array=[]
	for index in page.list.item_count:
		listed.append(page.list.get_item_metadata(index))
	var catalog:Array=FORGE.SKILLS.ids()
	if not _check(page.is_visible_in_tree() and not catalog.is_empty() and listed.size()==catalog.size() and catalog.all(func(id):return id in listed), "open the full codex with each current skill exactly once"):
		return
	for index in page.list.item_count:
		if page.list.get_item_metadata(index) == skill:
			page.list.select(index)
			page.list.item_selected.emit(index)
			await process_frame
			await process_frame
			await _shot("11-codex")
			var before := profile.snapshot()
			_click(page.recipe_button)
			_check(not page.visible and ui.selected_skill == skill and profile.snapshot() == before, "codex refills without charge")
			_check_inflight(MAIN, AUX, "codex refill")
			return
	_check(false, "new discovery appears in the codex")

func _potion_controls() -> void:
	profile = _stocked(1729)
	profile.save.set_value("quality_skills","potions",{"shape":1,"mechanism":1,"trigger":1})
	profile.save.set_value("quality_skills", "pity", {skill: 3})
	await _open()
	_pick()
	for kind: String in FORGE.POTIONS:
		_click(ui.potion_buttons[kind])
		_check(ui.brew_potion == kind and ui.forecast.options == FORGE.candidates(skill,kind)
				and ui.forecast.max_batch == 1, "potion buttons show the matching three outcomes " + kind)
	ui._process(0.6)
	var before := profile.snapshot()
	_click(ui.slot_buttons[0])
	_check(ui.selected_materials == ["", AUX] and ui.brew_potion == "trigger"
			and ui.forecast.is_empty() and ui.get_node("%Brew").disabled, "withdraw landed ingredient without clearing modifier")
	_click(ui.material_rows[MAIN].button)
	_check(ui.forecast.ready and ui.selected_skill == skill and profile.snapshot() == before,
			"refilling a withdrawn slot restores the recipe at no cost")
	_click(ui.get_node("%Brew"))
	ui._process(1.0)
	_click(ui.get_node("%Skip"))
	ui._process(0.6)
	_click(ui.get_node("%Skip"))
	if not _check(ui.stage == "receipt" and ui.receipt.learned and ui.receipt.skill in FORGE.candidates(skill,"trigger"),
			"brewed item is one of the three final trigger outcomes"):
		return
	var discovered: String = ui.receipt.skill
	_click(ui.get_node("%Return"))
	ui._fill_known_recipe(discovered)
	_check(ui.selected_skill == skill and ui.brew_potion == "trigger" and not ui.forecast.ready
			and ui.potion_buttons.trigger.disabled, "refilling a discovered skill preserves the exhausted modifier")
	_click(ui.potion_buttons[""])
	_check(ui.forecast.ready and ui.forecast.options == [skill], "unmodified recipe remains available")

func _shortage() -> void:
	root.content_scale_size = Vector2i(960, 540)
	root.size = Vector2i(960, 540)
	profile = _stocked(1)
	profile.material_inventory[AUX] = 0
	await _open()
	var frame := root.get_visible_rect().grow(1.0)
	for path in ["%Brew", "%Tray0", "%Tray1", "%Codex", "%Count", "%Maximum"]:
		var control: Control = ui.get_node(path)
		var bounds := control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		_check(frame.encloses(bounds), path + " fits the small viewport")
	profile.record_crafted_skill(skill)
	var before := profile.snapshot()
	_check(not ui.material_rows[AUX].button.visible, "out-of-stock material hidden from bag")
	ui._fill_known_recipe(skill)
	_click(ui.get_node("%Brew"))
	_check(ui.get_node("%Brew").disabled and ui.stage == "idle" and profile.snapshot() == before, "no partial batch on shortage")
	await _shot("10-shortage-small")
	_click(ui.get_node("%Exit"))
	_check(ui.played.is_empty(), "opening and cancelling a short-stock recipe is silent")

func _drag_and_retry() -> void:
	profile = _stocked(4)
	await _open()
	var before := profile.snapshot()
	var transform: Transform2D = ui.pot.get_global_transform_with_canvas()
	for id in [MAIN,AUX]:
		var button: Button = ui.material_rows[id].button
		var from := transform * button.get_rect().get_center()
		var release := CENTER + (Vector2(-56,20) if id == MAIN else Vector2(75,-17))
		_mouse(from,false,true)
		_mouse(from,true,false)
		var last := from
		for i in range(1,7):
			var motion := InputEventMouseMotion.new()
			motion.position = from.lerp(transform * release, i / 6.0)
			motion.global_position = motion.position
			motion.relative = motion.position - last
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			last = motion.position
			root.push_input(motion,true)
		_check(root.gui_is_dragging(), "dragging material " + id)
		_mouse(transform * release,false,false)
		await process_frame
		_check(root.gui_is_drag_successful(), "drop onto the furnace " + id)
		var drop: Vector2 = ui.pot._flights.back().from if not ui.pot._flights.is_empty() else Vector2.INF
		_check(drop.distance_to(release) < 2.0, "drag continues from the release point " + id)
	if not _check(ui.selected_skill == skill and profile.snapshot() == before, "both materials drop into the scaled pot before any debit"):
		return
	_click(ui.get_node("%Count"))
	await process_frame
	_mouse(transform * CENTER,true,false)
	_mouse(transform * CENTER,false,false)
	_check(not ui._choices.visible and ui.stage == "idle", "dismiss quantity menu without brewing")
	_click(ui.get_node("%Brew"))
	ui._process(1.25)
	var kind: int = ui.kind
	profile.material_inventory[AUX] = 0
	var changed := profile.snapshot()
	ui._skip()
	_check(ui.stage == "idle" and profile.snapshot() == changed and ui.get_node("%Brew").disabled, "stale batch cannot spend or award anything")
	_check(ui.played == ["pharmacy_furnace_open.wav"], "stock changed before settlement: no bottle")
	profile.material_inventory[AUX] = 9
	ui.build_ui()
	ui._process(0.5)
	_click(ui.get_node("%Brew"))
	ui._process(1.25)
	if not _check(ui.kind == kind and ui.stage == "play", "retry retains the same anomaly"):
		return
	_gesture(kind)
	_check(ui.stage == "brew" and ui.receipt.get("ok",false), "scaled gesture finishes the retried batch")

func _check_inflight(first: String, second: String, step: String) -> void:
	# Inspect synchronously. The two pot icons must agree with the trays before
	# either ingredient lands, even if both slots refer to the same ingredient.
	var filled := 2 - [first, second].count("")
	_check(ui.selected_materials[0] == first and ui.selected_materials[1] == second
			and ui.get_node("%Costs").text == "投料  %d / 2" % filled, step + " updates both slots and counter")
	var flights := {}
	for item in ui.pot._flights:
		flights[item.get("slot", -1)] = item.get("id", "")
		var target: Vector2 = item.get("target", Vector2.INF)
		_check(ui.slot_buttons[item.slot].get_rect().has_point(target),
				step + " lands inside the proper socket")
	_check(ui.pot._flights.size() == filled and flights.size() == filled
			and flights.get(0, "") == first and flights.get(1, "") == second, step + " has one flight per filled slot")

func _selection_flights() -> void:
	profile = _stocked(9)
	await _open()
	var before := profile.snapshot()
	_check_inflight("", "", "empty furnace")
	_click(ui.slot_buttons[1])
	_check(ui.selected_tray == 1, "empty tray still selects a destination")
	_click(ui.slot_buttons[1])
	_check(ui.selected_tray == -1, "second click releases an empty destination")
	_click(ui.material_rows[MAIN].button)
	_check_inflight(MAIN, "", "first pick")
	_click(ui.material_rows.dew.button)
	_check_inflight(MAIN, "dew", "second pick")
	_click(ui.get_node("%Tray1"))
	_check_inflight(MAIN, "", "left-click cancels only the second flight")
	_check(ui.selected_tray == -1 and ui.selected_skill.is_empty() and ui.get_node("%Brew").disabled,
			"withdraw clears tray focus and invalidates the recipe")
	_click(ui.material_rows[AUX].button)
	_check_inflight(MAIN, AUX, "replace second ingredient")
	_click(ui.get_node("%Tray0"), MOUSE_BUTTON_RIGHT)
	_check_inflight("", AUX, "withdraw first ingredient")
	_click(ui.get_node("%Clear"))
	_check_inflight("", "", "clear")
	_click(ui.material_rows[MAIN].button)
	_click(ui.material_rows[MAIN].button)
	_check_inflight(MAIN, MAIN, "duplicate ingredients")
	_check(ui.get_node("%Brew").disabled, "two filled slots do not make an invalid pair brewable")
	_click(ui.get_node("%Tray1"))
	_check_inflight(MAIN, "", "withdraw just one duplicate")
	_click(ui.material_rows[AUX].button)
	_check_inflight(MAIN, AUX, "refill freed slot")
	var original: Array = ui.pot._flights.duplicate(true)
	ui._process(0.1)
	_click(ui.get_node("%Brew"))
	ui._process(0.32)
	await process_frame
	_check(ui.stage == "pour" and profile.snapshot() == before, "selection and furnace zoom do not charge inventory")
	_check(ui.pot._flights.is_empty() or ui.pot._flights == original, "opening the furnace does not restart ingredient flights")
	ui._process(0.7)
	_check(ui.stage == "play" and ui.pot._flights.is_empty(), "no lingering ingredient effects during the anomaly")
