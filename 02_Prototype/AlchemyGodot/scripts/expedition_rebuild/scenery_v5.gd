extends "res://scripts/expedition_rebuild/scenery_v3.gd"
## Paint streamed terrain using the same cell mask as collision. Logical seams
## neither create a terrain rim nor change how the world texture is sampled.

const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const PROPS := preload("res://scripts/hd2d/regions/props.gd")
const VOXELS := preload("res://scripts/hd2d/regions/wilds.gd")
const RELIEF := preload("res://scripts/hd2d/regions/relief.gd")
const WILD_SHADER := preload("res://shaders/hd2d/regions_wilds.gdshader")

const TRAIL_PAINT := preload("res://scripts/projected_scenery/trail_paint.gd")

var _terrain_grid: Dictionary
var _has_height := false
var _origin := Vector2.ZERO
var _biome := ""
var _campaign := ""
var _theme: Dictionary = {}
var _campaign_posts := {}
var _extra_posts: Array[Dictionary] = []

func _campaign_id(role: String) -> String:
	return "campaign_v5/" + _campaign + "/" + role

var _chunk_seed := 0
var _chunk_bounds := Rect2()
var _watercourse: Array[Rect2] = []
var _paint_path := PackedFloat32Array()
var _ford_tiles := PackedFloat32Array()
var _phase := 0
var _mark_index := 0
var _post_index := 0
var _prop_index := 0
var _boundary: Dictionary
var _grove_index := 0
var _prepared: Dictionary
var _prepared_marks: Dictionary
var _low_voxels := {}

class PaintRoot extends Node3D:
	var projection := preload("res://scripts/projected_scenery/world_projection.gd").new()
	var _actor: Node2D
	var _field: Node2D
	var _camera: Camera3D
	var _unit_scale := 0.01
	var relief_material: ShaderMaterial
	var _last_focus := Vector3.INF
	var _last_eye := Vector3.INF

	func configure_view(world: Node3D, unit_scale: float) -> void:
		_unit_scale = unit_scale
		projection.occluded_coverage = 0.45
		var source: Variant = world.get("field")
		if source is Node2D:
			_actor = source.get("player") as Node2D
			if source.has_method("surface_height_px"):
				_field = source
		_camera = world.get("camera") as Camera3D
		set_process(is_instance_valid(_camera) and is_instance_valid(_actor))

	func _process(delta: float) -> void:
		if not is_instance_valid(_actor) or not is_instance_valid(_camera):
			return
		var ground: float = _field.surface_height_px(_actor.position) if is_instance_valid(_field) else 0.0
		var feet := Vector3(_actor.position.x, ground, _actor.position.y) * _unit_scale
		projection.update_battle(_camera.get_camera_transform().origin, feet, 0.64, delta)
		if relief_material and _camera.global_position != _last_eye:
			_last_eye = _camera.global_position
			relief_material.set_shader_parameter("camera_eye", _last_eye)
		if relief_material and feet != _last_focus:
			_last_focus = feet
			relief_material.set_shader_parameter("hero_focus", feet + Vector3.UP * 0.34)


static func build_chunk(parent: Node3D, chunk: Dictionary, units_per_pixel: float) -> Node3D:
	if not is_instance_valid(parent) or units_per_pixel <= 0.0:
		return null
	var painter := new()
	return painter._paint(parent, chunk, units_per_pixel)

static func prepare_ground(chunk: Dictionary, art_unit := 0.0) -> Dictionary:
	# Only pure arrays here; texture creation and all SceneTree operations
	# happen on the rendering thread after the worker result is handed off.
	var painter := new()
	if not painter._configure_chunk(chunk):
		return {}
	var data := painter._ground_arrays()
	if art_unit > 0.0:
		data.surface = painter._surface_arrays(art_unit)
		data.marks = painter._prepare_marks(art_unit)
		data.boundary = VOXELS.prepare(chunk, data.wet, art_unit, data.paths)
	return data


func _configure_chunk(chunk: Dictionary) -> bool:
	var grid: Dictionary = chunk.get("grid", {})
	_grid = grid.get("size", Vector2i.ZERO)
	_cells = grid.get("open", PackedByteArray())
	_cell = float(grid.get("cell_size", 24.0))
	_origin = grid.get("origin", Vector2.ZERO)
	if _grid.x <= 0 or _grid.y <= 0 or _cells.size() != _grid.x * _grid.y or _cell <= 0.0:
		return false
	_map = chunk
	_terrain_grid = grid
	_has_height = grid.has("height_px") and grid.height_px.size() == _cells.size()
	_campaign = String(chunk.get("campaign_region", ""))
	_theme = PROPS.CATALOG.THEMES.get(_campaign, {})
	_biome = String(chunk.get("biome", "field"))
	_chunk_seed = int(hash([chunk.get("seed", 0), Vector2i(_origin), _biome]))
	_chunk_bounds = Rect2(Vector2.ZERO, Vector2(_grid) * _cell)
	for mark in chunk.get("terrain_marks", []):
		if not chunk.get("canyon", false) and String(mark.get("kind", "")) in ["river", "stream", "water", "watercourse"]:
			var rect: Rect2 = mark.get("bounds", Rect2())
			rect.position -= _origin
			_watercourse.append(rect)
	return true


