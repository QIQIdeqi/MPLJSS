extends SceneTree
## Controlled real scene, not a player progression test.
## godot --path . --script res://tests/buff_hover_smoke.gd -- --migration-test
## Run with a fresh isolated XDG_DATA_HOME/XDG_CONFIG_HOME and visible display.
## Headless explicitly skips: only the actual graphical pointer path qualifies.
const ROOM := "res://scenes/levels/greyford_01_boss.tscn"
var field
var hud
var statuses
var pop: PanelContainer
var copy
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(note)

func mount() -> void:
	field = (load(ROOM) as PackedScene).instantiate()
	field.field_seed = 77
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.activate_stage()
	if field.manor_intro:
		field.manor_intro.skip()
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.update_camera(0.0)
	for _i in 7:
		await process_frame
	hud = field.get_node("Interface/CombatHUD")
	check(hud.is_visible_in_tree(),"playable boss HUD is visible after the entrance")
	hud.set_process(false)
	statuses = hud.statuses
	pop = statuses.get_node("BuffHover")
	copy = pop.get_node("Copy")
	hud._process(0.0)
	await process_frame

func frame() -> void:
	hud._process(0.0)
	await process_frame

func move_to(local: Vector2) -> void:
	var screen: Vector2 = statuses.get_global_transform_with_canvas() * local
	root.warp_mouse(screen)
	var motion := InputEventMouseMotion.new()
	motion.position = screen
	motion.global_position = screen
	root.push_input(motion,true)
	await frame()

func items(kind: String, small: bool) -> Array:
	return statuses._badges.filter(func(b): return b.small == small and b.item.kind == kind)

func hover_badge(b: Dictionary, note: String) -> void:
	await move_to(b.center)
	check(pop.visible and not copy.text.is_empty(),note + ": actual hover is shown")
	check(copy.source == String(b.item.tip),note + ": copy uses actual effect semantics")
	check(Rect2(Vector2.ZERO,statuses.size).encloses(pop.get_rect()),note + ": tooltip stays within the visible HUD")

func ignore_tree(node: Node) -> bool:
	if node is Control and node.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	for child in node.get_children():
		if not ignore_tree(child):
			return false
	return true

func lifecycle(b: Dictionary) -> void:
	await hover_badge(b,"before window-exit notification")
	statuses.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	check(not pop.visible and copy.text.is_empty(),"controlled window-exit notification clears visible copy")
	statuses.notification(Node.NOTIFICATION_WM_MOUSE_ENTER)
	await move_to(b.center)
	check(pop.visible,"hover works after pointer re-enters")
	statuses.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(not pop.visible and copy.text.is_empty(),"controlled focus-out notification clears visible copy")
	await move_to(b.center)
	check(pop.visible,"hover returns after a new pointer movement")
	root.focus_exited.emit()
	check(not pop.visible and copy.text.is_empty(),"window focus-exited signal also clears hover")
	# The controlled notification is not an actual OS focus-change test.
	await move_to(Vector2(3,3))

func transparent_input() -> void:
	# A normal GUI sibling behind the full-screen status view must receive a
	# real mouse press at an empty status pixel. No pressed.emit fallback.
	var probe := Button.new()
	probe.text = "QA input probe"
	probe.position = Vector2(72,450)
	probe.size = Vector2(120,34)
	hud.add_child(probe)
	hud.move_child(probe,statuses.get_index())
	var received := [false]
	probe.pressed.connect(func(): received[0] = true)
	await process_frame
	var point: Vector2 = probe.get_global_transform_with_canvas() * (probe.size*0.5)
	var local: Vector2 = statuses.get_global_transform_with_canvas().affine_inverse() * point
	await move_to(local)
	check(root.gui_get_hovered_control() == probe,"transparent full-screen layer allows the real GUI hit")
	for down: bool in [true,false]:
		var button := InputEventMouseButton.new()
		button.position = point
		button.global_position = point
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		root.push_input(button,true)
		await process_frame
	check(received[0],"transparent hover layer passes an actual mouse press to the underlying control")
	probe.queue_free()
	await process_frame

