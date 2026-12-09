extends RefCounted

const DATA := preload("res://data/skills/skill_data.gd")
const OIL := preload("res://art/vfx/skill_expansion/fire_oil.png")
const FURNACE := preload("res://art/vfx/fixed_combos/furnace.png")
const DEW := preload("res://art/vfx/fixed_combos/dew_pickup.png")
const TIDE := preload("res://art/vfx/pixelfx_ice_wind/tide_wave.png")
# A single sliver from the first fixed_combos/crystal_gate frame.
const CRYSTAL := preload("res://art/vfx/family_traits/guard_shard.png")
# The first pixelfx_ice_wind/wind_burst streak wrapped around the impact.
const WIND := preload("res://art/vfx/family_traits/guard_ring.png")


static func oil(target: Node2D) -> void:
	var fx := _attached(target, &"TraitOil", OIL, Vector2(8, -23), 0.17, -1.0)
	fx.age = 0.0
	fx.frame = 0


static func clear_oil(target: Node2D) -> void:
	_clear(target, &"TraitOil")


static func furnace(target: Node2D) -> void:
	var fx := _burst(target, FURNACE, DATA.STARFIRE_MARK_RADIUS * 2.0 / 54.0, 0.28)
	# The furnace footprint is centered six pixels below its 96px frame center.
	fx.offset.y = -6.0
	fx.floor_ratio = 54.0 / 22.0


static func dew(target: Node2D, player: Node2D) -> void:
	var fx := _burst(target, DEW, 0.38, 0.38)
	fx.destination = player
	fx.height = 17


static func tide(target: Node2D) -> void:
	_attached(target, &"TraitTide", TIDE, Vector2.ZERO, 0.28, DATA.TIDE_SLOW_SECONDS).floor_ratio = 1.0


static func clear_tide(target: Node2D) -> void:
	_clear(target, &"TraitTide")


static func crystal(player: Node2D) -> void:
	var fx := _attached(player, &"TraitCrystal", CRYSTAL, Vector2(15, -20), 0.75, DATA.CRYSTAL_GUARD_SECONDS)
	fx.hframes = 1
	fx.vframes = 1


static func clear_crystal(player: Node2D) -> void:
	_clear(player, &"TraitCrystal")


static func wind(target: Node2D) -> void:
	var fx := _burst(target, WIND, 1.0, 0.20)
	fx.hframes = 1
	fx.vframes = 1
	fx.floor_ratio = 1.0
	fx.expanding_ring = true
	fx.scale = Vector2.ONE * 0.2


static func _clear(target: Node2D, key: StringName) -> void:
	var fx := target.get_node_or_null(NodePath(key))
	if fx:
		target.remove_child(fx)
		fx.queue_free()


static func _attached(target: Node2D, key: StringName, sheet: Texture2D,
		anchor: Vector2, size_scale: float, seconds: float) -> Feedback:
	var fx := target.get_node_or_null(NodePath(key)) as Feedback
	if not fx or fx.is_queued_for_deletion():
		if fx:
			target.remove_child(fx)
		fx = Feedback.new()
		fx.name = key
		target.add_child(fx)
		fx.configure(sheet, size_scale)
		fx.position.x = anchor.x
		fx.height = -anchor.y
	fx.remaining = seconds
	return fx


static func _burst(target: Node2D, sheet: Texture2D, size_scale: float, seconds: float) -> Feedback:
	var fx := Feedback.new()
	target.get_parent().add_child(fx)
	fx.configure(sheet, size_scale)
	fx.global_position = target.global_position
	fx.origin = fx.global_position
	fx.remaining = seconds
	fx.clip_duration = seconds
	return fx


class Feedback extends Sprite2D:
	var age := 0.0
	var remaining := -1.0
	var clip_duration := 0.0
	var height := 0.0:
		set(value):
			height = value
			offset.y = -height / scale.y
	var origin := Vector2.ZERO
	var destination: Node2D
	var field: Node
	var expanding_ring := false
	var floor_ratio := 0.0:
		set(value):
			floor_ratio = value
			z_index = -1
			scale.y = scale.x * value

	func configure(sheet: Texture2D, size_scale: float) -> void:
		texture = sheet
		hframes = 8
		vframes = 3
		scale = Vector2.ONE * size_scale
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		z_index = 1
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
		if clip_duration > 0.0:
			var progress := minf(age / clip_duration, 1.0)
			if expanding_ring:
				scale = Vector2.ONE * lerpf(0.2, DATA.CRYSTAL_BURST_RADIUS / 47.5, ease(progress, 0.45))
				modulate.a = 1.0 - progress * progress
			else:
				frame = mini(int(progress * 24.0), 23)
			if is_instance_valid(destination):
				global_position = origin.lerp(destination.global_position, ease(progress, 1.6))
		elif hframes == 1:
			modulate.a = minf(remaining * 5.0, 0.87 + 0.13 * cos(age * 7.0))
		else:
			frame = int(age * 16.0) % 24