func begin_chunk(parent: Node3D, chunk: Dictionary, units_per_pixel: float, prep: Dictionary = {}) -> Node3D:
	if not is_instance_valid(parent) or units_per_pixel <= 0.0 or not _configure_chunk(chunk):
		return null
	_unit = units_per_pixel
	_visual_rng.seed = _chunk_seed

	_host = PaintRoot.new()
	_host.name = "PaintedChunk_%s" % str(Vector2i(_origin / _cell))
	parent.add_child(_host)
	_host.position = super._at(_origin, 0.0)
	(_host as PaintRoot).configure_view(parent, _unit)
	_host.set_meta("chunk_origin", _origin)
	_host.set_meta("biome", _biome)
	_prepared = prep
	_prepared_marks = prep.get("marks", {})
	return _host


func _paint(parent: Node3D, chunk: Dictionary, units_per_pixel: float) -> Node3D:
	var host := begin_chunk(parent, chunk, units_per_pixel)
	if host != null:
		while not paint_next():
			pass
	return host


## At most one major feature, trail prop or strip of bank terrain attaches
## to the visual tree per outer-world render frame, without losing any art.
func paint_next() -> bool:
	if not is_instance_valid(_host):
		return true
	match _phase:
		0:
			var data := _prepared if not _prepared.is_empty() else _ground_arrays()
			_wet = data.wet
			_paint_path = data.paths
			_terrain_surface(ImageTexture.create_from_image(Image.create_from_data(_grid.x, _grid.y, false, Image.FORMAT_RGBA8, data.pixels)), data.get("surface", []), data.chasm)
			_boundary = data.get("boundary", {})
			_prepared = {}
		1:
			_mount_boundary()
			if not _theme.is_empty():
				_plan_campaign_posts()
		2:
			var marks: Array = _map.get("terrain_marks", [])
			if _mark_index < marks.size():
				_paint_mark(marks[_mark_index], _mark_index)
				_prepared_marks.erase(_mark_index)
				_mark_index += 1
				return false
			if _post_index < _boundary.posts.size():
				var post: Dictionary = _boundary.posts[_post_index]
				var size: Vector3 = post.size
				if not _theme.is_empty():
					_paint_campaign_post(post, _post_index)
				elif not post.has("shelf") or QUALITY.keep(post.shelf, QUALITY.current().ambient_density):
					PROPS.mount(_host, (_host as PaintRoot).projection, post.model, post.at, size.y, post.yaw, size.x, size.z)
				_post_index += 1
				return false
			if _post_index < _boundary.get("posts", []).size() + _extra_posts.size():
				var offset := _post_index - int(_boundary.posts.size())
				_paint_campaign_post(_extra_posts[offset], _post_index)
				_post_index += 1
				return false
		3:
			var props: Array = _map.get("dressing_props", [])
			if _prop_index < props.size():
				_paint_plain_prop(props[_prop_index])
				_prop_index += 1
				return false
		4:
			_paint_meadow_understory()
		5:
			if not _paint_grove_batch():
				return false
		6:
			if _theme.is_empty():
				VOXELS.understory(_low_voxels, _boundary.clumps)
			else:
				_campaign_verges()
			VOXELS.shore(_low_voxels, _boundary.verge, _biome)
			var world := _host.get_parent()
			if (_theme.is_empty() or _campaign == "greyford_01") and world.has_method("register_surface_mesh") and world.get("landscape"):
				var area := Rect2(_origin * _unit, _chunk_bounds.size * _unit)
				world.landscape.add_wild_grass(_host, area,
						VOXELS.grass_floor.bind(_terrain_grid, _wet, _paint_path, _unit), _chunk_seed, _campaign == "greyford_01")
			if not _low_voxels.is_empty():
				PROPS.flush(_host, _low_voxels, _chunk_bounds.size.x * _unit / 3.0)
				_low_voxels.clear()
		7:
			var gate: Dictionary = _map.get("boss_gate", {})
			if not gate.is_empty():
				_add_survey_gate(gate)
			_phase += 1
			return true
		_:
			return true
	_phase += 1
	return false


func _in_sample(p: Vector2i) -> bool:
	# Boundary rows have identical walk masks on opposite sides of a seam.
	# Extend the edge sample instead of counting unstreamed ground as a wall.
	return _is_open(p.clamp(Vector2i.ZERO, _grid - Vector2i.ONE))

