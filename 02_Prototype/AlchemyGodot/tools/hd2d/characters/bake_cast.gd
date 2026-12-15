extends SceneTree
## Atlas compiler for the HD-2D cast. The PNGs in ArtSource are untouched.
## Run with Godot 4.7.2, see 05_Art/ArtSource/HD2D/Characters/README.md.

const HERO := Vector2i(160, 112)
const MOB := Vector2i(96, 96)
const BOSS := Vector2i(128, 128)
const NPC_NAMES := ["npc_captain_down_idle", "npc_villager_01", "npc_guard_stay", "npc_raziel_bench"]
const BOSS_HEIGHTS := {"source": 99, "weaver": 84, "spore": 94, "dusk": 87, "king": 105}
const MOB_HEIGHTS := {"skeleton": 61, "bat": 42, "spider": 43, "wolf": 55, "slime": 39, "mushroom": 53, "water_spirit": 62}

# Hand-picked ramps keep the same reds, brass, ivory, skin and hair across poses.
const COMMON := [
	"201728", "2b1c32", "3b2435", "502c35", "683939", "865044", "a66950", "ce8c58",
	"edb976", "edc0a1", "ffdbb8", "ffead1", "fff7dc", "fff8f6",
	"43304b", "61405b", "815570", "a9798b", "c497a5", "dfb9bf", "f4d7d8", "ffece7",
	"561c35", "7f213a", "a02b45", "c73449", "e95043", "ff7950", "ffb28a",
	"7d442d", "b35c2d", "dc8e31", "f5bd68", "ffe5a0", "ffefb5",
	"302840", "4d415b", "6b6078", "8c8092", "b7a4a7", "d6c4bf",
	"36402f", "65622b", "90802e", "bec24c", "ebdd83",
]
const COOL := [
	"10283c", "12394c", "16556d", "187b83", "218fad", "29b9c4", "49dbd5",
	"89dfce", "bef6de", "eaffee", "267d69", "246050", "658648", "9cba64",
	"3c2855", "583871", "7b4590", "a964c2", "db85e2", "ffb9e7", "fff3ff",
	"272844", "393d57", "4d5573", "798aa0", "a8bcc2", "c3dbd7",
]
var _project: String
var _src: String
var _dst: String
var _palette: Array[Color] = []
var _lookup: Dictionary[int, Color] = {}
var _errors := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_project = ProjectSettings.globalize_path("res://")
	for arg in args:
		if arg.begins_with("--cast-root="):
			_project = arg.trim_prefix("--cast-root=").replace("\\", "/")
	_src = _project.path_join("../../05_Art/ArtSource/HD2D/Characters").simplify_path()
	_dst = _project.path_join("art/hd2d/characters")
	if not DirAccess.dir_exists_absolute(_src):
		push_error("Missing source directory: " + _src)
		quit(1)
		return
	for hex in COMMON + COOL:
		_palette.append(Color(hex))
	_town()
	_bosses()
	_lilita()
	_enemies()
	_dummy()
	print("HD2D cast bake complete, %d errors" % _errors)
	quit(1 if _errors else 0)


func _save(atlas: Image, name: String) -> void:
	var path := _dst.path_join(name + ".png").simplify_path()
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK or atlas.save_png(path) != OK:
		_errors += 1
		push_error("Could not save " + path)


func _input(name: String) -> Image:
	var path := _src.path_join(name + ".png")
	if not FileAccess.file_exists(path):
		push_error("Missing source " + path)
		_errors += 1
		return null
	var source := Image.load_from_file(path)
	if not source or source.detect_alpha() == Image.ALPHA_NONE:
		push_error(path + " needs a transparent background")
		_errors += 1
		return null
	source.convert(Image.FORMAT_RGBA8)
	return source


