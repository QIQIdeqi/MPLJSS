extends "res://scripts/expedition_rebuild/scenery_v3.gd"
## Paint streamed terrain using the same cell mask as collision. Logical seams
## neither create a terrain rim nor change how the world texture is sampled.

const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const ELDER_OAK := preload("res://scripts/expedition_rebuild/elder_oak_v5.gd")
const ART := preload("res://scripts/hd2d/art_direction.gd")
const PROPS := preload("res://scripts/hd2d/regions/props.gd")
const VOXELS := preload("res://scripts/hd2d/regions/wilds.gd")
const RELIEF := preload("res://scripts/hd2d/regions/relief.gd")
const WILD_SHADER := preload("res://shaders/hd2d/regions_wilds.gdshader")

const TRAIL_PAINT := preload("res://scripts/projected_scenery/trail_paint.gd")
const BOUNDARY := preload("res://scripts/expedition_rebuild/natural_boundary_v5.gd")
const ROCK_SLOPE := preload("res://art/expedition_rebuild/obstacles_v5/natural_boundary.gdshader")
const SLATE_FACE := preload("res://art/expedition_rebuild/obstacles_v5/natural/slate_face.png")
const SLATE_CAP := preload("res://art/expedition_rebuild/obstacles_v5/natural/slate_cap.png")

static var _chunk_shader: Shader
static var _gorge_shader: Shader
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

func _voxel_mode() -> bool:
	return not _theme.is_empty() or ART.enabled()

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

const FADE_SURFACE := preload("res://art/expedition_rebuild/obstacles_v5/landform_fade.gdshader")

class PaintRoot extends Node3D:
	var projection := preload("res://scripts/projected_scenery/world_projection.gd").new()
	var _actor: Node2D
	var _field: Node2D
	var _camera: Camera3D
	var _cover_sections: Array[MeshInstance3D] = []
	var _last_cover_density := -1.0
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

	func add_cover(section: MeshInstance3D) -> void:
		_cover_sections.append(section)
		_last_cover_density = -1.0
		_apply_cover_budget()

	func _apply_cover_budget() -> void:
		var density := float(QUALITY.current().ambient_density)
		if is_equal_approx(density,_last_cover_density):
			return
		_last_cover_density = density
		var visible_count := 1 if density < .5 else (2 if density < .9 else 3)
		for i in _cover_sections.size():
			_cover_sections[i].visible = i < visible_count

	func _process(delta: float) -> void:
		_apply_cover_budget()
		if not is_instance_valid(_actor) or not is_instance_valid(_camera):
			return
		var ground: float = _field.surface_height_px(_actor.position) if is_instance_valid(_field) else 0.0
		var feet := Vector3(_actor.position.x, ground, _actor.position.y) * _unit_scale
		projection.update(_camera.global_position, feet, 0.64, delta)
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
		data.boundary = VOXELS.prepare(chunk, data.wet, art_unit, data.paths) if (ART.enabled() or PROPS.CATALOG.THEMES.has(String(chunk.get("campaign_region", "")))) \
				else BOUNDARY.prepare(chunk, data.wet, art_unit)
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
			if _voxel_mode() and _post_index < _boundary.posts.size():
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
			if _voxel_mode():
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
			else:
				_scatter_low_cover()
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
	if _voxel_mode() and _map.get("major_event", false) and not _map.sites.is_empty():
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
	var voxels := _voxel_mode()
	if not voxels and _chunk_shader == null:
		_chunk_shader = Shader.new()
		_chunk_shader.code = _ground_shader_source()
	var mat := ShaderMaterial.new()
	mat.shader = WILD_SHADER if voxels else _chunk_shader
	if _map.get("canyon", false):
		# Full-range UNORM is essential: a filtered 0/1 byte mask collapses
		# the painted rim back to hard steps on fixed-precision samplers.
		if voxels:
			mat.set_shader_parameter("canyon", true)
		else:
			if _gorge_shader == null:
				_gorge_shader = Shader.new()
				_gorge_shader.code = _ground_shader_source(true)
			mat.shader = _gorge_shader
		var cut := Image.create_from_data(_grid.x, _grid.y, false, Image.FORMAT_RG8, cells)
		mat.set_shader_parameter("chasm", ImageTexture.create_from_image(cut))
	mat.set_shader_parameter("cartography", cartography)
	if voxels:
		mat.set_shader_parameter("campaign_surface", float(_theme.get("surface", -1)))
		mat.set_shader_parameter("ford_along_z", _map.get("bridge_axis", Vector2i.RIGHT) == Vector2i.DOWN)
		if _map.get("major_event",false) and not _map.sites.is_empty():
			mat.set_shader_parameter("courts",_court_sockets(_map.sites[0]))
	else:
		mat.set_shader_parameter("meadow", GRASS)
		mat.set_shader_parameter("dirt", DIRT)
		mat.set_shader_parameter("stones", STONE)
		mat.set_shader_parameter("scree", SLATE_CAP)
		mat.set_shader_parameter("cliff_face", SLATE_FACE)
		mat.set_shader_parameter("has_cliffs", _terrain_grid.get("elevation_kind","") == "terrace")
		mat.set_shader_parameter("planks", WOOD)
	var span := _chunk_bounds.size * _unit
	mat.set_shader_parameter("field_size", span)
	mat.set_shader_parameter("chunk_origin", _origin * _unit)
	var look := 0.0
	if _biome in ["valley","ford","canyon","river"]:
		look = 1.0
	elif _biome in ["maze","forest","woodland","woods"]:
		look = 2.0
	elif voxels and _biome == "three_yards":
		look = 5.0
	elif _biome in ["fishbone","road","trade","three_yards"]:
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
	var m := _mesh(mesh, Vector3(span.x * 0.5, -0.004 if voxels else -0.032, span.y * 0.5), mat, "ContinuousWalkMaskGround")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _host.get_parent().has_method("register_surface_mesh"):
		_host.get_parent().register_surface_mesh(m)

