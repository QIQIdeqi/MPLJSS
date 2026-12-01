extends SceneTree
## Exercise the real workbench scene and viewport GUI with an in-memory profile.
const VIEW := preload("res://scenes/workbench_ui.tscn")
const TALENTS := preload("res://scripts/talents/talent_service.gd")

var ui
var profile := ProfileStore.new()
var service := AlchemyService.new()
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event,true)

func tap(code: Key) -> void:
	key(code,true)
	key(code,false)

func mouse(button: MouseButton, down: bool, pos: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.global_position = pos
	event.button_index = button
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
	event.pressed = down
	root.push_input(event,true)

func hover(pos: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	root.push_input(event,true)

func focus_with_tab(target: Control) -> bool:
	for step in range(48):
		if target.has_focus():
			return true
		tap(KEY_TAB)
	return false

func run() -> void:
	var fixture := ConfigFile.new()
	fixture.set_value("material_inventory","fire_powder",8)
	fixture.set_value("material_inventory","earth_core",5)
	fixture.set_value("material_inventory","dew",3)
	var ranks := {}
	for node in TALENTS.WORKSHOP_ROUTE:
		ranks[str(node.id)] = node.prices.size()
	fixture.set_value("talents","ranks",ranks)
	profile.setup(fixture)
	service.setup(profile)
	# Seed one known recipe and its clip so the wall can be operated by keyboard.
	service.commit_brew(["fire_powder","dew"],"battle",0,"",profile.workshop.next_sequence,{"success_roll":0.0})
	service.commit_brew(["fire_powder","earth_core"],"blueprint",0,"",profile.workshop.next_sequence)
	ui = VIEW.instantiate()
	root.add_child(ui)
	ui.setup(null,service,profile)
	ui.open()
	await process_frame
	await process_frame
	check_bounds("opening")
	check(ui.visible and ui.material_rows.fire_powder.button.has_focus(),"Opening lands on a stocked ingredient")
	tap(KEY_SPACE)
	tap(KEY_SPACE)
	check(ui.selected_materials == ["fire_powder","fire_powder"],"Two key activations put two copies on the trays")
	check(ui.material_rows.fire_powder.chosen.text == "2","Row distinguishes preselected quantity")
	check(focus_with_tab(ui.slot_buttons[1]),"Tab can reach the second tray")
	tap(KEY_DELETE)
	check(ui.selected_materials == ["fire_powder",""],"Delete removes only the focused tray")
	var payload := {"workbench_material":"earth_core"}
	check(ui.slot_buttons[1]._can_drop_data(Vector2.ZERO,payload),"Trays accept ingredient drags")
	ui.slot_buttons[1]._drop_data(Vector2.ZERO,payload)
	check(ui.selected_materials == ["fire_powder","earth_core"],"Dropping on a tray uses that exact location")
	# Replace the full tray through a drop, then clear it through its actual right-click handler.
	ui.slot_buttons[1]._drop_data(Vector2.ZERO,{"workbench_material":"dew"})
	var tray_center: Vector2 = ui.slot_buttons[1].get_global_rect().get_center()
	hover(tray_center)
	mouse(MOUSE_BUTTON_RIGHT,true,tray_center)
	mouse(MOUSE_BUTTON_RIGHT,false,tray_center)
	check(ui.selected_materials == ["fire_powder",""],"Right-click removes a dropped ingredient")
	ui.slot_buttons[1]._drop_data(Vector2.ZERO,{"workbench_material":"dew"})
	var bellows: Button = ui.get_node("%Bellows")
	await process_frame
	await process_frame
	var center := bellows.get_global_rect().get_center()
	var before := profile.snapshot()
	hover(center)
	mouse(MOUSE_BUTTON_LEFT,true,center)
	check(ui.cycle == "hold","Mouse-down begins a reversible bellows hold (hover=%s, pos=%s, disabled=%s, cycle=%s)" % [root.gui_get_hovered_control(),center,bellows.disabled,ui.cycle])
	root.focus_exited.emit()
	mouse(MOUSE_BUTTON_LEFT,false,center)
	check(ui.cycle == "idle" and ui.visible and profile.snapshot() == before,"Window focus loss cancels the mouse hold without spending")
	check(focus_with_tab(bellows),"Tab reaches the bellows")
	key(KEY_SPACE,true)
	check(ui.cycle == "hold","Space begins a hold on the focused bellows")
	tap(KEY_ESCAPE)
	key(KEY_SPACE,false)
	check(ui.visible and ui.cycle == "idle" and profile.snapshot() == before,"Escape cancels the key hold and keeps both ingredients")
	# The earth+spirit pair still offers an unopened permanent project.
	profile.material_inventory.magic_shard = 2
	ui.slot_buttons[0]._drop_data(Vector2.ZERO,{"workbench_material":"earth_core"})
	ui.slot_buttons[1]._drop_data(Vector2.ZERO,{"workbench_material":"magic_shard"})
	tap(KEY_B)
	check(ui.purpose == "blueprint" and ui.get_node("%Forecast").text.contains("腐蚀工艺"),"B flips the same pair to its project")
	tap(KEY_B)
	check(ui.purpose == "battle" and ui.selected_materials == ["earth_core","magic_shard"],"B flips back without replacing the draft")
	check(focus_with_tab(ui.get_node("%WallTab")),"Keyboard can reach the wall")
	tap(KEY_SPACE)
	check(ui.get_node("%Wall").visible and ui.wall_items.has("recipe_burst"),"Wall shows the discovered recipe inline")
	check(focus_with_tab(ui.pin),"Keyboard can pin an entry without a mouse")
	tap(KEY_SPACE)
	tap(KEY_F)
	check(ui.selected_materials.has("fire_powder") and ui.selected_materials.has("dew") and ui.get_node("%Bag").visible,"Pinned recipe refills the trays and returns to the bag")
	check(focus_with_tab(ui.get_node("%LowFlash")),"Low-flash toggle is focusable (current=%s)" % root.gui_get_focus_owner())
	tap(KEY_SPACE)
	check(ui.get_node("%Pot").reduced and ui.get_node("%Forecast").text.contains("平稳"),"Low-flash mode keeps textual risk information")
	# A fresh mouse hold after refocus still captures a release outside the button.
	await process_frame
	var serial := int(profile.workshop.next_sequence)
	center = bellows.get_global_rect().get_center()
	hover(center)
	mouse(MOUSE_BUTTON_LEFT,true,center)
	check(ui.cycle == "hold","Mouse can begin a fresh hold after the cancelled one")
	var outside := center - Vector2(260,0)
	hover(outside)
	mouse(MOUSE_BUTTON_LEFT,false,outside)
	check(ui.cycle == "lock" and profile.workshop.next_sequence == serial + 1,"Releasing off the button locks the reentered hold exactly once")
	tap(KEY_ESCAPE)
	check(ui.cycle == "idle" and ui.visible,"Escape after the lock skips the animation without closing the workshop")
	for viewport_size in [Vector2i(960,540),Vector2i(1280,720),Vector2i(1600,1000)]:
		root.size = viewport_size
		await process_frame
		await process_frame
		check_bounds(str(viewport_size))
	ui.free()
	await create_timer(0.25, true, false, true).timeout
	print("WORKSHOP_UI_SMOKE checks=%d failures=%d" % [checks,failures])
	quit(0 if failures == 0 else 1)

func check_bounds(stage: String) -> void:
	var frame := Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(1)
	for path in ["%Header","%Bellows","%BagTab","%Gestures","%Feedback"]:
		var node: Control = ui.get_node(path)
		var bounds := Rect2(node.get_global_transform_with_canvas() * Vector2.ZERO,node.get_global_transform_with_canvas().get_scale() * node.size)
		check(frame.encloses(bounds),"%s fits %s (bounds %s in %s)" % [path,stage,bounds,frame])