func unmount() -> void:
	var old: WeakRef = weakref(statuses)
	field.queue_free()
	await process_frame
	await process_frame
	check(old.get_ref() == null,"scene teardown frees the hover owner, not just its text")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		print("BUFF_HOVER SKIP: actual graphical pointer unavailable")
		quit(77)
		return
	root.size = Vector2i(1280,720)
	await mount()
	check(is_instance_valid(pop) and ignore_tree(pop) and statuses.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"one tooltip and the full status layer never capture input")
	# Use the real battle's authoritative state, not a fabricated badge dict.
	var build = field.quality_battle
	build.assay_ward = 11.0
	build.film_charges = 3
	build.window_left = 4.0
	field.boss.entry.freeze_left = 2.0
	field.boss.entry.freeze_total = 4.0
	await frame()
	var films := items("film",false)
	check(films.size() == 2,"real hero ward and charges have the same glyph but two effects")
	if films.size() == 2:
		check(films[0].item.id == "assay_ward" and films[1].item.id == "film_charges" and films[0].item.tip != films[1].item.tip,
			"same glyph carries two distinct authoritative semantics")
		check(films.all(func(b): return b.item.total == 0.0 and b.item.left == 0.0),"count-only states have no countdown")
		await hover_badge(films[0],"hero ward")
		var ward: String = copy.source
		await hover_badge(films[1],"hero film charges")
		check(copy.source != ward,"hover switches between distinct same-glyph effects")
		# Test the actual icon edge just outside/inside (not its center only).
		var edge: Rect2 = films[0].rect
		await move_to(Vector2(edge.position.x + 1,edge.get_center().y))
		check(pop.visible and copy.source == String(films[0].item.tip),"inside true glyph hit bounds")
		await move_to(Vector2(films[0].center.x,edge.position.y - 2))
		check(not pop.visible,"outside true glyph hit bounds")
		await lifecycle(films[0])
	var cold := items("ice",false)
	check(cold.size() == 1,"real boss strip contains the timed status")
	if cold.size() == 1:
		await hover_badge(cold[0],"boss timed freeze")
		var at: Vector2 = cold[0].center
		var before: float = field.boss.entry.freeze_left
		await frame()
		check(field.boss.entry.freeze_left == before,"UI refresh does not own or decrement combat timers")
		field.boss.entry.freeze_left = 0.0
		await frame()
		await move_to(at)
		check(items("ice",false).is_empty() and not pop.visible,"expired state no longer has hit or stale tooltip")
	# Actual player world overhead uses the same source as the strip.
	var world_film := items("film",true)
	check(world_film.size() == 2,"world overhead exposes the same real hero status")
	if world_film.size() == 2:
		await hover_badge(world_film[1],"player world overhead")
		await move_to(Vector2(3,3))
		check(not pop.visible and copy.text.is_empty(),"leaving every badge clears hover")
	films = items("film",false)
	if not films.is_empty():
		await hover_badge(films[0],"before modal")
		hud.open_panel("pause")
		await frame()
		check(not pop.visible and not statuses.visible,"pause/ESC removes hover and status hit regions")
		hud.close_panel()
		await frame()
		await move_to(Vector2(3,3))
		check(not pop.visible,"closing modal does not restore a stale tooltip")
		films = items("film",false)
		if not films.is_empty():
			await hover_badge(films[0],"before run ending")
			field.ended = true
			await frame()
			check(not pop.visible and not statuses.visible,"ended run retires hover immediately")
			field.ended = false
			await frame()
	await transparent_input()
	await unmount()
	await mount()
	await move_to(Vector2(3,3))
	check(not pop.visible and copy.text.is_empty(),"new scene starts without previous scene tooltip")
	await unmount()
	print("BUFF_HOVER checks=%d failures=%d graphical_pointer=true" % [checks,failures])
	quit(int(failures > 0))
