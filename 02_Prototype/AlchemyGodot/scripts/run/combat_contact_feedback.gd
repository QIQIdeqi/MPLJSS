extends Node2D
## Hits and damage receipts drive these screen-space accents. This never
## changes collision, AI, damage, casts, time scale, or objective progress.
const REDRAW := preload("res://scripts/run/combat_redraw.gd")
const GRAPHICS := preload("res://scripts/settings/graphics.gd")
const MOTIONS := preload("res://art/vfx/distillery/motions.png")
const CONTACT_ROW := 27
const KICK_SECONDS := 0.095
const KICK_INTERVAL := 0.30
const LIMIT := 22
const PER_TICK := 5
const PEARL := Color("#fff0d0")
const GOLD := Color("#ffca80")
const RUST := Color("#f4775e")

enum Weight { LIGHT, HEAVY, FINISHER }
var field: Node2D
var contacts: Array[Dictionary] = []
var hurt_left := 0.0
var hurt_duration := 0.27
var hurt_heading := Vector2.ZERO
var hurt_tone := 1.0
var guarded := false
var kick_cooldown := 0.0
var kick := Vector2.ZERO
var reduced := false
var last_frame := -1
var ordinary_in_frame := 0

func attach(new_field: Node2D) -> void:
	field = new_field
	name = "CombatContactFeedback"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 2
	process_priority = 30
	set_process(false)

static func weight_of(dealt: float, baseline: float, finisher: bool) -> Weight:
	if finisher:
		return Weight.FINISHER
	if dealt >= maxf(0.5, baseline) * 2.45:
		return Weight.HEAVY
	return Weight.LIGHT

# The sprite recoils for a few frames while its collision and attack timers stay put.
static func recoil(impulse: Vector2, seconds: float) -> Vector2:
	if seconds >= 0.145:
		return Vector2.ZERO
	var peak := 0.030
	if seconds <= peak:
		return impulse * lerpf(0.65, 1.0, smoothstep(0.0, peak, seconds))
	return impulse * (1.0 - smoothstep(peak, 0.145, seconds))

func shake_offset() -> Vector2:
	var t := (KICK_INTERVAL - kick_cooldown) / KICK_SECONDS
	return Vector2.ZERO if t >= 1.0 else kick * cos(t * TAU) * (1.0 - t) * (1.0 - t)

func reset() -> void:
	contacts.clear()
	kick_cooldown = 0.0
	hurt_left = 0.0
	last_frame = -1
	queue_redraw()
	set_process(false)

func opponent(at:Vector2, from:Vector2, amount:float, baseline:float, finisher:bool,
		elevation := 0.25, critical := false, secondary := false) -> void:
	if amount <= 0.0 or not at.is_finite():
		return
	var grade := weight_of(amount,baseline,finisher)
	if critical and not finisher:
		grade = Weight.HEAVY
	var tick := Engine.get_physics_frames()
	if last_frame != tick:
		last_frame = tick
		ordinary_in_frame = 0
		reduced = GRAPHICS.workshop_low_flash(get_node_or_null("/root/GameSettings"))
	if grade == Weight.LIGHT:
		if ordinary_in_frame >= PER_TICK:
			return
		ordinary_in_frame += 1
	if contacts.size() >= LIMIT:
		var light := contacts.find_custom(func(item:Dictionary)->bool: return item.grade == Weight.LIGHT)
		if grade == Weight.LIGHT and light < 0:
			return
		contacts.remove_at(maxi(0,light))
	var dir := from.direction_to(at) if from.is_finite() else Vector2.ZERO
	if dir.is_zero_approx():
		dir = Vector2.RIGHT
	# Only a substantial direct blow gets a single small, non-stacking camera kick.
	if not secondary and not reduced and kick_cooldown <= 0.0 and (critical or amount >= baseline * 2.45):
		var point := _project(at, elevation)
		if get_viewport_rect().has_point(point):
			kick = _screen_heading(at, dir) * (3.0 if critical else 2.0)
			kick_cooldown = KICK_INTERVAL
	contacts.append({"at":at,"dir":dir,"height":elevation,"critical":critical,
		"grade":grade,"time":0.0,"duration":[.14,.17,.19][grade]})
	set_process(true)
	REDRAW.request(self)

func received(dealt:float, health_cap:float, incoming_direction:Vector2) -> void:
	if dealt <= 0.0:
		return
	guarded = false
	hurt_tone = lerpf(.75,1.2,clampf(dealt/maxf(1.0,health_cap)*3.5,0.0,1.0))
	hurt_heading = incoming_direction.normalized() if incoming_direction.is_finite() else Vector2.ZERO
	hurt_duration = .30
	hurt_left = hurt_duration
	set_process(true)
	REDRAW.request(self)

func blocked(toward_source:Vector2) -> void:
	if hurt_left > 0.0 and not guarded:
		return
	guarded = true
	hurt_tone = .92
	hurt_heading = toward_source.normalized() if toward_source.is_finite() else Vector2.ZERO
	hurt_duration = .18
	hurt_left = hurt_duration
	set_process(true)
	REDRAW.request(self)

func _process(delta:float) -> void:
	if not is_instance_valid(field):
		return
	for i in range(contacts.size()-1,-1,-1):
		contacts[i].time += delta
		if contacts[i].time >= contacts[i].duration:
			contacts.remove_at(i)
	kick_cooldown = maxf(0.0, kick_cooldown-delta)
	hurt_left = maxf(0.0,hurt_left-delta)
	queue_redraw()
	if contacts.is_empty() and hurt_left <= 0.0 and kick_cooldown <= 0.0:
		set_process(false)

func _project(at:Vector2, elevation:float) -> Vector2:
	if is_instance_valid(field.hd_view) and is_instance_valid(field.hd_view.world_view):
		return field.hd_view.world_view.screen_at(at,elevation)
	return field.get_global_transform_with_canvas() * at - Vector2(0,elevation*100.0)

func _screen_heading(at:Vector2, direction:Vector2) -> Vector2:
	if direction.is_zero_approx():
		return Vector2.ZERO
	return _project(at,.36).direction_to(_project(at+direction*84.0,.36))

func _draw() -> void:
	if not is_instance_valid(field) or field.world_controls_blocked() or get_tree().paused:
		return
	var screen := get_viewport_rect().grow(48)
	for hit:Dictionary in contacts:
		var at := _project(hit.at,hit.height)
		if not at.is_finite() or not screen.has_point(at):
			continue
		var t := float(hit.time)/float(hit.duration)
		var grade := int(hit.grade)
		var span := float([54.0,74.0,86.0][grade])
		var dir := _screen_heading(hit.at,hit.dir)
		var tint := Color("ffad75") if hit.critical else Color("ffe6aa") if grade else Color("fff9e4")
		tint.a = (0.53 if reduced else 1.0) * (1.0-smoothstep(.66,1.0,t))
		var cell := Rect2(floorf(t*12.0)*64.0, CONTACT_ROW*64.0, 64.0, 64.0)
		var size := Vector2(span, span * (0.88 if grade else 0.74))
		draw_set_transform((at + dir * (t * 7.0)).round(), dir.angle())
		draw_texture_rect_region(MOTIONS,Rect2(-size*0.5,size),cell,tint)
	draw_set_transform(Vector2.ZERO, 0.0)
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
