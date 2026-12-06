extends "res://scripts/expedition_rebuild/scenery_v3.gd"
## Paint streamed terrain using the same cell mask as collision. Logical seams
## neither create a terrain rim nor change how the world texture is sampled.

const OBSTACLE_ART := preload("res://scripts/expedition_rebuild/obstacle_art_v5.gd")

static var _chunk_shader: Shader
var _origin := Vector2.ZERO
var _biome := ""
var _chunk_seed := 0
var _chunk_bounds := Rect2()
var _watercourse: Array[Rect2] = []
var _paint_path := PackedFloat32Array()
var _ford_tiles := PackedFloat32Array()
var _phase := 0
var _mark_index := 0
var _prop_index := 0
var _prop_rng := RandomNumberGenerator.new()
var _rim_y := 1
var _rim_count := 0
var _rim_bank: SurfaceTool
var _prepared: Dictionary
var _prepared_marks: Dictionary

class PaintRoot extends Node3D:
	var _actor: Node2D
	var _camera: Camera3D
	var _unit_scale := 0.01
	var _canopies: Array[MeshInstance3D] = []
	var _reveal: Dictionary = {}

	func configure_view(world: Node3D, unit_scale: float) -> void:
		_unit_scale = unit_scale
		var source: Variant = world.get("field")
		if source is Node2D:
			_actor = source.get("player") as Node2D
		_camera = world.get("camera") as Camera3D
		var roots := find_children("CanopyOverhang*", "MeshInstance3D", true, false)
		for canopy: Node in roots:
			# Small clusters belong to blocked forest islands and do not need
			# the broad safety fade reserved for the giant landmark canopy.
			if String(canopy.get_parent().get_meta("source_kind","")) in ["giant_tree","giant_oak"]:
				var mesh := canopy as MeshInstance3D
				var mat := mesh.material_override as ShaderMaterial
				if mat != null:
					mat.set_shader_parameter("reveal", 1.0)
					_canopies.append(mesh)
					_reveal[mesh] = 1.0
		set_process(not _canopies.is_empty() and is_instance_valid(_camera) and is_instance_valid(_actor))

	func _process(delta: float) -> void:
		if not is_instance_valid(_actor) or not is_instance_valid(_camera):
			return
		var at := Vector3(_actor.position.x * _unit_scale, .92, _actor.position.y*_unit_scale)
		for canopy in _canopies:
			var mat := canopy.material_override as ShaderMaterial
			if mat == null:
				continue
			var source := canopy.to_local(_camera.global_position)
			var target := canopy.to_local(at)
			# A single modeled crown is large enough to hide the player's
			# attack tells. Keep roots and branches solid; fade foliage only
			# when the camera ray really crosses its 3D bounds.
			var blocked: bool = canopy.get_aabb().intersects_segment(source,target) != null
			var from: float = _reveal.get(canopy,1.0)
			var reveal := lerpf(from, .26 if blocked else 1.0, 1.0-exp(-delta*13.0))
			_reveal[canopy] = reveal
			mat.set_shader_parameter("reveal",reveal)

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
		data.marks = painter._prepare_marks(art_unit)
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
	_biome = String(chunk.get("biome", "field"))
	_chunk_seed = int(hash([chunk.get("seed", 0), Vector2i(_origin), _biome]))
	_chunk_bounds = Rect2(Vector2.ZERO, Vector2(_grid) * _cell)
	for mark in chunk.get("terrain_marks", []):
		if String(mark.get("kind", "")) in ["river", "stream", "water", "watercourse"]:
			var rect: Rect2 = mark.get("bounds", Rect2())
			rect.position -= _origin
			_watercourse.append(rect)
	return true


