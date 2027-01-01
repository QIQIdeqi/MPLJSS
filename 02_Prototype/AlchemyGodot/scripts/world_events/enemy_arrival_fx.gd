extends Node2D
## A short, ground-space ink entrance. The field advances this on the same
## gameplay clock as the monster grace period; no nodes are spawned per mote.

const REDRAW := preload("res://scripts/run/combat_redraw.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const HOLD_SECONDS := 1.0
const INK := Color("#432d3c")
const EDGE := Color("#d3ad75")
const SCATTER := 6
const OPEN_END := 0.38
const DUST_END := 0.72
# Dust reaches 35 px plus 4 px strokes, antialiasing and a camera margin.
const INK_BOUNDS := Rect2(-64, -64, 128, 128)
const DESPAWN_EPSILON := 0.00001

static var _ink_ring: ArrayMesh
static var _dust: ArrayMesh

var progress := 0.0
var phase := 0.0
var _ring_ready := false
var _dust_layer: Node2D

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
	value = clampf(value, 0.0, 1.0)
	if progress == value:
		return
	if value < progress:
		_ring_ready = false
	progress = value
	if not _ring_ready or QUALITY.current().decorative_density < 1.0:
		REDRAW.request(self)
		return
	# The seven antialiased shapes are fixed once open. Keep their canvas
	# commands and fade only this item; the six streaks have their own clock.
	self_modulate.a = 1.0 - smoothstep(0.48, 0.94, progress)
	if _dust_layer and _dust_layer.visible:
		if progress >= DUST_END:
			_dust_layer.hide()
		else:
			REDRAW.request(_dust_layer)

func _draw() -> void:
	_ring_ready = false
	self_modulate = Color.WHITE
	if _dust_layer:
		_dust_layer.hide()
	# Offscreen arrivals still advance and request a draw every tick, so
	# a camera pan reveals the current phase rather than restarting the ink.
	if not get_viewport_rect().intersects(get_global_transform_with_canvas() * INK_BOUNDS):
		return
	var open := smoothstep(0.0, OPEN_END, progress)
	var fade := 1.0 - smoothstep(0.48, 0.94, progress)
	var radius := lerpf(9.0, 31.0, open)
	if fade <= 0.0:
		return
	# Keep the artist's full-quality strokes. Lower settings share two meshes,
	# not 13 separately antialiased primitives per monster at wave startup.
	if QUALITY.current().decorative_density < 1.0:
		_draw_shared_ink(radius, fade)
		return
	_ring_ready = progress >= OPEN_END
	self_modulate.a = fade
	var ink_fill := Color(INK, 0.28)
	draw_circle(Vector2.ZERO, lerpf(7.0, 19.0, open), ink_fill, true, -1.0, true)
	for i in 3:
		var angle := phase + float(i) * TAU / 3.0
		draw_arc(Vector2.ZERO, radius, angle, angle + 1.31, 12, Color(INK, 0.66), 2.7, true)
		draw_arc(Vector2.ZERO, radius - 3.0, angle + 0.09, angle + 1.01, 9, Color(EDGE, 0.72), 1.4, true)
	if progress >= DUST_END:
		return
	if not _ring_ready:
		_draw_dust(self)
		return
	# A single temporary layer only for visible, open rings with live dust.
	if not _dust_layer:
		_dust_layer = Node2D.new()
		_dust_layer.draw.connect(_draw_dust.bind(_dust_layer))
		add_child(_dust_layer)
	_dust_layer.show()

func _draw_dust(layer: Node2D) -> void:
	var drift := smoothstep(0.03, 0.65, progress)
	var fade := 1.0 - smoothstep(0.17, DUST_END, progress)
	for i in SCATTER:
		var direction := Vector2.from_angle(phase + i * TAU / SCATTER)
		var at := direction * (13.0 + drift * (15.0 + posmod(i * 7, 8)))
		var alpha := (0.60 if i % 2 == 0 else 0.43) * fade
		layer.draw_line(at, at - direction.orthogonal() * (2.0 + i % 3), Color(EDGE if i % 2 == 0 else INK, alpha), 2.1, true)


func _draw_shared_ink(radius: float, fade: float) -> void:
	if not _ink_ring:
		_ink_ring = _build_ink(false)
		_dust = _build_ink(true)
	var ring := Transform2D(phase, Vector2.ZERO).scaled(Vector2.ONE * radius / 31.0)
	draw_mesh(_ink_ring, null, ring, Color(1, 1, 1, fade))
	if progress < DUST_END:
		var spread := lerpf(0.43, 1.0, smoothstep(0.03, 0.65, progress))
		var dust := Transform2D(phase, Vector2.ZERO).scaled(Vector2.ONE * spread)
		draw_mesh(_dust, null, dust, Color(1, 1, 1, 1.0 - smoothstep(0.17, DUST_END, progress)))

static func _build_ink(dust: bool) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	if dust:
		for i in SCATTER:
			var r := 28.0 + posmod(i * 7, 8)
			var color := Color(EDGE, 0.60) if i % 2 == 0 else Color(INK, 0.43)
			_band(mesh, r - 1.05, r + 1.05, i * TAU / SCATTER, (2.0 + i % 3) / r, 1, color)
	else:
		_band(mesh, 0.0, 19.0, 0.0, TAU, 32, Color(INK, 0.28))
		for i in 3:
			var a := float(i) * TAU / 3.0
			_band(mesh, 29.65, 32.35, a, 1.31, 11, Color(INK, 0.66))
			_band(mesh, 27.3, 28.7, a + 0.09, 0.92, 8, Color(EDGE, 0.72))
	return mesh.commit()

static func _band(mesh: SurfaceTool, inner: float, outer: float, angle: float,
		sweep: float, segments: int, tint: Color) -> void:
	mesh.set_color(tint)
	for i in segments:
		var a := Vector2.from_angle(angle + sweep * i / segments)
		var b := Vector2.from_angle(angle + sweep * (i + 1) / segments)
		var vertices := [a * inner, a * outer, b * outer]
		if inner > 0.0:
			vertices.append_array([b * outer, b * inner, a * inner])
		for p: Vector2 in vertices:
			mesh.add_vertex(Vector3(p.x, p.y, 0.0))

## Only the image outlives the encounter. Never keep a combat body out of its pool.
static func depart(field: Node2D, body: CharacterBody2D) -> void:
	if not body.is_visible_in_tree() or body.art.modulate.a <= 0.0:
		return
	var pose := Node2D.new()
	var sprite := body.art.duplicate(0) as Sprite2D
	pose.add_child(sprite)
	body.get_parent().add_child(pose)
	pose.transform = body.transform
	field.defeated_art[pose] = sprite
	fade(sprite, false).tween_callback(field.remove_defeated.bind(pose))

## Non-combatant transitions and survivor exits share the same short envelope.
## Enemy entry still uses hold() because the grace clock owns reveal progress.
static func fade(sprite: Sprite2D, entering: bool) -> Tween:
	if entering:
		if not sprite.visible:
			sprite.modulate.a = 0.0
		sprite.show()
	var tween := sprite.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(sprite, "modulate:a", 1.0 if entering else 0.0, 0.32)
	if not entering:
		tween.tween_callback(sprite.hide)
	return tween
