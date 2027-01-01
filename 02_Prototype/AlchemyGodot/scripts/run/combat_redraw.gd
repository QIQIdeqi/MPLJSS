extends RefCounted
## Physics can flush deferred draws several times before one presentation.
## Keep advancing the effect on every tick, but project the final state once
## against the current camera. SceneTree still emits process_frame on pause.

static func request(layer: CanvasItem) -> void:
	if not Engine.is_in_physics_frame() or not layer.is_inside_tree():
		layer.queue_redraw()
		return
	var next := layer.get_tree().process_frame
	if not next.is_connected(layer.queue_redraw):
		next.connect(layer.queue_redraw, Object.CONNECT_ONE_SHOT)