func begin_chunk(parent: Node3D, chunk: Dictionary, units_per_pixel: float, prep: Dictionary = {}) -> Node3D:
	if not is_instance_valid(parent) or units_per_pixel <= 0.0 or not _configure_chunk(chunk):
		return null
	_unit = units_per_pixel
	_visual_rng.seed = _chunk_seed
	_prop_rng.seed = hash([_chunk_seed, "prop-geometry"])
	_host = PaintRoot.new()
	_host.name = "PaintedChunk_%s" % str(Vector2i(_origin / _cell))
	parent.add_child(_host)
	_host.position = _at(_origin, 0.0)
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
			_terrain(ImageTexture.create_from_image(Image.create_from_data(_grid.x, _grid.y, false, Image.FORMAT_RGBA8, data.pixels)))
			_prepared = {}
		1:
			var marks: Array = _map.get("terrain_marks", [])
			if _mark_index < marks.size():
				_paint_mark(marks[_mark_index], _mark_index)
				_prepared_marks.erase(_mark_index)
				_mark_index += 1
				return false
		2:
			var props: Array = _map.get("dressing_props", [])
			if _prop_index < props.size():
				_paint_plain_prop(props[_prop_index], _prop_rng)
				_prop_index += 1
				return false
		3:
			_paint_meadow_understory()
		4:
			if not _paint_rim_strip():
				return false
		5:
			_dress_verges()
		6:
			_scatter_low_cover()
		7:
			var gate: Dictionary = _map.get("boss_gate", {})
			if not gate.is_empty():
				_add_survey_gate(gate)
			(_host as PaintRoot).configure_view(_host.get_parent(), _unit)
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
	return {"pixels":pixels, "wet":_wet, "paths":_paint_path}

func _paint_feature_field() -> void:
	_paint_path.resize(_cells.size())
	_ford_tiles.resize(_cells.size())
	for route: Dictionary in _map.get("paths", []):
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

func _terrain(cartography: ImageTexture) -> void:
	if _chunk_shader == null:
		_chunk_shader = Shader.new()
		_chunk_shader.code = _ground_shader_source()
	var mat := ShaderMaterial.new()
	mat.shader = _chunk_shader
	mat.set_shader_parameter("cartography", cartography)
	mat.set_shader_parameter("meadow", GRASS)
	mat.set_shader_parameter("dirt", DIRT)
	mat.set_shader_parameter("stones", STONE)
	mat.set_shader_parameter("planks", WOOD)
	var span := _chunk_bounds.size * _unit
	mat.set_shader_parameter("field_size", span)
	mat.set_shader_parameter("chunk_origin", _origin * _unit)
	var look := 0.0
	if _biome in ["valley","ford","canyon","river"]:
		look = 1.0
	elif _biome in ["maze","forest","woodland","woods"]:
		look = 2.0
	elif _biome in ["fishbone","road","trade","three_yards"]:
		look = 3.0
	elif _biome == "reinforcement_keep":
		look = 4.0
	mat.set_shader_parameter("wild_look", look)
	var mesh := PlaneMesh.new()
	mesh.size = span
	var m := _mesh(mesh, Vector3(span.x * 0.5, -0.032, span.y * 0.5), mat, "ContinuousWalkMaskGround")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _ground_shader_source() -> String:
	# Keep project textures and physically lit shading, but apply stylized
	# ground succession as a separate streamed terrain variant.
	var source := TERRAIN.code.replace("uniform vec2 field_size", "uniform vec2 chunk_origin = vec2(0.0);\nuniform float wild_look = 0.0;\nuniform vec2 field_size")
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
	vec3 weathered = mix(wood * vec3(.60,.53,.42), gravel, .24 + .28*scatter);
	inside = mix(inside,weathered,board*.94);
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


func _prepare_marks(art_unit: float) -> Dictionary:
	var ready := {}
	var marks: Array = _map.get("terrain_marks", [])
	for i in marks.size():
		var mark := _local_mark(marks[i])
		if _mark_in_render_bounds(mark):
			ready[i] = OBSTACLE_ART.prepare(mark, art_unit, _chunk_seed, _occupied_for_art.bind(24.0))
	return ready


