extends RefCounted
## Pure decoration payload from the final collision mask. Positions are
## chunk-local. The old height arrays remain a geometry diagnostic; the
## live scene mounts illustrated strips, not the old faceted filler.
const SEAM_DEPTH := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd").APERTURE_DEPTH
const CORNERS := [Vector2i(-1,-1),Vector2i(0,-1),Vector2i(-1,0),Vector2i.ZERO]
const ROCK := 1
const BANK := 2
const ROOTS := 3
const GORGE := 4
const PAINTED := preload("res://art/expedition_rebuild/obstacles_v5/natural_boundary_painted.gdshader")
const DEPTH_PAPER := preload("res://art/expedition_rebuild/obstacles_v5/natural_gorge_haze.gdshader")
const SILT := preload("res://art/expedition_rebuild/obstacles_v5/natural/slate_cap.png")
const SHALE := preload("res://art/expedition_rebuild/obstacles_v5/natural/slate_face.png")
const TERRACE_EARTH := preload("res://art/village_v2/block1_sw/tile_dirt_road.png")
const TERRACE_MOSS := preload("res://art/village_v2/block1_sw/tile_grass.png")
const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const ATLAS := "res://art/expedition_rebuild/obstacles_v5/natural/painted_profiles.png"
const CARDINAL := [Vector2i(0,1), Vector2i(0,-1), Vector2i(1,0), Vector2i(-1,0)]

var size: Vector2i
var cell: float
var origin: Vector2
var unit: float
var kind := PackedByteArray()
var distance := PackedByteArray()
var noise := FastNoiseLite.new()
var strata := FastNoiseLite.new()
var biome: String
var vertices := PackedVector3Array()
var indices := PackedInt32Array()
var colors := PackedColorArray()
var thickets := PackedVector3Array()
var relief_tint: Color
var height_scale: float
var flora_budget: int
var painted_type := PackedByteArray()
var art_starts := PackedVector2Array()
var art_positions := PackedVector3Array()
var art_normals := PackedVector3Array()
var art_uvs := PackedVector2Array()
var art_colors := PackedColorArray()
var art_triangles := PackedInt32Array()
var elevation_px := PackedFloat32Array()
var elevation_tags := PackedByteArray()
var ground: Dictionary
var has_terrace_pigment := false

# Altitude, mineral / moss tone and forest density are independent of
# walkability. Fade to shared neutral geology across the seam apron.
const PROFILES := {
	"plain": [0.80, Color(1.04,1.00,0.76), 5],
	"valley": [1.03, Color(0.64,0.89,1.04), 4],
	"canyon": [1.14, Color(0.90,0.77,0.66), 2],
	"maze": [0.65, Color(0.58,0.92,0.52), 14],
	"fishbone": [0.94, Color(1.09,0.76,0.47), 3],
	"three_yards": [0.91, Color(0.82,0.75,0.60), 4],
	"reinforcement_keep": [1.15, Color(0.69,0.66,0.79), 2],
}


static func prepare(chunk: Dictionary, wet: PackedFloat32Array, scale: float, diagnostics := false) -> Dictionary:
	return new()._build(chunk, wet, scale, diagnostics)


## Same classified cells, clearances and grove anchors for both art sets.
## Do not allocate the legacy cutouts on the voxel worker path.
static func voxel_mask(chunk: Dictionary, wet: PackedFloat32Array, scale: float) -> Dictionary:
	var source := new()
	source._prepare_mask(chunk, wet, scale)
	source._build_groves(chunk.seed)
	return {"groves":source.thickets, "art_types":source.painted_type, "distance":source.distance}


func _prepare_mask(chunk: Dictionary, wet: PackedFloat32Array, scale: float) -> void:
	size = chunk.grid.size
	cell = chunk.grid.cell_size
	origin = chunk.grid.origin
	unit = scale
	biome = "canyon" if chunk.get("canyon",false) else chunk.biome
	ground = chunk.grid
	elevation_px = ground.get("height_px", PackedFloat32Array())
	elevation_tags = ground.get("height_tags", PackedByteArray())
	if elevation_px.size() != size.x * size.y:
		elevation_px.clear()
	var profile: Array = PROFILES.get(biome, PROFILES.plain)
	height_scale = profile[0]
	relief_tint = profile[1]
	flora_budget = profile[2]
	noise.seed = chunk.seed
	noise.frequency = 0.071
	noise.fractal_octaves = 3
	strata.seed = noise.seed ^ 70429
	strata.noise_type = FastNoiseLite.TYPE_CELLULAR
	strata.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	strata.frequency = 0.184
	_classify(chunk, wet)
	_distance_field()
	_clear_landmarks(chunk)


