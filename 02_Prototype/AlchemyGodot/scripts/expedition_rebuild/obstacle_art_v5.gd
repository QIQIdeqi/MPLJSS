extends RefCounted
## Natural obstacle silhouettes for V5. Meshes are presentation only: not allowed
## to invent walk-blocking ground. Each object samples its own terrain-contact
## footprint against the chunk mask before adding its roots/talus.
const SURFACE := preload("res://art/expedition_rebuild/obstacles_v5/landform.gdshader")
const BARK := [Color("#66543f"), Color("#756044"), Color("#8a7250"), Color("#544938")]
const LEAVES := [Color("#4d6137"), Color("#587344"), Color("#728750"), Color("#87a060"), Color("#465c37")]
const LEAF_DRY := [Color("#566139"), Color("#637749"), Color("#778654"), Color("#8c9665"), Color("#53583a")]
const NEEDLES := [Color("#435344"), Color("#50654b"), Color("#597451"), Color("#6f8558"), Color("#40513e")]
const STONE := [Color("#5e5d51"), Color("#6f6d61"), Color("#7b786a"), Color("#8b836d"), Color("#6b6b56")]
const SLOPE := [Color("#625b50"), Color("#6f6457"), Color("#777060"), Color("#837662"), Color("#74695a")]
const EARTH := [Color("#585342"), Color("#655b48"), Color("#74664f"), Color("#827258"), Color("#706a4f")]

var _unit: float
var _pivot: Vector2
var _mask: Callable
var _rng := RandomNumberGenerator.new()
var _rock_faces := 0
var _wood_faces := 0
var _leaf_faces := 0
var _support := PackedVector2Array()
var _rock := SurfaceTool.new()
var _wood := SurfaceTool.new()
var _leaf := SurfaceTool.new()

static func build(parent: Node3D, mark: Dictionary, unit: float, seed: int, is_blocked: Callable = Callable()) -> Node3D:
	if not is_instance_valid(parent):
		return null
	return attach_prepared(parent, prepare(mark, unit, seed, is_blocked))


## Vector construction, normal generation and indices use only worker-local
## SurfaceTools. Return their arrays without creating any RenderingServer RID.
static func prepare(mark: Dictionary, unit: float, seed: int, is_blocked: Callable = Callable()) -> Dictionary:
	var kind := String(mark.get("kind", ""))
	if not kind in ["giant_tree","giant_oak","ridge","cliff","canyon","mountain","woods","forest","riverbank","bank"]:
		return {}
	var bounds: Rect2 = mark.get("bounds", Rect2())
	if not bounds.has_area() or unit <= 0.0:
		return {}
	var generator := new()
	generator._rng.seed = hash([seed, kind, mark.get("label",""), bounds.position, bounds.size])
	return generator._prepare(mark, bounds, unit, is_blocked)


func _prepare(mark: Dictionary, bounds: Rect2, unit: float, is_blocked: Callable) -> Dictionary:
	var kind := String(mark.kind)
	_unit = unit
	_pivot = mark.get("center", bounds.get_center())
	_mask = is_blocked
	_begin_surface(_rock)
	_begin_surface(_wood)
	_wood.set_smooth_group(0)
	_begin_surface(_leaf)
	_leaf.set_smooth_group(0)
	match kind:
		"giant_tree", "giant_oak":
			_elder_oak(bounds)
		"woods", "forest":
			_woods(bounds)
		_:
			var label := String(mark.get("label",""))
			var profile := kind
			if kind=="ridge" and "冲蚀" in label:
				profile = "canyon"
			elif kind=="ridge" and "断脊" in label:
				profile = "mountain"
			var major := minf(bounds.size.x,bounds.size.y) >= 260.0 \
				and maxf(bounds.size.x,bounds.size.y) >= 480.0
			if not major or not _escarpment(bounds, profile):
				_landform(bounds, profile)
	if _rock_faces + _wood_faces + _leaf_faces == 0:
		return {}
	return {"kind":kind, "position":Vector3(_pivot.x, 0.0, _pivot.y) * _unit, "support":_support,
		"stone":_surface_arrays(_rock, _rock_faces), "wood":_surface_arrays(_wood, _wood_faces),
		"leaf":_surface_arrays(_leaf, _leaf_faces)}


