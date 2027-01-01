extends "res://scripts/hd2d/timber.gd"
## Moving accessories for the granary. Build each rigid part once, in metres.
const GOLD := Color("#dda047")
const SUN := Color("#f9cf68")
const WALNUT := Color("#56323a")
const EMBER := Color("#ffb75e")


static func standard(st: SurfaceTool) -> void:
	# Folded oxblood cloth suspended by a brass-tipped rod. The long sides
	# articulate the fork in the hem even in the distant courtyard framing.
	box(st, Vector3.ZERO, Vector3(1.24, .042, .042), WALNUT)
	box(st, Vector3(0, -.19, -.38), Vector3(.068, .064, .81), WALNUT)
	box(st, Vector3(0, -.095, -.036), Vector3(.075, .22, .072), GOLD, 0, Vector3.UP, true)
	for side: float in [-1, 1]:
		box(st, Vector3(.62 * side, 0, 0), Vector3.ONE * .075, GOLD, PI * .25, Vector3.BACK, true)
	for i in range(-8, 9):
		var height := 1.58 + .038 * absf(i)
		var fold := cos(i * 1.19)
		var x := i * .053
		var z := .026 * fold
		var shade := Color("#8d1d39").lerp(Color("#bb3742"), .48 + .43 * fold)
		box(st, Vector3(x, -.5 * height, z), Vector3(.054, height, .034), shade)
		if absi(i) == 7:
			box(st, Vector3(x, -.5 * height, z + .022), Vector3(.022, height - .08, .016), GOLD)
		box(st, Vector3(x, .07 - height, z + .022), Vector3(.054, .04, .016), GOLD)
	box(st, Vector3(0, -.86, .053), Vector3(.036, 1.02, .021), GOLD)
	for row in 4:
		for side: float in [-1, 1]:
			var at := Vector3(.097 * side, -.5 - row * .18, .057)
			box(st, at, Vector3(.088, .228, .038), SUN if side < 0 else GOLD, -side * .78)
	box(st, Vector3(0, -.28, .057), Vector3(.118, .181, .04), SUN, PI * .25)


static func window(st: SurfaceTool) -> void:
	box(st, Vector3(0, .29, 0), Vector3(.455, .58, .078), WALNUT)
	for row in 3:
		for col in 3:
			var at := Vector3((col - 1) * .13, .121 + row * .17, .046)
			box(st, at, Vector3(.109, .148, .027), EMBER.lerp(SUN, row * .33), 0, Vector3.UP, false, true)
	box(st, Vector3(0, .026, .028), Vector3(.51, .055, .14), Color("#a6623e"))


static func cane(st: SurfaceTool) -> void:
	# The landlord taps the brass ferrule twice before stepping into the yard.
	box(st, Vector3(0, .27, 0), Vector3(.041, .49, .041), Color("#a05236"))
	box(st, Vector3(0, .051, 0), Vector3(.077, .10, .074), WALNUT)
	box(st, Vector3(0, .016, 0), Vector3(.074, .033, .074), GOLD, 0, Vector3.UP, true)
	box(st, Vector3(0, .48, 0), Vector3(.19, .082, .077), GOLD, 0, Vector3.UP, true)
	box(st, Vector3(.126, .706, -.143), Vector3(.176, .449, .169), Color("#4a1836"), -.57)
	box(st, Vector3(.023, .58, -.069), Vector3(.197, .1, .171), Color("#8b2344"), -.32)
	for i in 4:
		box(st, Vector3(i * .041 - .062, .513 + sin(i) * .016, .027),
				Vector3(.043, .084, .098), SUN if i < 2 else GOLD, -.15)


static func bundle(st: SurfaceTool) -> void:
	for i in range(-3, 4):
		var x := i * .049
		var tilt := -.18 * i
		box(st, Vector3(x, .266, 0), Vector3(.049, .54, .13), GOLD, tilt)
		box(st, Vector3(2 * x, .55 - .028 * absi(i), .004), Vector3(.065, .172, .134),
				SUN if i % 2 else Color("#db8836"), tilt)
	for i in 3:
		box(st, Vector3(0, .214 + i * .026, 0), Vector3(.342, .026, .16),
				Color("#9b572c") if i == 1 else WALNUT)


static func sacks(st: SurfaceTool) -> void:
	for row in 3:
		for col in 2:
			var at := Vector3((col - .5) * .319, .08 + row * .153, 0)
			at.x += sin(row * 4 + col) * .024
			box(st, at, Vector3(.302, .136, .33), Color("#b87a44"))
			box(st, at + Vector3.UP * .005, Vector3(.27, .155, .365), Color("#d69554"))
			box(st, at + Vector3(0, .01, .183), Vector3(.25, .026, .019), Color("#f2c16d"))


static func ear(st: SurfaceTool) -> void:
	box(st, Vector3(0, .154, 0), Vector3(.018, .31, .017), Color("#ad6639"))
	for side: float in [-1, 1]:
		box(st, Vector3(side * .039, .219, 0), Vector3(.022, .159, .025), GOLD, -side * .46)
		for i in 4:
			box(st, Vector3(.016 * side, .316 + i * .034, .006 * side),
					Vector3(.027, .054, .036), SUN if i % 2 else GOLD, -side * .52)
	box(st, Vector3(0, .46, 0), Vector3(.026, .068, .024), SUN)


static func grain(st: SurfaceTool) -> void:
	box(st, Vector3.ZERO, Vector3(.014, .034, .011), SUN, 0, Vector3.UP, false, true)
