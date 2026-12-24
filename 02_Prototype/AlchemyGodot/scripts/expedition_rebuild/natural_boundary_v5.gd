extends RefCounted
## Derive chunk-local terrain classes and grove anchors from the final collision mask.
const SEAM_DEPTH := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd").APERTURE_DEPTH
const ROCK := 1
const BANK := 2
const ROOTS := 3
const GORGE := 4
const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const CARDINAL := [Vector2i(0,1), Vector2i(0,-1), Vector2i(1,0), Vector2i(-1,0)]

var size: Vector2i
var cell: float
var origin: Vector2
var unit: float
var kind := PackedByteArray()
var distance := PackedByteArray()
var thickets := PackedVector3Array()
var flora_budget: int

# Relief scale and maximum groves per biome.
const PROFILES := {
	"plain": [0.80, 5],
	"valley": [1.03, 4],
	"canyon": [1.14, 2],
	"maze": [0.65, 14],
	"fishbone": [0.94, 3],
	"three_yards": [0.91, 4],
	"reinforcement_keep": [1.15, 2],
}


static func voxel_mask(chunk: Dictionary, wet: PackedFloat32Array, scale: float) -> Dictionary:
	var source := new()
	source._prepare_mask(chunk, wet, scale)
	source._build_groves(chunk.seed)
	return {"groves":source.thickets, "art_types":source.kind, "distance":source.distance}


func _prepare_mask(chunk: Dictionary, wet: PackedFloat32Array, scale: float) -> void:
	size = chunk.grid.size
	cell = chunk.grid.cell_size
	origin = chunk.grid.origin
	unit = scale
	var biome: String = "canyon" if chunk.get("canyon",false) else chunk.biome
	var profile: Array = PROFILES.get(biome, PROFILES.plain)
	flora_budget = profile[1]
	_classify(chunk, wet)
	_distance_field()
	_clear_landmarks(chunk)


func _build_groves(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([origin, seed_value, "boundary flora"])
	var pockets := PackedVector2Array()
	var candidates := PackedInt32Array()
	for y in range(4, size.y - 4):
		for x in range(4, size.x - 4):
			var index := x + y * size.x
			if kind[index] == ROCK and distance[index] in [2, 3]:
				candidates.append(index)
	while not candidates.is_empty() and pockets.size() < flora_budget:
		var pick := rng.randi_range(0, candidates.size() - 1)
		var selected := candidates[pick]
		candidates[pick] = candidates[-1]
		candidates.resize(candidates.size() - 1)
		_grove(selected % size.x, floori(float(selected)/size.x), pockets, rng)


func _clear_landmarks(chunk: Dictionary) -> void:
	# Do not encircle the existing artist-owned oak root system with rocks or
	# fake mini trees. Its collision is still that of the original mark.
	for land: Dictionary in chunk.get("terrain_marks", []):
		if land.kind not in ["giant_tree", "giant_oak"]:
			continue
		var rect: Rect2 = land.bounds
		var at := (rect.get_center() - origin) / cell
		var radii := rect.size * 0.58 / cell
		var first := Vector2i((at - radii).floor()).max(Vector2i.ZERO)
		var last := Vector2i((at + radii).ceil()).min(size)
		for y in range(first.y, last.y):
			for x in range(first.x, last.x):
				if ((Vector2(x + 0.5, y + 0.5) - at) / radii).length_squared() < 1.0:
					kind[x + y * size.x] = 0


func _classify(chunk: Dictionary, wet: PackedFloat32Array) -> void:
	var mask: PackedByteArray = chunk.grid.open
	kind.resize(mask.size())
	for i in mask.size():
		if not mask[i]:
			kind[i] = 0 if wet[i] >= 0.28 else (BANK if wet[i] > 0.05 else ROCK)
	var gorge: PackedByteArray = chunk.grid.get("gorge", PackedByteArray())
	if gorge.size() == kind.size():
		for i in gorge.size():
			if gorge[i] and not mask[i]:
				kind[i] = GORGE
	# Existing trees and hand-shaped outcrops keep their silhouettes. Their
	# outer collision apron gets a shallow grounding shelf, not a second peak.
	for mark: Dictionary in chunk.get("terrain_marks", []):
		if mark.kind not in ["giant_tree","giant_oak","woods","forest","ridge","cliff","mountain","canyon"]:
			continue
		var bounds: Rect2 = mark.bounds
		var center := (bounds.get_center() - origin) / cell
		var radii := bounds.size * 0.5 / cell
		var begin := Vector2i((center - radii * 1.22).floor()).max(Vector2i.ONE * SEAM_DEPTH)
		var end := Vector2i((center + radii * 1.22).ceil()).min(size - Vector2i.ONE * SEAM_DEPTH)
		for y in range(begin.y, end.y):
			for x in range(begin.x, end.x):
				var i := x + y * size.x
				if kind[i] == ROCK and ((Vector2(x+0.5,y+0.5)-center)/radii).length_squared() < 1.46:
					kind[i] = ROOTS
	for prop: Dictionary in chunk.get("dressing_props", []):
		var box: Rect2i = prop.cells
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				kind[x + y * size.x] = 0
	# Preserve explicit authored cliff constraints even inside the radius
	# of a vegetation or landmark mark.
	var elevation_tags: PackedByteArray = chunk.grid.get("height_tags", PackedByteArray())
	if elevation_tags.size() == kind.size():
		for i in kind.size():
			if elevation_tags[i] == 3 and not mask[i] and kind[i] != GORGE:
				kind[i] = ROCK


func _distance_field() -> void:
	# Bounded Manhattan transform. The first shelf stays low for readable
	# combat; only deep, physically unreachable mass can form high ridges.
	distance.resize(kind.size())
	for y in size.y:
		for x in size.x:
			var i := x + y * size.x
			if not kind[i]:
				continue
			var left := distance[i-1] if x else 10
			var above := distance[i-size.x] if y else 10
			distance[i] = mini(10, mini(left, above) + 1)
	for y in range(size.y-1,-1,-1):
		for x in range(size.x-1,-1,-1):
			var i := x + y * size.x
			if x < size.x-1:
				distance[i] = mini(distance[i], distance[i+1]+1)
			if y < size.y-1:
				distance[i] = mini(distance[i], distance[i+size.x]+1)


func _grove(x: int, y: int, pockets: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	if pockets.size() >= flora_budget:
		return
	var at := Vector2(x,y)
	for previous in pockets:
		if at.distance_squared_to(previous) < 100.0:
			return
	pockets.append(at)
	for offset: Vector2i in [Vector2i.ZERO, Vector2i(2,1), Vector2i(-1,3)]:
		var p := Vector2i(x,y) + offset
		var index := p.x + p.y * size.x
		if kind[index] != ROCK or distance[index] < 2:
			continue
		# The painter centres the root on this cell and samples the actual cap height.
		var foot := Vector3(p.x * cell * unit, -0.032, p.y * cell * unit)
		thickets.append(foot)
		thickets.append(Vector3(rng.randf_range(1.04,1.74), rng.randi_range(0,2), rng.randf()))