static func _ground_shader_source(canyon := false) -> String:
	# Keep project textures and physically lit shading, but apply stylized
	# ground succession as a separate streamed terrain variant.
	var source := TERRAIN.code.replace("uniform vec2 field_size", "uniform vec2 chunk_origin = vec2(0.0);\nuniform float wild_look = 0.0;\nuniform vec2 field_size")
	source = source.replace("uniform vec2 field_size","uniform sampler2D scree : source_color, filter_linear_mipmap, repeat_enable;\nuniform vec2 field_size")
	# World XZ degenerates to a stripe on a vertical riser. Read the same
	# painted slate as the rim in the vertical plane, never stretch sod.
	source = source.replace("void vertex() {", """
uniform sampler2D cliff_face : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_cliffs;
varying float ground_y;
void vertex() {
	ground_y = (MODEL_MATRIX * vec4(VERTEX,1.0)).y;
""")
	source = source.replace("ALBEDO = base;", """
	if (has_cliffs) {
		vec3 p = vec3(world_xz.x,ground_y,world_xz.y);
		vec3 n = normalize(cross(dFdx(p),dFdy(p)));
		if (abs(n.y) < 0.72) {
			vec2 uv = vec2(abs(n.x) > abs(n.z) ? p.z : p.x, -p.y);
			base = textureLod(cliff_face, uv / vec2(3.6,2.4), 1.0).rgb * vec3(0.57,0.55,0.49);
		}
	}
	ALBEDO = base;
""")
	source = source.replace("world_xz/field_size", "(world_xz-chunk_origin)/field_size")
	source = source.replace("vec3 grass = mute(texture(meadow, world_xz/2.4).rgb,.28);", """
	vec2 local = world_xz - chunk_origin;
	float edge_dist = min(min(local.x, field_size.x-local.x), min(local.y, field_size.y-local.y));
	float biome_blend = smoothstep(.2, 2.2, edge_dist);
	float swale = smoothstep(.27,.72,noise(world_xz*.23)+.14*noise(world_xz*.79));
	float scatter = pow(max(0.0,noise(world_xz*3.3)*2.0-1.0),2.0);
	vec3 grass = mute(texture(meadow, world_xz/2.4).rgb,.21);
	vec3 undyed = grass;
	if (wild_look < .5) {
		float fern = smoothstep(.41,.72,noise(world_xz*.83)+.13*noise(world_xz*2.5));
		grass = mix(grass*vec3(.67,.88,.62), grass * vec3(1.17,1.04,.73), swale);
		grass = mix(grass,grass*vec3(.75,.85,.75),fern*.63);
	} else if (wild_look < 1.5) {
		grass = mix(grass*vec3(.58,.88,.83), grass*vec3(.96,1.04,.80), swale);
	} else if (wild_look < 2.5) {
		float needles = smoothstep(.39,.74,noise(world_xz*.66) + .16*noise(world_xz*4.9));
		grass = mix(grass*.82*vec3(.76,1.02,.79),texture(dirt,world_xz/1.48).rgb*vec3(.68,.52,.36), needles*.72);
	} else if (wild_look < 3.5) {
		grass = mix(grass*vec3(.83,.96,.74),grass*vec3(1.16,1.10,.71), swale);
	} else {
		vec3 ash = mute(texture(dirt,world_xz/1.8).rgb,.61)*vec3(.69,.60,.64);
		grass = mix(grass*.70, ash, swale*.7+.20);
	}
	// Sun-dried shoulders, a cool wet return and local slate on the
	// steepest inclines. Grade is sampled from this exact terrain mesh.
	float high = smoothstep(-0.26, 0.68, ground_y);
	vec3 bank_tint = mix(vec3(.78,.91,.94), vec3(1.14,1.05,.85), high);
	grass *= bank_tint;
	grass = mix(undyed, grass, biome_blend);
	grass = mix(grass, vec3(.33,.24,.15), scatter*biome_blend*.27);
""")
	source = source.replace("inside = mix(inside,wood*vec3(.70,.64,.58),board*.90);","""
	float bank = smoothstep(.09,.35,mask.a)*(1.0-board);
	float grain = noise(world_xz*21.0);
	vec3 grit_small = mute(texture(dirt,world_xz/.43).rgb,.69);
	vec3 sand = mix(vec3(.24,.24,.18),grit_small*vec3(.60,.63,.55),.52+.3*grain);
	vec3 gravel = sand * (.83+.33*grain+.16*noise(world_xz*4.5));
	inside = mix(inside, gravel, bank*.84);
	// Old stone treads are only visible where an already painted road
	// climbs. Their phase follows altitude, never the chunk origin.
	vec3 ground_point = vec3(world_xz.x, ground_y, world_xz.y);
	float pitch = 1.0 - abs(normalize(cross(dFdx(ground_point),dFdy(ground_point))).y);
	float stair = smoothstep(.009,.033,pitch) * smoothstep(.29,.59, mask.b) * biome_blend;
	float joint = smoothstep(.07,.24,fract(ground_y * 6.0 + .07 * grain));
	vec3 tread = mix(gravel, stone * vec3(.66,.61,.54), .72) * (.68 + .39 * joint);
	inside = mix(inside, tread, stair * .77 * (1.0-board));
	vec3 weathered = mix(wood * vec3(.60,.53,.42), gravel, .24 + .28*scatter);
	inside = mix(inside,weathered,board*.94);
	// At the actual walk-mask transition scatter a gravel apron, not a dark
	// painted outline. The field stays grassy between rock formations.
	float verge = 1.0 - smoothstep(.51,.665,mask.r + 0.05*clod);
	vec3 fragments = texture(scree,world_xz/1.52).rgb * vec3(.69,.61,.47);
	inside = mix(inside, fragments, verge * (.52+.30*grain) * (1.0-bank) * (1.0-board));
	outside = mix(outside,fragments, .65*(1.0-wet));
""")
	if canyon:
		source = source.replace("uniform vec2 field_size", "uniform sampler2D chasm : filter_linear, repeat_disable;\nuniform vec2 field_size")
		source = source.replace("void fragment() {", """void fragment() {
	vec2 lip_uv = (world_xz - chunk_origin) / field_size;
	vec2 lip_grid = vec2(textureSize(chasm,0));
	vec2 legal = texelFetch(chasm, clamp(ivec2(floor(lip_uv*lip_grid)),ivec2(0),ivec2(lip_grid)-1),0).rg;
	// Four filtered taps reconstruct a continuous ink field. Only the
	// authoritative, closed gorge cells may ever lose ground pixels.
	vec2 h = vec2(0.56,0.56) / lip_grid;
	vec2 bank_ink = (texture(chasm,lip_uv+h).rg + texture(chasm,lip_uv-h).rg
		+ texture(chasm,lip_uv+vec2(h.x,-h.y)).rg + texture(chasm,lip_uv+vec2(-h.x,h.y)).rg) * 0.25;
	// Deck pixels contribute to the valley silhouette without cutting
	// through the actual deck. A bridge is not a third bank of soil.
	float rift = bank_ink.r + bank_ink.g;
	if (bank_ink.r > 0.0) {
		rift += 0.086*(noise(world_xz*3.7)-0.5) + 0.058*(noise(world_xz*14.0)-0.5);
	}
	if (legal.r > 0.5 && legal.g < 0.5 && rift > 0.642) { discard; }
""")
		source = source.replace("vec3 base = mix(outside, inside,walk);", """
	vec3 base = mix(outside, inside,walk);
	// Carry broken slate onto the grassy shoulder and bed the end of
	// each deck in worn earth. These are pigments, not extra walkways.
	float approach = smoothstep(0.01,0.45,bank_ink.g);
	float rim = smoothstep(0.035,0.46,bank_ink.r + 0.16*clod);
	vec3 apron = mix(fragments,gravel,0.31+0.39*grain);
	base = mix(base,apron,approach*0.84);
	vec3 ledge = mix(fragments*vec3(0.74,0.77,0.82),grit_small*vec3(0.36,0.34,0.27),0.30*grain);
	base = mix(base,ledge,rim);
	base *= 1.0 - 0.26*smoothstep(0.49,0.67,rift)*rim;
""")
	return source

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
		if _voxel_mode():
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
		var oak := ELDER_OAK.new()
		oak.mount(_host,(_host as PaintRoot).projection,mark,_unit)
		oak.anchor.position = _at(main,0.0)
		return
	var points: PackedVector3Array = _prepared_marks[index] if _prepared_marks.has(index) else _painted_supports(mark)
	var woodland := k in ["woods","forest","tree_island","brush","brushline","grove"]
	var profile: Array = BOUNDARY.PROFILES.get("canyon" if _map.get("canyon",false) else _biome, BOUNDARY.PROFILES.plain)
	var tint := Color("#c2c7ac" if woodland else "#beb9a9").lerp(profile[1], .35)
	for j in points.size():
		var pt := points[j]
		var pos := Vector2(pt.x,pt.z)
		var painted: Texture2D = [PINE_A,PINE_B,PINE_C][j%3] if woodland else ROCK
		# Preserve the painted ridge under sparse outcrops. Break repeated
		# silhouettes with low scrub and deterministic strata, not a row
		# of identical giants. Never roll against the gameplay RNG.
		var variant := posmod(hash([index, pt, _chunk_seed]), 11)
		var rise := 2.95 * pt.y
		var dye := tint
		if not woodland:
			dye = tint.lerp(Color("#72815b"),0.14 + 0.055 * variant)
			rise = (1.23 + 0.12 * variant) * pt.y
			if variant <= 2 and j > 0:
				painted = BUSH
				rise *= 0.64
		_card(pos,painted,rise,dye)


