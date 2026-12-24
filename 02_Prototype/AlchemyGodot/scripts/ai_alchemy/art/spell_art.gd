extends RefCounted
## The stamp on a page, the loadout badge and the flying emblem share this die.
## Only fixed-size raster operations and local palette indices reach Image.

const PROTOCOL := preload("res://scripts/ai_alchemy/protocol.gd")
const SIDE := 48
const LIMIT := 64
const FAMILIES := ["star", "tide", "crystal", "aether"]
const SHAPES := ["bolt", "beam", "fan", "ring", "field", "chain", "orbit", "sigil", "trail", "ward"]
const MOTIFS := PROTOCOL.MOTIFS
const TRAILS := PROTOCOL.TRAILS
const PALETTES := PROTOCOL.PALETTES

const INK := Color("#190f1e")
const BRONZE := Color("#975029")
const GOLD := Color("#efaf54")
const GILT := Color("#ffedab")
const WHITE := Color("#ffffed")
# Inks run from the recessed enamel to the sunlit rim of the stone.
const COLORS := [
	[Color("#350e21"), Color("#ab2132"), Color("#ff5c1c"), Color("#ffad47"), Color("#ffeb91")],
	[Color("#091f37"), Color("#054469"), Color("#009f9c"), Color("#27e7c1"), Color("#a7fff0")],
	[Color("#121d43"), Color("#324891"), Color("#5680ef"), Color("#78cfff"), Color("#cbf6ff")],
	[Color("#2a1042"), Color("#632288"), Color("#ac4bed"), Color("#e394ff"), Color("#ffdafe")],
]

static var _icons: Dictionary[int, Texture2D] = {}
static var _emblems: Dictionary[int, Texture2D] = {}
static var _plates: Dictionary[int, Image] = {}
static var _glow: Texture2D


class Style:
	var family: int
	var motif: String
	var trail: String
	var shape: String
	var seed: int
	var key: int
	var die: int
	var base: Color
	var shade: Color
	var mid: Color
	var light: Color
	var accent: Color

	# Canonical cache key shared by the badges, particles and projectiles.
	# Re-evaluate the six inputs even for a mutable preview dictionary.
	static func key_for(spec: Dictionary) -> int:
		var family_idx := _index(FAMILIES, spec.get("family"))
		var palette := _index(PALETTES, spec.get("palette"))
		var crest := _index(MOTIFS, spec.get("motif"))
		var tail := _index(TRAILS, spec.get("trail"))
		var form := _index(SHAPES, spec.get("shape"))
		var value: Variant = spec.get("seed")
		var variant_seed := 0
		if (value is int or value is float) and is_finite(value):
			variant_seed = int(clampf(value, 0.0, 65535.0))
		return family_idx | (palette << 2) | (crest << 4) | (tail << 7) | (form << 9) | (variant_seed << 13)

	func _init(spec: Dictionary) -> void:
		key = key_for(spec)
		family = key & 3
		var palette := (key >> 2) & 3
		motif = MOTIFS[(key >> 4) & 7]
		trail = TRAILS[(key >> 7) & 3]
		shape = SHAPES[(key >> 9) & 15]
		seed = key >> 13
		die = key & 127
		var inks: Array = COLORS[family]
		base = inks[0]
		shade = inks[1]
		mid = inks[2]
		light = inks[3]
		accent = inks[4]
		if palette == 1:
			mid = mid.lerp(Color("#ff9541"), 0.18)
			light = light.lerp(Color("#ffe194"), 0.22)
			accent = GILT
		elif palette == 2:
			shade = shade.lerp(Color("#432680"), 0.33)
			light = light.lerp(Color("#94dcff"), 0.25)
			accent = Color("#e2edff")

	static func _index(choices: Array, value: Variant) -> int:
		if value is String or value is StringName:
			return maxi(0, choices.find(value))
		return 0


static func color_of(spec: Dictionary) -> Color:
	return Style.new(spec).light


static func icon(spec: Dictionary) -> Texture2D:
	var style := Style.new(spec)
	if not _icons.has(style.key):
		if _icons.size() >= LIMIT:
			_icons.erase(_icons.keys()[0])
		_icons[style.key] = ImageTexture.create_from_image(raster(style))
	return _icons[style.key]


static func emblem(style: Style) -> Texture2D:
	if not _emblems.has(style.die):
		var pen := Pen.new(style, Image.create_empty(24, 24, false, Image.FORMAT_RGBA8))
		pen.mark(Vector2(12, 12), 10.0)
		_emblems[style.die] = ImageTexture.create_from_image(pen.canvas)
	return _emblems[style.die]


