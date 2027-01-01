extends RefCounted
## One bounded look-ahead per field. Never stage a live profile, player, enemy,
## receipt or settlement in a worker. Only a validated destination can consume it.
const COVER := preload("res://scripts/loading/cover.gd")
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
const WORLD := preload("res://scripts/hd_village.gd")
const WAIT_MS := 60000
# Declaring these transitive resources explicitly keeps Godot 4.7.2 from
# orphaning RefCounteds when the worker first parses combat script preloads.
const BATTLE_ART := "res://scripts/loading/battle_art.tres"

var interactive := DisplayServer.get_name() != "headless" or OS.get_cmdline_user_args().has("--loading-test")
var active := false
var _ticket: COVER.Ticket
var _previous_mode: Node.ProcessMode
var _wanted := ""
var _pending := ""
var _packed: PackedScene
var _art: Resource
var _layout: WORLD.V2_SCENERY
var _building := false


func warm(tree: SceneTree, path: String) -> void:
	if not interactive or _wanted == path:
		return
	_wanted = path
	# Coalesce rapid changes in the level picker. Keep the last successful scene
	# alive while its replacement loads; several regions share the same base.
	if _pending == "" and not _building:
		_pump(tree)


func _pump(tree: SceneTree) -> void:
	if not _pending.is_empty():
		var status := ResourceLoader.load_threaded_get_status(_pending)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			tree.process_frame.connect(_pump.bind(tree), CONNECT_ONE_SHOT)
			return
		var loaded := ResourceLoader.load_threaded_get(_pending) if status == ResourceLoader.THREAD_LOAD_LOADED else null
		var request := _pending
		_pending = ""
		if request == BATTLE_ART:
			_art = loaded
			if not _art:
				return
		elif request == _wanted:
			_packed = loaded as PackedScene
			_prebuild(tree)
			return
	if _wanted.is_empty() or not ResourceLoader.exists(_wanted, "PackedScene"):
		_packed = null
		return
	if _packed and _packed.resource_path == _wanted:
		_prebuild(tree)
		return
	# Never synchronously load over an in-flight threaded request.
	var want_art := not _art and _wanted != VILLAGE and _wanted != "res://scenes/menu.tscn"
	var next := BATTLE_ART if want_art else _wanted
	if ResourceLoader.load_threaded_request(next, "Resource" if want_art else "PackedScene", false) == OK:
		_pending = next
		tree.process_frame.connect(_pump.bind(tree), CONNECT_ONE_SHOT)
	else:
		_packed = null


func _prebuild(tree: SceneTree) -> void:
	if not _packed or _wanted != VILLAGE or _layout != null:
		return
	# A return visit always owns fresh scenery; retain the PackedScene so its
	# authored textures stay resident until the off-tree builder is finished.
	_layout = WORLD.V2_SCENERY.new()
	_layout.name = "GreyfordV2"
	_building = true
	await _layout.build_sliced(tree)
	_building = false
	if _wanted != VILLAGE:
		_layout.free()
		_layout = null
		_pump(tree)


func guard(source: Node) -> void:
	if not interactive or active:
		return
	active = true
	_previous_mode = source.process_mode
	source.process_mode = Node.PROCESS_MODE_DISABLED
	_ticket = COVER.begin(source)


func confirm_frame(next: Node) -> bool:
	if not interactive:
		return true
	return active and _ticket != null and await _ticket.confirm_frame(next)


func open(source: Node, path: String) -> PackedScene:
	if path.is_empty() or active:
		return null
	if not interactive:
		return load(path) as PackedScene
	var tree := source.get_tree()
	guard(source)
	warm(tree, path)
	await _ticket.present()
	var deadline := Time.get_ticks_msec() + WAIT_MS
	while not _pending.is_empty() or _building:
		if Time.get_ticks_msec() >= deadline:
			cancel(source)
			return null
		await tree.process_frame
	if not _packed or _packed.resource_path != path:
		_wanted = ""
		cancel(source)
		return null
	return _packed


func hand_over_layout() -> void:
	if _layout != null and not _building and _wanted == VILLAGE:
		if is_instance_valid(WORLD.prebuilt_scenery):
			WORLD.prebuilt_scenery.free()
		WORLD.prebuilt_scenery = _layout
		_layout = null


func cancel(source: Node) -> void:
	if not active:
		return
	_ticket.release()
	_ticket = null
	active = false
	source.process_mode = _previous_mode


func finish(destination: Node) -> void:
	if active:
		_ticket.finish(destination)
		_ticket = null
		active = false


func dispose(tree: SceneTree) -> void:
	if tree.process_frame.is_connected(_pump.bind(tree)):
		tree.process_frame.disconnect(_pump.bind(tree))
	if is_instance_valid(_layout):
		_layout.free()
	_layout = null
	_packed = null
	if not _pending.is_empty():
		_drain(tree, _pending)


static func _drain(tree: SceneTree, pending: String) -> void:
	# Outlive the previous scene without blocking on work requiring the renderer.
	while ResourceLoader.load_threaded_get_status(pending) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
	if ResourceLoader.load_threaded_get_status(pending) == ResourceLoader.THREAD_LOAD_LOADED:
		ResourceLoader.load_threaded_get(pending)
