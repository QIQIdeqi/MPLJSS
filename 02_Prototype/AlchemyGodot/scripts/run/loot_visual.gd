extends RefCounted
## The material silhouette identifies the item. Its halo shows crafting quality.
const MATERIALS := preload("res://data/materials/material_data.gd")
const ALCHEMY_ART := preload("res://scripts/hd2d/alchemy_art.gd")
const NEUTRAL_AURA := Color("#eadbbb")
const AURA_GRADES := {"common":0, "fine":1, "epic":2, "legendary":3}
const COMMON := 0
const SIZE := 64
static var textures := {}
# All sixteen materials share one 128px atlas. Reading a texture from the GPU
# for each new drop stalls the render thread, even for a single 32px cell.
static var _ingredients: Image
# Only five combinations in the catalog (four grades plus neutral pickups).
# Compose each icon on its own copy so a new drop never paints an old one.
static var _auras: Dictionary = {}

static func tier(material_id: String) -> int:
	# Event finales and reward flight timing use the original drop tiers.
	return clampi(int(MATERIALS.by_id(material_id).get("tier", COMMON)), 0, 3)

static func color(material_id: String) -> Color:
	return MATERIALS.QUALITY_COLORS.get(MATERIALS.quality_of(material_id), NEUTRAL_AURA)

static func material_sprite(material_id: String, core: Color) -> Texture2D:
	if textures.has(material_id):
		return textures[material_id]
	var quality := MATERIALS.quality_of(material_id)
	var icon := ALCHEMY_ART.ingredient(material_id)
	var cell: Image
	if icon is AtlasTexture:
		if not _ingredients:
			_ingredients = icon.atlas.get_image()
		if _ingredients:
			cell = _ingredients.get_region(Rect2i(icon.region))
	elif icon:
		cell = icon.get_image()
	return _baked(material_id, AURA_GRADES.get(quality, COMMON), core, cell, 25, Image.INTERPOLATE_NEAREST)

static func pickup_sprite(kind: int, icon: Texture2D) -> Texture2D:
	var key := "pickup_%d" % kind
	if textures.has(key): return textures[key]
	return _baked(key, COMMON, Color.WHITE, icon.get_image().duplicate() if icon else null, 29)

static func _aura(grade: int, aura: Color) -> Image:
	var variant := [grade, aura]
	if _auras.has(variant):
		return _auras[variant]
	var result := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	result.fill(Color.TRANSPARENT)
	var middle := Vector2(SIZE / 2.0 - 0.5, SIZE / 2.0 - 0.5)
	var radius := 27.0 + grade * 1.5
	# All beams are symmetric about x. Common items have no upper beacon,
	# so their top and bottom halves also share exact pixel values.
	var rows := SIZE / 2 if grade == COMMON else SIZE
	for y in rows:
		for x in SIZE / 2:
			var relative := Vector2(x, y) - middle
			var spread := maxf(0.0, 1.0 - relative.length() / radius)
			var beacon := 0.0
			if grade > COMMON and relative.y < -5 and absf(relative.x) <= 2.8:
				beacon = (1.0 - absf(relative.x) / 3.0) * (
					1.0 - smoothstep(13.0, 32.0, -relative.y)) * (0.28 + 0.08 * grade)
			var alpha := maxf(pow(spread, 1.55) * (0.68 + grade * 0.07), beacon)
			if alpha > 0.014:
				var ink := Color(aura, alpha)
				result.set_pixel(x, y, ink)
				result.set_pixel(SIZE - 1 - x, y, ink)
				if grade == COMMON:
					result.set_pixel(x, SIZE - 1 - y, ink)
					result.set_pixel(SIZE - 1 - x, SIZE - 1 - y, ink)
	_auras[variant] = result
	return result


static func _baked(key: String, grade: int, core: Color, art: Image, icon_size := 25, interpolation := Image.INTERPOLATE_BILINEAR) -> Texture2D:
	var result := _aura(grade, color(key)).duplicate() as Image
	if art:
		art.convert(Image.FORMAT_RGBA8)
		var bounds := art.get_used_rect()
		if bounds.has_area():
			art = art.get_region(bounds)
			var factor := float(icon_size) / maxf(art.get_width(), art.get_height())
			art.resize(maxi(1, roundi(art.get_width() * factor)), maxi(1, roundi(art.get_height() * factor)),
				interpolation)
			result.blend_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), (Vector2i(SIZE, SIZE) - art.get_size()) / 2)
	else:
		var middle := Vector2(SIZE / 2.0 - 0.5, SIZE / 2.0 - 0.5)
		# Compact faceted core when the material has no item portrait yet.
		for y in range(22, 42):
			for x in range(22, 42):
				var d := absf(x - middle.x) + absf(y - middle.y) * 0.83
				if d < 10.0:
					result.set_pixel(x, y, core.lightened(0.26) if x + y < 62 else core)
				elif d < 11.7:
					result.set_pixel(x, y, Color("#493829"))
	var texture := ImageTexture.create_from_image(result)
	textures[key] = texture
	return texture