func _ground_arrays() -> Dictionary:
	_paint_feature_field()
	var pixels := PackedByteArray()
	pixels.resize(_cells.size() * 4)
	_wet.resize(_cells.size())
	var interior_stone := 0.70 if _biome in ["cave", "dungeon", "arena"] else 0.0
	var ground_path_bias := 0.11 if _biome in ["fishbone", "road", "trade", "valley", "ford", "river"] else 0.04
	for y in _grid.y:
		for x in _grid.x:
			var g := Vector2i(x, y)
			var index := y * _grid.x + x
			var open := _cells[index] != 0
			var open_count := 0
			for d: Vector2i in STEP:
				if _in_sample(g + d):
					open_count += 1
			var strength := 96.0 + open_count * 8.0 + (44.0 if open else -24.0)
			var fade := smoothstep(1.0, 8.0, float(mini(mini(x, y), mini(_grid.x - 1 - x, _grid.y - 1 - y))))
			pixels[index * 4] = roundi(strength)
			pixels[index * 4 + 1] = roundi(interior_stone * fade * 255.0)
			pixels[index * 4 + 2] = roundi(maxf(_paint_path[index], ground_path_bias) * fade * 255.0)
			if not _watercourse.is_empty():
				var pt := _center(g)
				for river: Rect2 in _watercourse:
					if not river.has_point(pt):
						continue
					var rel := (pt-river.get_center())/(river.size*.5)
					var shore := 1.0-smoothstep(.66,1.12,rel.length())
					# The attenuated open-side value creates a mud/gravel
					# margin; actual water and collision stop at the mask.
					_wet[index] = maxf(_wet[index], (0.33 if open else 0.83) * shore * fade)
			# The ford contract belongs to the same route mask. Existing terrain
			# shader maps this higher alpha on walkable cells to weathered planks.
			pixels[index * 4 + 3] = roundi(maxf(_wet[index], _ford_tiles[index] * fade) * 255.0)
	# Only soften the painted apron of closed oak cells. The walk mask,
	# including its edge and all open cells, stays authoritative.
	for mark in _map.get("terrain_marks", []):
		if mark.kind not in ["giant_tree","giant_oak"]:
			continue
		var center := (Vector2(mark.center)-_origin)/_cell
		var radii := Vector2(mark.bounds.size)*(.5/_cell)
		var reach := radii*1.2
		for y in range(maxi(1,floori(center.y-reach.y)),mini(_grid.y-1,ceili(center.y+reach.y))):
			for x in range(maxi(1,floori(center.x-reach.x)),mini(_grid.x-1,ceili(center.x+reach.x))):
				var idx := y*_grid.x+x
				if _cells[idx] != 0 or _wet[idx]>0.0:
					continue
				var r := ((Vector2(x+.5,y+.5)-center)/radii).length()
				if r < 1.2:
					pixels[idx*4] = roundi(lerpf(130.0,124.0,smoothstep(.45,1.2,r)))
	if _map.get("major_event", false) and not _map.sites.is_empty():
		_court_floor(pixels, _map.sites[0])
	var cut := PackedByteArray()
	if _map.get("canyon", false):
		# Full range UNORM for the two legal masks. The worker only touches
		# packed bytes, the main thread only uploads the finished image.
		var gorge: PackedByteArray = _terrain_grid.gorge
		var bridge: PackedByteArray = _terrain_grid.bridge
		cut.resize(_cells.size() * 2)
		for i in _cells.size():
			cut[2*i] = 255 if gorge[i] else 0
			cut[2*i+1] = 255 if bridge[i] else 0
	return {"pixels":pixels, "wet":_wet, "paths":_paint_path, "chasm":cut}


func _court_sockets(site: Dictionary) -> PackedVector3Array:
	# Match the hub and three event pads even when the layout rotates.
	var result := PackedVector3Array()
	var centers := PackedVector2Array([site.position])
	centers.append_array(PackedVector2Array(site.placements))
	for i in mini(4,centers.size()):
		var at := (centers[i]-_origin)*_unit
		var radius := float(site.hub_radius if i == 0 else site.pad_radius) * (0.91 if i == 0 else 0.73)
		result.append(Vector3(at.x,at.y,radius*_unit))
	result.resize(4)
	return result


func _court_floor(pixels: PackedByteArray, site: Dictionary) -> void:
	# Three Yards and Reinforcement Keep have a real hub and three reserved
	# encounter pads. Paint only those sockets and cut off at the walk mask.
	var centers := PackedVector2Array([site.position])
	centers.append_array(PackedVector2Array(site.placements))
	for i in centers.size():
		var at := (centers[i] - _origin) / _cell
		var radius := float(site.hub_radius if i == 0 else site.pad_radius) / _cell * (0.91 if i == 0 else 0.73)
		for z in range(maxi(2, floori(at.y-radius)), mini(_grid.y-2, ceili(at.y+radius))):
			for x in range(maxi(2, floori(at.x-radius)), mini(_grid.x-2, ceili(at.x+radius))):
				var j := z*_grid.x+x
				if not _cells[j]:
					continue
				var point := (Vector2(x+0.5,z+0.5)-at).abs() / radius
				var depth := maxf(maxf(point.x,point.y), (point.x+point.y) * 0.7071)
				# Send distance through G, so the pavement can carry an inset
				# course without meshes, world-space decals or visual drift.
				var value := 1.0 - smoothstep(0.79, 1.0, depth)
				pixels[j*4+1] = maxi(pixels[j*4+1], roundi((1.0-depth)*255))
				_paint_path[j] = maxf(_paint_path[j], value)