func _paint_mark(world_mark: Dictionary, index: int) -> void:
	var mark := _local_mark(world_mark)
	if not _mark_in_render_bounds(mark):
		return
	var main: Vector2 = mark.center
	var bounds: Rect2 = mark.bounds
	var k := String(mark.get("kind", ""))
	var obstacle := OBSTACLE_ART.attach_prepared(_host, _prepared_marks[index]) if _prepared_marks.has(index) \
		else OBSTACLE_ART.build(_host, mark, _unit, _chunk_seed, _occupied_for_art.bind(24.0))
	if is_instance_valid(obstacle):
		return
	if k in ["giant_tree", "giant_oak", "old_oak", "tree", "tree_island"] and not _at_is_open(main):
		_card(main, OAK, 5.4, Color("#cabd8c"))
		for dx in [-56, 40, 69]:
			if not _at_is_open(main + Vector2(dx, 25)):
				_card(main + Vector2(dx, 25), ROCK, 0.57, Color("#938570"))
	var woodland := k in ["woods", "forest", "tree_island", "brush", "brushline", "giant_tree", "grove"]
	var count := 15 if woodland else 8
	for i in count:
		var angle := TAU * (float(i) / count) + _visual_rng.randf_range(-.15,.15)
		var center := main + Vector2.from_angle(angle) * bounds.size * _visual_rng.randf_range(.13,.42)
		if not _occupied_for_art(center, 29.0):
			continue
		if woodland:
			var pines: Array[Texture2D] = [PINE_A, PINE_B, PINE_C]
			_card(center, pines[_visual_rng.randi_range(0,2)], _visual_rng.randf_range(1.35, 2.62), Color("#a6b594"))
		else:
			var color := Color("#9e9482") if k in ["ruins", "wall", "building"] else Color("#a5a18a")
			_card(center, ROCK, _visual_rng.randf_range(.5,1.1), color)

func _occupied_for_art(p: Vector2, radius: float) -> bool:
	if not _chunk_bounds.grow(-radius - 12.0).has_point(p) or _at_is_open(p) or _at_is_wet(p):
		return false
	for d: Vector2i in STEP:
		if _at_is_open(p + Vector2(d) * radius):
			return false
	return true

func _paint_plain_prop(prop: Dictionary, rng: RandomNumberGenerator) -> void:
	var bark := _mat("trail_worn_wood", WOOD, Color("#a19173"))
	var grain := _mat("trail_end_grain", preload("res://art/village_hd/WoodGrain.png"), Color("#c3a273"))
	var iron := _mat("trail_rusted_iron", STONE, Color("#58584c"))
	var stone := _mat("trail_lichen_stone", STONE, Color("#aaa58a"))
	var anchor := Node3D.new()
	anchor.name = "Trail_"+String(prop.kind)
	anchor.position = _at(Vector2(prop.center)-_origin,0.0)
	anchor.rotation.y = -PI*.5 if prop.vertical else 0.0
	anchor.set_meta("footprint",prop.bounds)
	_host.add_child(anchor,true)
	var footprint: Vector2 = prop.bounds.size*_unit
	var length := footprint.y if prop.vertical else footprint.x
	var depth := footprint.x if prop.vertical else footprint.y
	match String(prop.kind):
		"fence":
			_fence_run(anchor,length,depth,bark,grain,rng)
		"crate_stack":
			_crate_pile(anchor,length,depth,bark,grain,iron,rng)
		"wall":
			var stones := maxi(2,roundi(length/.19))
			var block := length/stones
			for i in stones:
				var h := rng.randf_range(.18,.32)
				var rock := _box(Vector3((i+.5)*block-length*.5,h*.43,0),Vector3(block+.022,h,depth*.92),stone,"TumbledStone",anchor)
				rock.rotation.y = rng.randf_range(-.12,.12)
		"stump":
			_minor_cylinder(anchor,Vector3(0,.125,0),length*.51,.25,bark,"Bark",0.0,8)
			_minor_cylinder(anchor,Vector3(0,.251,0),length*.43,.013,grain,"ExposedEnd",0.0,8)
		"logs":
			for j in 3:
				_minor_log(anchor,Vector3(0,.097,(j-1)*depth*.33),length-(j%2)*.055,depth*.165,bark,grain)
			_minor_log(anchor,Vector3(-.04,.245,-.07),length*.91,depth*.135,bark,grain)

