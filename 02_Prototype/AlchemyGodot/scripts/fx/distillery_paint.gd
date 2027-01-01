extends RefCounted
## A single painting path for the HD view and the canvas skill range. The combat
## dictionary owns positions and time. Only a hit gets an independent tail.
const HD_ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const SHEET := preload("res://art/vfx/distillery/motions.png")
const BURSTS := preload("res://art/vfx/distillery/bursts.png")
const EMBER := preload("res://art/vfx/distillery/ember.png")
const BURST_ROWS := 7
const DETAIL_ROWS := {8:0, 9:1, 10:2, 11:3, 24:4, 34:5, 35:6}
const VIAL := preload("res://scenes/fx/brew_result_vial.png")
const TIDE_VIAL := preload("res://art/vfx/family/tide/brew_result_vial.png")
const POOL := &"_distillery_idle"
const FRAMES := 12
const ROWS := 48
const CELL := 64.0
const FPS := 18.0
const MAX_IDLE := 72

class World extends Node3D:
	var paint
	func _process(delta: float) -> void:
		paint.sample(delta)

class Flat extends Node2D:
	var paint
	func _process(delta: float) -> void:
		paint.sample(delta)


static func start_world(parent: Node3D, info: Dictionary) -> void:
	_start(parent, info, true)


static func start_canvas(parent: Node2D, info: Dictionary) -> void:
	_start(parent, info, false)


static func _start(parent: Node, info: Dictionary, hd: bool) -> void:
	if not is_instance_valid(parent) or parent.is_queued_for_deletion():
		return
	if not parent.has_meta(POOL):
		parent.set_meta(POOL, [])
	var idle: Array = parent.get_meta(POOL)
	var node
	while not idle.is_empty():
		node = idle.pop_back()
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			break
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		node = World.new() if hd else Flat.new()
		node.paint = new()
		node.paint.host = node
		node.paint.world = hd
		node.set_meta("skill_expansion_fx", true)
	node.set_meta("skill_id", info.get("skill_id", ""))
	node.set_meta("event", info.event)
	if node.get_parent() == null:
		parent.add_child(node)
	node.paint.begin(info)


var host
var world := false
var sprites: Array[Node] = []
var cursor := 0
var ground_height: Callable
var state: Dictionary
var generation: int
var number: int
var family: int
var direction: Vector2
var right: Vector3
var down: Vector3
var position: Vector2
var height: float
var radius: float
var width: float
var age: float
var phase: float
var frame: int
var alpha: float
var body_scale := 1.0
var hit: bool
var _tint := Color.WHITE
var slam := false
var end_time: float


func begin(info: Dictionary) -> void:
	_tint = info.get("fx_tint",Color.WHITE)
	state = info.get("state", {})
	generation = int(state.get("_pool_generation", 0))
	number = clampi(int(state.get("number", info.get("number", 1))), 1, 200)
	family = floori((number - 1) * 0.02)
	ground_height = info.get("surface_y", Callable())
	position = info.get("target", Vector2.ZERO)
	radius = float(info.get("radius", 12.0))
	age = 0.0
	hit = info.event == "distill_hit"
	# Range attacks supply world-space extents. Their sprites and clamps
	# also need the factor, but detached bodies already store settled radii.
	body_scale = float(state.get("body_scale",1.0)) if not hit or state.get("form","")=="impact" else 1.0
	slam = hit and number == 40 and state.get("slam", false)
	if hit:
		# An impact can outlive an immediately recycled projectile.
		if state.has("ether_tail") or state.get("thread_snap",false):
			direction = state.get("dir",Vector2.RIGHT)
			end_time = float(state.get("ether_tail",.22))
			if state.get("thread_snap",false):
				end_time /= maxf(.01,float(state.get("velocity_scale",1.)))
		elif state.get("stone_crack",false):
			direction = state.dir
			end_time = .38
		elif state.get("bubble_pop",false):
			direction = state.dir
			end_time = .41
		else:
			state = {}
			end_time = 0.34 if radius >= 30.0*body_scale else 0.21
		if number in [31,32,33,34,35,36,37,38,39,40] and radius >= 30.0*body_scale:
			end_time = 0.40 if slam else (0.23 if number == 40 else 0.35)
	host.show()
	host.set_process(true)
	sample(0.0)


