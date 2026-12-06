extends RefCounted
## Bridges scene replacement under the book's final black frame, then reveals
## the destination. A root-owned cover survives removal of the book.

const REVEAL_SECONDS := 0.62

static func cover(tree: SceneTree) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "StoryBookHandoff"
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var black := ColorRect.new()
	black.name = "Black"
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color = Color.BLACK
	layer.add_child(black)
	tree.root.add_child(layer)
	return layer

static func reveal(layer: CanvasLayer, destination: Node) -> void:
	if not is_instance_valid(layer):
		return
	if not is_instance_valid(destination) or not destination.is_inside_tree():
		layer.queue_free()
		return
	# A fast second scene change must not leave a cover above an unrelated scene.
	destination.tree_exiting.connect(layer.queue_free, CONNECT_ONE_SHOT)
	var tree := layer.get_tree()
	# Keep at least one complete frame black while the destination starts drawing.
	await tree.process_frame
	await tree.process_frame
	if not is_instance_valid(layer) or layer.is_queued_for_deletion():
		return
	var fade := layer.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	fade.tween_property(layer.get_node("Black"), "color:a", 0.0, REVEAL_SECONDS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_callback(layer.queue_free)