func _paint_feature_field() -> void:
	_paint_path.resize(_cells.size())
	_ford_tiles.resize(_cells.size())
	var routes: Array = _map.get("paths", [])
	if _terrain_grid.get("elevation_kind","") == "terrace":
		# Worn soil bends through both ramp mouths; the authored routes and
		# combat placement stay untouched. Never paint on the closed banks.
		var links: Array = _terrain_grid.elevation_links
		var a := _center(links[0]) + _origin
		var b := _center(links[1]) + _origin
		var axis := a.direction_to(b)
		var side := axis.orthogonal() * _cell * .78
		routes = routes.duplicate()
		routes.append({"kind":"plain_worn_track", "points": PackedVector2Array([
			a-axis*_cell*2.0, a.lerp(b,.22)+side, a.lerp(b,.78)-side, b+axis*_cell*2.0]),
			"widths": PackedFloat32Array([167,196,184])})
	for route: Dictionary in routes:
		var points: PackedVector2Array = route.get("points", PackedVector2Array())
		var widths: PackedFloat32Array = route.get("widths", PackedFloat32Array())
		if points.size() < 2:
			continue
		var is_ford := String(route.get("kind", "")) == "causeway"
		for i in range(points.size()-1):
			var a := points[i]-_origin
			var b := points[i+1]-_origin
			var width := widths[i] * (.33 if route.get("kind","")=="plain_worn_track" else .28) if i < widths.size() else 46.0
			var window := Rect2(a.min(b), (a-b).abs()).grow(width)
			var start := Vector2i((window.position/_cell).floor()).max(Vector2i.ZERO)
			var last := Vector2i((window.end/_cell).ceil()).min(_grid)
			for y in range(start.y,last.y):
				for x in range(start.x,last.x):
					var index := x+y*_grid.x
					if _cells[index] == 0:
						continue
					var p := _center(Vector2i(x,y))
					var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
					var value := 1.0-smoothstep(width*.28,width,d)
					_paint_path[index] = maxf(_paint_path[index], value*(.62 if route.get("kind","")=="plain_worn_track" else .74))
					if is_ford:
						# Mark the actual closed water channel intersection only;
						# the surrounding fields remain soil rather than plank.
						for river: Rect2 in _watercourse:
							if river.has_point(p):
								_ford_tiles[index] = maxf(_ford_tiles[index], value*.88)
								break

func _at(at: Vector2, y: float) -> Vector3:
	if _has_height:
		y += SURFACE.sample_grid(_terrain_grid, at + _origin) * _unit
	return super._at(at, y)


# Paint through every authored cell center. Large flat margins require only
# two endpoints, but cliff edges need a pair of samples to retain the step.
func _axis_samples(across: bool) -> PackedFloat32Array:
	var n := _grid.x if across else _grid.y
	var stride := 1 if across else _grid.x
	var h: PackedFloat32Array = _terrain_grid.height_px
	var tags: PackedByteArray = _terrain_grid.get("height_tags", PackedByteArray())
	var cuts := PackedByteArray()
	cuts.resize(n)
	var first := n
	var last := -1
	for i in h.size():
		var k := i % n if across else i / _grid.x
		if h[i] != 0.0:
			first = mini(first, k)
			last = maxi(last, k)
		if k > 0 and tags.size() == h.size() and (tags[i] == SURFACE.CLIFF or tags[i-stride] == SURFACE.CLIFF) and absf(h[i]-h[i-stride]) > 18.0:
			cuts[k] = 1
	var axis := PackedFloat32Array([0.0])
	for k in range(maxi(0, first-2), mini(n, last+3)):
		if cuts[k]:
			axis.append(k * _cell - 0.15)
			axis.append(k * _cell + 0.15)
		axis.append((k + 0.5) * _cell)
	axis.append(n * _cell)
	return axis


func _surface_arrays(unit: float) -> Array:
	if not _has_height:
		return []
	var xs := _axis_samples(true)
	var zs := _axis_samples(false)
	var w := xs.size()
	var d := zs.size()
	var center := _chunk_bounds.size * 0.5
	var heights: PackedFloat32Array = _terrain_grid.height_px
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	points.resize(w*d)
	normals.resize(w*d)
	indices.resize(6*(w-1)*(d-1))
	var cursor := 0
	for z in d:
		for x in w:
			var i := z*w+x
			var pos := Vector2(xs[x],zs[z])
			var coord := pos / _cell - Vector2(0.5,0.5)
			var h := 0.0
			if coord == coord.floor():
				h = heights[int(coord.x)+int(coord.y)*_grid.x]
			elif _terrain_grid.get("elevation_version",1)==2 or (x > 0 and x < w-1 and z > 0 and z < d-1):
				h = SURFACE.sample_grid(_terrain_grid, _origin + pos)
			points[i] = Vector3(pos.x-center.x,h,pos.y-center.y) * unit
			if x > 0 and z > 0:
				indices[cursor] = i-w-1
				indices[cursor+1] = i-w
				indices[cursor+2] = i
				indices[cursor+3] = i-w-1
				indices[cursor+4] = i
				indices[cursor+5] = i-1
				cursor += 6
	for z in d:
		for x in w:
			var i := z*w+x
			var dx := points[mini(i+1,(z+1)*w-1)] - points[maxi(i-1,z*w)]
			var dz := points[mini(i+w,(d-1)*w+x)] - points[maxi(i-w,x)]
			normals[i] = dz.cross(dx).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_NORMAL] = normals
	return arrays