func recycle() -> void:
	state = {}
	ground_height = Callable()
	host.hide()
	host.set_process(false)
	var idle: Array = host.get_parent().get_meta(POOL)
	if idle.size() < MAX_IDLE:
		idle.append(host)
	else:
		host.queue_free()


func sample(delta: float) -> void:
	if not host.is_processing():
		return
	if hit:
		age += delta
		if age >= end_time:
			recycle()
			return
	elif state.is_empty() or state.get("finished", false) or generation != int(state.get("_pool_generation", 0)):
		recycle()
		return
	var previous := cursor
	cursor = 0
	right = Vector3.RIGHT
	down = Vector3.DOWN
	if world and host.is_inside_tree():
		var camera: Camera3D = host.get_viewport().get_camera_3d()
		if camera:
			right = camera.global_basis.x.normalized()
			down = -camera.global_basis.y.normalized()
	if hit:
		phase = age / end_time
		alpha = 1.0
		frame = mini(floori(phase * FRAMES), FRAMES - 1)
		# A small stamp is still a stamp. Keep the authored animation and
		# move its clamps rather than applying the multiplier to radius again.
		var big := radius >= 30.0*body_scale
		var size := clampf(radius * 2.22, 82.0*body_scale, 206.0*body_scale) if big else clampf(radius * 2.6, 46.0*body_scale, 70.0*body_scale)
		if number==6 and not big:
			# A spark grazing the wire is distinct from either end exploding.
			stamp(27,position,24,31,0,1,1.-phase)
			stamp(46,position,24,18,0,1,1.-phase)
		elif state.get("stone_crack",false):
			preload("res://scripts/fx/distillery_stone.gd").impact(self)
		elif number >= 141 and number <= 150 and big:
			preload("res://scripts/fx/distillery_guard.gd").shatter(self)
		elif number >= 101 and number <= 150:
			preload("res://scripts/fx/distillery_crystal.gd").impact(self,size)
		elif number>=151 and number<=160:
			preload("res://scripts/fx/distillery_needle.gd").impact(self,size)
		elif number>=161 and number<=170:
			preload("res://scripts/fx/distillery_orb.gd").impact(self,size)
		elif number>=171 and number<=180:
			preload("res://scripts/fx/distillery_thread.gd").impact(self,size)
		elif state.get("bubble_pop",false):
			preload("res://scripts/fx/distillery_bubble.gd").impact(self)
		elif number>=181:
			preload("res://scripts/fx/distillery_support.gd").impact(self,size)
		elif number >= 81 and number <= 90:
			preload("res://scripts/fx/distillery_acid.gd").contact(self,size)
		elif big and number == 40:
			preload("res://scripts/fx/distillery_seal.gd").impact(self, size)
		elif big and number >= 31 and number <= 39:
			# Match the first contact frame with a compressed, glowing stone
			# before the rock splits outward into the native ground slam.
			var broad := number == 32
			var span := size * (1.35 if broad else 1.0)
			if phase < 0.18:
				stamp(30, position, 12, minf(span * 0.50, 76.0*body_scale), 0, 0.51, 1.0 - phase * 4.0)
			stamp(24, position, size * 0.12, span, 0, 0.65 if broad else 0.76)
			if number in [32,33]:
				floor_stamp(26, position, radius * 1.6, 1.0, 0.7, 0.0 if broad else PI * 0.5)
		else:
			stamp((8 if big else 4) + family, position, 14.0 if big else 24.0, size)
	else:
		if state.get("circling",false):
			# The spell's launch clock is parked while the rune steers it.
			age += delta
			frame = floori(age*FPS) % FRAMES
			phase = float(state.get("orbit_progress",0.0))
		else:
			age = float(state.get("age", 0.0))
			frame = floori(float(state.get("elapsed", age)) * FPS) % FRAMES
			phase = clampf(float(state.get("progress", age / maxf(0.01, float(state.get("duration", 1.0))))), 0.0, 1.0)
		position = state.get("pos", position)
		direction = state.get("dir", Vector2.RIGHT)
		if direction.is_zero_approx():
			direction = Vector2.RIGHT
		direction = direction.normalized()
		radius = maxf(2.0, float(state.get("radius", radius)))
		width = maxf(1.0, float(state.get("width", 8.0)))
		height = float(state.get("height", 0.0))
		alpha = 0.42 if state.get("dim", false) else 1.0
		var airborne := float(state.get("elapsed", age)) < float(state.get("travel", 0.0))
		compose("bottle" if airborne else String(state.get("form", "ball")), state.get("points", []))
	for i in range(cursor, previous):
		sprites[i].hide()


