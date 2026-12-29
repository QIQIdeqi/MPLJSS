extends RefCounted
## Suspended glass and its broken edges share a small pixel sheet. PixelFX
## supplies the light, ground glyph, pulse and streaks (art/vfx/distillery).
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
enum Cut { JEWEL, SPLIT, ARC, GLINT, CHIP, COUNT }
enum Hue { ICE, VIOLET, MINT, GOLD, COUNT }
const HUES := [Hue.ICE, Hue.ICE, Hue.ICE, Hue.MINT, Hue.VIOLET, Hue.ICE, Hue.VIOLET, Hue.ICE, Hue.MINT, Hue.GOLD]
const PALETTE := {
	"d":Color("26336f"), "b":Color("3751b6"), "v":Color("7169db"),
	"a":Color("209ce6"), "t":Color("48dcfa"), "c":Color("afffff"),
	"w":Color("ffffff"), "g":Color("ffdf91"), "y":Color("fff6cc"),
}
const JEWEL := [
	"       w",
	"       w",
	"      cwt",
	"      wct",
	"     cwctb",
	"     wtcab",
	"    cwtcaab",
	"    wttcatb",
	"   cwttcttcb",
	"   wtttctwcb",
	"  cwtatcwcabb",
	"  wtattwwaavb",
	" ctaaawwwavvbd",
	" watcwwywwvvvd",
	"cabwwyygyywwvvd",
	"wwwwwygygywwwww",
	"tvaawyygyywbbbd",
	" tvvawwyywbbbd",
	" cbvvawwwbbvbd",
	"  cbvvawbbvbd",
	"  tcbvbcbvvat",
	"   tcbvcvvat",
	"   ttcbcvvct",
	"    atccvct",
	"    bacwctt",
	"     bawtt",
	"     bawat",
	"      twc",
	"      awc",
	"       w",
	"       c",
]
const SHARD := [
	"        w",
	"       wc",
	"       wc",
	"      wct",
	"     wcct",
	"    wctta",
	"   wcttaa",
	"  wcttaab",
	" wcttaavb",
	"wcttaavb",
	"tctaavvb",
	" taavvbb",
	" tavvbbd",
	"  vvbbd",
	"  vbbd",
	"   bd",
]
static var _sheet: ImageTexture


static func _pixels(img: Image, x: int, y: int, rows: Array) -> void:
	for j in rows.size():
		var line: String = rows[j]
		for i in line.length():
			if line[i] != " ":
				img.set_pixel(x + i, y + j, PALETTE[line[i]])


static func _prepare() -> void:
	if _sheet:
		return
	var img := Image.create(32 * Cut.COUNT, 64 * Hue.COUNT, false, Image.FORMAT_RGBA8)
	_pixels(img, 8, 16, JEWEL)
	_pixels(img, 40, 16, JEWEL)
	_pixels(img, 40, 25, ["          d", "         wd", "       wdd", "       wd",
			"        wd", "    d wdd", "     dd", "     wd", "    wd dd", "  wdd   wd", "  d      d"])
	_pixels(img, Cut.CHIP * 32 + 11, 23, SHARD)
	_pixels(img, Cut.CHIP * 32 + 22, 26, ["  w", " wt", "wa", "b"])
	_pixels(img, Cut.CHIP * 32 + 5, 36, [" c", "wt", "a", "b"])
	_pixels(img, Cut.CHIP * 32 + 19, 42, ["w", "t"])
	for y in 64:
		for x in 32:
			var point := Vector2(x + .5, y - 31.5)
			var r := point.length()
			var angle := absf(atan2(point.y, point.x))
			var k := 1.0 - smoothstep(.72, 1.46, angle)
			var ink := Color(.16, .58, 1.0, .43 * smoothstep(15.0, 28.0, r) * k)
			if r > 28.5:
				ink = Color(.27, .67, 1.0, .42 * (1.0 - smoothstep(28.5, 32.0, r)) * k)
				if angle > .40 and angle < 1.15 and absf(r - 31.0) <= .54:
					ink = Color("a4f7ffc0")
			elif r > 27.2:
				ink = Color(.83, 1.0, 1.0, k)
			elif r > 25.8:
				ink = Color(.24, .76, 1.0, k * .89)
			elif r > 24.1 and angle < .86:
				ink = Color(.23, .36, .98, k * .53)
			img.set_pixel(Cut.ARC * 32 + x, y, ink)
			var a := Vector2(x - 16, y - 32).abs()
			var star := Color(.33, .85, 1.0, .66 * (1.0 - smoothstep(1, 8, a.length())))
			if (a.x + .95) * (a.y + .68) < 9.8:
				star = Color.WHITE if a.length() < 6.2 else Color("acffff")
			img.set_pixel(Cut.GLINT * 32 + x, y, star)
	# Vertex colour alone can darken a blue facet but cannot turn it into
	# luminous gold. Keep the palette swaps in rows of the same atlas.
	for y in 64:
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a <= .01:
				continue
			img.set_pixel(x, y + 64 * Hue.VIOLET, Color(.60 * c.r + .40 * c.b, .72 * c.g + .28 * c.r, c.b, c.a))
			img.set_pixel(x, y + 64 * Hue.MINT, Color(c.r, c.b, .76 * c.g + .16 * c.b, c.a))
			img.set_pixel(x, y + 64 * Hue.GOLD, Color(c.b, .79 * c.g + .12 * c.b, .78 * c.r, c.a))
	_sheet = ImageTexture.create_from_image(img)