func _card(at: Vector2, texture: Texture2D, height: float, tint: Color) -> void:
	if _voxel_mode():
		_voxel_at(at, texture, height)
		return
	super._card(at, texture, height, tint)
	if texture in [OAK, PINE_A, PINE_B, PINE_C, ROCK]:
		(_host as PaintRoot).projection.project(_host.get_child(-1) as Sprite3D, "stone" if texture==ROCK else "canopy")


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
	if _voxel_mode() and VOXELS.trail(anchor, (_host as PaintRoot).projection, prop.kind,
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
	var mosses := [Color("#899569"),Color("#78845c"),Color("#9b9e70")]
	for core in pockets:
		var first := rng.randf()*TAU
		for i in 5:
			var p := core+Vector2.from_angle(first+.68*i)*rng.randf_range(56,141)
			var q := Vector2i((p/_cell).floor())
			if not _contains(q) or not _at_is_open(p) or _on_plain_prop(p) or _paint_path[q.y*_grid.x+q.x]>.25:
				continue
			if not _understory_ok(p): continue
			_card(p,BUSH,rng.randf_range(.28,.56),mosses[i%mosses.size()])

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
	if _voxel_mode():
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
		return
	if _boundary.is_empty():
		_boundary = BOUNDARY.prepare(_map, _wet, _unit)
	paint_root.relief_material = BOUNDARY.mount_painted(_host, _boundary,
		paint_root.projection.occluded_coverage)
	_boundary = {"groves":_boundary.groves}
	if _map.get("canyon",false):
		_bridge_timbers()


func _paint_grove_batch() -> bool:
	var groves: PackedVector3Array = _boundary.groves
	var end := mini(_grove_index + 6, groves.size())
	while _grove_index < end:
		var foot := groves[_grove_index]
		var style := groves[_grove_index + 1]
		var pine: Texture2D = [PINE_A,PINE_B,PINE_C][int(style.y)]
		var tint := Color("#a6b594").lerp(Color("#839871"), style.z)
		if _voxel_mode():
			# The legacy projection uses cell corners. Centre the voxel roots
			# on the exact supporting rock to avoid floating over the next step.
			var centre := Vector2(foot.x, foot.z) / _unit + Vector2.ONE * _cell * 0.5
			_voxel_at(centre, pine, style.x)
		else:
			super._card(Vector2(foot.x,foot.z) / _unit, pine, style.x, tint)
			var sprite := _host.get_child(-1) as Sprite3D
			sprite.position.y += foot.y
			(_host as PaintRoot).projection.project(sprite, "canopy")
		_grove_index += 2
	return _grove_index == groves.size()


func _bridge_timbers() -> void:
	# Painted deck panels and edge strips, not modeled timbers. All share a
	# world-space deck footprint; the gorge collision remains independent.
	var bridge: PackedByteArray = _map.grid.bridge
	var along: Vector2i = _map.bridge_axis
	var across := Vector2i(along.y,along.x)
	var row := across.x + across.y * _grid.x
	var step := _cell * _unit
	var forward := Vector3(along.x,0.0,along.y)
	var side_axis := Vector3(across.x,0.0,across.y)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := 0
	for i in bridge.size():
		if not bridge[i] or (i >= row and bridge[i-row]):
			continue
		var span := 1
		while i + row*span < bridge.size() and bridge[i + row*span]:
			span += 1
		var cell_pos := Vector2i(i % _grid.x, i / _grid.x)
		var mid := _center(cell_pos) + Vector2(across) * (span-1) * _cell * 0.5
		var width := span * step
		var axis := cell_pos.x if along.x else cell_pos.y
		var x := Vector2(along) * _cell * 0.501
		var z := Vector2(across) * (width * .5 / _unit)
		var a := _at(mid-x-z,0.012)
		var b := _at(mid+x-z,0.012)
		var c := _at(mid+x+z,0.012)
		var d := _at(mid-x+z,0.012)
		var tint := Color("#b0a694").lerp(Color("#827d73"), float(posmod(axis,5))/13.0)
		_bridge_face(surface,a,b,c,d,Vector3.UP,tint,posmod(axis,4))
		for side: int in [-1,1]:
			var edge := _at(mid + z*side,0.012)
			var normal := side_axis * side
			var beam := Vector3.DOWN * 0.19
			var west := a if side < 0 else d
			var east := b if side < 0 else c
			_bridge_face(surface,west,east,east+beam,west+beam,normal,Color("#686257"))
			if axis % 4 == 0:
				var end := Vector3.DOWN * 2.45
				var post := forward * .055
				_bridge_face(surface,edge-post,edge+post,edge+post+end,edge-post+end,normal,Color("#6b6256"))
				# A return sheet keeps the posts legible when viewed along the deck.
				var back := side_axis * .045
				_bridge_face(surface,edge-back,edge+back,edge+back+end,edge-back+end,forward,Color("#78695b"))
		faces += 1
	if not faces:
		return
	var mat := _mat("ravine_cedar_paint", WOOD, Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	surface.set_material(mat)
	var instance := MeshInstance3D.new()
	instance.name = "HighBridgeTimbers"
	instance.mesh = surface.commit()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_host.add_child(instance)


func _bridge_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		normal: Vector3, tint: Color, strip := 1) -> void:
	var corners := [a,b,c,d]
	var low := float(strip)*0.25 + 0.02
	var high := low + 0.206
	var uv := [Vector2(0.04,low),Vector2(0.04,high),Vector2(0.96,high),Vector2(0.96,low)]
	var order := [0,1,2,0,2,3] if (b-a).cross(c-a).dot(normal) < 0.0 else [0,2,1,0,3,2]
	for i: int in order:
		st.set_uv(uv[i])
		st.set_normal(normal)
		st.set_color(tint)
		st.add_vertex(corners[i])


func _on_plain_prop(local: Vector2) -> bool:
	for prop: Dictionary in _map.get("dressing_props", []):
		if prop.bounds.grow(48.0).has_point(local+_origin):
			return true
	return false

func _scatter_low_cover() -> void:
	# These tiny plants are a single batched decorative mesh, not collision.
	# Large grass pockets are surrounded by breathing room for combat.
	var budget := 84 if _biome=="plain" else 32
	var clumps: Array[Vector2] = []
	var entry: Vector2 = _map.get("start", _origin+_chunk_bounds.get_center()) - _origin
	if _biome == "plain":
		clumps.append(entry+Vector2(-155,-35))
		clumps.append(entry+Vector2(135,-108))
		clumps.append(entry+Vector2(255,178))
		clumps.append(entry+Vector2(-248,185))
	for group: Dictionary in _map.get("dressing_clusters", []):
		clumps.append(Vector2(group.center)-_origin)
	for i in 8:
		clumps.append(Vector2(_visual_rng.randf_range(100,_chunk_bounds.size.x-100), _visual_rng.randf_range(100,_chunk_bounds.size.y-100)))
	var blades: Array[SurfaceTool] = []
	var blade_totals := [0,0,0]
	var deck: PackedByteArray = _terrain_grid.get("bridge", PackedByteArray())
	for lane in 3:
		var section := SurfaceTool.new()
		section.begin(Mesh.PRIMITIVE_TRIANGLES)
		blades.append(section)
	var made := 0
	for core: Vector2 in clumps:
		for i in 10:
			if made>=budget:
				break
			var local := core + Vector2.from_angle(_visual_rng.randf()*TAU)*_visual_rng.randf_range(18,130)
			var key := Vector2i((local/_cell).floor())
			if not _chunk_bounds.grow(-70).has_point(local) or not _is_open(key):
				continue
			var index := key.y*_grid.x+key.x
			if _wet[index] > .20 or (not deck.is_empty() and deck[index]):
				continue
			var is_meadow := _biome == "plain"
			var tint := Color("#c9b978").lerp(Color("#7e9465"),_visual_rng.randf()) if is_meadow else Color("#869263")
			# Interleave deterministic patches, preserving silhouettes/placements
			# when players change quality while exploring the same seed.
			var lane := made % 3
			_grass_blades(blades[lane],local,tint)
			blade_totals[lane] += 1
			made += 1
	if made == 0:
		return
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	for lane in 3:
		if blade_totals[lane] == 0:
			continue
		blades[lane].generate_normals()
		var node := _mesh(blades[lane].commit(),Vector3.ZERO,material,"SoftGroundCover%d" % lane)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(_host as PaintRoot).add_cover(node)

func _grass_blades(builder: SurfaceTool, at: Vector2, tint: Color) -> void:
	for i in _visual_rng.randi_range(5,9):
		var outward := Vector2.from_angle(_visual_rng.randf()*TAU)
		var width := outward.orthogonal()*_visual_rng.randf_range(1.0,2.4)
		var p := at+outward*_visual_rng.randf_range(2.0,10.0)
		var h := _visual_rng.randf_range(.13,.36)
		var curl := outward*_visual_rng.randf_range(3.2,13.5)
		var base_a := _at(p-width,.017)
		var base_b := _at(p+width,.017)
		var midway := p+curl*.33
		var end := _at(p+curl,h)
		var colors := [tint.darkened(.29), tint, tint.lightened(.20)]
		var half_a := _at(midway-width*.64,h*.65)
		var half_b := _at(midway+width*.64,h*.65)
		for pair in [[base_a,0],[half_a,1],[half_b,1],[base_a,0],[half_b,1],[base_b,0],[half_a,1],[end,2],[half_b,1]]:
			builder.set_color(colors[pair[1]])
			builder.add_vertex(pair[0])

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
	if _voxel_mode():
		var arch := PROPS.mount(_host, (_host as PaintRoot).projection, "regions/gate", _at(arrival, 0.0), 1.46)
		arch.name = "Outline_v5_boss"
		return
	var frame := Sprite3D.new()
	frame.texture = preload("res://art/village_v2/full_restoration/gate.png")
	frame.name = "Outline_v5_boss"
	frame.position = _at(arrival,0.0)
	frame.offset = Vector2(0,frame.texture.get_height()*.5)
	frame.pixel_size = 1.24/frame.texture.get_height()
	frame.rotation_degrees.x = -24.0
	frame.modulate = Color("#e6b7b5")
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_host.add_child(frame)
	var recipe := preload("res://scripts/projected_scenery/trail_gate.gd").new().from_card(frame)
	(_host as PaintRoot).projection.project(frame,"BossFrame",null,false,true,recipe)