func _terrain_surface(cartography: ImageTexture, arrays: Array, cells: PackedByteArray) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = WILD_SHADER
	if _map.get("canyon", false):
		# Full-range UNORM is essential: a filtered 0/1 byte mask collapses
		# the painted rim back to hard steps on fixed-precision samplers.
		mat.set_shader_parameter("canyon", true)
		var cut := Image.create_from_data(_grid.x, _grid.y, false, Image.FORMAT_RG8, cells)
		mat.set_shader_parameter("chasm", ImageTexture.create_from_image(cut))
	mat.set_shader_parameter("cartography", cartography)
	mat.set_shader_parameter("campaign_surface", float(_theme.get("surface", -1)))
	mat.set_shader_parameter("ford_along_z", _map.get("bridge_axis", Vector2i.RIGHT) == Vector2i.DOWN)
	if _map.get("major_event",false) and not _map.sites.is_empty():
		mat.set_shader_parameter("courts",_court_sockets(_map.sites[0]))
	var span := _chunk_bounds.size * _unit
	mat.set_shader_parameter("field_size", span)
	mat.set_shader_parameter("chunk_origin", _origin * _unit)
	var look := 0.0
	if _biome in ["valley","ford","canyon","river"]:
		look = 1.0
	elif _biome in ["maze","forest","woodland","woods"]:
		look = 2.0
	elif _biome == "three_yards":
		look = 5.0
	elif _biome in ["fishbone","road","trade"]:
		look = 3.0
	elif _biome == "reinforcement_keep":
		look = 4.0
	mat.set_shader_parameter("wild_look", look)
	var mesh: Mesh
	if _has_height:
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _surface_arrays(_unit) if arrays.is_empty() else arrays)
	else:
		mesh = PlaneMesh.new()
		mesh.size = span
	var m := _mesh(mesh, Vector3(span.x * 0.5, -0.004, span.y * 0.5), mat, "ContinuousWalkMaskGround")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _host.get_parent().has_method("register_surface_mesh"):
		_host.get_parent().register_surface_mesh(m)

func _local_mark(world_mark: Dictionary) -> Dictionary:
	var mark := world_mark.duplicate()
	mark.center = Vector2(mark.get("center", _origin)) - _origin
	var bounds: Rect2 = mark.get("bounds", Rect2())
	bounds.position -= _origin
	mark.bounds = bounds
	return mark


func _mark_in_render_bounds(mark: Dictionary) -> bool:
	var k := String(mark.get("kind", ""))
	return _chunk_bounds.grow(-36).has_point(mark.center) and not k in ["river", "stream", "water", "watercourse"]


# Prepare only projected, painted pieces, with no RIDs on the worker.
# Pick clustered supports along each landmark's long axis, then clip to
# the final mask so a carved switchback cuts the art as well as collision.
func _prepare_marks(_art_unit: float) -> Dictionary:
	var ready := {}
	var marks: Array = _map.get("terrain_marks", [])
	for i in marks.size():
		var mark := _local_mark(marks[i])
		if _mark_in_render_bounds(mark) and mark.kind not in ["giant_tree","giant_oak"]:
			ready[i] = _painted_supports(mark)
	return ready


func _painted_supports(mark: Dictionary) -> PackedVector3Array:
	var points := PackedVector3Array()
	var rect: Rect2 = mark.bounds
	var center: Vector2 = mark.center
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_chunk_seed, mark.kind, center, "illustrated-shoulder"])
	var radii := rect.size * .5
	var budget := clampi(roundi(rect.get_area() / 22000.0), 4, 18)
	for j in range(budget * 5):
		if points.size() >= budget:
			break
		var rel := Vector2.from_angle(rng.randf_range(0.0,TAU)) * sqrt(rng.randf()) * .87
		var pos := center + rel * radii
		if not _occupied_for_art(pos, 36.0):
			continue
		var crowded := false
		for q in points:
			if pos.distance_squared_to(Vector2(q.x,q.z)) < 76.0 * 76.0:
				crowded = true
				break
		if not crowded:
			points.append(Vector3(pos.x, rng.randf_range(.74,1.08) * (1.0 - .25 * rel.length()),pos.y))
	return points


