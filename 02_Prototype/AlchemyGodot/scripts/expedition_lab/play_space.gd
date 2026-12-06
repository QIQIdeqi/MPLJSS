extends RefCounted
## One authoritative play surface for collision, dash/skills, navigation and maps.
## Partition edges exactly; merge consecutive blocked cells to keep the body count small.

var walkable: Array
var obstacles: Array
var bounds: Rect2

func setup(layout: Dictionary) -> void:
	walkable = layout.walkable
	obstacles = layout.obstacles
	bounds = layout.bounds

func contains(at: Vector2) -> bool:
	for raw: Rect2 in obstacles:
		if raw.has_point(at):
			return false
	for raw: Rect2 in walkable:
		if raw.has_point(at):
			return true
	return false

func clear_at(at: Vector2, radius: float = 0.0) -> bool:
	if not at.is_finite() or not contains(at):
		return false
	if radius <= 0.01:
		return true
	for n in 8:
		if not contains(at + Vector2.from_angle(n * TAU / 8.0) * radius):
			return false
	return true

func clip(from: Vector2, to: Vector2, radius: float = 9.0) -> Vector2:
	var samples := maxi(1, ceili(from.distance_to(to) / 7.0))
	var prev := from
	for i in range(1, samples + 1):
		var p := from.lerp(to, float(i) / samples)
		if not clear_at(p, radius):
			return prev
		prev = p
	return to

func segment_clear(from: Vector2, to: Vector2, radius: float = 9.0) -> bool:
	return clip(from, to, radius).distance_squared_to(to) < 0.5

func solid_rectangles() -> Array[Rect2]:
	var fence := bounds.grow(80)
	var x: Dictionary = {fence.position.x:true, fence.end.x:true}
	var y: Dictionary = {fence.position.y:true, fence.end.y:true}
	for rect: Rect2 in walkable + obstacles:
		x[rect.position.x] = true
		x[rect.end.x] = true
		y[rect.position.y] = true
		y[rect.end.y] = true
	var xx := x.keys()
	var yy := y.keys()
	xx.sort()
	yy.sort()
	var done: Array[Rect2] = []
	var carry: Dictionary = {}
	for j in yy.size() - 1:
		var row: Dictionary = {}
		var run_start := -1
		for i in xx.size():
			var solid := i < xx.size() - 1 and not contains(Vector2((xx[i] + xx[i + 1]) * 0.5, (yy[j] + yy[j + 1]) * 0.5))
			if solid and run_start < 0:
				run_start = i
			if not solid and run_start >= 0:
				var id := Vector2i(run_start, i)
				var rect: Rect2 = carry.get(id, Rect2(xx[run_start], yy[j], xx[i] - xx[run_start], 0.0))
				rect.size.y += yy[j + 1] - yy[j]
				row[id] = rect
				run_start = -1
		for id in carry:
			if not row.has(id):
				done.append(carry[id])
		carry = row
	for rect: Rect2 in carry.values():
		done.append(rect)
	return done
