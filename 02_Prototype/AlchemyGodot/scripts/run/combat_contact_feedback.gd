extends Node2D
## Hits and damage receipts drive these screen-space accents. This never
## changes collision, AI, damage, casts, time scale, or objective progress.
const LIMIT := 22
const PER_TICK := 5
const INK := Color("#252029")
const PEARL := Color("#fff0d0")
const GOLD := Color("#ffca80")
const RUST := Color("#f4775e")
const DUSK := Color("#a84740")

enum Weight { LIGHT, HEAVY, FINISHER }
var field: Node2D
var contacts: Array[Dictionary] = []
var hurt_left := 0.0
var hurt_duration := 0.27
var hurt_heading := Vector2.ZERO
var hurt_tone := 1.0
var guarded := false
var last_frame := -1
var ordinary_in_frame := 0

func attach(new_field: Node2D) -> void:
	field = new_field
	name = "CombatContactFeedback"
	z_index = 2
	process_priority = 30
	set_process(false)

static func weight_of(dealt: float, baseline: float, finisher: bool) -> Weight:
	if finisher:
		return Weight.FINISHER
	if dealt >= maxf(0.5, baseline) * 2.45:
		return Weight.HEAVY
	return Weight.LIGHT

func opponent(at:Vector2, from:Vector2, amount:float, baseline:float, finisher:bool) -> void:
	if amount <= 0.0 or not at.is_finite():
		return
	var grade := weight_of(amount,baseline,finisher)
	var tick := Engine.get_physics_frames()
	if last_frame != tick:
		last_frame = tick
		ordinary_in_frame = 0
	if grade == Weight.LIGHT:
		if ordinary_in_frame >= PER_TICK:
			return
		ordinary_in_frame += 1
	if contacts.size() >= LIMIT:
		var light := contacts.find_custom(func(item:Dictionary)->bool: return item.grade == Weight.LIGHT)
		if grade == Weight.LIGHT and light < 0:
			return
		contacts.remove_at(maxi(0,light))
	contacts.append({"at":at,"dir":from.direction_to(at) if from.is_finite() else Vector2.ZERO,
		"grade":grade,"time":0.0,"duration":[.12,.185,.23][grade]})
	set_process(true)
	queue_redraw()

func received(dealt:float, health_cap:float, incoming_direction:Vector2) -> void:
	if dealt <= 0.0:
		return
	guarded = false
	hurt_tone = lerpf(.75,1.2,clampf(dealt/maxf(1.0,health_cap)*3.5,0.0,1.0))
	hurt_heading = incoming_direction.normalized() if incoming_direction.is_finite() else Vector2.ZERO
	hurt_duration = .30
	hurt_left = hurt_duration
	set_process(true)
	queue_redraw()

func blocked(toward_source:Vector2) -> void:
	if hurt_left > 0.0 and not guarded:
		return
	guarded = true
	hurt_tone = .92
	hurt_heading = toward_source.normalized() if toward_source.is_finite() else Vector2.ZERO
	hurt_duration = .18
	hurt_left = hurt_duration
	set_process(true)
	queue_redraw()

func _process(delta:float) -> void:
	if not is_instance_valid(field):
		return
	for i in range(contacts.size()-1,-1,-1):
		contacts[i].time += delta
		if contacts[i].time >= contacts[i].duration:
			contacts.remove_at(i)
	hurt_left = maxf(0.0,hurt_left-delta)
	queue_redraw()
	if contacts.is_empty() and hurt_left <= 0.0:
		set_process(false)

func _project(at:Vector2, elevation:float) -> Vector2:
	if is_instance_valid(field.hd_view) and is_instance_valid(field.hd_view.world_view):
		return field.hd_view.world_view.screen_at(at,elevation)
	return field.get_global_transform_with_canvas() * at - Vector2(0,elevation*80.0)

func _screen_heading(at:Vector2, direction:Vector2) -> Vector2:
	if direction.is_zero_approx():
		return Vector2.ZERO
	return _project(at,.36).direction_to(_project(at+direction*84.0,.36))

func _flare(at:Vector2, dir:Vector2, span:float, half_width:float, ink:Color, opacity:float) -> void:
	var normal := dir.orthogonal()
	var shape := PackedVector2Array([at-dir*span*.42,at+normal*half_width,
		at+span*dir,at-normal*half_width])
	draw_colored_polygon(shape,Color(ink,opacity))
	shape.append(shape[0])
	draw_polyline(shape,Color(INK,opacity*.80),1.6,true)

func _draw() -> void:
	if not is_instance_valid(field) or field.world_controls_blocked() or get_tree().paused:
		return
	var screen := get_viewport_rect().grow(48)
	for hit:Dictionary in contacts:
		var at := _project(hit.at,.42)
		if not at.is_finite() or not screen.has_point(at):
			continue
		var t := float(hit.time)/float(hit.duration)
		var alpha := 1.0-smoothstep(.09,1.0,t)
		var dir := _screen_heading(hit.at,hit.dir)
		if dir.is_zero_approx():
			dir = Vector2.RIGHT
		var grade := int(hit.grade)
		var span := [10.0,20.0,25.0][grade] as float
		_flare(at+dir*t*8.,dir,span*(.65+t*.65),3.0+grade*1.7,PEARL.lerp(GOLD,grade*.34),alpha)
		if grade != Weight.LIGHT:
			for wing: float in [-1.,1.]:
				var ray := dir.rotated(wing*.60)
				_flare(at+ray*(5.+14.*t),ray,7.+grade*2.,1.7,GOLD,alpha*.87)
		if grade == Weight.FINISHER:
			draw_arc(at,11.+18.*t,dir.angle()-1.25,dir.angle()+1.25,12,Color(GOLD,alpha*.68),2.0,true)
	if hurt_left <= 0.0:
		return
	var at := _project(field.player.position,.48)
	if not at.is_finite():
		return
	var t := 1.0 - hurt_left / hurt_duration
	var alpha := (1.0-smoothstep(.06,1.0,t))*hurt_tone
	var side := _screen_heading(field.player.position,hurt_heading)
	var tint := GOLD if guarded else RUST
	if side.is_zero_approx():
		# No known origin: show a two-pixel local tick, not an AoE outline.
		draw_line(at+Vector2(-4,-18),at+Vector2(4,-18),Color(tint,alpha*.60),1.5,true)
	else:
		# HUD direction tick, explicitly not a footprint or danger zone.
		var point := at+side*lerpf(29.0,34.0,t)
		var normal := side.orthogonal()
		draw_polyline(PackedVector2Array([point+side*5.0-normal*4.0,point,point+side*5.0+normal*4.0]),
			Color(tint.lerp(PEARL,.20),alpha*.70),1.8,true)