func _fence_run(anchor: Node3D, length: float, depth: float, bark: Material,
		dry: Material, rng: RandomNumberGenerator) -> void:
	# Shared posts and slightly irregular two-rail modules read as one
	# coherent barrier, not as isolated fences or stretched blocks.
	var bays := maxi(4, roundi(length/.62))
	var bay := (length-.10)/bays
	var offsets := PackedFloat32Array()
	var post_heights := PackedFloat32Array()
	for i in bays+1:
		var x := -.5*(length-.10)+i*bay
		if i>0 and i<bays:
			x+=rng.randf_range(-.038,.038)
		var top := rng.randf_range(.48,.68)
		offsets.append(x)
		post_heights.append(top)
		var post := _box(Vector3(x,top*.44,0),Vector3(.087,top,depth*.72),bark,"FencePost",anchor)
		post.rotation.z = rng.randf_range(-.045,.045)
		var cap := _box(Vector3(x,top*.94,0),Vector3(.091,.037,depth*.74),dry,"CutTop",anchor)
		cap.rotation.z = post.rotation.z
	for i in bays:
		for tier in 2:
			var lo := .17+float(tier)*.19+post_heights[i]*.07
			var hi := .17+float(tier)*.19+post_heights[i+1]*.07
			var horizontal := offsets[i+1]-offsets[i]
			var rail := _box(Vector3((offsets[i]+offsets[i+1])*.5,(lo+hi)*.5,
				-.025 if tier==0 else .025),Vector3(horizontal+.032,.074,depth*.57),
				dry if (i+tier)%4==1 else bark,"JoinedRail",anchor)
			rail.rotation.z = atan2(hi-lo,horizontal)
			rail.rotation.x = rng.randf_range(-.045,.045)

func _crate_pile(anchor: Node3D, length: float, depth: float, bark: Material,
		dry: Material, iron: Material, rng: RandomNumberGenerator) -> void:
	var nx := maxi(1,roundi(length/.43))
	var nz := maxi(1,roundi(depth/.42))
	var unit := Vector2(length/nx,depth/nz)
	for z in nz:
		for x in nx:
			var a := Vector3((x+.5)*unit.x-length*.5,0,(z+.5)*unit.y-depth*.5)
			var h := rng.randf_range(.26,.39)
			var dims := Vector2(unit.x*.96,unit.y*.96)
			_stacked_crate(anchor,a,dims,h,bark if (x+z)%4!=1 else dry,dry,iron)
			if (x+2*z)%3==1 and nx*nz>2:
				_stacked_crate(anchor,a+Vector3(.036,h,-.027),dims*.70,h*.62,dry,bark,iron)

func _stacked_crate(anchor: Node3D, a: Vector3, dims: Vector2, h: float, wood: Material,
		trim: Material, iron: Material) -> void:
	_box(a+Vector3(0,h*.5,0),Vector3(dims.x,h,dims.y),wood,"ShippingCrate",anchor)
	for sign_: float in [-1.0,1.0]:
		_box(a+Vector3(dims.x*.34*sign_,h+.012,0),Vector3(.031,.026,dims.y*.99),trim,"CrateLidBatten",anchor)
		for z_sign: float in [-1.0,1.0]:
			_box(a+Vector3(dims.x*.34*sign_,h*.51,dims.y*.5*z_sign),
				Vector3(.031,h*.89,.023),trim,"CrateFaceBatten",anchor)
			_box(a+Vector3(dims.x*.34*sign_,h*.75,dims.y*.516*z_sign),
				Vector3(.019,.026,.016),iron,"IronFastener",anchor)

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

func _minor_log(anchor: Node3D, at: Vector3, length: float, radius: float, bark: Material, grain: Material) -> void:
	_minor_cylinder(anchor,at,radius,length,bark,"FelledLog",0.0,9).rotation.z=PI*.5
	for side in [-1,1]:
		_minor_cylinder(anchor,at+Vector3(side*length*.5,0,0),radius*.86,.015,grain,"LogRings",0.0,9).rotation.z=PI*.5