func _frame(source: Image, count: Vector2i, frame: int, custom := Rect2i()) -> Image:
	var cell := Vector2(source.get_size()) / Vector2(count)
	var origin := Vector2(frame % count.x, floori(float(frame) / count.x)) * cell
	var box := Rect2i(Vector2i(origin.round()), Vector2i((origin + cell).round() - origin.round()))
	if custom.has_area():
		box = custom
	var tile := source.get_region(box)
	# Ignore translucent background fringe when computing the anchor.
	var data := tile.get_data()
	var min_x := box.size.x
	var min_y := box.size.y
	var max_x := -1
	var max_y := -1
	for y in box.size.y:
		for x in box.size.x:
			if data[(y * box.size.x + x) * 4 + 3] > 146:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	var bounds := Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
	if not bounds.has_area():
		_errors += 1
		push_error("No figure inside cell %d" % frame)
		return tile
	return tile.get_region(bounds)


func _snap(pixel: Color) -> Color:
	# Quantize the cache key first. This lookup runs only in the offline bake.
	var key := ((pixel.r8 >> 2) << 12) | ((pixel.g8 >> 2) << 6) | (pixel.b8 >> 2)
	if _lookup.has(key):
		return _lookup[key]
	var best := INF
	var chosen := Color.BLACK
	for value in _palette:
		var r := pixel.r - value.r
		var g := pixel.g - value.g
		var b := pixel.b - value.b
		var distance := r*r*0.31 + g*g*0.43 + b*b*0.26
		if distance < best:
			best = distance
			chosen = value
	_lookup[key] = chosen
	return chosen


func _ink(tile: Image, h: int, max_width: int) -> Image:
	var w := mini(max_width, roundi(float(h) * tile.get_width() / tile.get_height()))
	# Lanczos reduction resolves sub-pixel detailing once. Re-ink on the native
	# sprite grid, so rendering uses opaque texels and nearest sampling only.
	tile.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var drawn := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var c := tile.get_pixel(x, y)
			if c.a < 0.51:
				continue
			var edge := x == 0 or x + 1 == w or y == 0 or y + 1 == h \
				or tile.get_pixel(x - 1, y).a < 0.51 or tile.get_pixel(x + 1, y).a < 0.51 \
				or tile.get_pixel(x, y - 1).a < 0.51 or tile.get_pixel(x, y + 1).a < 0.51
			drawn.set_pixel(x, y, Color("241d31") if edge else _snap(c))
	return drawn.get_region(drawn.get_used_rect())


func _stamp(out: Image, sprite: Image, cell: Vector2i, col: int, row: int, baseline: int, dx := 0) -> void:
	var x := floori((cell.x - sprite.get_width()) * 0.5) + dx
	var y := baseline - sprite.get_height()
	if x < 0 or x + sprite.get_width() > cell.x or y < 0 or baseline > cell.y:
		_errors += 1
		push_error("Cell overflow %s, sprite %s" % [cell, sprite.get_size()])
		return
	out.blit_rect(sprite, Rect2i(Vector2i.ZERO, sprite.get_size()), Vector2i(cell.x * col + x, cell.y * row + y))


func _town() -> void:
	var source := _input("town")
	if not source:
		return
	for n in 4:
		var sheet := Image.create_empty(640, 112, false, Image.FORMAT_RGBA8)
		for frame in 4:
			var image := _frame(source, Vector2i(4, 4), n * 4 + frame)
			var h: int = [86, 90, 95, 87][frame] if n == 3 else [100, 102, 100, 100][frame]
			var feet: int = [104, 106, 104, 102][frame] if n == 3 else 103
			_stamp(sheet, _ink(image, h, 128), HERO, frame, 0, feet, -3 if n == 1 else 0)
		_save(sheet, "../../village_hd/npcs/hd2d/" + NPC_NAMES[n])