static func _cut(p, frame: int, pos: Vector3, x: Vector3, y: Vector3, fade: float, dye: Color) -> void:
	var slot: int = p.cursor
	p.quad(0, pos, x * 64.0, y * 64.0, fade, 0, dye, _sheet)
	if slot == p.cursor:
		return
	var card = p.sprites[slot]
	if card.hframes != Cut.COUNT:
		card.hframes = Cut.COUNT
		card.vframes = Hue.COUNT
		if p.world:
			card.material_override = p.HD_ATLAS.sheet(_sheet, Vector2i(Cut.COUNT, Hue.COUNT), card.billboard, card.render_priority)
	card.frame = HUES[p.number - 141] * Cut.COUNT + frame


static func _center(p) -> Vector3:
	var center: Vector3 = p.at(p.position, -5.0) - p.down * 30.0
	if p.world:
		center += p.down.cross(p.right) * 14.0
	return center


static func _color(n: int) -> Color:
	match n:
		142: return Color(.92, .94, 1.15)
		144: return Color(.82, 1.0, 1.0)
		145: return Color(1.0, .94, 1.0)
		147: return Color(1.0, .87, 1.0)
		148: return Color(1.24, .92, 1.05)
		149: return Color(.85, 1.0, .93)
		150: return Color(1.0, 1.0, .96)
	return Color.WHITE


static func _arc(p, center: Vector3, axis: Vector3, span: float, fade: float, dye: Color) -> void:
	var step := span / 28.0
	_cut(p, Cut.ARC, center + axis * 16.0 * step, axis * step, p.normal_axis(axis) * step, fade, dye)


static func _gem(p, pos: Vector3, axis: Vector3, scale: float, fade: float, dye: Color, cracked := false) -> void:
	var along: Vector3 = p.normal_axis(axis)
	_cut(p, Cut.SPLIT if cracked else Cut.JEWEL, pos, axis * scale, along * scale, fade, dye)


static func _star(p, pos: Vector3, scale: float, fade: float, dye: Color) -> void:
	_cut(p, Cut.GLINT, pos, p.right * scale, p.down * scale, fade, dye)