func _paint_mark(world_mark: Dictionary, index: int) -> void:
	var mark := _local_mark(world_mark)
	if not _mark_in_render_bounds(mark):
		return
	var main: Vector2 = mark.center
	var k := String(mark.get("kind", ""))
	if k in ["giant_tree","giant_oak"]:
		if not _theme.is_empty() and _campaign != "greyford_01":
			# Tall campaign silhouettes use levelled, sealed shelves below.
			return
		var size: Vector2 = mark.bounds.size * _unit
		var elder := PROPS.mount(_host, (_host as PaintRoot).projection, "regions/elder",
				_at(main, 0.0), 4.62 * _unit / 0.01, 0.0, size.x * 1.08, size.y * 1.12)
		elder.name = "ElderOak"
		elder.set_meta("source_kind", k)
		elder.set_meta("ground_support_points", PackedVector2Array([main]))
		return
	var points: PackedVector3Array = _prepared_marks[index] if _prepared_marks.has(index) else _painted_supports(mark)
	var woodland := k in ["woods","forest","tree_island","brush","brushline","grove"]
	for j in points.size():
		var pt := points[j]
		var pos := Vector2(pt.x,pt.z)
		var painted: Texture2D = [PINE_A,PINE_B,PINE_C][j%3] if woodland else ROCK
		# Preserve the painted ridge under sparse outcrops. Break repeated
		# silhouettes with low scrub and deterministic strata, not a row
		# of identical giants. Never roll against the gameplay RNG.
		var variant := posmod(hash([index, pt, _chunk_seed]), 11)
		var rise := 2.95 * pt.y
		if not woodland:
			rise = (1.23 + 0.12 * variant) * pt.y
			if variant <= 2 and j > 0:
				painted = BUSH
				rise *= 0.64
		_voxel_at(pos, painted, rise)


func _card(at: Vector2, texture: Texture2D, height: float, _tint: Color) -> void:
	_voxel_at(at, texture, height)


func _voxel_at(at: Vector2, texture: Texture2D, height: float) -> void:
	var g := Vector2i((at / _cell).floor())
	if not _contains(g):
		return
	var index := g.x + g.y * _grid.x
	var key := PROPS.CATALOG.stamp(_chunk_seed, at + _origin, texture.resource_path)
	var yaw := float(key & 127) * TAU / 128.0
	var pos := _at(at, 0.0)
	if _cells[index]:
		# Only the low meadow understory may occupy a walkable cell.
		if texture == BUSH and _wet[index] < 0.20:
			var low: String = ["common/flowers", "common/bush", "common/foxglove"][(key >> 7) % 3]
			if not _theme.is_empty():
				low = _theme.bush[key % _theme.bush.size()]
			PROPS.collect(_low_voxels, low, pos, minf(0.235, height * 0.54), yaw)
		return
	# Groves already participate in site selection. A separate terrain mark
	# can also seed an isolated pine or outcrop on the very same rock cap.
	# Reserve the post plus the decorative prop's contact radius in XZ.
	for post: Dictionary in _boundary.posts:
		var p: Vector3 = post.at
		if Vector2(p.x - pos.x, p.z - pos.z).length_squared() < 1.45 * 1.45:
			return
	var levels: PackedFloat32Array = _boundary.levels
	pos.y = maxf(pos.y - 0.012, levels[index] - 0.025)
	var id := "common/pine"
	if texture == ROCK:
		id = "common/bank" if key & 128 else "common/rock"
		# Outcrops have a 36 px clear apron. Keep the contact below that
		# radius at a route edge and allow larger stones on deeper shelves.
		var deep := _occupied_for_art(at, 68.0)
		height = minf(0.94 if deep else 0.52, height * 0.64)
		var width := 1.21 if deep else 0.68
		PROPS.mount(_host, (_host as PaintRoot).projection, id, pos, height, yaw, width, width * 0.73)
		return
	if texture == BUSH:
		id = "common/bush"
		height = minf(height, 0.44)
	elif texture == PINE_A:
		id = "common/pine_c"
	elif texture == PINE_B:
		id = "common/pine_b"
	elif texture == OAK:
		id = "common/oak"
	if not _theme.is_empty():
		var bank: Array = _theme.bush if texture == BUSH else _theme.oak
		id = bank[key % bank.size()]
		if _campaign == "capital_05" and texture != BUSH:
			# Formal piers and lamps replace the wild conifer canopy.
			id = _theme.marker if (key & 3) else "regions/stele"
			height = clampf(height, 0.62, 1.22)
	PROPS.mount(_host, (_host as PaintRoot).projection, id, pos, height, yaw)


# Reuse the sealed, levelled outpost sockets, ordered from the arrival route.
# Some layouts have few shelves. Fill missing roles only on flat, dry, sealed
# terrain (including the footprint corners), never by enlarging the collision.
func _plan_campaign_posts() -> void:
	var start: Vector2 = _map.start - _origin
	var indices := []
	for i in _boundary.posts.size():
		var p: Vector3 = _boundary.posts[i].at
		if _campaign_clear(Vector2(p.x, p.z) / _unit):
			indices.append(i)
	indices.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector3 = _boundary.posts[a].at
		var pb: Vector3 = _boundary.posts[b].at
		return (Vector2(pa.x,pa.z)/_unit).distance_squared_to(start) < (Vector2(pb.x,pb.z)/_unit).distance_squared_to(start))
	for role: String in ["landmark", "boundary"]:
		if not indices.is_empty():
			_campaign_posts[indices.pop_front()] = role
			continue
		var best := INF
		var target := {}
		for z in range(3, _grid.y-3, 2):
			for x in range(3, _grid.x-3, 2):
				var local := (Vector2(x,z)+Vector2.ONE*0.5)*_cell
				var dist := local.distance_squared_to(start)
				if dist >= best or not _occupied_for_art(local, 42) or not _campaign_clear(local):
					continue
				var n := x+z*_grid.x
				var levels: PackedFloat32Array = _boundary.levels
				var flat := true
				for dz in range(-1,2):
					for dx in range(-1,2):
						var j := n + dx + dz*_grid.x
						if _cells[j] or _wet[j] > 0.12 or absf(levels[j]-levels[n]) > 0.10:
							flat = false
				for other: Dictionary in _extra_posts + _boundary.posts:
					var op: Vector3 = other.at
					if local.distance_to(Vector2(op.x,op.z)/_unit) < 145:
						flat = false
				if flat:
					best = dist
					target = {"at":Vector3(local.x*_unit, levels[n]-0.012, local.y*_unit), "yaw":0.0}
		if not target.is_empty():
			_campaign_posts[_boundary.posts.size()+_extra_posts.size()] = role
			_extra_posts.append(target)

