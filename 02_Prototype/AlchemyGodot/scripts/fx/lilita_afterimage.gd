extends RefCounted
## A short trail sampled by distance along a real dash. The HD views mirror
## these same frozen frames and ages, never run a separate animation clock.

const COUNT := 5
const SPACING := 18.0
const LIFETIME := 0.20
const FIRST := Color(0.98, 1.22, 1.18, 0.58)
const LAST := Color(0.39, 0.69, 1.0, 0.0)

var frames: Array[Sprite2D] = []
var feet := PackedVector2Array()
var _life := PackedFloat32Array()
var _cursor := 0
var _next := 0.0
var _last := Vector2.INF
var _remaining := 0.0

func setup(art: Sprite2D) -> void:
	feet.resize(COUNT)
	_life.resize(COUNT)
	for i in COUNT:
		var ghost := Sprite2D.new()
		ghost.show_behind_parent = true
		ghost.region_enabled = true
		ghost.region_filter_clip_enabled = true
		ghost.hide()
		art.add_child(ghost)
		frames.append(ghost)

func clear() -> void:
	_remaining = 0.0
	_next = 0.0
	_life.fill(0.0)
	for ghost in frames:
		ghost.hide()

func advance(delta: float, art: Sprite2D, at: Vector2) -> void:
	if _remaining <= 0.0:
		return
	# A room change or a scripted reposition must not leave an old silhouette.
	if _last.distance_squared_to(at) > 128.0 * 128.0:
		clear()
		return
	_last = at
	_remaining = maxf(0.0, _remaining - delta)
	for i in COUNT:
		if _life[i] <= 0.0:
			continue
		_life[i] = maxf(0.0, _life[i] - delta) if _remaining > 0.0 else 0.0
		var ghost := frames[i]
		if _life[i] <= 0.0:
			ghost.hide()
			continue
		ghost.position = (feet[i] - at) / art.scale
		ghost.modulate = LAST.lerp(FIRST, _life[i] / LIFETIME)

func segment(art: Sprite2D, start: Vector2, end: Vector2, first: bool, teleport := false) -> void:
	if first:
		_next = 0.0
	var distance := start.distance_to(end)
	if distance < 0.01:
		return
	# A gate jump leaves one departing pose, never a row through the wall.
	if teleport:
		clear()
		_stamp(art, start, end)
		return
	var direction := (end - start) / distance
	while _next < distance:
		_stamp(art, start + direction * _next, end)
		_next += SPACING
	_next -= distance

func _stamp(art: Sprite2D, at: Vector2, end: Vector2) -> void:
	var ghost := frames[_cursor]
	feet[_cursor] = at
	_life[_cursor] = LIFETIME
	_last = end
	_remaining = LIFETIME
	_cursor = (_cursor + 1) % COUNT
	ghost.texture = art.texture
	ghost.region_rect = art.region_rect
	ghost.flip_h = art.flip_h
	ghost.flip_v = art.flip_v
	ghost.position = (at - end) / art.scale
	ghost.modulate = FIRST
	ghost.visibility_layer = art.visibility_layer
	ghost.show()


class TrailProjection:
	var cards: Array[Sprite3D] = []
	var _surface: Callable
	var _active := false

	func setup(parent: Node3D, project: Callable) -> void:
		_surface = project
		for i in COUNT:
			var card := Sprite3D.new()
			card.region_enabled = true
			card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			card.shaded = false
			card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			card.render_priority = -1
			card.hide()
			parent.add_child(card)
			cards.append(card)

	func sync(trail: RefCounted, portrait: Sprite3D) -> void:
		if cards.is_empty() or (not _active and trail._remaining <= 0.0):
			return
		_active = trail._remaining > 0.0
		for i in COUNT:
			var source: Sprite2D = trail.frames[i]
			var card := cards[i]
			if not source.visible or not portrait.visible:
				card.hide()
				continue
			card.basis = portrait.basis
			card.position = _surface.call(trail.feet[i])
			card.offset = portrait.offset
			card.pixel_size = portrait.pixel_size
			card.billboard = portrait.billboard
			card.texture = source.texture
			card.region_rect = source.region_rect
			card.flip_h = source.flip_h
			card.flip_v = source.flip_v
			card.modulate = source.modulate
			card.show()
