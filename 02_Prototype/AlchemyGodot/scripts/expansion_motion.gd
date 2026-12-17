extends "res://scripts/eleven_skill_painter.gd"
## Local to the existing expansion effect. Its collision clock, landing position,
## tracking, branch, expiry and terrain mask remain authoritative in both views.
const EXTRA := preload("res://scripts/simple_family_sheets.gd").SHEETS
const WIND := "sk_return_wind_powder"
const TRAIL_3D := preload("res://shaders/fire_trail.gdshader")
const TRAIL_2D := preload("res://shaders/fire_trail_canvas.gdshader")
const FIRE := preload("res://art/vfx/skill_expansion/fire_oil.png")
var oil: Array[Dictionary] = []
var oil_points := PackedVector4Array()
var terrain := Callable()
var bed_origin := Vector2.ZERO
var bed_height := 0.0
var heading := Vector2.RIGHT
var radius := 0.0
var kind := ""
var base := Color.WHITE
var drift := Vector2.ZERO
var previous := Vector2.ZERO
var renewal_ink: ShaderMaterial
var renewal_interval := 0.5

func _sheet(key: String) -> Texture2D:
	return EXTRA[key] if EXTRA.has(key) else super._sheet(key)

func bind(host: Node, info: Dictionary, mode: String, dir: Vector2, reach: float, ink: Color) -> void:
	id = String(info.skill_id)
	state = info.get("state", {})
	kind = mode
	heading = dir
	radius = reach
	base = ink
	previous = info.get("from", Vector2.ZERO)
	if host is Node3D:
		world = host
	else:
		canvas = Node2D.new()
		host.add_child(canvas)
	if id == "sk_fire_oil" and mode == "zone":
		terrain = info.get("surface_y",Callable())
		bed_origin = state.pos
		bed_height = terrain.call(bed_origin) if terrain.is_valid() else 0.0
		oil.append(state)
		oil_points.resize(32)
		if state.has("oil_path"):
			state.oil_path.painter = weakref(self)

func bind_renewal(material: ShaderMaterial) -> void:
	renewal_ink = material
	renewal_ink.set_shader_parameter("healing_atlas", _sheet("vital_root"))
	var runtime = state.get("runtime")
	renewal_interval = float(runtime.value("tick_interval")) if runtime else float(state.get("interval", 0.5))

# The first patch owns the strip. Combat still ticks each footprint independently.
func append_oil(patch: Dictionary) -> bool:
	if oil.is_empty() or oil.size() >= oil_points.size():
		return false
	var last: Dictionary = oil.back()
	if last.finished or Vector2(last.pos).distance_to(patch.pos) > 45.0:
		return false
	if terrain.is_valid() and absf(float(terrain.call(patch.pos)) - bed_height) > 5.0:
		return false
	oil.append(patch)
	return true

