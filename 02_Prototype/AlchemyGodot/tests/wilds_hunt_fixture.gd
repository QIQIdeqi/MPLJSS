extends RefCounted
## For tests of other systems that need a live door. Move into mounted
## terrain at a guaranteed rank, never synthesize a gate or edit its roll.
static func visit(field, key: Vector2i) -> Dictionary:
	var chunk: Dictionary = field._load_chunk(key)
	field.level = 21
	field.player.position = chunk.start
	field._enter_wilds_chunk()
	return field.boss_gates.get(key, {})


static func east(field, key := Vector2i(7, 0)) -> Dictionary:
	for step in 10:
		var gate := visit(field, key + Vector2i.RIGHT * step)
		if not gate.is_empty():
			return gate
	return {}