func _bosses() -> void:
	for id: String in BOSS_HEIGHTS:
		var source := _input(id)
		if not source:
			continue
		var base := Image.create_empty(512, 128, false, Image.FORMAT_RGBA8)
		var reaction := Image.create_empty(640, 256, false, Image.FORMAT_RGBA8)
		var ratio := float(BOSS_HEIGHTS[id]) / _frame(source, Vector2i(4, 3), 0).get_height()
		for frame in 12:
			# Bat closes its eyes in the first fall pose, so reverse this pair.
			var idx := 15 - frame if id == "dusk" and frame in [7, 8] else frame
			var strip := _frame(source, Vector2i(4, 3), idx)
			var image := _ink(strip, roundi(ratio * strip.get_height()), 122)
			if frame < 4:
				_stamp(base, image, BOSS, frame, 0, 115)
			elif frame < 7:
				_stamp(reaction, image, BOSS, frame - 4, 0, 115)
			else:
				_stamp(reaction, image, BOSS, frame - 7, 1, 115)
		_save(base, "boss/" + id)
		_save(reaction, "boss/" + id + "_react")


func _lilita() -> void:
	var idle := _input("lilita-idle")
	var walk := _input("lilita-walk")
	var fall := _input("lilita-fall")
	if not idle or not walk or not fall:
		return
	# Nonuniform gutters need custom cuts to keep the silver curls intact.
	const WX := [0, 280, 525, 768, 1008, 1250, 1536]
	const WY := [0, 245, 498, 755, 1024]
	const HURT := {0: 10, 2: 11, 3: 12, 4: 13, 6: 14, 7: 15}
	var sheet := Image.create_empty(960, 2464, false, Image.FORMAT_RGBA8)
	for row in 8:
		var direction := row % 4
		var walking := row >= 4
		for col in (6 if walking else 4):
			var cell: Image
			if walking:
				var box := Rect2i(WX[col], WY[direction], WX[col + 1] - WX[col], WY[direction + 1] - WY[direction])
				cell = _frame(walk, Vector2i(6, 4), direction * 6 + col, box)
			else:
				cell = _frame(idle, Vector2i(4, 4), direction * 4 + col)
			var h: int = [101, 103, 102, 101, 103, 102][col] if walking else [102, 103, 102, 100][col]
			var dx: int = [-4, 4, 0, -4][direction]
			var image := Image.create_empty(HERO.x, HERO.y, false, Image.FORMAT_RGBA8)
			_stamp(image, _ink(cell, h, 117), HERO, 0, 0, 106, dx)
			if row in [4, 5]:
				_stride(image, col, row == 5)
			elif walking:
				_profile_stride(image, col, row == 7)
			# Rightward strides extend well beyond the planted foot. Anchor
			# the head to a two-pixel sway instead of re-centering each pose.
			var sway: int = [0, -3, -1, 1, -3, -3][col] if row == 7 else 0
			var bounds := image.get_used_rect()
			var origin := bounds.position + Vector2i(col * HERO.x + sway, 0)
			if HURT.has(row):
				var hit := image.duplicate() as Image
				var settle := image.duplicate() as Image
				_eyes(image, row, col, 0)
				_eyes(hit, row, col, 1)
				_eyes(settle, row, col, 2)
				sheet.blit_rect(hit, bounds, origin + Vector2i(0, HURT[row] * HERO.y))
				sheet.blit_rect(settle, bounds, origin + Vector2i(0, (HURT[row] + 6) * HERO.y))
				if row == 0:
					sheet.blit_rect([image, hit, settle, image][col], bounds, origin + Vector2i(0, 8 * HERO.y))
			sheet.blit_rect(image, bounds, origin + Vector2i(0, row * HERO.y))
	for col in 6:
		var box := Rect2i()
		if col == 3:
			# Keep the upright staff and discard the loose branch on the left.
			box = Rect2i(0, 512, 512, 512)
			fall.fill_rect(Rect2i(0, 865, 152, 106), Color.TRANSPARENT)
		var cell := _frame(fall, Vector2i(3, 2), col, box)
		var height: int = [103, 97, 88, 78, 65, 54][col]
		_stamp(sheet, _ink(cell, height, 125), HERO, col, 9, 106)
	_save(sheet, "lilita")


