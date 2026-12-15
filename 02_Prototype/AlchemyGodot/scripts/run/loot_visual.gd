extends RefCounted
## The material silhouette identifies the item. Its halo shows crafting quality.
const MATERIALS := preload("res://data/materials/material_data.gd")
const ALCHEMY_ART := preload("res://scripts/hd2d/alchemy_art.gd")
const NEUTRAL_AURA := Color("#eadbbb")
const AURA_GRADES := {"common":0, "fine":1, "epic":2, "legendary":3}
const COMMON := 0
const SIZE := 64
const ITEM_ART := {"dew":preload("res://art/icon_dew.png"),
	"fire_powder":preload("res://art/icon_fire_powder.png"), "magic_shard":preload("res://art/icon_magic_shard.png")}
# Pixel silhouettes distinguish small ground items even when their tier aura is identical.
const REAGENTS := {
	"nitrate_frost":["b7dfe8",["0001000","0101010","0011100","1112111","0011100","0101010","0001000"]],
	"mist_moss":["7fa767",["0000000","0010010","0121011","0111121","1211111","1111210","0111100"]],
	"shale_flake":["7c91a4",["0000000","0000110","0012211","0121110","0111000","1100110","0011100"]],
	"glow_mycelium":["a5e29d",["0000000","0110010","1200121","0100100","0011000","0112100","1000111"]],
	"copper_filings":["cf8053",["0000000","0020100","0110120","0101100","0000011","0120010","0100000"]],
	"shell_lime":["e9d5b0",["0011100","0121210","1212121","1121211","0111110","0011100","0001000"]],
	"mica_flake":["b5a7d0",["0002210","0021111","0111110","0012100","0121110","1111100","0110000"]],
	"gel_bead":["69cac9",["0001000","0012100","0121110","1211111","1111121","0111110","0011100"]]
}
static var textures := {}

static func tier(material_id: String) -> int:
	# Event finales and reward flight timing use the original drop tiers.
	return clampi(int(MATERIALS.by_id(material_id).get("tier", COMMON)), 0, 3)

static func color(material_id: String) -> Color:
	return MATERIALS.QUALITY_COLORS.get(MATERIALS.quality_of(material_id), NEUTRAL_AURA)

static func material_sprite(material_id: String, core: Color) -> Texture2D:
	var quality := MATERIALS.quality_of(material_id)
	if ALCHEMY_ART.enabled() and material_id in ALCHEMY_ART.MATERIALS:
		return _baked(material_id, AURA_GRADES.get(quality, COMMON), core, ALCHEMY_ART.ingredient(material_id), 25, true)
	return _baked(material_id, AURA_GRADES.get(quality, COMMON), core, ITEM_ART.get(material_id))

static func pickup_sprite(kind: int, icon: Texture2D) -> Texture2D:
	return _baked("pickup_%d" % kind, COMMON, Color.WHITE, icon, 29)

static func _baked(key: String, grade: int, core: Color, icon: Texture2D, icon_size := 25, illustrated := false) -> Texture2D:
	# Returning to the menu can change art while these texture caches survive.
	var cache_key := "hd2d/" + key if illustrated else key
	if textures.has(cache_key):
		return textures[cache_key]
	var aura := color(key)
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
	if not illustrated and REAGENTS.has(key):
		var pigment := Color(String(REAGENTS[key][0]))
		var rows: Array = REAGENTS[key][1]
		for y in rows.size():
			for x in String(rows[y]).length():
				var mark: String = rows[y][x]
				if mark != "0":
					var xy := Vector2i(21+x*3,21+y*3)
					result.fill_rect(Rect2i(xy,Vector2i(3,3)),pigment.lightened(.45) if mark == "2" else pigment)
	elif icon:
		var art := icon.get_image().duplicate() as Image
		art.convert(Image.FORMAT_RGBA8)
		var bounds := art.get_used_rect()
		if bounds.has_area():
			art = art.get_region(bounds)
			var factor := float(icon_size) / maxf(art.get_width(), art.get_height())
			art.resize(maxi(1, roundi(art.get_width() * factor)), maxi(1, roundi(art.get_height() * factor)),
				Image.INTERPOLATE_NEAREST if illustrated else Image.INTERPOLATE_BILINEAR)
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
	textures[cache_key] = texture
	return texture