static func compose(p) -> bool:
	if p.number < 141 or p.number > 150 or p.state.get("form") != "guard":
		return false
	_prepare()
	var s: Dictionary = p.state
	var n: int = p.number
	var age: float = p.age
	var tide := sin(4.0 * age)
	var center := _center(p)
	var fade := smoothstep(0.0, .24, float(s.left))
	var start := 1.0 - smoothstep(0.0, .30 if n == 142 else .18, age)
	var span := 34.0 + tide * .92 + start * 14.0
	var scale := 1.0 - .54 * start
	var dye := _color(n)
	var thin: bool = s.phase == 2 or (s.phase == 1 and n == 149)
	var light: bool = s.phase == 1 and n == 150
	if n == 149 and s.reform > age:
		_reform(p, center, fade, dye)
		return true
	if thin:
		scale *= .62
		fade *= .78
	elif n == 142:
		span += 4.0
		scale *= 1.36
		p.floor_stamp(14, p.position, 39.0, fade * .48)
	elif n == 144:
		scale *= .65
		fade *= .84
	elif n == 145:
		scale *= 1.19
	elif n == 146:
		_front(p, center, span + 3.0, scale, fade, dye)
		return true
	elif n == 147:
		span += 2.4 * cos(8.0 * age)
		_pulse(p, center, fade)
	elif n == 148:
		_core(p, center, span, scale, fade, dye)
		return true
	elif light:
		fade *= .69 + .14 * tide
		scale *= .48
		p.floor_stamp(45, p.position, 35.0, .56 * fade, 1.0, 0.0, dye)
	var broken: bool = n == 145 and s.has("cracked") and not thin
	var double: bool = n == 143 and not thin
	for side in [-1.0, 1.0]:
		if double and s.layers == 1 and side < 0.0:
			continue
		var axis: Vector3 = p.right * side
		var height := .11 * tide - .26 * start
		if double:
			height -= .35
		var tilt: Vector3 = axis * cos(height) + p.down * sin(height)
		_arc(p, center, axis, span, fade * (.85 if not thin else .48), dye)
		if n == 144 and not thin:
			_arc(p, center, tilt, span + 4.0 * sin(5.0 * age), fade * .53, dye)
		var pivot := center + tilt * span
		var cracked: bool = broken and (side < 0.0 or s.plate <= s.origin_plate * .5)
		var size := scale * (1.17 if double else 1.0)
		_gem(p, pivot, tilt * side, size, fade, dye, cracked)
		var shine := .55 + .46 * sin(age * 5.2 + side * 1.6)
		_star(p, pivot - p.down * (9.0 * size), .72 * shine, shine * fade, Color.WHITE)
		if cracked:
			var flash := fade * (1.0 - smoothstep(0.0, .16, age - float(s.cracked)))
			p.quad(7, pivot, p.down * 37.0, p.right * 22.0, flash, 0, Color.WHITE, p.EMBER)
			_star(p, pivot, 1.6, flash, Color.WHITE)
		if thin:
			continue
		if n == 147:
			var fork: Vector3 = p.right * side * .91 - p.down * .42
			_gem(p, pivot + fork * 11.0, fork * side, .57 * scale, fade, dye)
		var sweep: float = age * 2.55 + side * 1.57
		for i in 2:
			var angle := (.84 + .22 * sin(sweep)) * (1.0 if i else -1.0)
			var spoke: Vector3 = axis * cos(angle) + p.down * sin(angle)
			var mote := center + spoke * (span + 1.5)
			if n in [142, 147] or i == 0 and not double:
				_gem(p, mote, spoke * side, .38 * scale, fade, dye)
			else:
				_star(p, mote, .57 + .16 * cos(sweep), fade, dye)
	return true


static func _front(p, center: Vector3, span: float, scale: float, fade: float, dye: Color) -> void:
	var axis: Vector3 = p.screen_axis(p.direction)
	var side: Vector3 = p.normal_axis(axis)
	if p.world:
		center += p.down.cross(p.right) * maxf(0.0, axis.dot(p.down)) * 18.0
	_arc(p, center, axis, span, fade, dye)
	_arc(p, center, axis, span + 4.0, fade * .53, dye)
	for i in [-1, 1]:
		var spoke: Vector3 = axis * .75 + side * (.66 * i)
		_gem(p, center + spoke * span, spoke, scale * .69, fade, dye)
	_gem(p, center + axis * span, axis, scale * 1.38, fade, dye)
	_star(p, center + axis * span, .84 + .20 * cos(p.age * 6.0), fade, Color.WHITE)