static func halo() -> Texture2D:
	if _glow == null:
		var mask := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var r := Vector2(x, y).distance_to(Vector2(31.5, 31.5)) / 32.0
				mask.set_pixel(x, y, Color(Color.WHITE, pow(maxf(0.0, 1.0 - r), 2.3)))
		_glow = ImageTexture.create_from_image(mask)
	return _glow


static func clear_cache() -> void:
	_glow = null
	_icons.clear()
	_emblems.clear()
	_plates.clear()


static func raster(style: Style) -> Image:
	var plate := style.die & 15
	if not _plates.has(plate):
		var master := Pen.new(style, Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8))
		master.background()
		_plates[plate] = master.canvas
	var pen := Pen.new(style, _plates[plate].duplicate())
	pen.constellation()
	pen.carve()
	return pen.canvas


class Pen:
	var canvas: Image
	var s: Style

	func _init(style: Style, image: Image) -> void:
		s = style
		canvas = image

	func point(p: Vector2, color: Color, width := 1) -> void:
		var at := Vector2i(p.round()) - Vector2i.ONE * (width >> 1)
		canvas.fill_rect(Rect2i(at, Vector2i.ONE * width), color)

	func stroke(path: PackedVector2Array, color: Color, width := 1) -> void:
		for i in range(1, path.size()):
			var a := path[i - 1]
			var b := path[i]
			var d := (b - a).abs()
			var steps := maxi(1, ceili(maxf(d.x, d.y)))
			for j in steps + 1:
				point(a.lerp(b, float(j) / steps), color, width)

	func facets(path: PackedVector2Array, color: Color, outline := Color.TRANSPARENT) -> void:
		var bounds := Rect2(path[0], Vector2.ZERO)
		for v in path:
			bounds = bounds.expand(v)
		for y in range(floori(bounds.position.y), ceili(bounds.end.y) + 1):
			for x in range(floori(bounds.position.x), ceili(bounds.end.x) + 1):
				if Geometry2D.is_point_in_polygon(Vector2(x, y), path):
					point(Vector2(x, y), color)
		if outline.a > 0.0:
			path.append(path[0])
			stroke(path, outline)

	func curve(at: Vector2, span: Vector2, tilt := 0.0, start := 0.0, end := TAU) -> PackedVector2Array:
		var path := PackedVector2Array()
		for i in 33:
			path.append(at + (Vector2.from_angle(lerpf(start, end, i / 32.0)) * span).rotated(tilt))
		return path

	func glow(path: PackedVector2Array, width := 1) -> void:
		stroke(path, s.shade, width + 4)
		stroke(path, s.mid, width + 2)
		stroke(path, s.light, width)
		stroke(path.slice(1, maxi(3, path.size() / 2)), s.accent)

	func glint(p: Vector2, size: float) -> void:
		for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			stroke([p - axis * size, p + axis * size], s.light)
		point(p, WHITE)

	func jewel(p: Vector2, radius: float) -> void:
		var top := p + Vector2.UP * radius
		var right := p + Vector2.RIGHT * radius
		var foot := p + Vector2.DOWN * radius
		var left := p + Vector2.LEFT * radius
		facets([top, right, foot, left], s.mid, INK)
		facets([top, p, left], s.accent)
		facets([right, top, p], s.light)
		stroke([left, top], WHITE)
		point(p, WHITE)

	func background() -> void:
		# Brass, inner bevel, enamel. Transparent corner cuts expose the book.
		for y in SIDE:
			for x in SIDE:
				var u := mini(x, SIDE - 1 - x)
				var v := mini(y, SIDE - 1 - y)
				var d := mini(mini(u, v), floori((u + v - 6) * 0.60))
				if d < 0:
					continue
				var p := Vector2(x, y)
				var r := p.distance_to(Vector2(23, 22)) / 24.0
				var color := s.base.lerp(s.shade, 0.82 * (1.0 - smoothstep(0.0, 1.05, r)))
				if d == 0 or d == 3:
					color = INK
				elif d == 1:
					color = GILT if x + y < 38 else BRONZE
				elif d == 2:
					color = GOLD if x + y < 55 else Color("#683022")
				elif d == 4:
					color = s.shade.lerp(s.base, 0.52)
				canvas.set_pixel(x, y, color)
		for corner in [Vector2(6, 6), Vector2(41, 6), Vector2(6, 41), Vector2(41, 41)]:
			point(corner, BRONZE, 3)
			point(corner - Vector2.ONE, GILT)
			point(corner, GOLD)
		for left in [0, 47]:
			for y in range(20, 28):
				var x := 1 if left == 0 else 46
				canvas.set_pixel(x, y, GOLD if y % 3 == 0 else BRONZE)
			point(Vector2(left, 23), GILT)

	func constellation() -> void:
		# The small points change with the art seed, never the battle RNG.
		var value := s.seed + 1
		for i in 18:
			value = (value * 25173 + 13849) & 65535
			var at := Vector2(6 + value % 36, 6 + (value >> 8) % 36)
			if i % 7 == 0:
				glint(at, 1.0 + ((value >> 5) & 1))
			else:
				point(at, s.mid if i % 3 else s.light)

	func mark(p: Vector2, r: float) -> void:
		var u := Vector2.UP * r
		var h := Vector2.RIGHT * r
		match s.motif:
			"shard":
				var crown := p + u + h * 0.38
				var tip := p - u - h * 0.38
				var l := p - h * 0.67 + u * 0.23
				var b := p + h * 0.65 - u * 0.22
				facets([crown, b, tip, l], s.mid, INK)
				facets([l, crown, p], s.accent)
				facets([p, crown, b], s.light)
				facets([l, tip, p], s.shade)
				stroke([l, crown, p, tip], WHITE)
				stroke([p, b], s.accent)
			"crescent":
				var edge := curve(p, Vector2.ONE * r, 0.0, -1.46, 2.0)
				edge.append_array(curve(p - h * 0.5 + u * 0.29, Vector2.ONE * r * 0.72, 0, 1.39, -0.9))
				facets(edge, s.light, INK)
				stroke(edge.slice(1, 22), s.accent, 2)
				stroke(edge.slice(4, 16), WHITE)
				glint(p - h * 0.44 + u * 0.35, r * 0.34)
			"petal":
				for i in 5:
					var a := u.rotated(TAU * i / 5.0)
					var wing := a.orthogonal() * 0.34
					facets([p, p + a * 0.66 - wing, p + a, p + a * 0.66 + wing], s.light, s.shade)
					facets([p, p + a * 0.66 - wing, p + a], s.accent)
				jewel(p, r * 0.33)
			"feather":
				var a := p + (u + h) * 0.76
				var b := p - (u + h) * 0.76
				facets([b, p - h * 0.54 + u * 0.24, p + u * 0.65, a,
						p + h * 0.60, p + h * 0.19 - u * 0.5], s.mid, INK)
				facets([b, p - h * 0.54 + u * 0.24, p + u * 0.65, a], s.accent)
				stroke([b, a], WHITE, 2)
				for i in 3:
					var at := b.lerp(a, 0.28 + 0.18 * i)
					stroke([at + h * 0.18, at + h * 0.60], s.light)
					stroke([at + u * 0.33, at + u * 0.59], s.mid)
			"rune":
				var l := p - h * 0.75
				var b := p + h * 0.75
				stroke([p + u, b, p - u, l, p + u], s.mid, 4)
				stroke([p + u, b, p - u, l, p + u], s.accent, 2)
				stroke([l, p - u * 0.25, p + u * 0.27, b], WHITE)
			_:
				var star := PackedVector2Array()
				for i in 8:
					star.append(p + u.rotated(TAU * i / 8.0) * (1.0 if i % 2 == 0 else 0.41))
				facets(star, s.light, s.shade)
				for i in range(0, 8, 2):
					facets([p, star[i], star[i+1]], s.accent)
				stroke([p - u * 0.62, p + u * 0.72], WHITE)
				stroke([p - h * 0.64, p + h * 0.64], WHITE)
				point(p, WHITE, 3)

	func carve() -> void:
		var center := Vector2(24, 24)
		match s.shape:
			"bolt":
				var tip := Vector2(30, 17)
				facets([Vector2(7, 39), Vector2(20, 24), Vector2(12, 23), tip - Vector2(0, 4),
						tip + Vector2(5, 2), Vector2(24, 35), Vector2(24, 28)], s.mid, s.shade)
				glow([Vector2(8, 39), Vector2(22, 28), tip], 2)
				stroke([Vector2(14, 23), tip], s.light, 2)
				stroke([Vector2(17, 38), Vector2(29, 27)], s.accent)
				mark(tip, 10)
			"beam":
				var axis := Vector2(0.77, -0.64)
				var source := Vector2(15, 31)
				var end := Vector2(40, 10)
				stroke(curve(source, Vector2(6, 12), axis.angle()), s.mid, 4)
				stroke(curve(source, Vector2(6, 12), axis.angle()), s.accent, 2)
				for sign_value: float in [-1, 1]:
					var v := axis.orthogonal() * 6 * sign_value
					stroke([source + v, end + v * 0.6], s.light, 2)
				glow([source, end], 3)
				stroke([source, end], WHITE)
				mark(source, 6)
				glint(end, 3)
			"fan":
				var base := Vector2(24, 37)
				for i in [-2, 2, -1, 1, 0]:
					var ray := Vector2.UP.rotated(float(i) * 0.49)
					var wing := ray.orthogonal() * 5.2
					var head := base + ray * (30 - absi(i) * 3.8)
					facets([base, head * 0.68 + base * 0.32 + wing, head,
						head * 0.68 + base * 0.32 - wing], s.mid, s.shade)
					stroke([base, head], s.accent, 2)
					stroke([head, head - ray * 5], WHITE)
				mark(base - Vector2(0, 3), 7)
			"ring":
				glow(curve(center, Vector2(16, 16)), 2)
				stroke(curve(center, Vector2(11, 11)), s.mid, 2)
				for i in 4:
					var axis := Vector2.RIGHT.rotated(i * PI * 0.5)
					jewel(center + axis * 15, 3)
				mark(center, 8)
			"field":
				var basin := Vector2(24, 32)
				glow(curve(basin, Vector2(16, 6)), 2)
				stroke(curve(basin, Vector2(9, 3)), s.light, 2)
				for i in [-1, 0, 1]:
					var p := basin + Vector2(i * 10, 0)
					var dir := Vector2(i * 2, -6)
					glow([p, p + dir, p + Vector2(-i * 2, -11), p + dir * 3], 1)
				mark(Vector2(24, 16), 9)
			"chain":
				var a := Vector2(11, 33)
				var b := Vector2(23, 20)
				var c := Vector2(36, 15)
				var line := PackedVector2Array([a, Vector2(11, 18), b, Vector2(27, 32), c])
				stroke(line, s.shade, 7)
				stroke(line, s.mid, 5)
				stroke(line, s.accent, 3)
				stroke(line, WHITE)
				for p in [a, c]:
					jewel(p, 6.0)
				mark(b, 7.0)
			"orbit":
				var orbit := curve(center, Vector2(20, 8), -0.72)
				glow(orbit, 1)
				stroke(curve(center, Vector2(20, 9), 0.72), s.mid, 2)
				mark(center, 10)
				stroke(orbit.slice(0, 18), s.accent, 2)
				for i in [2, 13, 23]:
					jewel(orbit[i], 4)
			"sigil":
				var apex := Vector2(24, 40)
				var left := Vector2(8, 12)
				var right := Vector2(39, 12)
				stroke([apex, left, right, apex], s.mid, 5)
				stroke([apex, left, right, apex], s.accent, 2)
				stroke([Vector2(11, 32), Vector2(24, 7), Vector2(37, 32), Vector2(11, 32)], s.light, 2)
				for p in [apex, left, right]:
					jewel(p, 3)
				mark(Vector2(24, 22), 7)
			"trail":
				glow([Vector2(8, 37), Vector2(21, 34), Vector2(31, 26), Vector2(34, 14)], 2)
				stroke([Vector2(9, 32), Vector2(18, 29), Vector2(25, 22), Vector2(28, 13)], s.light, 2)
				stroke([Vector2(18, 39), Vector2(29, 35), Vector2(37, 24)], s.mid, 2)
				for at in [Vector2(12, 24), Vector2(16, 16), Vector2(22, 12)]:
					jewel(at, 2.4)
				mark(Vector2(32, 15), 8)
			"ward":
				var rim := PackedVector2Array([Vector2(24, 6), Vector2(38, 12), Vector2(37, 26),
						Vector2(33, 33), Vector2(24, 41), Vector2(15, 33), Vector2(11, 26), Vector2(10, 12)])
				facets(rim, s.mid, INK)
				rim.append(rim[0])
				stroke(rim, s.accent, 2)
				for i in rim.size():
					rim[i] = center.lerp(rim[i], 0.79)
				facets(rim, s.shade, s.light)
				stroke([Vector2(24, 13), Vector2(24, 33)], s.mid, 5)
				stroke([Vector2(15, 22), Vector2(33, 22)], s.mid, 5)
				mark(Vector2(24, 22), 9)
		# The lower inlay repeats the chosen flight stroke on every badge.
		match s.trail:
			"ribbon":
				stroke([Vector2(16, 44), Vector2(24, 42), Vector2(32, 44)], s.light)
			"helix":
				for j in [-1, 1]:
					stroke([Vector2(18, 43 - j), Vector2(24, 43 + j), Vector2(30, 43 - j)], s.accent)
			"lightning":
				stroke([Vector2(18, 44), Vector2(25, 42), Vector2(22, 44), Vector2(30, 42)], s.accent)
			_:
				for x in [18, 24, 30]:
					point(Vector2(x, 43), s.light, 2)