func _minor_cylinder(anchor: Node3D, at: Vector3, radius: float, length: float, mat: Material,
		label: String, tilt: float, segments: int) -> MeshInstance3D:
	var template := CylinderMesh.new()
	template.bottom_radius=radius
	template.top_radius=radius
	template.height=length
	template.radial_segments=segments
	template.rings=0
	var mesh := _mesh(template,at,mat,label,anchor)
	mesh.rotation.x=tilt
	return mesh

func _paint_rim_strip() -> bool:
	# Open plains deliberately lack the 3D wall tracing the old room outline.
	# Here low shared-profile banks delineate only interior cliff/cave contours.
	# Water banks are painted into the ground mask rather than traced in stone.
	# Steep sections use separate volumetric ridge/mountain marks.
	if not _biome in ["arena", "dungeon", "cave"]:
		return true
	if _rim_bank == null:
		_rim_bank = SurfaceTool.new()
		_rim_bank.begin(Mesh.PRIMITIVE_TRIANGLES)
	var end_y := mini(_rim_y + 8, _grid.y - 1)
	for y in range(_rim_y, end_y):
		for x in range(1, _grid.x - 1):
			var g := Vector2i(x, y)
			if _is_open(g):
				continue
			var ctr := _center(g)
			for d: Vector2i in STEP:
				if not _is_open(g + d):
					continue
				var n := Vector2(d)
				var edge := ctr + n * _cell * 0.5
				var cross := Vector2(-n.y, n.x) * _cell * 0.5
				var a := edge - cross
				var b := edge + cross
				var bottom := (0.08 if _at_is_wet(ctr) else 0.16)
				var height := (0.22 if _at_is_wet(ctr) else (0.65 if _biome in ["arena", "cave", "dungeon"] else 0.34))
				var ridge := n * _cell * (0.65 + sin((_origin.x + ctr.x + _origin.y + ctr.y) * .052) * .10)
				_quad(_rim_bank, _at(a,.004), _at(a-ridge*.60,height), _at(b-ridge*.60,height), _at(b,.004),false)
				_quad(_rim_bank, _at(a-ridge*.60,height), _at(a-ridge,bottom), _at(b-ridge,bottom), _at(b-ridge*.60,height),true)
				_rim_count += 1
	_rim_y = end_y
	if _rim_y < _grid.y - 1:
		return false
	if _rim_count > 0:
		_rim_bank.generate_normals()
		_mesh(_rim_bank.commit(), Vector3.ZERO, _stone("silt_bank", Color("#817c69"), .88), "LocalLedgeBanks")
	_rim_bank = null
	return true


func _dress_verges() -> void:
	# Sparse silhouettes only on legal solid fore/backlots. No tall collision-
	# less sprites inside the open meadow; landmarks must still read as space.
	var count := 24 if _biome in ["woods", "maze", "forest", "woodland"] else 14
	for i in count:
		var local := Vector2(_visual_rng.randf_range(45.0,_chunk_bounds.size.x-45.0), _visual_rng.randf_range(45.0,_chunk_bounds.size.y-45.0))
		if _occupied_for_art(local, 22.0) and not _on_plain_prop(local):
			_card(local, BUSH if i%3!=0 else PINE_A, .55 if i%3!=0 else 1.6, Color("#9caa85"))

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
	var blades := SurfaceTool.new()
	blades.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made := 0
	for core: Vector2 in clumps:
		for i in 10:
			if made>=budget:
				break
			var local := core + Vector2.from_angle(_visual_rng.randf()*TAU)*_visual_rng.randf_range(18,130)
			var key := Vector2i((local/_cell).floor())
			if not _chunk_bounds.grow(-70).has_point(local) or not _is_open(key):
				continue
			if _wet[key.y*_grid.x+key.x] > .20:
				continue
			var is_meadow := _biome == "plain"
			var tint := Color("#c9b978").lerp(Color("#7e9465"),_visual_rng.randf()) if is_meadow else Color("#869263")
			_grass_blades(blades,local,tint)
			made +=1
	if made == 0:
		return
	blades.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	var node := _mesh(blades.commit(),Vector3.ZERO,material,"SoftGroundCover")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	var prior_map := _map
	_map = {"gates": [{"kind":"boss", "position":arrival, "id":"v5_boss"}]}
	_doors()
	_map = prior_map
