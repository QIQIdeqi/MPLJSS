extends Node2D
## A short, ground-space ink entrance. The field advances this on the same
## gameplay clock as the monster grace period; no nodes are spawned per mote.

const HOLD_SECONDS := 1.0
const INK := Color("#432d3c")
const EDGE := Color("#d3ad75")
const SCATTER := 6
const DESPAWN_EPSILON := 0.00001

var progress := 0.0
var phase := 0.0

static func begin(entry: Dictionary) -> void:
	var body: CharacterBody2D = entry.body
	var fx := new()
	fx.name = "EventEnemyArrival"
	fx.phase = float(posmod(hash(body.position), 1024)) * TAU / 1024.0
	body.add_child(fx)
	# Under the monster sprite, but above ordinary ground in both render paths.
	body.move_child(fx, 0)
	# The group is already committed by the caller. Keep skill knockback,
	# pulling and rewind from dragging a still-appearing silhouette.
	entry.spawn_grace_left = HOLD_SECONDS
	entry.spawn_grace_frame = Engine.get_physics_frames()
	entry.spawn_grace_fx = fx
	entry.anchored = true
	body.show_spawn_reveal(0.14)

static func hold(entry: Dictionary, delta: float) -> void:
	var body: CharacterBody2D = entry.body
	var dt := 0.0 if Engine.get_physics_frames() == int(entry.spawn_grace_frame) else maxf(delta, 0.0)
	var left := maxf(0.0, float(entry.spawn_grace_left) - dt)
	if left <= DESPAWN_EPSILON:
		left = 0.0
	var elapsed := HOLD_SECONDS - left
	var fx := entry.get("spawn_grace_fx") as Node2D
	if is_instance_valid(fx):
		fx.set_progress(elapsed / HOLD_SECONDS)
	body.advance_spawn_hold(dt, lerpf(0.14, 1.0, smoothstep(0.02, 0.46, elapsed)))
	entry.windup = {}
	if left > 0.0:
		entry.spawn_grace_left = left
	else:
		retire(entry)

static func retire(entry: Dictionary) -> void:
	if not entry.has("spawn_grace_left"):
		return
	var fx := entry.get("spawn_grace_fx") as Node2D
	if is_instance_valid(fx):
		fx.queue_free()
	entry.erase("spawn_grace_left")
	entry.erase("spawn_grace_frame")
	entry.erase("spawn_grace_fx")
	entry.erase("anchored")

func set_progress(value: float) -> void:
	progress = clampf(value, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	var open := smoothstep(0.0, 0.38, progress)
	var fade := 1.0 - smoothstep(0.48, 0.94, progress)
	var radius := lerpf(9.0, 31.0, open)
	var ink_fill := Color(INK, 0.28 * fade)
	draw_circle(Vector2.ZERO, lerpf(7.0, 19.0, open), ink_fill, true, -1.0, true)
	for i in 3:
		var angle := phase + float(i) * TAU / 3.0
		draw_arc(Vector2.ZERO, radius, angle, angle + 1.31, 12, Color(INK, 0.66 * fade), 2.7, true)
		draw_arc(Vector2.ZERO, radius - 3.0, angle + 0.09, angle + 1.01, 9, Color(EDGE, 0.72 * fade), 1.4, true)
	for i in SCATTER:
		var direction := Vector2.from_angle(phase + i * TAU / SCATTER)
		var drift := smoothstep(0.03, 0.65, progress)
		var at := direction * (13.0 + drift * (15.0 + posmod(i * 7, 8)))
		var alpha := (0.60 if i % 2 == 0 else 0.43) * (1.0 - smoothstep(0.17, 0.72, progress))
		draw_line(at, at - direction.orthogonal() * (2.0 + i % 3), Color(EDGE if i % 2 == 0 else INK, alpha), 2.1, true)