func paint_oil(age: float, floor_node: Node, ink: ShaderMaterial) -> bool:
	while not oil.is_empty() and oil.front().finished:
		oil.pop_front()
	if oil.is_empty():
		return false
	var shader := TRAIL_3D if world else TRAIL_2D
	if ink.shader != shader:
		ink.shader = shader
		ink.set_shader_parameter("width_px",radius)
	var area := Rect2(Vector2(oil.front().pos)-bed_origin,Vector2.ZERO)
	cursor = 0
	draw_order = -8
	for i in oil.size():
		var patch: Dictionary = oil[i]
		var at: Vector2 = patch.pos - bed_origin
		var elapsed := float(patch.duration) - float(patch.left)
		var warm := smoothstep(-0.035,0.13,elapsed) * smoothstep(0.0,0.42,patch.left)
		area = area.expand(at)
		oil_points[i] = Vector4(at.x,at.y,warm,0.73+0.27*warm)
		if warm < 0.02:
			continue
		var seed_phase := fposmod(patch.pos.x * 0.0173 + patch.pos.y * 0.0327,1.0)
		var flick := sin(TAU * (elapsed * 1.37 + seed_phase))
		var gust := sin(age * 4.8 + at.x * 0.026 - at.y * 0.018)
		var heat := warm * (0.80 + 0.12 * flick + 0.06 * gust)
		# Play only the living flame band of the PixelFX oil atlas. Its baked
		# dark pools are cropped off, so the shadow cannot double up on bends.
		var frame := 4 + floori((0.5+0.5*sin(TAU*(seed_phase+elapsed*0.86)))*6.99)
		var cell := FIRE.get_size() / Vector2(8,3)
		var uv := Rect2(cell*Vector2(frame%8,floorf(frame/8.0))+Vector2(19,15),Vector2(82,40))
		var size_y := radius * (0.98 + 0.28*seed_phase + 0.12*flick) * (0.55+0.45*heat)
		var base_point := _point(at,2.0)
		var axis := _down()*size_y - _axis()*(flick*3.5 + gust*6.0)
		_textured_quad(FIRE,uv,base_point-axis*0.46,_axis()*radius*1.42,axis,
			Color(1.0,0.94,0.77,minf(1.0,heat*1.17)),Vector2i(8,3))
	for i in range(cursor,sprites.size()):
		sprites[i].hide()
	area = area.grow(radius)
	ink.set_shader_parameter("span",area.size)
	ink.set_shader_parameter("low",area.position)
	ink.set_shader_parameter("seconds",age)
	ink.set_shader_parameter("path",oil_points)
	ink.set_shader_parameter("count",oil.size())
	if floor_node is MeshInstance3D:
		floor_node.scale = Vector3(area.size.x,area.size.y,2.0*radius) / (2.0*radius)
		floor_node.position = _ground(area.get_center())*0.01 + Vector3.UP*0.057
	else:
		floor_node.position = area.position
		floor_node.size = area.size
	return true

