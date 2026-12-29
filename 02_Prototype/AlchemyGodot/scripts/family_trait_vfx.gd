extends RefCounted

const MOTIONS := preload("res://art/vfx/distillery/motions.png")

static func burn(target: Node2D) -> void:
	_attached(target,&"TraitBurn",31,Vector2(0,-15),.40,-1.0)

static func tide(target: Node2D, seconds: float) -> void:
	_attached(target,&"TraitTide",47,Vector2.ZERO,.86,seconds).floor_ratio = 1.0

static func fracture(target: Node2D, seconds: float) -> void:
	_attached(target,&"TraitFracture",2,Vector2(13,-28),.42,seconds)

static func dew(target: Node2D, player: Node2D) -> void:
	if not target.get_parent():
		return
	var fx := Feedback.new()
	target.get_parent().add_child(fx)
	fx.configure(42,.39)
	fx.global_position = target.global_position
	fx.origin = fx.global_position
	fx.remaining = .38
	fx.destination = player
	fx.offset.y = -35.0

static func clear_burn(target: Node2D) -> void:
	_clear(target,&"TraitBurn")

static func clear_tide(target: Node2D) -> void:
	_clear(target,&"TraitTide")

static func clear_fracture(target: Node2D) -> void:
	_clear(target,&"TraitFracture")

static func _clear(target: Node2D, key: StringName) -> void:
	if not is_instance_valid(target):
		return
	var fx := target.get_node_or_null(NodePath(key))
	if fx:
		target.remove_child(fx)
		fx.queue_free()

static func _attached(target: Node2D, key: StringName, row: int, anchor: Vector2, size_scale: float, seconds: float) -> Feedback:
	var fx := target.get_node_or_null(NodePath(key)) as Feedback
	if not fx or fx.is_queued_for_deletion():
		if fx:
			target.remove_child(fx)
		fx = Feedback.new()
		fx.name = key
		target.add_child(fx)
		fx.configure(row,size_scale)
		fx.offset = anchor / size_scale
	fx.remaining = seconds
	return fx

class Feedback extends Sprite2D:
	var age := 0.0
	var remaining := -1.0
	var origin := Vector2.ZERO
	var destination: Node2D
	var field: Node
	var row := 0
	var floor_ratio := 0.0

	func configure(track: int, size_scale: float) -> void:
		texture = MOTIONS
		hframes = 12
		vframes = 48
		row = track
		frame = row * hframes
		scale = Vector2.ONE * size_scale
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		z_index = -1 if row == 47 else 1
		add_to_group(&"family_trait_visual")
		field = get_parent()
		while field and not field.has_method("world_controls_blocked"):
			field = field.get_parent()

	func _process(delta: float) -> void:
		if field and field.world_controls_blocked():
			return
		age += delta
		if remaining >= 0.0:
			remaining -= delta
			if remaining <= 0.0:
				queue_free()
				return
			modulate.a = minf(remaining * 5.0,.94)
		if is_instance_valid(destination):
			global_position = origin.lerp(destination.global_position,ease(minf(age/.38,1.0),1.6))
		frame = row * hframes + int(age * 16.0) % hframes
