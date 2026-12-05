extends RefCounted
## One cached, translucent sprite per drop: the core denotes the item, the aura denotes tier.
const MATERIALS := preload("res://data/materials/material_data.gd")
const COLORS := [Color("#eadbbb"), Color("#83c9d5"), Color("#c69ae8"), Color("#f0c474")]
const COMMON := 0
const SIZE := 64
const ITEM_ART := {"dew":preload("res://art/icon_dew.png"),
	"fire_powder":preload("res://art/icon_fire_powder.png"), "magic_shard":preload("res://art/icon_magic_shard.png")}
static var textures := {}

static func tier(material_id: String) -> int:
	return clampi(int(MATERIALS.by_id(material_id).get("tier", COMMON)), 0, COLORS.size() - 1)

static func color(material_id: String) -> Color:
	return COLORS[tier(material_id)]

static func material_sprite(material_id: String, core: Color) -> Texture2D:
	return _baked(material_id, tier(material_id), core, ITEM_ART.get(material_id))

static func pickup_sprite(kind: int, icon: Texture2D) -> Texture2D:
	return _baked("pickup_%d" % kind, COMMON, Color.WHITE, icon, 29)

static func _baked(key: String, grade: int, core: Color, icon: Texture2D, icon_size := 25) -> Texture2D:
	if textures.has(key):
		return textures[key]
	var aura: Color = COLORS[grade]
	var result := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	result.fill(Color.TRANSPARENT)
	var middle := Vector2(SIZE / 2.0 - 0.5, SIZE / 2.0 - 0.5)
	for y in SIZE:
		for x in SIZE:
			var relative := Vector2(x, y) - middle
			var radius := 27.0 + grade * 1.5
			var spread := maxf(0.0, 1.0 - relative.length() / radius)
			var beacon := 0.0
			if grade > COMMON and relative.y < -5 and absf(relative.x) <= 2.8:
				beacon = (1.0 - absf(relative.x) / 3.0) * (
					1.0 - smoothstep(13.0, 32.0, -relative.y)) * (0.28 + 0.08 * grade)
			var alpha := maxf(pow(spread, 1.55) * (0.68 + grade * 0.07), beacon)
			if alpha > 0.014:
				result.set_pixel(x, y, Color(aura, alpha))
	if icon:
		var art := icon.get_image().duplicate() as Image
		art.convert(Image.FORMAT_RGBA8)
		var bounds := art.get_used_rect()
		if bounds.has_area():
			art = art.get_region(bounds)
			var factor := float(icon_size) / maxf(art.get_width(), art.get_height())
			art.resize(maxi(1, roundi(art.get_width() * factor)), maxi(1, roundi(art.get_height() * factor)), Image.INTERPOLATE_BILINEAR)
			result.blend_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), (Vector2i(SIZE, SIZE) - art.get_size()) / 2)
	else:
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