## The RenderServer is touched only at attachment, on the main thread.
static func attach_prepared(parent: Node3D, prepared: Dictionary) -> Node3D:
	if not is_instance_valid(parent) or prepared.is_empty():
		return null
	var kind: String = prepared.kind
	var root := Node3D.new()
	root.name = {
		"giant_tree":"ElderOak", "giant_oak":"ElderOak", "ridge":"RidgeShoulder", "cliff":"FaultScarp",
		"canyon":"CanyonTalus", "mountain":"MountainFoot", "woods":"WoodlandStand", "forest":"WoodlandStand",
		"riverbank":"AlluvialBank", "bank":"AlluvialBank",
	}[kind]
	root.position = prepared.position
	parent.add_child(root)
	root.set_meta("ground_support_points", prepared.support)
	root.set_meta("source_kind", kind)
	_mount_surface(root, prepared.stone, 1, "LayeredStoneAndTalus")
	_mount_surface(root, prepared.wood, 0, "RootAndBranches")
	_mount_surface(root, prepared.leaf, 2, "CanopyOverhang")
	return root


func _begin_surface(s: SurfaceTool) -> void:
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1)


func _surface_arrays(s: SurfaceTool, count: int) -> Array:
	if count == 0:
		return []
	s.generate_normals()
	s.index()
	return s.commit_to_arrays()


static func _mount_surface(root: Node3D, arrays: Array, surface_kind: int, label: String) -> void:
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("surface_kind", float(surface_kind))
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(instance)


func _pos(at: Vector2, height: float) -> Vector3:
	return Vector3(at.x-_pivot.x, height, at.y-_pivot.y) * _unit

