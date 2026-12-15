extends SubViewportContainer
## Match the number of rendered pixels to the displayed game rectangle, while
## HUD anchors, world projections, clicks and the camera all stay in the same
## logical canvas. The graphics profile still controls scaling_3d_scale.

const ART := preload("res://scripts/hd2d/art_direction.gd")
var _world: SubViewport


func install(view: SubViewport) -> void:
	_world = view
	add_child(view)
	if ART.enabled():
		stretch = false
		get_viewport().size_changed.connect(_fit)
		_fit()


func _fit() -> void:
	if not is_inside_tree() or not is_instance_valid(_world):
		return
	var canvas := get_viewport()
	var logical := canvas.get_visible_rect().size
	if logical.x < 2.0 or logical.y < 2.0:
		return
	# Window.size includes any letterbox bars. The canvas transform excludes
	# those bars and also handles the editor's embedded and test viewports.
	var pixels := Vector2i((logical * canvas.get_stretch_transform().get_scale()).round())
	pixels = pixels.max(Vector2i(2,2))
	_world.size_2d_override = Vector2i(logical.round())
	_world.size_2d_override_stretch = true
	if _world.size != pixels:
		_world.size = pixels
	scale = logical / Vector2(pixels)
