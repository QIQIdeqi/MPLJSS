extends CanvasLayer

const BINDINGS := preload("res://scripts/settings/controls.gd")

const WORLD := preload("res://scripts/hd_battle_world.gd")
const GAMEPLAY_CANVAS_LAYER := 2

var world_view: WORLD
var source_viewport: Viewport
var previous_canvas_mask: int
var field: Node2D
var effects_capture: SubViewport
var event_ground_capture: SubViewport

func attach(source: Node2D) -> void:
	field = source
	layer = -1
	source_viewport = get_viewport()
	previous_canvas_mask = source_viewport.canvas_cull_mask
	# Share the physics canvas with a capture viewport, but keep the HUD on the game window.
	field.visibility_layer = GAMEPLAY_CANVAS_LAYER
	source_viewport.canvas_cull_mask &= ~(GAMEPLAY_CANVAS_LAYER | WORLD.SOURCE_HIDDEN_LAYER)
	# Boss warning nodes already exist before the HD view attaches after a scene transition.
	for child in field.get_children():
		if child is Node2D:
			tag_world_tree(child)
	get_tree().node_added.connect(tag_added_world_item)
	effects_capture = SubViewport.new()
	effects_capture.size = Vector2i(field.MAP.size)
	effects_capture.disable_3d = true
	effects_capture.transparent_bg = true
	effects_capture.canvas_cull_mask = GAMEPLAY_CANVAS_LAYER
	effects_capture.world_2d = source_viewport.find_world_2d()
	effects_capture.gui_disable_input = true
	effects_capture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(effects_capture)

	var container := preload("res://scripts/hd2d/world_frame.gd").new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.install(viewport)
	world_view = WORLD.new()
	viewport.add_child(world_view)
	world_view.setup(field, effects_capture.get_texture())
	viewport.size_changed.connect(_refresh_paused_frame)
	_refresh_paused_frame()

# Pause only the static battle layers. The top-level window must keep
# rendering cards, cursor feedback and the settings menu.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_refresh_paused_frame()
	elif what == NOTIFICATION_UNPAUSED and is_inside_tree() and not get_tree().paused:
		_set_capture_mode(SubViewport.UPDATE_ALWAYS)

func _refresh_paused_frame() -> void:
	if is_inside_tree() and get_tree().paused:
		_set_capture_mode(SubViewport.UPDATE_ONCE)

func _set_capture_mode(mode: SubViewport.UpdateMode) -> void:
	if not is_instance_valid(world_view) or not world_view.is_inside_tree(): return
	effects_capture.render_target_update_mode = mode
	var view := world_view.get_viewport() as SubViewport
	view.render_target_update_mode = mode
	if is_instance_valid(event_ground_capture) and world_view.event_ground_active:
		event_ground_capture.render_target_update_mode = mode

func set_event_ground_layer(ink: Node2D, active: bool) -> void:
	if not is_instance_valid(event_ground_capture):
		if not active:
			return
		event_ground_capture = SubViewport.new()
		event_ground_capture.name = "WorldEventGroundCapture"
		event_ground_capture.disable_3d = true
		event_ground_capture.transparent_bg = true
		event_ground_capture.gui_disable_input = true
		event_ground_capture.world_2d = World2D.new()
		add_child(event_ground_capture)
		ink.reparent(event_ground_capture, false)
		ink.transform = Transform2D.IDENTITY
		world_view.install_event_ground(event_ground_capture.get_texture())
	var screen_size := Vector2i(world_view.get_viewport().get_visible_rect().size).max(Vector2i.ONE * 2)
	if event_ground_capture.size != screen_size:
		event_ground_capture.size = screen_size
	world_view.set_event_ground_visible(active)
	event_ground_capture.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED

func tag_world_tree(node: Node) -> void:
	if node is CanvasItem:
		node.visibility_layer = GAMEPLAY_CANVAS_LAYER
	for child in node.get_children():
		tag_world_tree(child)

func tag_added_world_item(node: Node) -> void:
	if node is CanvasItem and (field.get_node("Actors").is_ancestor_of(node) or node.get_parent() == field):
		node.visibility_layer = GAMEPLAY_CANVAS_LAYER

func _exit_tree() -> void:
	if is_instance_valid(source_viewport):
		source_viewport.canvas_cull_mask = previous_canvas_mask

func rebuild() -> void:
	world_view.rebuild()

func screen_at(point: Vector2) -> Vector2:
	return world_view.screen_at(point)

func _process(delta: float) -> void:
	if is_instance_valid(world_view):
		world_view.update_view(delta)
		if field.follows_player_combat_canvas():
			var center: Vector2 = field.player.position
			var span: Vector2 = field.MAP.size
			if world_view.granary:
				center = world_view.granary.bounds.get_center()
				var quad := world_view.ground_effect_overlay.mesh as QuadMesh
				span = (quad.size / WORLD.UNITS_PER_PIXEL).round()
			if effects_capture.size != Vector2i(span):
				effects_capture.size = Vector2i(span)
			effects_capture.canvas_transform = Transform2D(0.0, span * 0.5 - center)

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_instance_valid(world_view) or field.manor_intro:
		return
	var portal: ConfirmationDialog = field.portal_dialog
	if (is_instance_valid(portal) and portal.visible):
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_T when OS.has_feature("editor"):
			world_view.preview_next_time()
		KEY_Y when OS.has_feature("editor"):
			world_view.preview_next_weather()
		_ when BINDINGS.pressed(event, "view_angle"):
			world_view.cycle_view_angle()
		_:
			return
	get_viewport().set_input_as_handled()