func _build(chunk: Dictionary, wet: PackedFloat32Array, scale: float, diagnostics: bool) -> Dictionary:
	_prepare_mask(chunk, wet, scale)
	var painted := _paper_layers(chunk, wet)
	_build_groves(chunk.seed)
	var output := {"groves":thickets, "paper":painted, "art_starts":art_starts,
		"depth_paper":_gorge_paper(chunk), "art_types":painted_type, "terrace_pigment":has_terrace_pigment}
	if not diagnostics:
		return output
	var stride := size.x + 1
	vertices.resize(stride * (size.y + 1))
	colors.resize(vertices.size())
	for y in size.y + 1:
		for x in stride:
			_corner(x, y, x + y * stride)
	for y in size.y:
		for x in size.x:
			var i := x + y * size.x
			if not kind[i]:
				continue
			var a := x + y * stride
			var b := a + 1
			var c := b + stride
			var d := a + stride
			var low := minf(minf(vertices[a].y, vertices[b].y), minf(vertices[c].y, vertices[d].y))
			var high := maxf(maxf(vertices[a].y, vertices[b].y), maxf(vertices[c].y, vertices[d].y))
			if (kind[i] == GORGE and high >= -0.033) or (kind[i] != GORGE and low < 0.0):
				# Even a one-cell spur with four exposed corners needs a
				# visible crest. Do not span a concavity with a shortcut.
				var p := Vector2(x + 0.5, y + 0.5)
				var r := noise.get_noise_2dv(origin / cell + p)
				var peak := (0.66 + r * 0.24) * high
				var minimum := 5.0 if kind[i] == BANK else (9.0 if kind[i] == ROOTS else 15.0)
				var h := maxf(peak, minimum * unit * (1.0 + 0.42 * r))
				if kind[i] == GORGE:
					h = minf(-unit * (49.0 + 15.0*r), low * (0.51 + r*0.12))
				var center := vertices.size()
				vertices.append(Vector3(p.x * cell * unit, h, p.y * cell * unit))
				colors.append(_pigment(kind[i], r))
				indices.append_array(PackedInt32Array([a,b,center,b,c,center,c,d,center,d,a,center]))
			elif vertices[a].y + vertices[c].y > vertices[b].y + vertices[d].y:
				indices.append_array(PackedInt32Array([a,b,c,a,c,d]))
			else:
				indices.append_array(PackedInt32Array([a,b,d,b,c,d]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_COLOR] = colors
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP) # The shader derives faceted normals from world position.
	arrays[Mesh.ARRAY_NORMAL] = normals
	output.arrays = arrays
	return output


## The generator describes ground at cell centers. All card/ribbon coordinates
## are local cell coordinates; convert into rendered units exactly once.
func _grade(p: Vector2) -> float:
	if elevation_px.is_empty():
		return 0.0
	return unit * SURFACE.sample_grid(ground, origin + p * cell)


func _elevation_kind(p: Vector2) -> int:
	if elevation_tags.size() != size.x * size.y:
		return 0
	var q := Vector2i(p.floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
	return elevation_tags[q.x + q.y * size.x]


func _build_groves(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([origin, seed_value, "boundary flora"])
	var pockets := PackedVector2Array()
	var candidates := PackedInt32Array()
	for y in range(4, size.y - 4):
		for x in range(4, size.x - 4):
			var index := x + y * size.x
			if painted_type[index] == ROCK and distance[index] in [2, 3]:
				candidates.append(index)
	while not candidates.is_empty() and pockets.size() < flora_budget:
		var pick := rng.randi_range(0, candidates.size() - 1)
		var selected := candidates[pick]
		candidates[pick] = candidates[-1]
		candidates.resize(candidates.size() - 1)
		_grove(selected % size.x, floori(float(selected)/size.x), pockets, rng)


static func mount_painted(parent: Node3D, data: Dictionary, occluded := 0.45) -> ShaderMaterial:
	var floor_arrays: Array = data.get("depth_paper", [])
	if not floor_arrays.is_empty() and not floor_arrays[Mesh.ARRAY_INDEX].is_empty():
		var depth_mesh := ArrayMesh.new()
		depth_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, floor_arrays)
		var bottom := MeshInstance3D.new()
		bottom.name = "GorgeDepthPaper"
		bottom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bottom.mesh = depth_mesh
		var depth := ShaderMaterial.new()
		depth.shader = DEPTH_PAPER
		depth.set_shader_parameter("silt", SILT)
		bottom.material_override = depth
		parent.add_child(bottom)
	var cards: Array = data.get("paper", [])
	if cards.is_empty() or cards[Mesh.ARRAY_INDEX].is_empty():
		return null
	var atlas := load(ATLAS) as Texture2D
	if atlas == null:
		push_error("Missing painted natural-boundary atlas")
		return null
	# Ground pigment must not cast screenshot-sized checker shadows.
	var pigment := PackedInt32Array()
	var cliff := cards
	if data.get("terrace_pigment",false):
		var faces := PackedInt32Array()
		var source: PackedInt32Array = cards[Mesh.ARRAY_INDEX]
		var uv: PackedVector2Array = cards[Mesh.ARRAY_TEX_UV]
		for t in range(0,source.size(),3):
			var row := uv[source[t]].y
			if row > 1.02 and row < 1.07:
				pigment.append(source[t])
				pigment.append(source[t+1])
				pigment.append(source[t+2])
			else:
				faces.append(source[t])
				faces.append(source[t+1])
				faces.append(source[t+2])
		cliff = cards.duplicate()
		cliff[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cliff)
	var instance := MeshInstance3D.new()
	instance.name = "NaturalPaintedLayers"
	instance.mesh = mesh
	var ink := ShaderMaterial.new()
	ink.shader = PAINTED
	ink.set_shader_parameter("profile_atlas", atlas)
	ink.set_shader_parameter("painted_shale", SHALE)
	ink.set_shader_parameter("painted_cap", SILT)
	ink.set_shader_parameter("terrace_earth", TERRACE_EARTH)
	ink.set_shader_parameter("terrace_moss", TERRACE_MOSS)
	ink.set_shader_parameter("occluded_coverage", occluded)
	instance.material_override = ink
	parent.add_child(instance)
	if not pigment.is_empty():
		var wash := cards.duplicate()
		wash[Mesh.ARRAY_INDEX] = pigment
		var wash_mesh := ArrayMesh.new()
		wash_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,wash)
		var wash_instance := MeshInstance3D.new()
		wash_instance.name = "TerraceSoilPigment"
		wash_instance.mesh = wash_mesh
		wash_instance.material_override = ink
		wash_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(wash_instance)
	return ink