func at(point: Vector2, lift: float) -> Vector3:
	var z := float(ground_height.call(point)) if world and ground_height.is_valid() else 0.0
	return Vector3(point.x, lift + z + 6.0, point.y)


func quad(row: int, center: Vector3, across: Vector3, along: Vector3,
		opacity := 1.0, offset := 0, dye := Color.WHITE, texture: Texture2D = SHEET) -> void:
	if opacity <= 0.01 or across.cross(along).length_squared() < 0.001:
		return
	if cursor == sprites.size():
		var part
		if world:
			part = Sprite3D.new()
			part.pixel_size = 0.01
			part.shaded = false
			part.double_sided = true
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			part.render_priority = mini(3 + cursor, 32)
		else:
			part = Sprite2D.new()
			part.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			part.z_index = mini(3 + cursor, 32)
		host.add_child(part)
		sprites.append(part)
	var sprite = sprites[cursor]
	cursor += 1
	sprite.show()
	# At explosion scale a 64 px cell makes blocky debris. Sample the
	# high-resolution sheet without changing the gameplay footprint.
	var cell := CELL
	if texture == SHEET and DETAIL_ROWS.has(row) and across.length_squared() >= 96.0 * 96.0:
		texture = BURSTS
		row = DETAIL_ROWS[row]
		cell *= 2.0
	# A slot may alternate between whole glass, 64 px and 128 px regions.
	if sprite.texture != texture:
		if world:
			sprite.material_override = null
		else:
			sprite.material = null
		sprite.frame = 0
		sprite.hframes = 1
		sprite.vframes = 1
		sprite.texture = texture
		if texture == SHEET or texture == BURSTS or texture == EMBER:
			sprite.hframes = FRAMES
			sprite.vframes = BURST_ROWS if texture == BURSTS else (8 if texture == EMBER else ROWS)
		if world:
			HD_ATLAS.dress(sprite)
	if texture == SHEET or texture == BURSTS or texture == EMBER:
		sprite.frame = row * FRAMES + posmod(frame + offset, FRAMES)
	sprite.modulate = Color(dye * _tint, opacity * alpha)
	var x := across / cell
	var y := along / cell
	if world:
		sprite.transform = Transform3D(Basis(x, -y, x.cross(-y).normalized()), center * 0.01)
	else:
		sprite.transform = Transform2D(flat(x), flat(y), flat(center))


static func flat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z - point.y)


func stamp(row: int, point: Vector2, lift: float, size: float, angle := 0.0,
		stretch := 1.0, opacity := 1.0, offset := 0, dye := Color.WHITE) -> void:
	var x := right * cos(angle) + down * sin(angle)
	var y := down * cos(angle) - right * sin(angle)
	quad(row, at(point, lift), x * size, y * size * stretch, opacity, offset, dye)


func vial(point: Vector2, lift: float, angle: float, opacity := 1.0) -> void:
	var glass := VIAL if family == 0 else TIDE_VIAL
	var tint := Color.WHITE
	if number >= 81 and number <= 90:
		tint = Color("bdff70")
	elif family == 3:
		tint = Color("b9ffca")
	var x := right * cos(angle) + down * sin(angle)
	var y := down * cos(angle) - right * sin(angle)
	quad(0, at(point, lift), x * 32.0 * body_scale, y * 32.0 * body_scale, opacity, 0, tint, glass)


func floor_stamp(row: int, point: Vector2, r: float, opacity := 1.0,
		stretch := 1.0, angle := 0.0, dye := Color.WHITE) -> void:
	if row in [14,18,19,45] and stretch == 1.0 and angle == 0.0:
		preload("res://scripts/fx/distillery_seal.gd").ground(self, row, point, r, opacity, dye)
		return
	var x := Vector3(cos(angle), 0, sin(angle)) * 2.6 * r
	quad(row, at(point, 0), x, Vector3(-x.z, 0, x.x) * stretch, opacity, 0, dye)


func strip(row: int, start: Vector2, end: Vector2, lift: float, thickness: float, opacity: float) -> void:
	var a := at(start, lift)
	var b := at(end, lift)
	var d := b - a
	if d.length_squared() < 0.25:
		return
	var across := Vector3(-d.z, 0.0, d.x).normalized()
	quad(row, (a + b) * 0.5, d * 1.10, across * thickness, opacity)