func play(age: float, phase: float, fade: float, lift: float, tip: Vector2, current: float, position: Vector2) -> void:
	cursor = 0
	draw_order = 2
	time = age
	var tint := Color(base, fade)
	var f: Vector2 = state.get("direction", heading)
	if f.is_zero_approx():
		f = heading
	var side := f.orthogonal()
	var at := Vector2.ZERO
	var beat := fposmod(age * 1.6, 1.0)
	match kind:
		"arc", "spark":
			# A charged grain and a folded spray travel on the combat arc.
			var progress := phase
			if state.has("left") and state.has("duration"):
				progress = 1.0 - float(state.left) / maxf(0.01, float(state.duration))
			var salt := id == "sk_thunder_salt"
			var trail := minf(43.0, 8.0 + progress * 108.0)
			var along := _ground(f * trail) + Vector3.UP * clampf((0.5 - progress) * 58.0, -lift * 0.5, 28.0)
			var head := _point(at, lift)
			quad("star_coal" if salt else "skate_shard", 0.15 + progress * 0.65,
					head - along * 0.5, along, _ground(side * (19.0 if salt else 18.0)), tint)
			if salt:
				billboard("salt_charge", 0.16 + beat * 0.29, at, lift, 54, 39, tint, age * 7.0)
		"burst":
			match id:
				"sk_thunder_salt":
					# One stroke from sky to target. The secondary branches are
					# condensed into the same short receipt, without a second hit.
					var power := 1.0 - smoothstep(0.25, 1.0, phase)
					var strike := smoothstep(0.02,0.13,phase)
					billboard("salt_arc", 0.045 + phase * 0.37, at, 97, 116 + 61 * power, 214, Color(base, strike * power))
					billboard("salt_charge", 0.14 + 0.77 * phase, at, 19, 74, 60, tint)
				"sk_fire_oil":
					for edge: float in [-1.0, 1.0]:
						billboard("star_coal", 0.3 + phase * 0.41, -f * (6 + 16 * phase) + side * edge * phase * 10.0,
								5.0 + 9.0 * sin(PI * phase), 21, 19, tint, edge * phase)
		"zone":
			if renewal_ink:
				_renewal(age)
		"oil_flare":
			# Keep damage feedback close to the embers, with no rising pillar.
			billboard("star_spark", phase, at, 8.0 + 4.0 * phase, 47, 29, tint)
		"ring":
			_mercury_front(current,age,fade)
		"ring_hit":
			var burst := 1.0 - pow(1.0-phase,3.0)
			billboard("water_crown",phase*0.75,at,12.0+5.0*burst,72,53,tint)
			billboard("cast_glint",phase*0.28,at,16.0,57,45,Color(base,fade*(1.0-phase)))
			for i in 3:
				var drop := f.rotated((i-1)*1.14)*burst*(14.0+6.0*i)
				var height := sin(PI*phase)*(19.0+8.0*(i%2))
				var size := (18.0+5.0*(i%2))*(1.0-0.52*phase)
				billboard("mercury_bead",beat,drop,8.0+height,size,size,tint)
		"cone":
			var half := float(state.get("half_angle", deg_to_rad(35.0)))
			var reach := radius * lerpf(0.33, 1.0, ease(minf(1.0, phase * 3.0), 0.4))
			for i in 3:
				var ray := f.rotated((i - 1.0) * half * 0.58)
				var head := ray * reach * (1.0 if i == 1 else 0.93)
				var breadth := maxf(4.0, reach * sin(half) * 0.96)
				ground("wind_foam", fposmod(0.28*i + phase, 1.0), head * 0.5, 12.0,
						head, ray.orthogonal() * breadth, tint)
				billboard("water_vapour", phase, head * 0.89, 9.0 + phase * 13.0, breadth * 0.8, 31, tint)
		"return_ready":
			# The first landing scatters powder at the heels. The player has
			# not chosen a second direction, so no wave or dash plays yet.
			for i in 6:
				var u := clampf((phase - 0.025 * i) / (1.0 - 0.025 * i), 0.0, 1.0)
				var spread := 1.0 - pow(1.0 - u, 3.0)
				var grain := -f.rotated((i - 2.5) * 0.64) * (5.0 + spread * (16.0 + 3.0 * (i % 3)))
				var lift_px := 2.0 + sin(PI * u) * (6.0 + 4.0 * (i % 2))
				var size := (14.0 + 5.0 * (i % 2)) * (1.0 - u * 0.54)
				billboard("water_bead", 0.54 - 0.42 * u, grain, lift_px, size, size, tint)
		"dash":
			if tip.length_squared() > 1.0:
				var forward := tip.normalized()
				var crosswise := forward.orthogonal()
				var closed: bool = state.get("closed", false)
				var finish := clampf((phase - 0.49) * 1.9, 0.0, 1.0)
				if id == WIND:
					# The bright end of the PixelFX spray points left in the
					# atlas. Lock it to the true foot position, including stops at walls.
					var trail := tip * (1.0 - smoothstep(0.38, 1.0, phase))
					ground("wind_foam", beat, tip - 0.5 * trail, 8.0, -trail, crosswise * 52.0, tint)
					for i in 4:
						var lane := crosswise * (9.0 if i % 2 else -9.0)
						var grain := tip - trail * (0.16 + 0.18 * i) + lane * (0.6 + phase)
						billboard("water_bead", beat, grain, 8.0 + 7.0 * sin(PI * phase + i), 15, 15, tint)
					if closed:
						billboard("water_crown", finish, tip, 8.0, 53.0, 32.0, tint)
				else:
					for edge: float in [-1.0, 1.0]:
						var lane := crosswise * edge * (7.0 + phase * 5.0)
						ground("skate_shard", beat, tip * 0.5 + lane, 7.0, tip, crosswise * 32.0, tint)
						var wake := lane + tip * (0.21 + 0.42 * phase)
						billboard("crystal_mica", beat, wake, 6 + 13 * sin(PI * phase),
								16.0, 20.0, tint, edge * phase * 1.4)
					if closed:
						billboard("frost_petals", finish, tip, 8.0, 69.0, 43.0, tint)
					else:
						ground("crystal_mica", phase, tip, 4.0, forward * 32, crosswise * 23, tint)
		"follow":
			if position.distance_squared_to(previous) > 0.01:
				drift = previous.direction_to(position)
			if drift.is_zero_approx():
				drift = heading
			var wake := -drift * (22.0 + 10.0 * sin(PI * phase))
			for hand: float in [-1.0, 1.0]:
				var wing := drift.orthogonal() * hand * (10.0 + 6.0 * sin(time * 12.0))
				ground("aether_shuttle", 0.25 + beat * 0.3, (wake + wing) * 0.56, 13.0,
						-(wake + wing), drift.orthogonal() * 17, tint)
			billboard("wing_fall", fposmod(age * 1.75, 0.77) + 0.09, wake * 0.76,
					19, 81, 65, tint)
		"charge":
			var fill := clampf(float(state.get("progress", phase)), 0, 1)
			for i in 3:
				var angle := TAU * i / 3.0 + 6.0 * phase
				var spot := Vector2.RIGHT * (14.0 + cos(angle) * 14 * (1.0 - fill))
				billboard("distill_dew", beat, spot, 12 + 26 * fill + 12 * sin(angle) * (1.0 - fill),
						8.0, 10.0, Color(base, 0.84 - 0.7 * fill))
			billboard("mana_release", 0.06, Vector2.RIGHT * 14, 12.0 + 26 * fill,
					27 + 24 * fill, 27 + 24 * fill, Color(base, 0.70 * fill))
		"spill":
			billboard("aether_knot", 0.07 + phase * 0.72, Vector2.RIGHT * 19, 7, 38, 29, tint)
		"heal", "recovery":
			billboard("dew_halo", beat, at, 26 + 8 * phase, 43, 70, tint)
			if kind == "heal":
				billboard("mana_release", phase, at, 32, 71, 64, Color(base, 0.66 * fade))
	previous = position
	for i in range(cursor, sprites.size()):
		sprites[i].hide()