func _campaign_clear(local: Vector2) -> bool:
	var p := local + _origin
	if p.distance_to(_map.start) < 76:
		return false
	for site: Dictionary in _map.sites:
		if p.distance_to(site.position) < 100: return false
		for pad: Vector2 in site.get("placements", []):
			if p.distance_to(pad) < 82: return false
	return true

func _paint_campaign_post(post: Dictionary, i: int) -> void:
	var at: Vector3 = post.at
	if not _campaign_clear(Vector2(at.x,at.z)/_unit): return
	var role: String = _campaign_posts.get(i, "")
	if role.is_empty() and post.has("shelf") and not QUALITY.keep(post.shelf, QUALITY.current().ambient_density): return
	var id: String
	var height: float
	if not role.is_empty():
		id = _campaign_id(role)
		height = 1.24 if role == "landmark" else 0.56
	elif i % 3 == 0:
		id = _campaign_id("boundary")
		height = 0.54
	else:
		id = _theme.stands[i % _theme.stands.size()][0] if i % 3 == 1 else _theme.marker
		height = 1.01 if i % 3 == 1 else 0.82
	var ext := PROPS.VOX.mesh(id).get_aabb().size
	# Preserve the authored proportions while fitting the levelled footprint.
	var safe_height := minf(height, 0.90 * ext.y / maxf(maxf(ext.x,ext.z),0.001))
	PROPS.mount(_host, (_host as PaintRoot).projection, id, at, safe_height, post.yaw)

func _campaign_verges() -> void:
	var data: PackedVector3Array = _boundary.clumps
	for i in range(0,data.size(),2):
		var at := data[i]
		if not _campaign_clear(Vector2(at.x,at.z)/_unit): continue
		if not QUALITY.keep(hash(at), QUALITY.current().ambient_density): continue
		var style := data[i+1]
		var j := int(i / 2)
		var id: String = _campaign_id("verge") if j % 4 == 0 else _theme.verge[j % _theme.verge.size()]
		PROPS.collect(_low_voxels, id, at, style.y, style.z)

func _occupied_for_art(p: Vector2, radius: float) -> bool:
	if not _chunk_bounds.grow(-radius - 12.0).has_point(p) or _at_is_open(p) or _at_is_wet(p):
		return false
	for d: Vector2i in STEP:
		if _at_is_open(p + Vector2(d) * radius):
			return false
	return true

func _paint_plain_prop(prop: Dictionary) -> void:
	var anchor := Node3D.new()
	anchor.name = "Trail_"+String(prop.kind)
	anchor.position = _at(Vector2(prop.center)-_origin,0.0)
	anchor.rotation.y = -PI*.5 if prop.vertical else 0.0
	anchor.set_meta("footprint",prop.bounds)
	_host.add_child(anchor,true)
	var footprint: Vector2 = prop.bounds.size * _unit
	var dimensions := Vector2(footprint.y,footprint.x) if prop.vertical else footprint
	var floor_at := func(x: float, z: float) -> float: return _base_offset(anchor,x,z)
	if VOXELS.trail(anchor, (_host as PaintRoot).projection, prop.kind,
			dimensions, floor_at, PROPS.CATALOG.stamp(_chunk_seed, prop.center, prop.kind)):
		return
	TRAIL_PAINT.new().paint(anchor, (_host as PaintRoot).projection, prop.kind,
			dimensions, floor_at, hash([_chunk_seed, prop.center, prop.kind]))


func _base_offset(anchor: Node3D, x: float, z: float) -> float:
	var p := anchor.transform * Vector3(x,0.0,z)
	return _at(Vector2(p.x,p.z)/_unit,0.0).y-anchor.position.y