func screen_axis(dir: Vector2) -> Vector3:
	var axis := Vector3(dir.x,0,dir.y)
	return (right*axis.dot(right) + down*(axis.dot(down) if world else dir.y)).normalized()


func normal_axis(axis: Vector3) -> Vector3:
	return down*axis.dot(right)-right*axis.dot(down)


func paint_ray(a: Vector2,b: Vector2,index: int,size: float) -> void:
	# Construct the barrel, aperture and core in the same projected basis.
	var first := at(a,24)
	var end := at(b,24)
	var dir := screen_axis(b-a)
	var lateral := normal_axis(dir)
	var secondary := index>0 and number==46
	var start := first
	if not secondary:
		start = first.lerp(end,minf(.26,21.0/a.distance_to(b)))
		var diameter := clampf(50.0*body_scale+size*.86,52.0*body_scale,92.0*body_scale)
		if number==44: diameter *= .76
		quad(2,start,dir*diameter*.46,lateral*diameter,.97,0,Color.WHITE,EMBER)
		stamp(46 if family==0 else 27,a.lerp(b,first.distance_to(start)/maxf(.01,first.distance_to(end))),24,diameter*.52)
	var shaft := end-start
	var breadth := clampf(size*5.6,14*body_scale,210*body_scale)
	if number==46: breadth *= .29 if secondary else .54
	quad(20+family,start+shaft*.5,shaft,lateral*breadth,.85 if number==46 and secondary else .96)
	quad(6 if family==0 else 7,start+shaft*.072,shaft*.144,lateral*breadth*.51,.98,0,Color.WHITE,EMBER)
	if not secondary:
		stamp(46 if family==0 else 27,b,24,38*body_scale)


func paint_hotspot(points: Array) -> void:
	# Lift along the camera's up axis so the flame stays above the actor's card.
	var center := at(position,0) - down*height
	var flash := clampf((float(state.get("flash",0.0))-age)/.13,0,1)
	if points.size() >= 2:
		var shaft := at(points[1],24) - center
		var projected := Vector2(shaft.dot(right),shaft.dot(down)) if world else flat(shaft)
		var lateral := (down*projected.x - right*projected.y).normalized()
		quad(20,center+shaft*.5,shaft,lateral*width*(3.2+1.6*flash),smoothstep(0,.48,flash))
	var fade := 1.0-smoothstep(.89,1.0,phase)
	var size := (84.0+14.0*flash)*smoothstep(0,.12,age)*fade*body_scale
	# Turn the PixelFX fireball's trail upward and flash its core on release.
	quad(0,center,down*size,-right*size,fade)
	quad(46,center,right*size*.58,down*size*.58,flash*.8*fade)


# The unlit seam is painted along the two clipped endpoints used for hits.
func _seam(a: Vector2,b: Vector2) -> void:
	var tint := Color(.98,.26,.12) if family==0 else Color(.78,.86,1.0)
	var glow := Color(1.0,.54,.21) if family==0 else Color(.57,.91,1.0)
	var row := 20+family
	var side := a.direction_to(b).orthogonal()
	var length := a.distance_to(b)
	var steps := clampi(ceili(length/21.0),3,13)
	var prev := a
	var flicker := .85+.14*sin(age*7.0)
	alpha = smoothstep(0,.10,age)*smoothstep(0,.20,float(state.left))
	for i in range(1,steps+1):
		var pt := a.lerp(b,float(i)/steps)
		if i<steps: pt += side*(4.1*sin(i*12.96)+3.1*cos(i*3.29))
		var delta := at(pt,0)-at(prev,0)
		if delta.length_squared()>.01:
			var across := Vector3(-delta.z,0,delta.x).normalized()
			quad(row,at(prev,0)+delta*.5,delta*1.4,across*19.0*body_scale,flicker,i,tint)
			if i%3==1:
				var end := pt+side*(10.0 if i%2==0 else -10.0)+(b-a).normalized()*7.0
				strip(row,pt,end,.2,7*body_scale,.74)
			if i%3==2:
				quad(46,at(pt,1),right*15*body_scale,down*15*body_scale,flicker,i,glow)
		prev = pt