# Small hand-painted clusters for the iris, lashes, hose, buckles and soles.
# The original transparent sheets stay intact. All coordinates are in a
# single 160 × 112 frame, before the game scales it to screen pixels.
const INKS := {
	"K": Color("241d31"), "P": Color("3b2435"), "N": Color("502c35"),
	"C": Color("683939"), "L": Color("865044"), "H": Color("a66950"),
	"B": Color("ce8c58"), "G": Color("f5bd68"), "Y": Color("ffe5a0"),
	"I": Color("561c35"), "R": Color("a02b45"), "T": Color("e95043"),
	"w": Color("fff8f6"), "e": Color("ffece7"), "a": Color("ffdbb8"),
	"s": Color("edc0a1"), "b": Color("dfb9bf"), "m": Color("c497a5"),
}


func _pixels(image: Image, x: int, y: int, brush: Array, mirror := false) -> void:
	for j in brush.size():
		var line: String = brush[j]
		for i in line.length():
			var tag := line[i]
			if tag != ".":
				var u := i - line.length() / 2
				image.set_pixel(x + (-u if mirror else u), y + j, INKS[tag])


func _eyes(image: Image, row: int, col: int, expression: int) -> void:
	# Centers of both pupils (one for a profile) and their shared height.
	# The blink in the third idle pose is already drawn in the source.
	if expression == 0 and row < 4 and col == 2:
		return
	const EYES := {
		0: [[73, 87, 43], [74, 87, 41], [72, 87, 44], [73, 87, 45]],
		2: [[71, 0, 42], [72, 0, 40], [72, 0, 42], [71, 0, 44]],
		3: [[95, 0, 41], [95, 0, 40], [94, 0, 42], [95, 0, 43]],
		4: [[75, 88, 41], [75, 88, 39], [73, 86, 40], [73, 86, 41], [75, 88, 40], [75, 88, 41]],
		6: [[72, 0, 41], [70, 0, 39], [69, 0, 39], [69, 0, 40], [69, 0, 39], [69, 0, 40]],
		7: [[96, 0, 38], [100, 0, 37], [98, 0, 38], [95, 0, 39], [101, 0, 37], [101, 0, 38]],
	}
	const FRONT := ["KKKKK", "PwKII", "IwKIR", "RIKIR", "RIRRT", "RTRTe", ".CTC."]
	const SIDE := ["KKK", "wKI", "IKR", "RIR", "RTR", ".T."]
	const SQUEEZE := [
		".sssss.", "ssaaaas", "aPPaaaa", "aNKKPaa",
		"aaaNKKP", "aaPKPaa", "aPKaaaa", "bsaaaas", ".saaaa.",
	]
	const RECOVER := [
		".sssss.", "ssaaaas", "aaaaaaa", "aaaaaaa",
		"NPaaaaa", "aKKKKKP", "aasPPsa", "bsaaaas", ".saaaa.",
	]
	var eyes: Array = EYES[row][col]
	for n in (1 if eyes[1] == 0 else 2):
		if expression == 0:
			_pixels(image, eyes[n], eyes[2] - 3, FRONT if eyes[1] else SIDE)
		else:
			_pixels(image, eyes[n], eyes[2] - 4, SQUEEZE if expression == 1 else RECOVER, n == 1 or row % 4 == 2)