static func _core(p, center: Vector3, span: float, scale: float, fade: float, dye: Color) -> void:
	var pivot: Vector3 = center - p.down * (span + 12.0 + 2.5 * sin(p.age * 4.0))
	p.quad(44, pivot, p.right * 55.0, p.down * 51.0, fade * .71, 0, dye)
	_gem(p, pivot, p.right, scale, fade, dye)
	for i in [-1, 1]:
		var off: Vector3 = p.right * 14.0 * i + p.down * (4.0 * sin(p.age * 5.0 + i))
		_star(p, pivot + off, .59, fade, dye)


static func _reform(p, center: Vector3, fade: float, dye: Color) -> void:
	var t := smoothstep(0.0, .21, p.state.reform - p.age)
	for i in 6:
		var angle := TAU * i / 6.0 + t * .78
		var axis: Vector3 = p.right * cos(angle) + p.down * sin(angle)
		var offset := axis * (33.0 + t * 35.0)
		if p.world:
			offset += p.down.cross(p.right) * maxf(0.0, offset.dot(p.down) - 30.0) * 1.6
		_gem(p, center + offset, axis, .54 - t * .35, fade * (1.0 - t * .95), dye)


static func _pulse(p, center: Vector3, fade: float) -> void:
	var t := float(p.age - p.state.get("pulse", -1.0)) / .21
	if t >= 1.0:
		return
	var goal: Vector3 = p.at(p.state.contact, 20.0)
	var launch := center.move_toward(goal, minf(25.0, center.distance_to(goal) * .65))
	var line := goal - launch
	p.quad(22, (launch + goal) * .5, line, p.normal_axis(line.normalized()) * 21.0, fade * (1.0 - t))


static func shatter(p) -> void:
	_prepare()
	var t: float = p.phase
	var fly := 1.0 - (1.0 - t) * (1.0 - t)
	var flash := 1.0 - smoothstep(.03, .32, t)
	var center := _center(p)
	var dye := _color(p.number)
	var span: float = p.radius
	p.floor_stamp(45 if p.number == 150 else 14, p.position, span * (.39 + .61 * fly),
			.34 * (1.0 - smoothstep(.21, .68, t)), 1.0, 0.0, dye)
	for i in [-1.0, 1.0]:
		var side: Vector3 = p.right * i
		_arc(p, center, side, 35.0 + fly * 16.0, flash, dye)
		if p.number == 148:
			var open := smoothstep(0.0, .31, t) * PI * .5
			var spoke: Vector3 = side * sin(open) - p.down * cos(open)
			_gem(p, center + spoke * 43.0, spoke, 1.13, 1.0 - smoothstep(.18, .40, t), dye)
		else:
			_star(p, center + side * 34.0, 1.95 * flash, flash, Color.WHITE)
	var count := 12 if float(QUALITY.current().decorative_density) >= .5 else 7
	for i in count:
		var angle := (i + .15) * TAU / count + .13 * sin(i * 14.2)
		var ray := Vector2.from_angle(angle)
		var axis: Vector3 = p.screen_axis(ray)
		var fade := 1.0 - smoothstep(.29, .98 - .11 * (i % 3), t)
		var reach := 29.0 + (span * (.93 + .12 * cos(23.0 * i)) - 29.0) * fly
		# Each chip follows the floor under its own arc, including the near
		# half of the ring, where a screen-space spray would sink into ramps.
		var lift := 29.0 + sin(PI * t) * (5.0 + 13.0 * sin(5.2 * i)) - 26.0 * t * t
		var spot: Vector3 = p.at(p.position + ray * reach, -4.0) - p.down * lift
		var turn := atan2(axis.dot(p.down), axis.dot(p.right)) + t * (1.6 if i % 2 else -2.1)
		var edge: Vector3 = p.right * sin(turn) - p.down * cos(turn)
		var size := (1.26 + .31 * sin(i * 5.2)) * (1.0 - t * .63)
		_cut(p, Cut.CHIP, spot, edge * size, -p.normal_axis(edge) * size, fade, dye)
		if i % 2 == 0:
			if t < .35:
				p.quad(7, spot - axis * 11.0, axis * 32.0, p.normal_axis(axis) * 16.0, flash * .82, i, dye, p.EMBER)
			_star(p, spot + axis * 8.0, .74 + .28 * sin(i + t * 17.0), fade, Color.WHITE)