func compose(form: String, points: Array) -> void:
	if number>=181:
		preload("res://scripts/fx/distillery_support.gd").compose(self)
		return
	if number>=151 and number<=160:
		preload("res://scripts/fx/distillery_needle.gd").compose(self)
		return
	if number>=161 and number<=170:
		preload("res://scripts/fx/distillery_orb.gd").compose(self)
		return
	if number>=171 and number<=180:
		preload("res://scripts/fx/distillery_thread.gd").compose(self)
		return
	if number in [39,40] and preload("res://scripts/fx/distillery_seal.gd").compose(self, form):
		return
	if number >= 31 and number <= 40 and state.has("afterglow"):
		# The impact node owns the rebound. Do not hold the intact seal over it.
		return
	if number >= 71 and number <= 80 and preload("res://scripts/fx/distillery_bubble.gd").compose(self,form,points):
		return
	if number >= 111 and number <= 120 and preload("res://scripts/fx/distillery_stone.gd").compose(self):
		return
	if number >= 121 and number <= 130 and preload("res://scripts/fx/distillery_quartz.gd").compose(self):
		return
	if number >= 141 and number <= 150 and preload("res://scripts/fx/distillery_guard.gd").compose(self):
		return
	if state.get("circling", false):
		# A rune redirects the skill itself. Never paint its old path as well.
		match number:
			2:
				# The active annulus uses 39% of the unscaled spell extent.
				radius = float(state.extent)*.39
				projectile(position,0,form)
			3:
				var wing := direction.orthogonal()*sin(age*21.0)*23.0*body_scale
				projectile(position-wing,0,form)
				projectile(position+wing,1,form)
			4:
				var spin := float(state.get("cross_spin",direction.angle()))+age*9.
				stamp(28,position,24.0,77.0*body_scale,spin,1.0,1.0,-frame)
			6:
				stamp(46,position,24,46*body_scale)
				stamp(27,position,24,22*body_scale)
			8:
				preload("res://scripts/fx/distillery_fire_ring.gd")._meteor(self)
			_:
				projectile(position, 0, form)
		return
	if number<=18 and preload("res://scripts/fx/distillery_fire_ring.gd").compose(self,form):
		return
	if number<=40 and preload("res://scripts/fx/distillery_fire.gd").compose(self,form,points):
		return
	if number in [28,29,108] and state.get("dim",false) and points.size()>=2:
		_seam(points[0],points[1])
		return
	if number in [28,29,108] and points.is_empty(): return
	if (number>=101 and number<=110) or (number>=131 and number<=140):
		preload("res://scripts/fx/distillery_crystal.gd").compose(self)
		return
	if number == 58 and not state.has("afterglow"):
		if age==0.0: position = state.goal
		alpha = .93
		floor_stamp(17,position,radius,.74)
		stamp(33,position,8.0+(84.0 if age==0.0 else height),49*body_scale)
		return
	if number==69 and state.get("dim",false):
		alpha = .91
		floor_stamp(16+family,position,113.0*body_scale,.34)
		floor_stamp(32,position,54.0*body_scale,.88,.55,direction.angle())
		return
	if number == 47:
		paint_hotspot(points)
		return
	if number >= 51 and number <= 60 and preload("res://scripts/fx/distillery_water.gd").compose(self):
		return
	if number >= 81 and number <= 90 and preload("res://scripts/fx/distillery_acid.gd").compose(self):
		return
	if number >= 91 and number <= 100 and preload("res://scripts/fx/distillery_pool_ink.gd").compose(self):
		return
	if number == 4 and points.size() == 4:
		# The four endpoints belong to the same rotating star.
		stamp(28, position, 24.0, 77.0*body_scale, position.direction_to(points[0]).angle() - frame * TAU / FRAMES)
		return
	match form:
		"wall", "line", "ray":
			if points.size() < 2:
				if form != "ray" and (state.get("dim", false) or not state.has("elapsed")):
					stamp(45 if family == 0 else 12 + family, position, 10, 44.0)
			else:
				for i in range(0, points.size() - 1, 2):
					segment(form, points[i], points[i + 1], i)
		"field", "ring", "impact", "mark":
			if points.is_empty():
				zone(form, position)
			else:
				for point in points:
					zone(form, point)
		_:
			if points.is_empty():
				projectile(position, 0, form)
			else:
				for i in points.size():
					projectile(points[i], i, form)