func _stride(image: Image, col: int, back: bool) -> void:
	# The source favors the same leading foot in both half cycles. Redraw
	# the two contacts, passing step and lifted boot under the moving hem.
	const GROUNDED := [
		".PssssssmP.", ".PebbeeesP.", ".PeweeewsP.", ".PewweeesP.",
		".PeeeebbmP.", ".PbbbbmmmP.", ".PNCCCCNNP.", ".KHLHHLLCK.",
		".KLLLLLCCK.", ".KCCLLCCNK.", ".KNNNNNNPK.", ".KHHHLLCCK.",
		".PCLLLCCNK.", ".PNCLCCNNP.", "KCLLLLCCNK.", "KLHLHLLCCNK",
		"KHLLLCCCCNK", "KCLCCCNNNPK", ".KPPPPPPPK.", "..KKKKKKK..",
	]
	const HEEL := [
		".KLLHLLCCK.", ".KLLHLLCCK.", ".KCLLLCCNK.", ".KCLLLCCNK.",
		".KNCCCNNPK.", ".KNNNNNNPK.", "KPNPPPPPPPK", "KPNNNNNNPPK",
		"KPNNNNNNPPK", ".KPPPPPPPK.", "..KKKKKKK..",
	]
	const TRAILING := [
		"KmmmmmmbK", "KbmmmmmbK", "KmmmmbbmK", "KNCCCCCNK",
		"KCCLLLCCK", "KNNCCCNPK", "KCCCCCCNK", "KCCCCCNNK",
		"KNNNNNNPK", "KPPPPPPPK", ".KKKKKKK.",
	]
	const PASSING := [
		"KmmmbbmmK", "KbbbbbbmK", "KebbeebmK", "KbbbbbbmK",
		"KNNCCCNNK", "KCLLLLCCK", "KNCCLLCNK", "KNNNNNNPK",
		"KLLLLCCNK", "KLLLCCCNK", "KCCCCCNNK", "KNNNNNNPK",
		"KPPPPPPPK", ".KKKKKKK.",
	]
	const LIFTED := [
		".KbbbeebmK.", ".KeweeeemK.", ".KebbeebmK.", ".KNNCCCNNK.",
		".KLLLLCCNK.", ".KCLLCCCNK.", ".KNNNNNNPK.", ".KHLHLLCCK.",
		".KLLLLCCNK.", "KPNNNNNNNPK", "KPNPPPPPPPK", "KPNNPPPNPPK",
		"KPNNNNNNPPK", "KPPPPPPPPPK", ".KPPPPPPPK.", "..KKKKKKK..",
	]
	# The staff moves close to the boots on the last front-facing pose.
	image.fill_rect(Rect2i(70, 89, 24, 17), Color.TRANSPARENT)
	image.fill_rect(Rect2i(68 if back else 70, 93, 25, 13), Color.TRANSPARENT)
	if back and col == 5:
		image.fill_rect(Rect2i(69, 90, 1, 3), Color.TRANSPARENT)
	var hip: int = [81, 81, 81, 82, 81, 80][col] if back else [81, 81, 80, 80, 81, 81][col]
	var side := -1 if col < 3 else 1
	var planted := hip + side * 5
	var free := hip - side * (4 if col % 3 == 1 else 5)
	_pixels(image, free, 86, [TRAILING, PASSING, LIFTED][col % 3], side > 0)
	_pixels(image, planted, 86, GROUNDED, side > 0)
	if not back and col % 3 == 2:
		_pixels(image, planted, 83, ["..PeebbsP..", ".PebeeeesP.", ".PeweeeesP.", ".PeeeebbmP."])
	if back:
		_pixels(image, planted, 95, HEEL, side > 0)
	else:
		_pixels(image, planted - 2 * side, 95, ["NGG", "NYB"], side > 0)


func _profile_stride(image: Image, col: int, right: bool) -> void:
	# The near leg is forward on frame 0, then trails on frames 2–4.
	# Preserve the staff and cloak while changing the lighting at crossover.
	if col < 2 or (right and col == 5):
		return
	const NEAR := [
		[Rect2i(80, 86, 15, 20), Rect2i(87, 88, 20, 18)],
		[Rect2i(68, 87, 17, 19), Rect2i(65, 88, 12, 18), Rect2i(72, 87, 18, 19)],
	]
	const FAR := [
		[Rect2i(63, 82, 16, 16), Rect2i(61, 84, 15, 20), Rect2i(72, 84, 17, 22), Rect2i(73, 86, 22, 20)],
		[Rect2i(91, 78, 16, 15), Rect2i(91, 84, 26, 21), Rect2i(91, 81, 18, 21)],
	]
	_leg_light(image, FAR[int(right)][col - 2], false)
	if col - 2 < NEAR[int(right)].size():
		_leg_light(image, NEAR[int(right)][col - 2], true)
		const STRAPS := [
			[Vector2i(88, 95), Vector2i(97, 95)],
			[Vector2i(76, 96), Vector2i(68, 96), Vector2i(79, 97)],
		]
		var pin: Vector2i = STRAPS[int(right)][col - 2]
		_pixels(image, pin.x, pin.y, ["NCCNN", "LLGBC", "HLLCC"], right)
	elif col == 4:
		_pixels(image, 88, 86, [
			"...PmmmmmmP....", "...PbbbeebmP...", "....PeweeebP...", "....PewweebmP..",
			".....PeeebmNP..", ".....PbNNCLLK..", "......KLLHHLLK.", "......KCLLLLCK.",
			"......KGCCCLCK.", ".....KLLLCCCNK.", "....KHHLLCCNPK.", "...KHLCCNNPPK..",
			"...KCCNNPPKK...", "...KNNPPKK.....", "....KKKK.......",
		])
	else:
		_pixels(image, 71, 83, [
			"..PmmmsssssmP..", ".PbbbeeeeebmP..", ".PeeewweeeemP..", ".PewwwwweebmP..",
			"..PeweeeebbmP..", "..PeeebmNNNNP..", "...PbbNNLHLLK..", "...KCLHHLLLCK..",
			"....KLLLCCLCK..", "....KNLLCGCNK..", "....KLLCCNPNK..", "...KLHLLCCNPK..",
			"..KHHLLCCNPK...", "..KHLLCCNPK....", "..KCCNNPPK.....", "...KPPKKK......",
			"....KK.........",
		])


