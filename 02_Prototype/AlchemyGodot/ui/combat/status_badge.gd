extends RefCounted
## Layered native pixel art shared by every status strip and actor marker.
## Only presentation uses glyph names; status identity and clocks stay with gameplay.
const NATIVE := 32
const LARGE := 48
const MASKS := [
	preload("res://art/ui/combat/status_badges/background_masks/down.png"),
	preload("res://art/ui/combat/status_badges/background_masks/up.png"),
]
const FRAMES := [
	preload("res://art/ui/combat/status_badges/frames/down.png"),
	preload("res://art/ui/combat/status_badges/frames/up.png"),
]
const UP_GLYPHS := ["spark","reserve","armor","film","damage","haste"]

# Pixel-art foregrounds and flat plate colors remain independently replaceable.
const GLYPHS := {
	"spark": preload("res://art/ui/combat/status_badges/glyphs/spark.png"),
	"reserve": preload("res://art/ui/combat/status_badges/glyphs/reserve.png"),
	"armor": preload("res://art/ui/combat/status_badges/glyphs/armor.png"),
	"film": preload("res://art/ui/combat/status_badges/glyphs/film.png"),
	"damage": preload("res://art/ui/combat/status_badges/glyphs/damage.png"),
	"haste": preload("res://art/ui/combat/status_badges/glyphs/haste.png"),
	"ice": preload("res://art/ui/combat/status_badges/glyphs/ice.png"),
	"burn": preload("res://art/ui/combat/status_badges/glyphs/burn.png"),
	"fracture": preload("res://art/ui/combat/status_badges/glyphs/fracture.png"),
	"slow": preload("res://art/ui/combat/status_badges/glyphs/slow.png"),
	"bind": preload("res://art/ui/combat/status_badges/glyphs/bind.png")
}
const TONES := {
	"spark": Color("#302727"),
	"reserve": Color("#19352f"),
	"armor": Color("#1e3041"),
	"film": Color("#342944"),
	"damage": Color("#3b3028"),
	"haste": Color("#1d3836"),
	"ice": Color("#182f45"),
	"burn": Color("#40252b"),
	"fracture": Color("#37243f"),
	"slow": Color("#293444"),
	"bind": Color("#3c293d")
}

static var _icons: Dictionary[String, Texture2D] = {}


static func _rgba(texture: Texture2D) -> Image:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	return image


static func _compose(kind: String, up: bool) -> Image:
	var mask := _rgba(MASKS[int(up)])
	var frame := _rgba(FRAMES[int(up)])
	var foreground := _rgba(GLYPHS[kind])
	var tone: Color = TONES[kind]
	# The authored native glyph positions are y9 (up) and y5 (down).
	# Align the same independent foreground to the actual polarity without
	# changing any foreground pixel or allowing the contour to obscure it.
	var shift := 0 if up == UP_GLYPHS.has(kind) else (4 if up else -4)
	var image := Image.create(NATIVE,NATIVE,false,Image.FORMAT_RGBA8)
	for y in NATIVE:
		for x in NATIVE:
			# Colors are independent of the polarity mask, including transparent pixels.
			var pixel := Color(tone.r,tone.g,tone.b,mask.get_pixel(x,y).a)
			var source_y := y-shift
			if source_y >= 0 and source_y < NATIVE:
				var glyph := foreground.get_pixel(x,source_y)
				if glyph.a > 0.0:
					pixel = glyph
			var outline := frame.get_pixel(x,y)
			if outline.a > 0.0:
				pixel = outline
			image.set_pixel(x,y,pixel)
	return image


static func texture(kind: String, up: bool, small: bool) -> Texture2D:
	# Unknown display kinds use the existing neutral spark glyph. They do not
	# add a cache key or modify the actual effect's ID, description or timer.
	var glyph := kind if GLYPHS.has(kind) else "spark"
	var id := glyph + ("+" if up else "-") + ("s" if small else "l")
	if _icons.has(id):
		return _icons[id]
	var image := _compose(glyph,up)
	if not small:
		image.resize(LARGE,LARGE,Image.INTERPOLATE_NEAREST)
	_icons[id] = ImageTexture.create_from_image(image)
	return _icons[id]


static func _icon_rect(center: Vector2, extent: Vector2) -> Rect2:
	return Rect2(center-extent*.5,extent)


static func icon_rect(center: Vector2, item: Dictionary, small: bool) -> Rect2:
	return _icon_rect(center,texture(item.kind,item.up,small).get_size())


static func draw(view: Control, center: Vector2, item: Dictionary, small: bool) -> void:
	var icon := texture(item.kind,item.up,small)
	view.draw_texture(icon,_icon_rect(center,icon.get_size()).position)
	if item.total > 0 and item.left < item.total:
		var elapsed := clampf(1.0-item.left/item.total,0,1)
		var radius := 9.0 if small else 15.0
		var points := PackedVector2Array([center,center+Vector2.UP*radius])
		for corner in [Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)]:
			if elapsed <= .125+.25*(points.size()-2):
				break
			points.append(center+corner*radius)
		var dir := Vector2.UP.rotated(TAU*elapsed)
		points.append(center+dir*(radius/maxf(absf(dir.x),absf(dir.y))))
		if elapsed > .0001:
			view.draw_colored_polygon(points,Color("#100e19ba"))
	if small:
		return
	var label: String = "%.1f"%(ceilf(item.left*10)*.1) if item.left>0 else item.value
	if not label.is_empty():
		var font := view.get_theme_default_font()
		var p := center+Vector2(-28,19)
		view.draw_string_outline(font,p,label,HORIZONTAL_ALIGNMENT_RIGHT,50,14,4,Color("#0d0c17"))
		view.draw_string(font,p,label,HORIZONTAL_ALIGNMENT_RIGHT,50,14,Color("#fffae6"))