# The floor strip and upright PixelFX flames share the actual contact line.
# A pulse lifts the flames. Trace segments and the end of the trail stay low.
func _fire_line(a: Vector2, b: Vector2, index: int, size: float) -> void:
	var length := a.distance_to(b)
	var trace: bool = index>=state.get("active_ends",state.points.size())
	var boost := float(state.get("heat",0.0))
	var strength := smoothstep(0.0,.20,float(state.left))
	if state.get("dim",false):
		strip(26,a,b,-3.0,size*1.5,.80)
		return
	if trace: strength *= .51
	if number==26 and index>0 and not trace:
		strength *= lerpf(.39,1.0,index/float(state.active_ends))
	strip(20,a,b,-3.0,size*(1.9 if trace else 2.80),strength*(.56+.24*boost))
	var count := clampi(ceili(length/(30.0 if trace else 21.0)),1,20)
	var height_base := 55.0
	match number:
		23: height_base = 94.0+17.0*cos(index*3.2+age*12.0)
		24: height_base = 64.0 if index==4 else 43.0
		26: height_base = 50.0
		27: height_base = 72.0
		28: height_base = 86.0 if index==0 else 48.0
		30: height_base = 102.0 if size>55*body_scale else 50.0
	height_base *= body_scale
	var breadth := maxf(51.0*body_scale,length/count*2.28)*clampf(size/(36.0*body_scale),.89,1.38)
	for j in count:
		var offset := j*5+index*4
		var k := (j+.5+.15*sin(offset*5.2))/count
		var spot := a.lerp(b,k)
		var drift := .20*sin(offset*3.6+age*4.0)
		var crest := 1.0+.24*sin(age*8.0-offset*.9)+.30*boost
		if number==25: crest *= .7+k*.75
		if number==22: drift += .32*sin(age*5.03)
		var lift := height_base*crest*sqrt(strength)
		var wide := breadth*(1.0+.1*sin(offset*4.58))
		quad(31,at(spot,lift*.31),right*wide,(down+right*drift)*lift,.92*strength,offset)
	if not trace and number in [23,25,29] and boost>.08:
		var hot := a.lerp(b,.50) if number==23 else (a if number==29 and b.is_equal_approx(position) else b)
		stamp(25,hot,height_base*.36,height_base*.95,0.0,.95,boost*.8*strength,index*3)


func segment(form: String, a: Vector2, b: Vector2, index: int) -> void:
	var delta := b - a
	if delta.length_squared() < 0.25:
		return
	var angle := delta.angle()
	var size := clampf(width, 2.0*body_scale, 88.0*body_scale)
	if form == "wall":
		_fire_line(a,b,index,size)
		return
	if number >= 81 and number <= 100:
		var count := clampi(ceili(delta.length() / maxf(12.0, size * 1.5)), 1, 12)
		for j in count:
			floor_stamp(34 if number < 91 else 35, a.lerp(b, (j + 0.5) / count), size, 0.72)
		return
	if number >= 61 and number <= 70:
		# The native waterfall is laid flat. Its falling water runs forward
		# across the bar and the broken foam edge stays on the leading side.
		var across := Vector3(delta.x, 0.0, delta.y)
		var advance := Vector3(delta.y, 0.0, -delta.x).normalized()
		if advance.dot(Vector3(direction.x, 0.0, direction.y)) < 0.0:
			advance = -advance
		var length_px := clampf(size * 4.2, 39.0*body_scale, 72.0*body_scale)
		var center := at((a + b) * 0.5, 6.0) - advance * (length_px * 0.17)
		quad(32, center, across * 1.30, advance * length_px, 0.95)
		return
	if form == "ray" and family == 0:
		paint_ray(a,b,index,size)
		return
	var z := height + (0.0 if number in [13, 16, 32, 33, 34, 39] else 24.0)
	var thick := clampf(size * 5.6, 12.0*body_scale, 215.0*body_scale)
	strip(20 + family, a, b, z, thick, 0.92)