func _renewal(age: float) -> void:
	# Real pools count down, resonance copies count up. Use the same clock for the
	# ground mark and the four droplets even when the pool follows the player.
	var duration := float(state.get("duration", 2.0))
	var elapsed := float(state.get("age", age))
	if state.get("kind") == "renewal_pool":
		elapsed = duration - float(state.left)
	var pulse := fposmod(elapsed / maxf(renewal_interval, 0.01), 1.0)
	var life := smoothstep(0.0, 0.13, elapsed) * smoothstep(0.0, 0.17, duration - elapsed)
	renewal_ink.set_shader_parameter("renewal_clock", Vector3(elapsed, pulse, life))
	var rise := sin(pulse * PI)
	var size := minf(13.0, radius * 0.18)
	for i in 4:
		var ray := Vector2.from_angle(TAU * i / 4.0 + elapsed * 0.40)
		var spot := ray * radius * (0.87 - 0.49 * smoothstep(0.22, 1.0, pulse))
		billboard("distill_dew", 0.24 + pulse * 0.43, spot, 4.0 + rise * 7.0,
				size, size * 1.22, Color(base, rise * life * 0.87))


func _mercury_front(current: float, seconds: float, fade: float) -> void:
	if current < 1.0:
		return
	# Keep a fixed set of travelling crests. Re-spacing them whenever the
	# radius changed made all the droplets teleport at once.
	var rise := smoothstep(6.0,70.0,current)
	var release := 1.0-smoothstep(0.0,0.19,seconds)
	if release > 0.0:
		billboard("water_crown",seconds*3.2,Vector2.ZERO,8.0,current*1.9,current*0.75,
			Color(base,0.92*release))
	for i in 9:
		var seed_phase := fposmod(i*0.618,1.0)
		var angle := TAU*i/9.0 + 0.16*sin(i*4.2) + seconds*(1.1+seed_phase)
		var normal := Vector2.from_angle(angle)
		var sweep := normal.orthogonal()
		var launch := fposmod(seed_phase+seconds*2.1,1.0)
		var lift := sin(PI*launch)*rise*fade
		var length := minf(current*0.55,30.0+32.0*seed_phase)
		var head := normal*maxf(0.0,current-6.0-4.0*launch)
		var streak := (sweep*0.92+normal*0.38)*length
		ground("water_jet",0.15+launch*0.38,head-streak*0.5,3.0,streak,
			normal*(9.0+10.0*lift),Color(base,fade*rise*(0.46+0.42*lift)))
		var size := 12.0+lift*(16.0+11.0*seed_phase)
		billboard("mercury_bead",launch,head,3.0+lift*(5.0+13.0*seed_phase),
			size*1.12,size,Color(base,lift))
		if i%2 == 0:
			billboard("water_bead",launch,head-sweep*(11.0+11.0*launch),
				7.0+25.0*lift,13,12,Color(base,lift))