func _paint_meadow_understory() -> void:
	if _biome!="plain":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_chunk_seed,"meadow understory"])
	var pockets: Array[Vector2] = []
	for group: Dictionary in _map.get("dressing_clusters", []):
		pockets.append(Vector2(group.center)-_origin)
	for mark: Dictionary in _map.get("terrain_marks", []):
		if mark.kind in ["woods","giant_tree"]:
			var r: Rect2=mark.bounds
			for ns in [-1,1]:
				pockets.append(Vector2(mark.center)-_origin+Vector2(r.size.x*.53*ns,r.size.y*.31))
	# Populate a few dense verge pockets and leave clear green between them.
	for core in pockets:
		var first := rng.randf()*TAU
		for i in 5:
			var p := core+Vector2.from_angle(first+.68*i)*rng.randf_range(56,141)
			var q := Vector2i((p/_cell).floor())
			if not _contains(q) or not _at_is_open(p) or _on_plain_prop(p) or _paint_path[q.y*_grid.x+q.x]>.25:
				continue
			if not _understory_ok(p): continue
			_voxel_at(p, BUSH, rng.randf_range(.28,.56))

func _understory_ok(local: Vector2) -> bool:
	var at := local+_origin
	for site: Dictionary in _map.get("sites", []):
		if at.distance_to(site.position) < 85.0:
			return false
	return true

func _mount_boundary() -> void:
	# Neighbours arrive prebuilt by ChunkJob. Only the synchronous entry
	# path (or an unprepared diagnostic chunk) computes a surface here.
	var paint_root := _host as PaintRoot
	if _boundary.is_empty():
		_boundary = VOXELS.prepare(_map, _wet, _unit, _paint_path)
	paint_root.relief_material = RELIEF.mount(_host, _boundary, paint_root.projection.occluded_coverage)
	if not _boundary.ford.is_empty():
		# Private render grid with the exact same heights. Grass sampling
		# uses its deck mask too, without touching the original chunk.
		_terrain_grid = _boundary.ford
	if _boundary.has("crossing"):
		VOXELS.bridge(_host, paint_root.projection, _terrain_grid, _boundary.crossing, _unit)
	_boundary = {"groves": _boundary.groves, "levels": _boundary.levels,
			"verge": _boundary.verge, "posts": _boundary.posts, "clumps": _boundary.clumps}


func _paint_grove_batch() -> bool:
	var groves: PackedVector3Array = _boundary.groves
	var end := mini(_grove_index + 6, groves.size())
	while _grove_index < end:
		var foot := groves[_grove_index]
		var style := groves[_grove_index + 1]
		var pine: Texture2D = [PINE_A,PINE_B,PINE_C][int(style.y)]
		# Centre each root on the supporting rock.
		var centre := Vector2(foot.x, foot.z) / _unit + Vector2.ONE * _cell * 0.5
		_voxel_at(centre, pine, style.x)
		_grove_index += 2
	return _grove_index == groves.size()


func _on_plain_prop(local: Vector2) -> bool:
	for prop: Dictionary in _map.get("dressing_props", []):
		if prop.bounds.grow(48.0).has_point(local+_origin):
			return true
	return false

func _paint_major_sites() -> void:
	var events: Array = _map.get("sites",[])
	if events.is_empty() or not events[0].get("major",false):
		return
	var site: Dictionary = events[0]
	var at: Vector2 = site.position-_origin
	var realm := Color("#d8b380") if _biome=="three_yards" else Color("#c494a4")
	# Flat, broken survey stones are painted only on the traversable face;
	# all non-walkable rocks/fabric are still given by the terrain mask.
	_compound_stones(at,realm,110.0,14)
	for i in site.placements.size():
		var pad: Vector2 = site.placements[i]-_origin
		_compound_stones(pad,realm.darkened(.10),143.0+float(i)*13.0,12+i)


func _compound_stones(at: Vector2, color: Color, radius: float, count: int) -> void:
	var rng_phase := _visual_rng.randf_range(0.0,TAU)
	var material := _mat("major exposed stones %s" % color.to_html(false),STONE,color.darkened(.12))
	var ink := SurfaceTool.new()
	ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stamped := 0
	for i in count:
		if i%5==2:
			continue
		var angle := rng_phase+float(i)*TAU/float(count)
		var axis := Vector2.from_angle(angle)
		var p := at+axis*radius*_visual_rng.randf_range(.90,1.06)
		var tangent := axis.orthogonal()*_visual_rng.randf_range(14.0,26.0)
		axis*=_visual_rng.randf_range(5.0,12.0)
		var corners := [p-tangent-axis,p+tangent-axis,p+tangent+axis,p-tangent+axis]
		if corners.any(func(v: Vector2) -> bool: return not _at_is_open(v)):
			continue
		for v in PackedInt32Array([0,2,1,0,3,2]):
			ink.set_uv(Vector2(corners[v])*.034)
			ink.add_vertex(_at(corners[v],.003))
		stamped+=1
	if stamped>0:
		ink.generate_normals()
		var mesh := _mesh(ink.commit(),Vector3.ZERO,material,"BrokenEncounterStoneInlay")
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _add_survey_gate(gate: Dictionary) -> void:
	var p: Vector2 = gate.get("position", _origin)
	var arrival := p - _origin
	if not _chunk_bounds.has_point(arrival):
		return
	# The runtime owns gate presence, physics and interaction. Art simply
	# reads its fixed placement so no other template acquires a gate by RNG.
	var arch := PROPS.mount(_host, (_host as PaintRoot).projection, "regions/gate", _at(arrival, 0.0), 1.46)
	arch.name = "Outline_v5_boss"