func zone(form: String, p: Vector2) -> void:
	if form == "mark":
		if family == 0:
			stamp(45, p, 30.0, clampf(radius * 2.0, 32.0, 72.0))
		else:
			stamp(12 + family, p, 26.0, clampf(radius * 2.0, 28.0, 60.0))
		return
	if form == "impact":
		frame = mini(floori(phase * FRAMES), FRAMES - 1)
		stamp(8 + family, p, 10.0 + height, maxf(36.0, radius * 2.45))
		return
	var fade := clampf((1.0 - phase) * 8.0, 0.0, 1.0)
	if form == "ring" or number in [2, 12, 17, 54, 84]:
		floor_stamp(12 + family, p, radius, fade, 1.0, 0.0, Color("bcff69") if number == 84 else Color.WHITE)
	elif number >= 91 and number <= 100:
		floor_stamp(17, p, radius, fade * 0.43)
		stamp(35, p, 12.0, radius * 2.44, 0.0, 0.82, fade)
	elif number >= 81 and number <= 90:
		floor_stamp(13, p, radius * 0.91, fade * 0.68, 1, 0, Color("b8fb62"))
		stamp(34, p, 4, radius * 1.89, 0.0, 0.44, fade)
	else:
		floor_stamp(16 + family, p, radius, fade)


func projectile(p: Vector2, index: int, form: String) -> void:
	var a := direction.angle()
	var z := height + 24.0
	var gain := sqrt(maxf(1.0, float(state.get("power", 1.0))))
	var size := clampf(radius * 3.0, 32.0, 124.0) * gain
	if number <= 10: size = 59.0 * gain * body_scale
	var side := -1.0 if direction.x < 0.0 else 1.0
	if form == "bottle":
		var arc := 1.0 if number in [15, 16, 18] else (0.88 if number == 19 else 3.0 / 7.0)
		var lift := lerpf(33.0, 8.0, phase) + height * arc
		vial(p, lift, side * (0.38 + phase * TAU))
	elif form == "hammer":
		var extent := (99.0 if number == 32 else (58.0 if number == 34 else 74.0)) * gain * body_scale
		var seals := 2 if number == 34 else 1
		var held := height >= 65.0
		var drop := 1.0 - clampf(height / 84.0, 0.0, 1.0)
		floor_stamp(45, p, radius, 0.42 + 0.46 * drop)
		for j in seals:
			var spot := p if seals == 1 else p + direction.orthogonal() * radius * (0.48 if j == 0 else -0.48)
			var up := height + extent * 0.27
			if not held and drop < 0.99:
				stamp(25, spot, up + 24.0, extent * 1.38, 0.0, 1.0, 0.90)
			var w := extent * (0.72 if number == 33 else 1.0)
			# The block does not spin in flight. Its face hardens as it drops.
			var scale_in := smoothstep(0.0, 0.07, age) if held else 1.0
			stamp(30, spot, up, w * (0.75 + 0.25 * scale_in), 0, 0.68 if number == 32 else (1.45 if number == 33 else 1.0), 0.66 + 0.34 * scale_in, j * 5)
	elif form == "drop":
		if number <= 10:
			floor_stamp(12, p, radius * (1.22 - phase * .35), 0.86)
			stamp(0, p, z, size, PI * 0.5)
		else:
			floor_stamp(13, p, maxf(10.0, radius * 0.7), 0.53)
			stamp(33, p, height + 8.0, (32.0 if number in [53, 54, 60] else 44.0)*body_scale, 0, 2.2 if number == 52 else 1.0, 1.0, index)
	elif number >= 61 and number <= 70:
		floor_stamp(32, p, maxf(radius, 30.0), 0.94, 1.30, a)
	elif number == 2:
		stamp(12 + family, p, z, radius * 2.67 * body_scale)
	elif number == 3:
		stamp(0, p, z, size, a, 0.63, 1.0, index * 3)
	elif number == 5:
		var squash := 1.0-smoothstep(0,.13,minf(phase,1.0-phase))
		var stretch := sin(phase*TAU)*sin(phase*TAU)*.16
		if state.get("circling",false):
			squash = 0.0
			stretch = 0.0
		var ratio := 1.0+.3*squash-stretch
		quad(0,at(p,height+16.0/ratio),right*size*.84*ratio,down*size*.84/ratio,1.0,0,Color.WHITE,EMBER)
	elif number == 7:
		var axis := screen_axis(direction)
		var bite := 1.0 if not state.has("bit") else .87+.11*sin(age*60.0)
		quad(1,at(p,z)-axis*size*(.28 if state.has("bit") else .03),axis*size*1.16*bite,normal_axis(axis)*size,1.0,0,Color.WHITE,EMBER)
		for j in maxi(0,3-int(state.get("phase",0))):
			stamp(46,p+Vector2.RIGHT*(j-1)*8,45,12.0)
	elif number in [4, 9]:
		stamp(28 if number == 4 else 45, p, z, size, a)
	else:
		stamp(family, p, z, size, a)