func _triangle(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	if (b - a).cross(c - a).length_squared() < 0.00000001:
		return
	# Tiny vertex offsets keep broad faces painterly without tiny triangles.
	for j in 3:
		var pigment := color.lightened(.012) if j == 1 else color
		var correction := .36 if s==_leaf else (.60 if s==_rock else .78)
		s.set_color(pigment.srgb_to_linear().lerp(pigment,correction))
		s.add_vertex([a,b,c][j])
	if s == _rock:
		_rock_faces += 1
	elif s == _wood:
		_wood_faces += 1
	else:
		_leaf_faces += 1

func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(s,a,b,c,color)
	_triangle(s,a,c,d,color.darkened(.022))

# Godot's front face winds clockwise. For a closed mesh, compare each
# face with the outward direction instead of relying on the loop handiness.
func _outward_triangle(s: SurfaceTool, a: Vector3, b: Vector3,c: Vector3, color: Color, outside: Vector3) -> void:
	if (b-a).cross(c-a).dot(outside)>0.0:
		_triangle(s,a,c,b,color)
	else:
		_triangle(s,a,b,c,color)

func _outward_quad(s: SurfaceTool, a: Vector3, b: Vector3,c: Vector3,d: Vector3,color: Color, outside: Vector3) -> void:
	_outward_triangle(s,a,b,c,color,outside)
	_outward_triangle(s,a,c,d,color.darkened(.016),outside)

func _require(at: Vector2) -> bool:
	return not _mask.is_valid() or bool(_mask.call(at))

func _profile_points(center: Vector2, radii: Vector2, angle: float, count: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for j in count:
		pts.append(center + (radii * Vector2.from_angle(TAU * float(j)/count)).rotated(angle))
	return pts

func _touches_ground(center: Vector2, radii: Vector2, angle: float) -> bool:
	# Prove the actual ellipse rows, not just the bound's center. Extra edge
	# samples keep a root, nearby chunk seam, or concave bank from spilling.
	if not _require(center):
		return false
	for frac: float in [0.33,0.66,1.0]:
		for p: Vector2 in _profile_points(center, radii*frac, angle, 20):
			if not _require(p):
				return false
	return true

func _fit(center: Vector2, radii: Vector2, angle: float) -> Vector2:
	for factor: float in [1.0,.83,.68,.53,.41,.30]:
		var fit := radii*factor
		if fit.x >= 8.0 and fit.y >= 8.0 and _touches_ground(center, fit, angle):
			return fit
	return Vector2.ZERO

func _remember(center: Vector2, radii: Vector2, angle: float) -> void:
	_support.append(center)
	for p: Vector2 in _profile_points(center, radii, angle, 20):
		_support.append(p)

func _rock_body(s: SurfaceTool, center: Vector2, radii: Vector2, yaw: float, height: float, palette: Array, style: String) -> void:
	if radii == Vector2.ZERO:
		return
	_remember(center,radii,yaw)
	var count := 10 if style == "summit" else 9
	var rings: Array[PackedVector3Array] = []
	var base_jitter := PackedFloat32Array()
	for i in count:
		base_jitter.append(_rng.randf_range(0.78,1.0))
	var levels: Array = {
		"summit": [[0.0,1.0],[.17,.90],[.35,.72],[.52,.66],[.69,.48],[.90,.31],[1.0,.16]],
		"ledge": [[0.0,1.0],[.15,.98],[.31,.94],[.47,.80],[.54,.82],[.69,.76],[.86,.65],[1.0,.60]],
		"talus": [[0.0,1.0],[.27,.86],[.65,.66],[.88,.42],[1.0,.26]],
	}[style]
	var lean := Vector2(_rng.randf_range(-.13,.13),_rng.randf_range(-.12,.12))*radii
	for layer in levels.size():
		var y: float = levels[layer][0]
		var a: float = levels[layer][1]
		var result := PackedVector3Array()
		for j in count:
			var d := Vector2.from_angle(TAU*float(j)/count)
			# Tilt one side into a coherent plane and expose ragged breaks at
			# interleaved strata instead of making free-floating cliff slices.
			var jitter := base_jitter[j] * (_rng.randf_range(.86,.998) if layer>0 else 1.0)
			var local := (radii * d * a * jitter + lean*y).rotated(yaw)
			var h := (y + (0.05 * sin(j*2.05 + y*6.0) + _rng.randf_range(-.026,.026) if layer>0 else -0.02)) * height
			result.append(_pos(center+local, h))
		rings.append(result)
	for layer in range(1, rings.size()):
		for j in count:
			var k := (j+1)%count
			var color: Color = palette[mini(layer-1,palette.size()-1)]
			var side := sin(j * 1.74) * 0.08 + _rng.randf_range(-0.055,0.045)
			color = color.darkened(maxf(0.0,side)).lightened(maxf(0.0,-side))
			var outward := (rings[layer-1][j] + rings[layer-1][k]) * .50 - _pos(center,0.0)
			outward.y = 0.0
			_outward_quad(s,rings[layer-1][j],rings[layer][j],rings[layer][k],rings[layer-1][k],color,outward)
	var top := _pos(center+lean.rotated(yaw),height*1.01)
	for j in count:
		_outward_triangle(s,rings[-1][j],top,rings[-1][(j+1)%count],palette[-1],Vector3.UP)

func _escarpment(bounds: Rect2, kind: String) -> bool:
	# The heightfield conforms to an exact blocked mask. This uses the entire
	# ridge footprint as one grounded terrain mass, not one mesh stretched into
	# a tall cylinder or a series of caps at regular intervals.
	var step := 16.0
	var dims := Vector2i(ceili(bounds.size.x/step)+1,ceili(bounds.size.y/step)+1)
	var delta := bounds.size / Vector2(dims-Vector2i.ONE)
	var inward := PackedFloat32Array()
	inward.resize(dims.x*dims.y)
	var supported := 0
	for y in dims.y:
		for x in dims.x:
			var at := bounds.position + Vector2(x,y)*delta
			if x>0 and y>0 and x<dims.x-1 and y<dims.y-1 and _require(at):
				inward[y*dims.x+x] = 200.0
				supported += 1
	if supported < 54:
		return false
	var max_depth := 0.0
	for backward: bool in [false,true]:
		var offsets: Array = [Vector2i(1,0),Vector2i(0,1),Vector2i(1,1),Vector2i(-1,1)] if backward 			else [Vector2i(-1,0),Vector2i(0,-1),Vector2i(-1,-1),Vector2i(1,-1)]
		for iy in range(1,dims.y-1):
			var y := dims.y-1-iy if backward else iy
			for ix in range(1,dims.x-1):
				var x := dims.x-1-ix if backward else ix
				var n := y*dims.x+x
				if inward[n] == 0.0:
					continue
				var d := inward[n]
				for v:Vector2i in offsets:
					d = minf(d,inward[(y+v.y)*dims.x+x+v.x]+(1.4142 if absi(v.x)+absi(v.y)>1 else 1.0))
				inward[n] = d
				if backward:
					max_depth=maxf(max_depth,d)
	if max_depth < 3.2:
		# A clipped lane-edge mark isn't wide enough to credibly support a hill.
		return false
	var tall := minf(345.0,max_depth*step*(2.13 if kind=="mountain" else 1.86))
	var palette := SLOPE if kind in ["mountain","canyon"] else STONE
	var type_phase := _rng.randf_range(0.0,TAU)
	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	positions.resize(inward.size())
	colors.resize(inward.size())
	var spine_in_x := bounds.size.x>bounds.size.y
	for y in dims.y:
		for x in dims.x:
			var g := y*dims.x+x
			var at := bounds.position+Vector2(x,y)*delta
			var d := inward[g]
			if d <= 0.0:
				continue
			var averaged := 0.0
			var weight_total := 0.0
			for ay in range(-2,3):
				for ax in range(-2,3):
					var cell := Vector2i(x+ax,y+ay)
					if not Rect2i(Vector2i.ZERO,dims).has_point(cell):
						continue
					var weight := 1.0/(1.0+float(ax*ax+ay*ay))
					averaged += inward[cell.y*dims.x+cell.x]*weight
					weight_total+=weight
			# Common topological seams (notches caused by the target's 24 px
			# cells) remain at grass height rather than creating toothy peaks.
			var dist := lerpf(d, averaged/maxf(weight_total,.01),.70)
			var skirt := smoothstep(0.80,2.40,d)
			# Upper sill (thick), middle scarp, and broad talus foot. The shelf
			# profile and ridge wobble remain continuous along the spine.
			var t := clampf((dist-1.0)/maxf(3.0,max_depth-1.0),0.0,1.0)
			var terrace := pow(t,.82)*.62 + smoothstep(.30,.41,t)*.15 + smoothstep(.49,.66,t)*.23
			var along := float(x)/dims.x if spine_in_x else float(y)/dims.y
			var ridge := .77+.17*sin(along*4.15+type_phase)+.055*sin(along*18.0+type_phase)
			var h := -2.2 + skirt*terrace*tall*ridge
			positions[g]=_pos(at,h)
			var stratum := clampi(floori((terrace + .067*sin(along*5.3))*5.0),0,4)
			var rock:Color=palette[stratum].darkened(.07*(.5+.5*sin(along*14.0+stratum)))
			var foot:Color=EARTH[2].lerp(STONE[0],.38)
			colors[g]=foot.lerp(rock,smoothstep(.04,.27,t))
			_support.append(at)
	_rock.set_smooth_group(0)
	var before := _rock_faces
	for y in range(1,dims.y-2):
		for x in range(1,dims.x-2):
			var a:=y*dims.x+x
			var b:=a+1
			var c:=b+dims.x
			var d:=c-1
			if inward[a]>0 and inward[b]>0 and inward[c]>0:
				var m:=bounds.position+Vector2(x+.66,y+.33)*delta
				if _require(m):
					_surface_cell(positions,colors,a,b,c)
			if inward[a]>0 and inward[c]>0 and inward[d]>0:
				var m:=bounds.position+Vector2(x+.33,y+.66)*delta
				if _require(m):
					_surface_cell(positions,colors,a,c,d)
	_rock.set_smooth_group(-1)
	if _rock_faces==before:
		return false
	# Fallen plates break up the continuous foot where the mass changes height.
	# Their variable thickness and spacing intentionally avoid a ring of stones.
	var talus := PackedVector2Array()
	for attempt in 150:
		if talus.size()>=8:
			break
		var ip := Vector2i(_rng.randi_range(2,dims.x-3),_rng.randi_range(2,dims.y-3))
		var index := ip.y*dims.x+ip.x
		if inward[index]<1.7 or inward[index]>4.5 or positions[index].y>.48:
			continue
		var at := bounds.position+Vector2(ip)*delta
		var near := false
		for v: Vector2 in talus:
			if at.distance_to(v)<60.0:
				near=true
				break
		if near:
			continue
		var yaw := _rng.randf_range(-.62,.62) + (0.0 if spine_in_x else PI*.50)
		var plate := _fit(at,Vector2(_rng.randf_range(26.0,55.0),_rng.randf_range(18.0,32.0)),yaw)
		if plate == Vector2.ZERO:
			continue
		talus.append(at)
		var h := plate.y*_rng.randf_range(.63,1.2) + maxf(0.0, positions[index].y/_unit)
		_rock_body(_rock,at,plate,yaw,h,palette,"talus")
	return true

func _surface_cell(vertices: PackedVector3Array, colors: PackedColorArray,a:int,b:int,c:int) -> void:
	# x then z winds face outward for Godot's up direction.
	for n in [a,b,c]:
		var pigment := colors[n]
		_rock.set_color(pigment.srgb_to_linear().lerp(pigment,.60))
		_rock.add_vertex(vertices[n])
	_rock_faces+=1

func _landform(bounds: Rect2, kind: String) -> void:
	# Follow the longest contour. Broad mountain feet have sweeping shoulders,
	# scarp marks share shale ledges and valley walls descend into alluvial debris.
	var along_x := bounds.size.x > bounds.size.y
	var length := maxf(bounds.size.x,bounds.size.y)
	var depth := minf(bounds.size.x,bounds.size.y)
	var axis := Vector2.RIGHT if along_x else Vector2.DOWN
	var normal := axis.orthogonal()
	var base_angle := axis.angle()
	var palette := SLOPE if kind in ["mountain","canyon","riverbank","bank"] else STONE
	var spine_count := clampi(roundi(length/maxf(depth*.92,190.0)),2,5)
	var thin := kind in ["riverbank","bank"]
	# Use a shallow skirt beneath the full spine. Because pieces overlap and
	# have a sloped base, a player sees a single landform, not a tiled fence.
	for i in spine_count:
		var phase := (i + 0.5) / float(spine_count) - 0.5
		var position := _pivot + axis * phase * length * .68 + normal * depth * .12 * sin(phase*7.4 + 1.1)
		var yaw := base_angle + _rng.randf_range(-.20,.20)
		var plateau := _fit(position,Vector2(length*0.52/spine_count + depth*.25,depth*.43),yaw)
		if plateau == Vector2.ZERO:
			position = position.lerp(_pivot,.45)
			plateau = _fit(position,Vector2(length*0.46/spine_count + depth*.21,depth*.39),yaw)
		if plateau == Vector2.ZERO:
			continue
		_rock_body(_rock,position,plateau,yaw,minf(plateau.x,plateau.y)*(.43 if thin else .91),EARTH,"talus")
		var crown_position := position + normal * depth * .035 * sin(i*1.44)
		var crown := _fit(crown_position,plateau*Vector2(.92,.88),yaw)
		var h := minf(clampf(depth * _rng.randf_range(.32,.66),42.0,282.0),maxf(40.0,minf(crown.x,crown.y)*1.9))
		if thin:
			h *= .33
		if kind == "mountain":
			h *= 1.26 + 0.46 * (1.0 - absf(phase)*2.0)
		_rock_body(_rock,crown_position,crown,yaw,h,palette,"summit" if kind=="mountain" else "ledge")
		for j in (2 if thin else 4):
			var fringe := position + normal * (1 if j%2==0 else -1) * plateau.y * _rng.randf_range(.76,1.16)
			fringe += axis * plateau.x * _rng.randf_range(-.80,.82)
			var talus_angle := yaw + _rng.randf_range(-.95,.95)
			var r := _fit(fringe,Vector2(_rng.randf_range(20,48),_rng.randf_range(15,33)),talus_angle)
			_rock_body(_rock,fringe,r,talus_angle,r.y*_rng.randf_range(.58,1.08),palette,"talus")

func _elder_oak(bounds: Rect2) -> void:
	var span := minf(bounds.size.x,bounds.size.y)
	var core := _fit(_pivot,Vector2.ONE * clampf(span*.114,24.0,82.0),0.0)
	if core == Vector2.ZERO:
		return
	_remember(_pivot,core,0.0)
	var tree_r := core.x
	var h := clampf(tree_r*4.52,135.0,279.0)
	var yaw := _rng.randf_range(0.0, TAU)
	var drift := Vector2.from_angle(yaw)*h*.18
	var crown_palette := LEAVES if _rng.randf() < .62 else LEAF_DRY
	var grain := Vector2.from_angle(yaw+.8)
	# A wide fluted base, a narrowing crooked trunk, and a forked crown
	# are readable separately in a 2.5D camera.
	var trunk := PackedVector3Array([
		_pos(_pivot,-4.0), _pos(_pivot+grain*tree_r*.04,tree_r*.23),
		_pos(_pivot+grain*tree_r*.10,h*.16), _pos(_pivot+grain*tree_r*.14,h*.28),
		_pos(_pivot+drift*.53,h*.55), _pos(_pivot+drift*.81,h*.77),
		_pos(_pivot+drift,h*.94), _pos(_pivot+drift+grain*tree_r*.25,h*1.08)])
	_tube(trunk,[tree_r*1.32,tree_r*1.05,tree_r*.85,tree_r*.75,
		tree_r*.62,tree_r*.47,tree_r*.28,tree_r*.098],22)
	for i in 9:
		var angle := yaw + TAU*float(i)/9.0 + _rng.randf_range(-.28,.27)
		var length := minf(span*.43,tree_r*_rng.randf_range(1.64,3.16))
		_root_buttress(_pivot,angle,tree_r,length)
	# A broad, low earth collar pulls the flared trunk and roots into one single
	# landmark footprint. Mossy humps sit under, not in front of, the roots.
	for i in 5:
		var theta := yaw + (TAU*float(i))/5.0
		var spot := _pivot + Vector2.from_angle(theta) * tree_r * .37
		var r := _fit(spot,Vector2(tree_r*1.47,tree_r*1.18),theta)
		_rock_body(_rock,spot,r,theta,r.y*.28,EARTH,"talus")
	# Major fork arms and smaller offshoots carry contiguous leaf masses.
	for i in 6:
		var angle := yaw + TAU*float(i)/6.0 + _rng.randf_range(-.29,.27)
		var dir := Vector2.from_angle(angle)
		var sideways := dir.orthogonal()*_rng.randf_range(-.20,.18)
		var height := h * _rng.randf_range(.43,.73)
		var elbow := _pivot + drift*.68 + dir*tree_r*_rng.randf_range(.68,1.23)
		var tip := _pivot + drift*.75 + (dir+sideways)*tree_r*_rng.randf_range(1.52,2.92)
		var tip_height := height + h * _rng.randf_range(.24,.44)
		_tube(PackedVector3Array([_pos(_pivot+drift*.54,height),
			_pos(elbow,height+h*.13),_pos(tip,tip_height)]),
			[tree_r*.32,tree_r*.21,tree_r*.045],8)
		for twig in 2:
			var side := (-1.0 if twig==0 else 1.0)
			var twig_end := tip + dir*tree_r*.25 + dir.orthogonal()*side*tree_r*_rng.randf_range(.40,1.06)
			var twig_height := tip_height + tree_r*_rng.randf_range(.32,.98)
			_tube(PackedVector3Array([_pos(elbow.lerp(tip,.64),lerpf(height+h*.13,tip_height,.64)),
				_pos(tip.lerp(twig_end,.58),lerpf(tip_height,twig_height,.42)),_pos(twig_end,twig_height)]),
				[tree_r*.13,tree_r*.081,tree_r*.023],6)
			_canopy(twig_end,twig_height+.18*tree_r,Vector2(tree_r*_rng.randf_range(.88,1.35),
				tree_r*_rng.randf_range(.63,.98)),tree_r*_rng.randf_range(.54,.91),angle+side*.63, crown_palette, 14)
		_canopy(tip.lerp(_pivot,.24),tip_height+tree_r*.43,Vector2(tree_r*1.59,tree_r*1.15),tree_r*.82,angle, crown_palette, 15)
	for i in 3:
		var crown := _pivot+drift+Vector2.from_angle(yaw+i*TAU*.333)*tree_r*.68
		_canopy(crown,h*1.02+tree_r*_rng.randf_range(.10,.58),Vector2(tree_r*1.59,tree_r*1.17),
			tree_r*_rng.randf_range(.83,1.19),yaw+i, crown_palette, 14)
	# The lowest visible masses unify the alluvial soil and broken roots.
	for i in 10:
		var angle := yaw + i*TAU*.105 + _rng.randf_range(-.3,.3)
		var center := _pivot + Vector2.from_angle(angle)*tree_r*_rng.randf_range(1.25,2.06)
		var skirt := _fit(center,Vector2(tree_r*_rng.randf_range(.35,.64),tree_r*_rng.randf_range(.19,.37)),angle)
		_rock_body(_rock,center,skirt,angle,skirt.y*_rng.randf_range(.40,.78),EARTH,"talus")

func _root_buttress(center: Vector2, angle: float, core: float, span: float) -> void:
	var axis := Vector2.from_angle(angle)
	var side := axis.orthogonal()
	var curve := _rng.randf_range(-.26,.28)
	var twist := _rng.randf_range(-.12,.12)
	for attempt in 5:
		var clear := true
		var samples := PackedVector2Array()
		for check in 19:
			var frac := 0.26 + 0.74*float(check)/18.0
			var q := center + (axis*frac + side*(curve*sin(frac*PI)+twist*frac*frac))*span
			var w := core*lerpf(.62,.024,pow(frac,1.16))
			for lateral: float in [-1.0,-.60,0.0,.60,1.0]:
				var foot := q + side*w*lateral
				samples.append(foot)
				if not _require(foot):
					clear = false
		if clear:
			_support.append_array(samples)
			var ridges: Array[PackedVector3Array] = []
			for i in 11:
				var frac := .26 + .74*float(i)/10.0
				var p := center + (axis*frac + side*(curve*sin(frac*PI)+twist*frac*frac))*span
				var w := core*lerpf(.59,.022,pow(frac,1.14))
				var y := 0.6 + core*1.48*pow(1.0-frac,2.8)
				var ring := PackedVector3Array()
				for v in 7:
					var arc := PI*float(v)/6.0
					var weight := -cos(arc)
					var bent := .93 if v <= 3 else 1.06
					ring.append(_pos(p+side*weight*w*bent, -2.2 + y*pow(sin(arc),.68)))
				ridges.append(ring)
			for i in range(1,ridges.size()):
				for j in 6:
					var tone: Color = BARK[0].lerp(BARK[1],sin(PI*float(j)/5.0)*.77)
					_outward_quad(_wood,ridges[i-1][j],ridges[i][j],ridges[i][j+1],ridges[i-1][j+1],tone,Vector3.UP)
			return
		span *= .83

func _tube(line: PackedVector3Array, radial: Array, sides: int) -> void:
	var rings: Array[PackedVector3Array] = []
	var ribs := PackedFloat32Array()
	for j in sides:
		ribs.append(_rng.randf_range(.85,1.073))
	for i in line.size():
		var axis := (line[mini(i+1,line.size()-1)]-line[maxi(i-1,0)]).normalized()
		var around := axis.cross(Vector3.FORWARD)
		if around.length_squared()<.02:
			around = axis.cross(Vector3.RIGHT)
		around = around.normalized()
		var cross_axis := axis.cross(around).normalized()
		var ring := PackedVector3Array()
		for j in sides:
			var angle := TAU*float(j)/sides
			var offset := (around*cos(angle)+cross_axis*sin(angle)) * float(radial[i]) * _unit
			ring.append(line[i]+offset*ribs[j])
		rings.append(ring)
	for i in range(1,line.size()):
		for j in sides:
			var next := (j+1)%sides
			var shade: Color = (BARK[2] if j%7==4 else BARK[1]).darkened(.12*(0.5+0.5*sin(j*2.14)))
			var outside := .5*(rings[i-1][j]+rings[i-1][next])-line[i-1]
			_outward_quad(_wood,rings[i-1][j],rings[i][j],rings[i][next],rings[i-1][next],shade,outside)
	for j in sides:
		_outward_triangle(_wood,rings[-1][j],line[-1],rings[-1][(j+1)%sides],BARK[1],line[-1]-line[-2])

func _canopy(center: Vector2, height: float, radii: Vector2, depth: float, yaw: float, palette: Array, sides: int = 10) -> void:
	var levels: Array[Vector2] = [Vector2(-0.48,.33),Vector2(-.20,.80),Vector2(.04,1.0),Vector2(.34,.78),Vector2(.52,.36)]
	var rings: Array[PackedVector3Array] = []
	for i in levels.size():
		var ring := PackedVector3Array()
		for j in sides:
			var angle := TAU*float(j)/sides + (i%2)*PI/sides
			var edge := Vector2.from_angle(angle)*radii*levels[i].y*_rng.randf_range(.80,1.07)
			ring.append(_pos(center+edge.rotated(yaw),height+depth*(levels[i].x+_rng.randf_range(-.14,.12))))
		rings.append(ring)
	for i in range(1,rings.size()):
		for j in sides:
			var next := (j+1)%sides
			var color: Color = palette[mini(i-1,palette.size()-1)]
			color = color.darkened(.13 * (0.5 + .5 * sin(j * 1.56 + yaw)))
			var outside := .5*(rings[i-1][j]+rings[i-1][next])-_pos(center,height)
			_outward_quad(_leaf,rings[i-1][j],rings[i][j],rings[i][next],rings[i-1][next],color,outside)
	var cap := _pos(center+Vector2(0.17,-.09)*radii,height+depth*.65)
	var bottom := _pos(center,height-depth*.57)
	for j in sides:
		_outward_triangle(_leaf,rings[-1][j],cap,rings[-1][(j+1)%sides],palette[3],Vector3.UP)
		_outward_triangle(_leaf,rings[0][j],rings[0][(j+1)%sides],bottom,palette[0],Vector3.DOWN)

func _woods(bounds: Rect2) -> void:
	# Mixed brush, lean pines and wide broadleaf clusters read as a real copse.
	var sites := PackedVector2Array()
	var span := minf(bounds.size.x,bounds.size.y)
	var count := clampi(roundi(bounds.get_area()/19000),5,16)
	for i in count*13:
		if sites.size()>=count:
			break
		var center := _pivot + Vector2(_rng.randf_range(-.48,.48),_rng.randf_range(-.48,.48))*bounds.size
		var crowded := false
		for previous: Vector2 in sites:
			if center.distance_squared_to(previous)<43.0*43.0:
				crowded = true
		var spread := minf(span*.19,_rng.randf_range(21,47))
		if crowded or not _touches_ground(center,Vector2.ONE*spread*.36,0.0):
			continue
		sites.append(center)
		_remember(center,Vector2.ONE*spread*.36,0.0)
		var mode := _rng.randi_range(0,4)
		var height := spread*_rng.randf_range(2.20,4.2)
		var horizontal := Vector2.from_angle(_rng.randf()*TAU)*spread*.52
		var axis := horizontal.normalized()
		match mode:
			0:
				# Low shrubs lean into the foot of the obstacle rather than
				# making a tall repeated silhouette at every usable edge.
				for k in 3:
					var p := center+axis.rotated(k*2.09)*spread*.29
					_canopy(p,spread*.37+k*2.0,Vector2(spread*.63,spread*.52),spread*.59,i+k,LEAF_DRY,9)
			1,2:
				_tube(PackedVector3Array([_pos(center,-1.5),_pos(center+horizontal*.21,height*.39),
					_pos(center+horizontal,height*.98)]),[spread*.24,spread*.14,spread*.047],9)
				for tier in 4:
					var rad := spread*(1.06-tier*.22)
					_canopy(center+horizontal*(.64+tier*.12),height*(.49+tier*.15),
						Vector2(rad,rad*_rng.randf_range(.72,.96)),spread*.84,float(i+tier)*.43,NEEDLES,9)
			_:
				_tube(PackedVector3Array([_pos(center,-1.5),_pos(center+horizontal*.31,height*.34),
					_pos(center+horizontal,height*.83)]),[spread*.28,spread*.17,spread*.054],9)
				_canopy(center+horizontal*.47,height*.78,Vector2(spread*1.38,spread*.99),spread*1.1,i,LEAVES,12)
				for j in 4:
					var p:=center+horizontal+axis.rotated(j*1.9)*spread*.66
					var top:=height*_rng.randf_range(.65,.98)
					_tube(PackedVector3Array([_pos(center+horizontal*.50,height*.46),_pos(p,top)]),
						[spread*.105,spread*.035],6)
					_canopy(p,top,Vector2(spread*.90,spread*.73),spread*.82,j+i,LEAF_DRY if mode==4 else LEAVES,11)
