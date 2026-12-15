extends RefCounted
## Reuse the exact frame, texture, tint and world transform supplied by the
## existing PixelFX players. No parallel timer or replay of the source event.
const ART := preload("res://scripts/hd2d/art_direction.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const INK := preload("res://shaders/hd2d/combat_atlas.gdshader")
const MAX_MATERIALS := 256
static var _bank := {}
static var _keys: Array[Array] = []
static var _oldest := 0


static func clear() -> void:
	_bank.clear()
	_keys.clear()
	_oldest = 0


static func dress(sprite: Sprite3D, grid_override := Vector2i.ZERO) -> void:
	if not ART.enabled():
		return
	var source := sprite.texture
	# AtlasTexture can supply a second crop or a margin. Keep its native UV
	# handling, and never replace an authored water, glint or mask material.
	if sprite.material_override and (not sprite.material_override is ShaderMaterial or sprite.material_override.shader != INK):
		return
	if not source or sprite.shaded or sprite.no_depth_test or source is AtlasTexture \
			or source.resource_path.is_empty():
		if sprite.material_override:
			sprite.material_override = null
		return
	var grid := Vector2i(sprite.hframes, sprite.vframes)
	# A cut-out (flame crest, shard, bubble) may use only part of a frame.
	if grid_override != Vector2i.ZERO:
		grid = grid_override
	elif sprite.region_enabled and sprite.region_rect.has_area():
		grid = Vector2i((source.get_size() / sprite.region_rect.size).round())
	var page := sheet(source, grid, sprite.billboard, sprite.render_priority)
	if sprite.material_override != page:
		sprite.material_override = page


static func sheet(source: Texture2D, grid: Vector2i, facing: int, priority: int) -> ShaderMaterial:
	# Order varies per composition, whereas phase, colour and alpha are all
	# already vertex data. Never allocate materials for individual frames.
	var detail := float(QUALITY.current().decorative_density) >= 0.9
	var key := Vector4i(grid.x, grid.y, facing + 8*int(detail), priority)
	if _bank.has(source) and _bank[source].has(key):
		return _bank[source][key]
	# FIFO eviction only drops our reference. Active sprites retain their
	# original material even when a long expedition rotates through all FX.
	if _keys.size() == MAX_MATERIALS:
		var expired := _keys[_oldest]
		var pages: Dictionary = _bank[expired[0]]
		pages.erase(expired[1])
		if pages.is_empty():
			_bank.erase(expired[0])
		_keys[_oldest] = [source,key]
		_oldest = (_oldest+1) % MAX_MATERIALS
	else:
		_keys.append([source,key])
	var material := ShaderMaterial.new()
	material.shader = INK
	material.render_priority = priority
	material.set_shader_parameter("sheet", source)
	material.set_shader_parameter("cells", grid.max(Vector2i.ONE))
	material.set_shader_parameter("facing", facing)
	material.set_shader_parameter("detail", detail)
	if not _bank.has(source):
		_bank[source] = {}
	_bank[source][key] = material
	return material