func _clear_landmarks(chunk: Dictionary) -> void:
	painted_type = kind.duplicate()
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
					painted_type[x + y * size.x] = 0


func _paper_layers(chunk: Dictionary, wet: PackedFloat32Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([origin, chunk.seed, "painted geological cards v1"])
	var nav: PackedByteArray = chunk.grid.open
	for face: Vector2i in CARDINAL:
		var horizontal := face.y != 0
		var count := size.x if horizontal else size.y
		var rows := size.y if horizontal else size.x
		for row in range(1, rows - 1):
			var start := 1
			while start < count - 1:
				var grid := Vector2i(start, row) if horizontal else Vector2i(row, start)
				var type := _paper_edge(grid, face, nav, wet)
				if type == 0 or type == ROCK:
					start += 1
					continue
				var limit := rng.randi_range(7, 13)
				var span := 1
				var tangent := Vector2i(1, 0) if horizontal else Vector2i(0, 1)
				while start + span < count - 1 and span < limit and _paper_edge(grid + tangent * span, face, nav, wet) == type:
					span += 1
				var length := float(span)
				var pt := Vector2(grid) + Vector2.ONE * 0.5 + Vector2(tangent) * ((length - 1.0) * 0.5)
				var at := pt + Vector2(face) * 0.36
				var geom_width := length * cell * unit
				var height := clampf(geom_width * rng.randf_range(0.31, 0.45), 0.17, 1.47)
				if type == ROOTS:
					height = minf(height * 0.62, 0.56)
				elif type == BANK:
					height = minf(height * 0.64, 0.78)
				if type == GORGE:
					height = clampf(geom_width * 0.60, 0.51, 1.88)
					# Reserve wide rock-paper outcrops for irregular stretches.
					# The continuous beveled outline below does every step.
					if span >= 3:
						_paper_card(at - Vector2(face) * 0.09, Vector2(tangent), Vector2(face),
							geom_width, -0.21 - height, height, type, rng, 0.90)
				else:
					_paper_card(at, Vector2(tangent), Vector2(face), geom_width, -0.041, height, type, rng)
				# A second, irregularly higher outline is permitted only where
				# the full footprint stays inside the same solid mass.
				var inner := grid - face
				if span >= 4 and rng.randf() < 0.77 and _paper_inner(inner, tangent, span, type):
					var depth_at := pt - Vector2(face) * 1.11
					var high := minf(height * 1.1 + 0.12, 1.64)
					if type == GORGE:
						_paper_card(depth_at, Vector2(tangent), Vector2(face), geom_width * 0.91, -1.93, 1.14, type, rng, 0.50)
					elif type != BANK:
						_paper_card(depth_at, Vector2(tangent), Vector2(face), geom_width * 0.91, height * 0.22, high, type, rng, 0.83)
				art_starts.append(Vector2(grid))
				start += span
	_build_rock_contours(nav, rng)
	if chunk.get("canyon",false):
		_build_gorge_contours(chunk.grid.gorge)
	var packed := []
	packed.resize(Mesh.ARRAY_MAX)
	packed[Mesh.ARRAY_VERTEX] = art_positions
	packed[Mesh.ARRAY_NORMAL] = art_normals
	packed[Mesh.ARRAY_TEX_UV] = art_uvs
	packed[Mesh.ARRAY_COLOR] = art_colors
	packed[Mesh.ARRAY_INDEX] = art_triangles
	return packed


func _paper_edge(at: Vector2i, normal: Vector2i, nav: PackedByteArray, wet: PackedFloat32Array) -> int:
	var a := at.x + at.y * size.x
	var b := a + normal.x + normal.y * size.x
	var type := painted_type[a]
	if not type:
		return 0
	if type == GORGE:
		return GORGE if kind[b] != GORGE else 0
	if kind[b] == GORGE:
		return 0 # A down-cut slab reads as a drop, not a projectile wall.
	if nav[b]:
		return type
	if wet[b] >= 0.28:
		return BANK
	return 0


func _paper_inner(at: Vector2i, tangent: Vector2i, span: int, type: int) -> bool:
	# A 91%-length paper run still clips the first and last cells.
	# Those endpoints matter when a new bridge branches out of the gorge.
	for i in span:
		var p := at + tangent * i
		if painted_type[p.x + p.y * size.x] != type:
			return false
	return true


func _paper_card(at: Vector2, tangent: Vector2, normal: Vector2, width: float,
		bottom: float, height: float, type: int, rng: RandomNumberGenerator, layer_value := 1.0) -> void:
	var center := at * cell * unit
	var before := center - tangent * width * 0.5
	var after := center + tangent * width * 0.5
	# Each cutout folds back slightly at its painted crown; different cards
	# also have different real depths. Its foot and UV are invariant.
	var lean := -normal * minf(height * 0.18, cell * unit * 0.19)
	var n := Vector3(normal.x, 0.27, normal.y).normalized()
	var row := [0, 0, 2, 1, 3][type] as int
	var v0 := (float(row * 256) + 12.0) / 1024.0
	var v1 := (float(row * 256) + 244.0) / 1024.0
	var u0 := 12.0 / 1024.0
	var u1 := 1012.0 / 1024.0
	# Wider escarpment cutouts show more of the solid crest than the
	# tapered rubble tip. Short corner runs still use the whole contour.
	if type == GORGE or width >= 1.05:
		u0 = rng.randf_range(0.024, 0.135)
		u1 = rng.randf_range(0.57, 0.79) if type != GORGE else rng.randf_range(0.55, 0.68)
	if rng.randf() < 0.50:
		var temp := u0
		u0 = u1
		u1 = temp
	var local := minf(minf(at.x, at.y), minf(size.x - at.x, size.y - at.y))
	var tint := Color.WHITE.lerp(relief_tint, smoothstep(0.0, 7.0, local) * 0.73)
	if type == GORGE:
		tint *= Color(0.65, 0.81, 0.86)
	tint *= layer_value * rng.randf_range(0.88, 1.05)
	# Split long printed strips at the height sampling spacing, without
	# splitting their UV or drawing little freestanding tiles along slopes.
	var stride := cell * unit
	var panels := 1 if elevation_px.is_empty() else maxi(1, ceili(width / stride))
	var prior := before
	var prior_y := _grade(before / stride)
	for i in range(1, panels + 1):
		var next := before.lerp(after, float(i) / panels)
		var next_y := _grade(next / stride)
		var left := lerpf(u0, u1, float(i - 1) / panels)
		var right := lerpf(u0, u1, float(i) / panels)
		var first := art_positions.size()
		art_positions.append_array(PackedVector3Array([
			Vector3(prior.x, prior_y + bottom, prior.y), Vector3(next.x, next_y + bottom, next.y),
			Vector3(next.x + lean.x, next_y + bottom + height, next.y + lean.y),
			Vector3(prior.x + lean.x, prior_y + bottom + height, prior.y + lean.y)]))
		art_uvs.append_array(PackedVector2Array([Vector2(left, v1), Vector2(right, v1), Vector2(right, v0), Vector2(left, v0)]))
		for j in 4:
			art_normals.append(n)
			art_colors.append(Color(tint.r, tint.g, tint.b, 1.0))
		art_triangles.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
		prior = next
		prior_y = next_y

func _build_rock_contours(nav: PackedByteArray, rng: RandomNumberGenerator) -> void:
	var edges: Dictionary = {}
	var incoming: Dictionary = {}
	var turns := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var corners := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
	for y in range(1, size.y-1):
		for x in range(1, size.x-1):
			var base := Vector2i(x,y)
			var k := x+y*size.x
			if painted_type[k] != ROCK:
				continue
			for i in 4:
				var n: Vector2i = turns[i]
				if not nav[k+n.x+n.y*size.x]:
					continue
				var a: Vector2i = base + corners[i]
				var b: Vector2i = base + corners[(i+1)%4]
				if not edges.has(a):
					edges[a] = []
				edges[a].append(b)
				incoming[b] = true
	# Walk open runs first so a break for a river, grove or aperture does not
	# start at an arbitrary midpoint; closed rock rings follow afterwards.
	var starts := []
	for a: Vector2i in edges:
		if not incoming.has(a):
			starts.append(a)
	starts.append_array(edges.keys())
	for root: Vector2i in starts:
		while edges.has(root):
			var at := root
			var last := Vector2i.ZERO
			var path := PackedVector2Array([Vector2(at)])
			while edges.has(at):
				var ends: Array = edges[at]
				var slot := 0
				if ends.size() > 1 and last != Vector2i.ZERO and ends[1]-at == Vector2i(-last.y,last.x):
					slot = 1
				var selected: Vector2i = ends.pop_at(slot)
				if ends.is_empty():
					edges.erase(at)
				last = selected-at
				at = selected
				path.append(Vector2(at))
				if at == root:
					break
			if path.size() >= 2:
				_paint_rock_run(path,rng)


func _paint_rock_run(path: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var steps := path.size()-1
	var step_world := cell*unit
	var foot := PackedVector3Array()
	var top := PackedVector3Array()
	var profile := PackedVector3Array()
	var upright := PackedByteArray()
	var tagged := PackedByteArray()
	var pigments := PackedColorArray()
	# Keep the low base continuous even as individual paper sections vary.
	for j in path.size():
		var p := path[j]
		var direction := path[maxi(0,j-1)].direction_to(path[mini(steps,j+1)])
		if j == 0:
			direction = p.direction_to(path[1])
		elif j == steps:
			direction = path[j-1].direction_to(p)
		var n := Vector2(direction.y,-direction.x)
		var broad := noise.get_noise_2dv((origin/cell+p)*1.3)
		var tuck := (p - n*(0.26+0.07*broad))*step_world
		var crest := tuck - n*step_world*0.21
		var fade := 1.0
		if steps > 3 and path[0] != path[-1]:
			fade = 0.71 + 0.29*smoothstep(0.0,2.8,minf(float(j),steps-j))
		var h := clampf((0.64 + 0.48 * broad) * height_scale, 0.28, 1.15) * fade
		if steps <= 2:
			h *= 0.68
		var walk_grade := _grade(p + n * 0.50)
		var back_grade := _grade(p - n * 0.62)
		var face_grade := _grade(tuck / step_world)
		var crest_grade := _grade(crest / step_world)
		var riser := back_grade - walk_grade
		var tagged_bank := _elevation_kind(p - n * 0.57) == 3
		var crag := absf(riser) > step_world * 0.18 and tagged_bank
		if crag:
			# A crag reveals the grade discontinuity with a nearly upright
			# wall print, rather than drawing another broad mound on top.
			# Sub-pixel cover on the visible low side prevents z-fighting
			# against terrain's hard break, not a second collision ramp.
			tuck = (p + n * 0.031) * step_world
			crest = tuck - n * step_world * 0.15
			face_grade = minf(back_grade, walk_grade)
			crest_grade = maxf(back_grade, walk_grade)
			h = clampf(0.033 + broad * 0.040, 0.004, 0.065)
		elif tagged_bank:
			# This is the traversable top side of the same escarpment.
			# Its lip is a low weathered rim, never a second faux wall
			# ringing the entire summit and hiding enemies at their feet.
			h = clampf(0.016 + broad * 0.034, 0.0, 0.044)
		elif not elevation_px.is_empty():
			var grade_along := absf(_grade(p + direction * 0.58 + n * 0.56) - _grade(p - direction * 0.58 + n * 0.56))
			# Leave stair/slope mouths legible: the trim stays on the
			# closed side but settles toward the ground beside a grade.
			var transition := smoothstep(step_world * 0.026, step_world * 0.24, grade_along)
			# Rapid alternating corners are a mask raster, not a series
			# of peaks. Blend them down together rather than changing
			# the actual footprint used by nav or projectiles.
			var sharp := 0
			for k in range(maxi(1,j-3),mini(steps,j+4)):
				if absf(path[k-1].direction_to(path[k]).dot(path[k].direction_to(path[k+1]))) < 0.5:
					sharp += 1
			var raster := smoothstep(1.0,4.0,float(sharp))
			h *= lerpf(1.0, 0.35, maxf(transition, raster * 0.90))
			# Smooth the printed shoulder over the closed cells. A symmetric
			# half-cell filter cancels alternating stair corners but preserves
			# long straight edges. Do not alter the sampled path or a cliff.
			if j > 0 and j < steps:
				var corner := (path[j-1]+path[j+1]-2.0*p)*0.245
				var inset := p - n*(0.36 + broad*0.09) + corner
				var inset_cell := Vector2i(inset.floor())
				if painted_type[inset_cell.x + inset_cell.y*size.x] == ROCK:
					tuck = inset*step_world
					face_grade = _grade(inset)
				var flank := p - n*(1.06 + broad*0.53) + corner
				var flank_cell := Vector2i(flank.floor()).clamp(Vector2i.ZERO,size-Vector2i.ONE)
				if painted_type[flank_cell.x + flank_cell.y*size.x] == ROCK:
					crest = flank*step_world
					crest_grade = _grade(flank)
				else:
					crest = tuck-n*step_world*0.13
					crest_grade = _grade(crest/step_world)
		# Weathered low edges inherit the adjacent ground pigment, not
		# the saturated orange crest reserved for the high escarpment.
		var moss := Color(0.51,0.79,0.62).lerp(Color(0.92,0.93,0.89),smoothstep(0.11,0.70,h))
		pigments.append(moss*(0.94+0.13*broad))
		foot.append(Vector3(tuck.x,face_grade - 0.036,tuck.y))
		top.append(Vector3(crest.x,crest_grade + h,crest.y))
		profile.append(Vector3(n.x,0.35,n.y).normalized())
		upright.append(1 if crag else 0)
		tagged.append(1 if tagged_bank else 0)
	var first := 0
	while first < steps:
		var end := mini(steps, first+rng.randi_range(9,17))
		if steps-end <= 3:
			end = steps
		var u0 := rng.randf_range(0.06,0.16)
		var u1 := rng.randf_range(0.56,0.72)
		if rng.randf() < 0.5:
			var tmp := u0
			u0 = u1
			u1 = tmp
		var tint := Color.WHITE.lerp(relief_tint,0.37) * rng.randf_range(0.88,1.04)
		var q := (path[first]+path[first+1])*0.5
		var heading := path[first].direction_to(path[first+1])
		art_starts.append(q+Vector2(-heading.y,heading.x)*0.33)
		for j in range(first,end):
			var u := lerpf(u0,u1,float(j-first)/float(end-first))
			var v := lerpf(u0,u1,float(j+1-first)/float(end-first))
			var a := foot[j]
			var b := foot[j+1]
			var c := top[j+1]
			var d := top[j]
			if upright[j] and upright[j+1]:
				# An opaque, continuous illustrated face fills the true
				# elevation drop. Non-cliff slopes retain paper cutouts.
				_ribbon_quad(a,b,c,d,profile[j].lerp(profile[j+1],0.5).normalized(),1.08)
				_terrace_foot(path[j],path[j+1],profile[j],profile[j+1],step_world)
				continue
			if tagged[j] and tagged[j+1] and not upright[j] and not upright[j+1]:
				# Upper edge: stain the ground, not a continuous rail.
				# Foot and path collision remain governed separately.
				_terrace_foot(path[j],path[j+1],-profile[j],-profile[j+1],step_world, false)
				continue
			var pos := art_positions.size()
			# At transitions to/from a marked bluff, drop the decorative
			# profile before stitching so it cannot form an upright fin.
			if tagged[j] or tagged[j+1]:
				continue
			var middle := Vector2i((Vector2(a.x+b.x,a.z+b.z) / (2.0*step_world)).floor())
			if painted_type[middle.x + middle.y*size.x] != ROCK:
				var axis := path[j].direction_to(path[j+1])
				var inside := Vector2(-axis.y,axis.x)*0.19
				var p0 := path[j]+inside
				var p1 := path[j+1]+inside
				a = Vector3(p0.x*step_world,_grade(p0)-0.036,p0.y*step_world)
				b = Vector3(p1.x*step_world,_grade(p1)-0.036,p1.y*step_world)
			art_positions.append_array(PackedVector3Array([a,b,c,d]))
			art_uvs.append_array(PackedVector2Array([
				Vector2(u,0.23828),Vector2(v,0.23828),Vector2(v,0.01172),Vector2(u,0.01172)]))
			art_normals.append_array(PackedVector3Array([profile[j],profile[j+1],profile[j+1],profile[j]]))
			for i in 4:
				var rock_tint := tint * pigments[j + (1 if i in [1,2] else 0)]
				art_colors.append(Color(rock_tint.r,rock_tint.g,rock_tint.b,1.0))
			art_triangles.append_array(PackedInt32Array([pos,pos+1,pos+2,pos,pos+2,pos+3]))
		first = end


func _terrace_foot(p: Vector2, q: Vector2, a: Vector3, b: Vector3, stride: float, low_side := true) -> void:
	has_terrace_pigment = true
	var forward := p.direction_to(q)
	var outward := Vector2(forward.y, -forward.x) * (1.0 if low_side else -1.0)
	var n_a := Vector2(a.x,a.z).normalized().lerp(outward,0.58).normalized()
	var n_b := Vector2(b.x,b.z).normalized().lerp(outward,0.58).normalized()
	var r0 := noise.get_noise_2dv((origin/cell+p)*3.2)
	var r1 := noise.get_noise_2dv((origin/cell+q)*3.2)
	var width := 0.69 if low_side else 0.53
	var near_a := p + n_a * 0.075
	var near_b := q + n_b * 0.075
	var far_a := p + n_a * (width + r0 * 0.23)
	var far_b := q + n_b * (width + r1 * 0.23)
	_ribbon_quad(_wash_point(near_a,stride),_wash_point(near_b,stride),
		_wash_point(far_b,stride),_wash_point(far_a,stride),Vector3.UP,1.055 if low_side else 1.035)


func _wash_point(p: Vector2, stride: float) -> Vector3:
	return Vector3(p.x*stride, _grade(p)+0.008, p.y*stride)


func _build_gorge_contours(gorge: PackedByteArray) -> void:
	var edges: Dictionary = {}
	var turns := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var corners := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
	for y in range(1, size.y-1):
		for x in range(1, size.x-1):
			var base := Vector2i(x,y)
			var k := x + y*size.x
			if not gorge[k]:
				continue
			for i in 4:
				var n: Vector2i = turns[i]
				if gorge[k+n.x+n.y*size.x]:
					continue
				var from: Vector2i = base + corners[i]
				var to: Vector2i = base + corners[(i+1)%4]
				if not edges.has(from):
					edges[from] = []
				edges[from].append(to)
	# Right turns at diagonal contacts keep disjoint pockets separate.
	while not edges.is_empty():
		var anchor: Vector2i = edges.keys()[0]
		var at := anchor
		var last := Vector2i.ZERO
		var loop := PackedVector2Array()
		while edges.has(at):
			loop.append(Vector2(at))
			var queue: Array = edges[at]
			var i := 0
			if queue.size() > 1 and last != Vector2i.ZERO and queue[1]-at == Vector2i(-last.y,last.x):
				i = 1
			var next: Vector2i = queue.pop_at(i)
			if queue.is_empty():
				edges.erase(at)
			last = next-at
			at = next
			if at == anchor:
				break
		if at == anchor and loop.size() >= 4:
			_paint_gorge_ribbon(loop)


func _paint_gorge_ribbon(loop: PackedVector2Array) -> void:
	# Round the whole chain, not each stair in isolation. Two samples per
	# side retain one-cell spurs; tangent averaging removes the alternating
	# normals that used to split every diagonal into lit and dark columns.
	var points := PackedVector2Array()
	for j in loop.size():
		var p := loop[j]
		var q := loop[(j+1)%loop.size()]
		points.append(p.lerp(q,0.24))
		points.append(p.lerp(q,0.76))
	var step := unit*cell
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	var feet := PackedVector3Array()
	var normals := PackedVector3Array()
	for j in points.size():
		var p := points[j]*0.5 + (points[j-1]+points[(j+1)%points.size()])*0.25
		var edge := points[j-2].direction_to(points[(j+2)%points.size()])
		var n := Vector2(edge.y,-edge.x)
		var wobble := noise.get_noise_2dv((origin/cell+p)*4.3)
		var a := (p+n*(0.46+0.12*wobble))*step
		var b := (p-n*(0.51+0.09*wobble))*step
		var bank_grade := _grade(a / step)
		outer.append(Vector3(a.x,bank_grade - 0.029,a.y))
		inner.append(Vector3(b.x,bank_grade - 0.095-0.035*wobble,b.y))
		feet.append(Vector3(b.x,-2.10,b.y))
		normals.append(Vector3(n.x,0.22,n.y).normalized())
	for j in points.size():
		var k := (j+1)%points.size()
		_ribbon_quad(feet[j],feet[k],inner[k],inner[j],normals[j],1.1)
		_ribbon_quad(inner[j],inner[k],outer[k],outer[j],Vector3.UP,1.2)


func _ribbon_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, row: float) -> void:
	var first := art_positions.size()
	art_positions.append_array(PackedVector3Array([a,b,c,d]))
	for j in 4:
		art_uvs.append(Vector2(1.0 if j < 2 else 0.0,row))
		art_normals.append(normal)
		art_colors.append(Color(0.76,0.90,0.95,1.0))
	art_triangles.append_array(PackedInt32Array([first,first+1,first+2,first,first+2,first+3]))


func _gorge_paper(chunk: Dictionary) -> Array:
	var result := []
	if not chunk.get("canyon", false):
		return result
	var g: PackedByteArray = chunk.grid.gorge
	var bridge: PackedByteArray = chunk.grid.bridge
	var verts := PackedVector3Array()
	var tris := PackedInt32Array()
	var stride := cell * unit
	for y in size.y:
		var x := 0
		while x < size.x:
			var row := y * size.x
			if not g[row+x] and not bridge[row+x]:
				x += 1
				continue
			var first := x
			while x < size.x and (g[row+x] or bridge[row+x]):
				x += 1
			var k := verts.size()
			verts.append_array(PackedVector3Array([Vector3(first*stride, -2.06, y*stride),
				Vector3(x*stride, -2.06, y*stride), Vector3(x*stride, -2.06, (y+1)*stride),
				Vector3(first*stride, -2.06, (y+1)*stride)]))
			tris.append_array(PackedInt32Array([k,k+1,k+2,k,k+2,k+3]))
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = verts
	result[Mesh.ARRAY_INDEX] = tris
	return result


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
	# of a vegetation or landmark mark; never add painted wall on open cells.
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


func _corner(x: int, y: int, id: int) -> void:
	var v := Vector2i(x,y)
	var edge := mini(mini(x,y),mini(size.x-x,size.y-y))
	var depth := 10
	var type := ROCK
	var gorge_count := 0
	var inward := Vector2.ZERO
	for offset: Vector2i in CORNERS:
		var g := (v + offset).clamp(Vector2i.ZERO, size - Vector2i.ONE)
		var i := g.x + g.y * size.x
		depth = mini(depth, distance[i])
		type = maxi(type, kind[i])
		if kind[i] == GORGE:
			gorge_count += 1
			inward += Vector2(offset) + Vector2.ONE * 0.5
	if depth == 0 or (gorge_count > 0 and gorge_count < 4):
		# Soften stair steps inside the void only. A convex corner is
		# tucked farther back; the flat ground overlaps this hidden lip.
		var lip := Vector2(v)
		if gorge_count == 1:
			lip += inward * 0.73
		elif gorge_count == 2:
			lip += inward * (0.10 + 0.075 * noise.get_noise_2dv(origin / cell + lip))
		vertices[id] = Vector3(lip.x*cell*unit,_grade(lip) - (0.032 if gorge_count else 0.036),lip.y*cell*unit)
		colors[id] = Color(0.46,0.44,0.38)
		return
	var p := Vector2(v)
	var world := origin / cell + p
	var broad := noise.get_noise_2dv(world)
	var split := strata.get_noise_2dv(world + Vector2(1.0,-1.0)*broad)
	var variation := broad * 0.64 + split * 0.36
	# Both sides use the same capped depth, hue and undeformed XZ on seams.
	# Beyond the ribbon, perturb only corners with four solid incident cells.
	if edge == 0:
		depth = mini(depth, SEAM_DEPTH)
	else:
		p += Vector2(split,noise.get_noise_2dv(world*4.3)) * 0.19
	var height := 29.0 + 21.0 * variation
	height += smoothstep(1.0, 3.0, depth) * (24.0 + 19.0 * split)
	# A shared geological shoulder continues across the seam. Blend
	# toward the local distance gradient instead of cutting a one-row V.
	var local_weight := smoothstep(0.0, 8.0, float(edge))
	var foot := smoothstep(1.0, 3.0, depth)
	height += lerpf(foot, smoothstep(3.0, 9.0, depth), local_weight) * (66.0 + 61.0 * broad)
	if type == GORGE:
		height = -135.0 - 46.0 * variation - 60.0 * smoothstep(1.0, 4.0, depth)
	elif type != ROCK:
		height = (6.5 if type == BANK else 9.0) + 3.0 * variation
	else:
		height *= lerpf(1.0, height_scale, smoothstep(0.0,5.0,edge))
	vertices[id] = Vector3(p.x*cell*unit,height*unit + (0.0 if type==GORGE else _grade(p)),p.y*cell*unit)
	colors[id] = _pigment(type, variation) * Color.WHITE.lerp(relief_tint, smoothstep(0.0,5.0,edge))


func _pigment(type: int, variation: float) -> Color:
	var tone := Color(0.94,0.92,0.86)
	if type == BANK:
		tone = Color(0.53,0.63,0.60)
	elif type == ROOTS:
		tone = Color(0.64,0.70,0.46)
	return tone * (0.89 + 0.11 * variation)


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
		if painted_type[index] != ROCK or distance[index] < 2:
			continue
		# Saplings root on the ground behind a painted escarpment. Keeping the
		# former diagnostic slope's height here would make them float.
		var foot := Vector3(p.x * cell * unit, -0.032, p.y * cell * unit)
		thickets.append(foot)
		thickets.append(Vector3(rng.randf_range(1.04,1.74), rng.randi_range(0,2), rng.randf()))
