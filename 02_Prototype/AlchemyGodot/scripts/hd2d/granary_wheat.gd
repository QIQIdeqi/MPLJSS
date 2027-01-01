extends MultiMeshInstance3D
## The dim harvest on the rent line has no physics: one GPU batch for the
## contact shadows, the bronze undergrowth and the swaying ripe ears.
const WIND := preload("res://shaders/hd2d/granary_wheat.gdshader")
var _roots := PackedVector2Array()
var _seed := PackedColorArray()
var _wind := ShaderMaterial.new()


func configure(room: Rect2, unit: float) -> void:
	name = "HarvestVerge"
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wind.shader = WIND
	# Share the source of the landlord's ordinary wheat effect, not its glow.
	_wind.set_shader_parameter("sheet", load("res://art/manor/harvest_fx.png"))
	material_override = _wind
	var card := QuadMesh.new()
	card.subdivide_depth = 3
	var row := MultiMesh.new()
	row.transform_format = MultiMesh.TRANSFORM_3D
	row.use_custom_data = true
	row.mesh = card
	var groups := maxi(1, roundi(room.size.x / 118.0))
	var pitch := room.size.x / groups
	var rng := RandomNumberGenerator.new()
	rng.seed = 7081
	for layer in 3:
		for i in groups:
			var group_x := -room.size.x * 0.5 + (i + 0.5) * pitch
			var stems: int = [1, 4, 5][layer]
			for j in stems:
				var x := group_x + ((j + 0.5) / stems - 0.5) * pitch * 0.92
				var z := -6.0
				if layer != 0:
					x += rng.randf_range(-3.1, 3.1)
					z = (-12.0 if layer == 1 else -3.3) + rng.randf_range(-3.0, 2.4)
				var root := Vector2(x, z)
				var size := rng.randf_range(0.81, 1.0)
				_roots.append(root + room.get_center())
				_seed.append(Color(size, 0.0, rng.randf(), layer * 0.5))
	row.instance_count = _roots.size()
	for i in _roots.size():
		var loc := (_roots[i] - room.get_center()) * unit
		row.set_instance_custom_data(i, _seed[i])
		row.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(loc.x, 0.016, loc.y)))
	var width := room.size.x * unit + 2.0
	row.custom_aabb = AABB(Vector3(-width * 0.5, -0.1, -1.1), Vector3(width, 1.1, 2.2))
	multimesh = row


func sync(duel, player_at: Vector2, boss_at: Vector2, clock: float) -> void:
	visible = duel != null and duel.phase != "stun" and (duel.phase != "enter" or duel.elapsed >= 2.68)
	if not visible:
		return
	_wind.set_shader_parameter("wind", clock)
	var growing := smoothstep(2.68, 3.16, duel.elapsed) if duel.phase == "enter" else 1.0
	var sight: bool = duel.phase in ["track", "lock", "rush"]
	var start: Vector2 = boss_at if duel.phase == "rush" else duel.origin
	var turning: bool = duel.has_turn and not duel.past_turn
	var end: Vector2 = duel.turn if turning else duel.target
	var radius: float = duel.contact_radius()
	var sweep: bool = duel.phase == "frenzy" and duel.attack_time >= -duel.attack_warning and duel.attack_time <= 0.25
	for i in _roots.size():
		var at := _roots[i]
		var seed := _seed[i]
		var open := growing
		# Widen the windows around the two live symbols; a redirected charge
		# or the lone recovery ear can also fall anywhere between the tufts.
		for grain: Dictionary in duel.grains:
			var gap: Vector2 = grain.at - at
			open *= smoothstep(38.0, 55.0, (gap * Vector2(1, 0.59)).length())
		open *= smoothstep(34, 72, at.distance_to(player_at))
		open *= smoothstep(43, 82, at.distance_to(boss_at))
		if sight:
			var dist := at.distance_to(Geometry2D.get_closest_point_to_segment(at, start, end))
			if turning:
				dist = minf(dist, at.distance_to(Geometry2D.get_closest_point_to_segment(at, end, duel.target)))
			open *= lerpf(0.1, 1.0, smoothstep(radius, radius + 25, dist))
		elif sweep:
			var gap: Vector2 = at - duel.attack_origin
			if gap.length() <= duel.attack_radius + 30 and absf(gap.angle_to(duel.attack_aim)) < duel.attack_half + 0.25:
				open *= 0.20
		if seed.g != open:
			seed.g = open
			_seed[i] = seed
			multimesh.set_instance_custom_data(i, seed)