func _leg_light(image: Image, area: Rect2i, near: bool) -> void:
	const STOPS := [26, 36, 50, 70, 96, 130, 170, 215, 256]
	const LIGHT := ["P", "N", "C", "H", "s", "e", "e", "w", "w"]
	const SHADOW := ["K", "P", "P", "N", "N", "C", "L", "H", "m"]
	var ramp := LIGHT if near else SHADOW
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var pixel := image.get_pixel(x, y)
			if pixel.a == 0.0 or pixel.is_equal_approx(INKS.K):
				continue
			for i in STOPS.size():
				if pixel.g8 < STOPS[i]:
					image.set_pixel(x, y, INKS[ramp[i]])
					break


func _enemies() -> void:
	for id: String in MOB_HEIGHTS:
		var source := _input(id + "-run")
		var fall := _input(id + "-react")
		if not source or not fall:
			continue
		var base := Image.create_empty(384, 384, false, Image.FORMAT_RGBA8)
		var reaction := Image.create_empty(576, 192, false, Image.FORMAT_RGBA8)
		var ratio := float(MOB_HEIGHTS[id]) / _frame(source, Vector2i(4, 4), 0).get_height()
		for frame in 16:
			var cell := _frame(source, Vector2i(4, 4), frame)
			var height := roundi(cell.get_height() * ratio)
			_stamp(base, _ink(cell, height, 89), MOB, frame % 4, frame / 4, 82)
		# Source rows are front, side, back. Runtime stores two pairs per
		# direction in separate hit and death strips. Left uses side mirrored.
		var xcuts := [0, 362, 724, 1086, 1448]
		if id == "skeleton":
			xcuts = [0, 367, 716, 1040, 1448]
		elif id == "wolf":
			xcuts = [0, 342, 680, 1040, 1448]
		var scale_factor := float(MOB_HEIGHTS[id]) / _frame(fall, Vector2i(4, 3), 0).get_height()
		for dir_index in 3:
			for col in 4:
				var box := Rect2i(xcuts[col], dir_index * 362, xcuts[col + 1] - xcuts[col], 362)
				var cell := _frame(fall, Vector2i(4, 3), dir_index * 4 + col, box)
				var height := roundi(cell.get_height() * scale_factor)
				_stamp(reaction, _ink(cell, height, 89), MOB, dir_index * 2 + col % 2, col / 2, 82)
		_save(base, "mobs/" + id)
		_save(reaction, "mobs/" + id + "_react")


func _dummy() -> void:
	var source := _input("dummy")
	if not source:
		return
	var sheet := Image.create_empty(48, 56, false, Image.FORMAT_RGBA8)
	var sprite := _ink(_frame(source, Vector2i.ONE, 0), 52, 46)
	_stamp(sheet, sprite, Vector2i(48, 56), 0, 0, 54)
	_save(sheet, "dummy")
