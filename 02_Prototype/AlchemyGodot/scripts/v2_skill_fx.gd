extends Node3D

const HD_ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")

const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const FOOTPRINT := preload("res://scripts/fx/skill_ground_footprint.gd")
const SKILL_LIGHT := preload("res://scripts/v2_skill_light.gd")
const SPLIT_ALCHEMY_FX := preload("res://scripts/split_alchemy_fx.gd")
const BOTTLE_IMPACT := preload("res://scripts/blast_flask_impact.gd")
const BOTTLE_FLIGHT := preload("res://scripts/blast_flask_flight.gd")
const VIAL := preload("res://scenes/fx/brew_result_vial.png")
const MIST := preload("res://art/vfx/v2/mist_flask_cloud_24f.png")
const BRITTLE_SHATTER := preload("res://art/vfx/v2/pixelfx/brittle_mark_break.png")
const MITHRIL_FLIGHT := preload("res://art/vfx/v2/pixelfx/mithril_flight.png")
const MITHRIL_IMPACT := preload("res://art/vfx/v2/pixelfx/mithril_impact.png")
const GRAVITY_FLIGHT := preload("res://art/vfx/v2/pixelfx/gravity_flight.png")
const GRAVITY_ZONE := preload("res://art/vfx/v2/pixelfx/gravity_zone.png")
const ACID_IMPACT := preload("res://art/vfx/v2/pixelfx/acid_impact.png")
const ACID_ZONE := preload("res://art/vfx/v2/pixelfx/acid_zone.png")
const ACID_PIXEL_RANGE := preload("res://shaders/acid_pixelfx_range.gdshader")
const ACID_LIQUID := preload("res://scripts/acid_liquid_fx.gd")
const MIST_ZONE := preload("res://art/vfx/v2/pixelfx/mist_zone.png")
const CRYSTAL_IMPACT := preload("res://art/vfx/v2/pixelfx/crystal_impact.png")
const RUNE_BURST := preload("res://art/vfx/family/starfire/star_impact.png")
const OBSIDIAN_IMPACT := preload("res://art/vfx/v2/pixelfx/obsidian_impact.png")
const NEEDLE_FLIGHT := preload("res://art/vfx/v2/pixelfx/needle_flight.png")
const SPIRIT_GEL_FLIGHT := preload("res://art/vfx/v2/spirit_gel/spirit_gel_flight_24f.png")
const SPIRIT_GEL_IMPACT := preload("res://art/vfx/v2/spirit_gel/spirit_gel_impact_24f.png")
const ATLAS_COLUMNS := 8
const ATLAS_ROWS := 3
const ATLAS_FRAMES := ATLAS_COLUMNS * ATLAS_ROWS
const SPIRIT_GEL_IMPACT_FPS := 45.0
const WORLD_SCALE := 0.01
const FLOOR_Y := 0.055
const ZONE_FADE_DURATION := 0.45
const BREAK_DURATION := 0.36
const MARK_COLOR := Color("#ffc171")

static var box_mesh := BoxMesh.new()
static var shard_mesh := PrismMesh.new()
static var surface_materials: Dictionary[String, StandardMaterial3D] = {}
static var atlas_crops: Dictionary[String, AtlasTexture] = {}
static var fallback_animations: Dictionary[Texture2D, SpriteFrames] = {}
static var echo_symbol: ImageTexture
static var mark_textures: Dictionary[int, ImageTexture] = {}

var state: Dictionary = {}
var skill_id := ""
var event_name := ""
var split_side := 0
var age := 0.0
var zone_fade_left := ZONE_FADE_DURATION
var lifetime := 0.0
var world_radius := 0.6
var launch_point := Vector2.ZERO
var heading := Vector2.RIGHT
var sample_height := Callable()
var impact_point := Vector2.ZERO
var body: Node3D
var body_card: Sprite3D
var echo_badge: Sprite2D
var impact_card: Sprite3D
var library_card: Sprite3D
var zone_duration := 0.0
var floor_mat: ShaderMaterial
var acid_liquid: ACID_LIQUID
var pixel_pool_material: ShaderMaterial
var pixel_bubbles: Array[Sprite3D] = []

func start(info: Dictionary) -> void:
	skill_id = String(info.get("skill_id", ""))
	event_name = String(info.get("event", ""))
	var liquid_variant := skill_id == "sk_corrosive_flask" and bool(info.get("acid_liquid_3d", false))
	var pixel_range := skill_id == "sk_corrosive_flask"
	launch_point = info.get("from", Vector2.ZERO)
	var target: Vector2 = info.get("target", launch_point)
	impact_point = target
	sample_height = info.get("surface_y", Callable())
	state = info.get("state", info.get("projectile", {}))
	split_side = int(info.get("split_side", state.get("split_side", 0)))
	if split_side != 0:
		set_meta("split_side", split_side)
	heading = state.get("direction", launch_point.direction_to(target))
	if heading.is_zero_approx():
		heading = Vector2.RIGHT
	var radius_px := float(state.get("radius", info.get("radius", 42.0)))
	if skill_id == "sk_gravity_stone" and event_name == "impact":
		radius_px = float(info.get("impact_radius", radius_px * 0.62))
	world_radius = radius_px * WORLD_SCALE if radius_px > 0.0 else 0.42
	position = _surface_at(target)
	match event_name:
		"flight":
			if state.is_empty():
				queue_free()
				return
			lifetime = -1.0
			_make_flight()
			_move_flight()
		"zone_start":
			if state.is_empty():
				queue_free()
				return
			lifetime = -1.0
			position = _surface_at(state.get("pos", target))
			if liquid_variant:
				_make_acid_liquid()
			elif pixel_range:
				_make_pixel_pool()
			else:
				_make_zone()
		"mark_start":
			if state.is_empty():
				queue_free()
				return
			lifetime = -1.0
			_make_mark()
		"impact", "zone_tick":
			if liquid_variant:
				_make_acid_liquid()
			elif pixel_range and event_name == "impact":
				# The visible splash is 111 pixels across at its widest frame.
				_library_burst(ACID_IMPACT, 0.49, world_radius * 1.55 / 111.0, world_radius * 0.18)
			elif event_name == "impact":
				_impact(info.get("color", Color.WHITE))
			else:
				_zone_tick()
		"hop":
			_hop(target, launch_point)
	if is_zero_approx(lifetime):
		queue_free()
	elif split_side != 0:
		_add_split_accent(split_side)
	if HD_ATLAS.ART.enabled():
		# Flight sprites are parented to a moving body. Impact sprites are
		# direct children. Dress either after the first pose fixes its facing.
		for card: Sprite3D in [body_card, impact_card, library_card]:
			if card:
				HD_ATLAS.dress(card)
		for bubble in pixel_bubbles:
			# 97 x 36 is the painted crop *inside* a 140 x 100 frame.
			bubble.material_override = HD_ATLAS.sheet(bubble.texture, Vector2i(ATLAS_COLUMNS,ATLAS_ROWS),
					bubble.billboard, bubble.render_priority)

func _make_acid_liquid() -> void:
	acid_liquid = ACID_LIQUID.new()
	acid_liquid.name = "AcidLiquid3D"
	add_child(acid_liquid)
	acid_liquid.position.y = FLOOR_Y
	var tint := PALETTE.main_color(skill_id)
	if split_side != 0:
		tint = tint.lerp(SPLIT_ALCHEMY_FX.branch_color(split_side), 0.35)
	lifetime = acid_liquid.start(event_name, world_radius, tint, position)

func _make_pixel_pool() -> void:
	pixel_pool_material = ShaderMaterial.new()
	pixel_pool_material.shader = ACID_PIXEL_RANGE
	pixel_pool_material.set_shader_parameter("atlas", PALETTE.texture_for(ACID_ZONE, skill_id))
	pixel_pool_material.set_shader_parameter("accent", PALETTE.main_color(skill_id))
	pixel_pool_material.render_priority = -2
	if split_side != 0:
		pixel_pool_material.set_shader_parameter("accent", PALETTE.main_color(skill_id).lerp(SPLIT_ALCHEMY_FX.branch_color(split_side), 0.35))
		pixel_pool_material.set_shader_parameter("branch_palette", true)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * world_radius * 2.0
	var pool := MeshInstance3D.new()
	pool.name = "PixelFXRangePool"
	pool.mesh = quad
	pool.material_override = pixel_pool_material
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.position.y = 0.018
	pool.rotation_degrees.x = -90.0
	add_child(pool)
	# Preserve the original upright bubbling above the film. Keep the old flat
	# baseline out of these cards so it cannot be mistaken for the damage edge.
	var sites := [Vector2(-0.30, -0.31), Vector2(0.35, 0.27), Vector2(-0.38, 0.32)]
	for i in sites.size():
		var tint := Color.WHITE if split_side == 0 else Color.WHITE.lerp(SPLIT_ALCHEMY_FX.branch_color(split_side), 0.55)
		var pixel := world_radius * (0.010 if i == 0 else 0.007)
		var card := _card(PALETTE.texture_for(ACID_ZONE, skill_id), self, pixel, tint)
		card.region_enabled = true
		card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		card.position = Vector3(sites[i].x, 0.0, sites[i].y) * world_radius
		pixel_bubbles.append(card)
	_update_pixel_pool()

func _update_pixel_pool() -> void:
	var animation_frame := floori(age * 15.0) % ATLAS_FRAMES
	var fade := zone_fade_left / ZONE_FADE_DURATION
	pixel_pool_material.set_shader_parameter("atlas_frame", animation_frame)
	pixel_pool_material.set_shader_parameter("age", age)
	pixel_pool_material.set_shader_parameter("strength", fade)
	var camera := _world_camera()
	var upright := camera.global_basis.y.y if camera else 0.72
	for i in pixel_bubbles.size():
		var card := pixel_bubbles[i]
		var frame := (animation_frame + i * 7) % ATLAS_FRAMES
		card.region_rect = Rect2((frame % 8) * 140 + 22, floori(frame / 8.0) * 100 + 29, 97, 36)
		card.position.y = FLOOR_Y + 18.0 * card.pixel_size * upright
		card.modulate.a = fade

func _add_split_accent(side: int) -> void:
	match event_name:
		"flight":
			var accent := SPLIT_ALCHEMY_FX.new()
			body.add_child(accent)
			var trailing := skill_id not in ["sk_corrosive_flask", "sk_mist_flask"]
			accent.start_follow(side, false, trailing)
		"impact", "zone_start":
			var accent := SPLIT_ALCHEMY_FX.new()
			add_child(accent)
			var camera := _world_camera()
			if camera:
				accent.position = camera.global_basis.z.slide(Vector3.UP).normalized() * 0.14
			var height := 0.20 if event_name == "zone_start" else 0.37
			accent.start_mark(side, heading, height, 0.42)

func _process(delta: float) -> void:
	age += delta
	if lifetime >= 0.0 and age >= lifetime:
		queue_free()
		return
	if lifetime < 0.0 and state.get("finished", false):
		if event_name != "zone_start":
			queue_free()
			return
		zone_fade_left = maxf(0.0, zone_fade_left - delta)
		if is_zero_approx(zone_fade_left):
			queue_free()
			return
	if acid_liquid:
		acid_liquid.update_visual(age, zone_fade_left / ZONE_FADE_DURATION, float(state.get("tick_left", -1.0)))
	match event_name:
		"flight":
			_move_flight()
		"zone_start":
			position = _surface_at(state.get("pos", Vector2.ZERO))
			_update_zone()
		"mark_start":
			_move_mark()
	if impact_card:
		impact_card.frame = mini(floori(age * SPIRIT_GEL_IMPACT_FPS), ATLAS_FRAMES - 1)
		impact_card.modulate.a = 1.0 - smoothstep(0.34, lifetime, age)
	if library_card and lifetime > 0.0:
		library_card.frame = mini(floori(age / lifetime * ATLAS_FRAMES), ATLAS_FRAMES - 1)
		library_card.modulate.a = 1.0 - smoothstep(lifetime * 0.66, lifetime, age)
	if floor_mat and event_name != "zone_start":
		var progress := clampf(age / maxf(lifetime * 0.68, 0.06), 0.0, 1.0)
		floor_mat.set_shader_parameter("wave_radius", lerpf(0.13, 0.92, 1.0 - pow(1.0 - progress, 2.0)))
		floor_mat.set_shader_parameter("age", age)
		floor_mat.set_shader_parameter("strength", 1.0 - smoothstep(0.10, 1.0, progress))

func _make_flight() -> void:
	body = Node3D.new()
	add_child(body)
	match skill_id:
		"sk_mithril_drop":
			library_card = _library_sprite(MITHRIL_FLIGHT, body, 0.023)
		"sk_gravity_stone":
			library_card = _library_sprite(GRAVITY_FLIGHT, body, 0.0067)
		"sk_corrosive_flask":
			body_card = _card(PALETTE.texture_for(VIAL, skill_id), body, 0.0045, Color.WHITE, true)
			SKILL_LIGHT.add(body, Vector3.ZERO, 0.34, Color(PALETTE.light_color(skill_id), 0.43))
		"sk_mist_flask":
			var vial := _crop(PALETTE.texture_for(MIST, skill_id), Rect2(558, 441, 36, 48))
			body_card = _card(vial, body, 0.0055, Color.WHITE, true)
			SKILL_LIGHT.add(body, Vector3.ZERO, 0.36, Color(PALETTE.light_color(skill_id), 0.40))
		"sk_obsidian_blade":
			var blade := _piece(body, Vector3(0.03, 0.0, 0.0), Vector3(0.15, 0.39, 0.08), PALETTE.main_color(skill_id).darkened(0.78), true)
			blade.rotation.z = -PI * 0.5
			var edge := _piece(body, Vector3(0.0, 0.023, -0.027), Vector3(0.025, 0.35, 0.025), PALETTE.light_color(skill_id), true, true)
			edge.rotation.z = -PI * 0.48
			_streak(body, Vector3(-0.47, 0.0, 0.0), Vector3(-0.06, 0.0, 0.0), 0.022, PALETTE.main_color(skill_id))
			SKILL_LIGHT.add(body, Vector3(-0.22, 0.0, 0.0), 0.38, Color(PALETTE.main_color(skill_id), 0.48))
		"sk_spirit_gel":
			body_card = _card(PALETTE.texture_for(SPIRIT_GEL_FLIGHT, skill_id), body, 0.010, Color.WHITE)
			body_card.hframes = 8
			body_card.vframes = 3
			body_card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		"sk_soul_needle":
			library_card = _library_sprite(NEEDLE_FLIGHT, body, 0.012)

func _move_flight() -> void:
	var at: Vector2 = state.get("pos", launch_point)
	var direction: Vector2 = state.get("direction", heading)
	if not direction.is_zero_approx():
		heading = direction
	position = _world_at(at)
	var chord := launch_point.distance_to(impact_point)
	var ratio := clampf(launch_point.distance_to(at) / maxf(chord,1.0),0.0,1.0)
	position.y = lerpf(_elevation(launch_point),_elevation(impact_point),ratio)
	body.rotation.y = -heading.angle()
	body.position.y = 0.31
	if skill_id == "sk_corrosive_flask" or skill_id == "sk_mist_flask":
		var end: Vector2 = state.get("landing", state.get("destination", at))
		var distance := launch_point.distance_to(end)
		var progress := clampf(launch_point.distance_to(at) / maxf(distance, 0.01), 0.0, 1.0)
		body.position.y = lerpf(0.32, 0.13, progress) + sin(progress * PI) * 0.25
		body.rotation.y = 0.0
		body_card.rotation.z = -age * (8.0 if skill_id == "sk_corrosive_flask" else 6.0)
	elif skill_id == "sk_spirit_gel":
		body_card.frame = floori(age * 36.0) % ATLAS_FRAMES
	elif body_card:
		body_card.rotation.y = -body.rotation.y
	if library_card:
		library_card.frame = floori(age * 32.0) % ATLAS_FRAMES
		if skill_id == "sk_soul_needle":
			var camera := _world_camera()
			if camera:
				var center := library_card.global_position
				var ahead := center + _world_at(heading * 36.0)
				var projected := camera.unproject_position(ahead) - camera.unproject_position(center)
				if library_card.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
					library_card.billboard = BaseMaterial3D.BILLBOARD_DISABLED
					HD_ATLAS.dress(library_card)
				library_card.global_basis = camera.global_basis * Basis(Vector3.BACK, -projected.angle())

func _make_zone() -> void:
	zone_duration = maxf(float(state.get("left", 1.0)), 0.1)
	match skill_id:
		"sk_gravity_stone":
			_ground(world_radius, FOOTPRINT.Pattern.VORTEX, PALETTE.main_color(skill_id).darkened(0.66), PALETTE.light_color(skill_id))
			_zone_atlas(GRAVITY_ZONE, Vector4(64, 38, 56, 34))
		"sk_mist_flask":
			_ground(world_radius, FOOTPRINT.Pattern.MIST, PALETTE.main_color(skill_id).darkened(0.4), PALETTE.light_color(skill_id))
			_zone_atlas(MIST_ZONE, Vector4(109, 70, 81, 54))
	_update_zone()

func _zone_atlas(texture: Texture2D, frame_crop: Vector4) -> void:
	# Frame-space centre and half-extents of the painted area, excluding transparent gutters.
	floor_mat.set_shader_parameter("zone_atlas", PALETTE.texture_for(texture, skill_id))
	floor_mat.set_shader_parameter("atlas_crop", frame_crop)

func _update_zone() -> void:
	if pixel_pool_material:
		_update_pixel_pool()
		return
	if not floor_mat:
		return
	var fade := zone_fade_left / ZONE_FADE_DURATION
	floor_mat.set_shader_parameter("age", age)
	var frame := floori(age * 15.0) % ATLAS_FRAMES
	if skill_id == "sk_mist_flask":
		frame = mini(floori(age / zone_duration * ATLAS_FRAMES), ATLAS_FRAMES - 1)
	floor_mat.set_shader_parameter("atlas_frame", frame)
	floor_mat.set_shader_parameter("strength", fade)


func _make_mark() -> void:
	if skill_id == "sk_alchemy_echo":
		echo_badge = _echo_badge()
		add_child(echo_badge)
		_move_mark()
		return
	body = Node3D.new()
	add_child(body)
	body_card = _card(_brittle_texture(split_side), body, 0.024, Color.WHITE)
	body_card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	SKILL_LIGHT.add(body, Vector3.ZERO, 0.39, Color(MARK_COLOR, 0.62), 0.24, 0.30)
	_move_mark()

func _move_mark() -> void:
	if echo_badge:
		var victim: Variant = state.get("target", {}).get("body")
		var view := _world_camera()
		if not is_instance_valid(victim) or victim.is_queued_for_deletion() or view == null:
			echo_badge.hide()
			return
		position = _surface_at(victim.global_position)
		# Enemy cards tilt towards the camera. Project their actual top into the HUD.
		var head := global_position + Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(-27.0)) * _head_pixels(victim) * WORLD_SCALE
		echo_badge.visible = not view.is_position_behind(head)
		echo_badge.position = view.unproject_position(head).round() + Vector2.UP * 20.0
		return
	position = _surface_at(state.get("pos", launch_point))
	body.position = Vector3.UP * _mark_height(state)
	var camera := _world_camera()
	if camera:
		body.position += camera.global_basis.z.slide(Vector3.UP).normalized() * 0.27
	var remaining := float(state.get("left", 1.0))
	body_card.modulate.a = (0.86 + 0.14 * cos(age * TAU * 1.8)) * minf(remaining * 7.0, 1.0)

func _impact(event_tint: Color) -> void:
	lifetime = 0.37
	match skill_id:
		"sk_brittle_mark":
			_library_burst(BRITTLE_SHATTER, BREAK_DURATION, world_radius * 1.50 / 122.0, 0.18)
			# 源图集的碎裂重心偏右，把亮芯对准真实落点。
			library_card.offset.x = -27.0
			library_card.modulate = _mark_tint(split_side)
			_ground(world_radius, FOOTPRINT.Pattern.RIPPLE, Color("#654034"), MARK_COLOR)
			SKILL_LIGHT.add(self, Vector3.UP * 0.16, 0.60, Color(MARK_COLOR, 0.76), 0.19, 0.54)
		"sk_mithril_drop":
			_library_burst(MITHRIL_IMPACT, 0.34, 0.010, 0.25, true)
		"sk_gravity_stone":
			_ground(world_radius, FOOTPRINT.Pattern.RIPPLE, PALETTE.main_color(skill_id).darkened(0.42), PALETTE.light_color(skill_id))
			SKILL_LIGHT.add(self, Vector3(0.0, 0.16, 0.04), 0.40, PALETTE.main_color(skill_id), 0.17, 0.14)
		"sk_corrosive_flask":
			_library_burst(ACID_IMPACT, 0.49, 0.012, 0.18)
		"sk_mist_flask":
			SKILL_LIGHT.add(self, Vector3(0.0, 0.14, 0.04), 0.35, Color(PALETTE.light_color(skill_id), 0.45), 0.19)
		"sk_crystal_growth":
			_library_burst(CRYSTAL_IMPACT, 0.54, world_radius * 1.78 / 57.0, world_radius * 0.64, true)
			_ground(world_radius, FOOTPRINT.Pattern.CRYSTAL, PALETTE.main_color(skill_id).darkened(0.45), PALETTE.light_color(skill_id))
		"sk_alchemy_burst":
			_library_burst(RUNE_BURST, 0.26, world_radius * 1.05 / (RUNE_BURST.get_width() / 6.0), world_radius * 0.17, false, 6)
			_ground(world_radius, FOOTPRINT.Pattern.BLAST, Color("#9e3f1a"), event_tint)
			SKILL_LIGHT.add(self, Vector3.UP * 0.13, world_radius, Color(event_tint, 0.8), 0.16, 0.4)
		"sk_alchemy_echo":
			_ground(world_radius, FOOTPRINT.Pattern.ECHO, Color("#363363"), event_tint)
		"sk_obsidian_blade":
			_library_burst(OBSIDIAN_IMPACT, 0.32, 0.0085, 0.32, true)
		"sk_spirit_gel":
			_spirit_gel_impact()
		"sk_soul_needle":
			lifetime = 0.21
			_needle_glint(PALETTE.light_color(skill_id), 0.22)

func _spirit_gel_impact() -> void:
	lifetime = ATLAS_FRAMES / SPIRIT_GEL_IMPACT_FPS
	impact_card = _card(PALETTE.texture_for(SPIRIT_GEL_IMPACT, skill_id), self, 0.010, Color.WHITE)
	impact_card.hframes = 8
	impact_card.vframes = 3
	impact_card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	impact_card.position.y = 0.31
	var camera := _world_camera()
	if camera:
		var toward_camera := camera.global_basis.z.slide(Vector3.UP).normalized()
		impact_card.position += toward_camera * 0.13

func _library_sprite(texture: Texture2D, parent: Node3D, pixel: float) -> Sprite3D:
	var card := _card(PALETTE.texture_for(texture, skill_id), parent, pixel, Color.WHITE)
	card.hframes = ATLAS_COLUMNS
	card.vframes = ATLAS_ROWS
	card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	return card

func _library_burst(texture: Texture2D, duration: float, pixel: float, height: float, directional := false, columns := ATLAS_COLUMNS) -> void:
	lifetime = duration
	library_card = _library_sprite(texture, self, pixel)
	library_card.hframes = columns
	library_card.vframes = ATLAS_FRAMES / columns
	library_card.position.y = height
	var camera := _world_camera()
	if camera:
		var toward_camera := camera.global_basis.z.slide(Vector3.UP).normalized()
		library_card.position += toward_camera * 0.13
		library_card.flip_h = directional and camera.global_basis.x.dot(_world_at(heading)) < 0.0

func _world_camera() -> Camera3D:
	var viewport := get_viewport()
	return viewport.get_camera_3d() if viewport else null

func _zone_tick() -> void:
	lifetime = 0.22
	if skill_id in ["sk_gravity_stone", "sk_corrosive_flask", "sk_mist_flask"]:
		_fragments(3, PALETTE.main_color(skill_id), minf(1.0, world_radius), 0.18, 0.19, false, 0.034)

func _hop(target: Vector2, from: Vector2) -> void:
	lifetime = 0.18
	var metallic := skill_id == "sk_mithril_drop"
	var tint := PALETTE.light_color(skill_id) if metallic else PALETTE.main_color(skill_id)
	if split_side != 0:
		tint = tint.lerp(SPLIT_ALCHEMY_FX.branch_color(split_side), 0.57)
	var previous := _surface_at(from) - _surface_at(target) + Vector3.UP * 0.27
	var end := Vector3.UP * 0.27
	var sideways := Vector3.UP.cross(previous.direction_to(end))
	var joint := previous.lerp(end, 0.45) + sideways * (0.075 if metallic else 0.0)
	for segment in [[previous, joint], [joint, end]]:
		var trace := _streak(self, segment[0], segment[1], 0.026, tint)
		create_tween().tween_property(trace, "scale", Vector3.ZERO, 0.16)
	SKILL_LIGHT.add(self, end + Vector3.BACK * 0.07, 0.43, Color(tint, 0.92), 0.16, 0.65)

func _needle_glint(tint: Color, size: float) -> void:
	var at := Vector3.UP * 0.28
	SKILL_LIGHT.add(self, at + Vector3.BACK * 0.08, size * 1.85, Color(tint, 0.8), 0.14, 0.62)
	# A short silver stitch follows the actual needle direction into the target's shadow.
	var axis := Vector3(heading.x, 0.0, heading.y)
	var shadow := at + axis * size + Vector3.DOWN * 0.17
	var thread := _streak(self, at, shadow, 0.018, PALETTE.main_color(skill_id))
	var glint := _streak(self, at - axis * size * 0.45, at + axis * size * 0.45, 0.026, tint)
	create_tween().tween_property(thread, "scale", Vector3.ZERO, 0.18)
	create_tween().tween_property(glint, "scale", Vector3.ZERO, 0.12)

func _ground(radius: float, kind: FOOTPRINT.Pattern, tint: Color, accent: Color) -> void:
	var edge := accent
	if split_side != 0:
		edge = edge.lerp(SPLIT_ALCHEMY_FX.branch_color(split_side), 0.52)
	var height := 0.018 if skill_id == "sk_mist_flask" else FLOOR_Y
	floor_mat = FOOTPRINT.add_to(self, radius, kind, tint, edge, height)
	floor_mat.render_priority = -2 if event_name == "zone_start" else -1

func _fragments(count: int, tint: Color, speed: float, height: float, duration: float, pointed := false, size := 0.064) -> void:
	for i in count:
		var angle := float(i) * TAU / count + 0.31
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var at := out * 0.07 + Vector3.UP * 0.13
		var apex := at + out * speed * duration * 0.51 + Vector3.UP * height * (0.30 + float(i % 3) * 0.12)
		var end := out * speed * duration + Vector3.UP * FLOOR_Y
		var shape := Vector3(size * 0.58, size * (1.32 if pointed else 0.96), size * 0.51)
		var speck := _piece(self, at, shape, tint, pointed, not pointed)
		speck.rotation = Vector3(i * 0.81, -angle, -0.43)
		var flight := create_tween()
		flight.tween_property(speck, "position", apex, duration * 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		flight.tween_property(speck, "position", end, duration * 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		var fade := create_tween()
		fade.tween_property(speck, "scale", Vector3.ZERO, duration * 0.46).set_delay(duration * 0.54)

func _streak(parent: Node3D, from: Vector3, to: Vector3, width: float, tint: Color) -> MeshInstance3D:
	var length := from.distance_to(to)
	var line := _piece(parent, from.lerp(to, 0.5), Vector3(width, width, maxf(length, 0.001)), tint, false, true)
	if length > 0.001:
		var direction := from.direction_to(to)
		var up := Vector3.RIGHT if absf(direction.y) > 0.96 else Vector3.UP
		line.transform = Transform3D(Basis.looking_at(direction, up).scaled_local(line.scale), line.position)
	return line

func _piece(parent: Node3D, at: Vector3, size: Vector3, tint: Color, pointed: bool, luminous := false) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = shard_mesh if pointed else box_mesh
	item.material_override = _surface(tint, luminous)
	item.position = at
	item.scale = size
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

func _card(texture: Texture2D, parent: Node3D, pixel: float, tint: Color, shaded := false) -> Sprite3D:
	var card := Sprite3D.new()
	card.texture = texture
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	card.modulate = tint
	card.shaded = shaded
	card.pixel_size = pixel
	card.rotation_degrees.x = -27.0
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(card)
	return card

static func _surface(tint: Color, luminous: bool) -> StandardMaterial3D:
	var key := tint.to_html() + str(luminous)
	if not surface_materials.has(key):
		var surface := StandardMaterial3D.new()
		surface.albedo_color = tint
		surface.roughness = 0.65
		if luminous:
			surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			surface.emission_enabled = true
			surface.emission = tint * 0.14
		surface_materials[key] = surface
	return surface_materials[key]

static func _crop(texture: Texture2D, region: Rect2) -> AtlasTexture:
	var key := str(texture.get_instance_id()) + str(region)
	if not atlas_crops.has(key):
		var crop := AtlasTexture.new()
		crop.atlas = texture
		crop.region = region
		crop.filter_clip = true
		atlas_crops[key] = crop
	return atlas_crops[key]

static func _mark_tint(side: int) -> Color:
	if side == 0:
		return Color.WHITE
	return Color.WHITE.lerp(SPLIT_ALCHEMY_FX.branch_color(side), 0.55)

static func _mark_height(mark: Dictionary) -> float:
	var victim: Dictionary = mark.get("target", {})
	return 0.55 if victim.get("boss", false) else 0.43

static func _head_pixels(victim: Node2D) -> float:
	var art := victim.get("art") as Sprite2D
	if not is_instance_valid(art) or art.texture == null:
		return 42.0
	var top := art.to_global(art.get_rect().position)
	return maxf(8.0, victim.global_position.y - top.y)

static func _echo_badge() -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = "EchoDebuff"
	sprite.texture = _echo_symbol()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2(2, 2)
	sprite.z_index = 32
	return sprite

static func _echo_symbol() -> ImageTexture:
	if not echo_symbol:
		echo_symbol = _mark_pixel_texture([
			"...ooooooooooo...",
			".oogggggggggggoo.",
			".ogaaaaaaaaaaago.",
			"ogaoooooooooooago",
			"ogaooccooccoooago",
			"ogaoogccogccooago",
			"ogaooogccogccoago",
			"ogaoooogccogccago",
			"ogaooogccogccoago",
			"ogaoogccogccooago",
			"ogaooccooccoooago",
			"ogaoooooooooooago",
			".ogaaaaaaaaaaago.",
			".oogggggggggggoo.",
			"...ooooogooooo...",
			"......oogoo......",
			"........o........",
		], 2)
	return echo_symbol

static func _brittle_texture(side: int) -> ImageTexture:
	if not mark_textures.has(side):
		mark_textures[side] = _mark_pixel_texture([
		"...............",
		"..........a....",
		"....a....ag....",
		".....o..og.....",
		".....go.og.....",
		"......gog..a...",
		"..ao...cgao....",
		"...gogccgo.....",
		"....agcg.......",
		".....gogog.....",
		"....og..oggo...",
		"....ga....ao...",
		"...a...........",
		"...............",
		"...............",
		], side)
	return mark_textures[side]

static func _mark_colors(side: int) -> Dictionary:
	if side == 2:
		return {"o":Color("#3e2858"), "a":Color("#8056aa"), "g":Color("#c495ff"), "c":Color("#f6edff")}
	if side == 0:
		return {"o": Color("#663121"), "a": Color("#a65b37"), "g": MARK_COLOR, "c": Color("#fff1c3")}
	var tint := SPLIT_ALCHEMY_FX.branch_color(side)
	return {"o": tint.darkened(.64), "a": tint.darkened(.34), "g": tint, "c": tint.lerp(Color.WHITE, .68)}

static func _mark_pixel_texture(rows: PackedStringArray, palette := 0) -> ImageTexture:
	var width := rows[0].length()
	var image := Image.create_empty(width, rows.size(), false, Image.FORMAT_RGBA8)
	var colors := _mark_colors(palette)
	for y in rows.size():
		for x in width:
			var pixel := rows[y][x]
			if colors.has(pixel):
				image.set_pixel(x, y, colors[pixel])
	return ImageTexture.create_from_image(image)

## Shares the mark art with the HD view. Returns only nodes bound to a live state.
static func start_fallback(parent: Node2D, info: Dictionary) -> Node2D:
	var event := String(info.get("event", ""))
	var live_state: Dictionary = info.get("state", {})
	var side := int(info.get("split_side", live_state.get("split_side", 0)))
	if event in ["cast", "flight", "mark_start"]:
		if live_state.is_empty():
			return null
		if info.skill_id == "sk_alchemy_echo":
			var badge := _echo_badge()
			parent.add_child(badge)
			update_fallback(badge, live_state)
			return badge
		var sprite := Sprite2D.new()
		var flying := event == "flight" or event == "cast"
		sprite.texture = PALETTE.texture_for(VIAL, String(info.skill_id)) if flying else _brittle_texture(side)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2.ONE * (BOTTLE_FLIGHT.BOTTLE_PIXEL_SIZE / WORLD_SCALE if flying else 1.6)
		parent.add_child(sprite)
		update_fallback(sprite, live_state)
		return sprite
	if event != "impact":
		return null
	var burst := AnimatedSprite2D.new()
	burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	burst.modulate = _mark_tint(side)
	var target: Vector2 = info.get("target", Vector2.ZERO)
	burst.sprite_frames = _fallback_frames(PALETTE.texture_for(BRITTLE_SHATTER, "sk_brittle_mark"), BREAK_DURATION)
	burst.position = target + Vector2.UP * 18.0
	burst.offset.x = -27.0
	var radius := float(live_state.get("radius", 89.6))
	burst.scale = Vector2.ONE * (0.85 * radius / 89.6)
	parent.add_child(burst)
	burst.animation_finished.connect(burst.queue_free, CONNECT_ONE_SHOT)
	burst.play()
	return null

static func update_fallback(node: Node2D, live_state: Dictionary) -> void:
	if live_state.has("source"):
		var victim: Variant = live_state.get("target", {}).get("body")
		node.visible = is_instance_valid(victim) and not victim.is_queued_for_deletion()
		if node.visible:
			node.global_position = victim.global_position + Vector2.UP * (_head_pixels(victim) + 20.0)
		return
	var at: Vector2 = live_state.get("pos", Vector2.ZERO)
	if live_state.get("kind", "") == "blast_flask":
		var progress := _brittle_flight_progress(live_state)
		node.position = at + Vector2.UP * (BOTTLE_FLIGHT.flight_height(progress) / WORLD_SCALE)
		node.rotation = -BOTTLE_FLIGHT.flight_roll(progress)
		return
	node.position = at + Vector2.UP * (_mark_height(live_state) / WORLD_SCALE)
	node.modulate.a = minf(float(live_state.get("left", 1.0)) * 7.0, 1.0)

static func _brittle_flight_progress(flight: Dictionary) -> float:
	var origin: Vector2 = flight.origin
	return clampf(origin.distance_to(flight.pos) / maxf(origin.distance_to(flight.landing), 0.01), 0.0, 1.0)

static func canvas_vial(skill: String, side: int) -> Sprite2D:
	var vial := Sprite2D.new()
	if skill == "sk_mist_flask":
		vial.texture = _crop(PALETTE.texture_for(MIST, skill), Rect2(558, 441, 36, 48))
		vial.scale = Vector2.ONE * 0.55
	else:
		vial.texture = PALETTE.texture_for(VIAL, skill)
		vial.scale = Vector2.ONE * BOTTLE_FLIGHT.BOTTLE_PIXEL_SIZE / WORLD_SCALE
	vial.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	vial.modulate = _mark_tint(side)
	return vial

## Play the same authored impact frames in the canvas-only battle view.
static func show_canvas_impact(parent: Node2D, skill: String, point: Vector2, radius: float, side: int) -> bool:
	var texture: Texture2D
	var duration := 0.34
	var size := 1.0
	var at := point + Vector2.UP * 24.0
	var offset := Vector2.ZERO
	var columns := ATLAS_COLUMNS
	match skill:
		"sk_alchemy_burst":
			texture = RUNE_BURST
			columns = 6
			duration = 0.26
			size = radius * 1.05 / (RUNE_BURST.get_width() / 6.0)
			at = point + Vector2.UP * radius * 0.17
		"sk_blast_flask":
			texture = BOTTLE_IMPACT.BLAST
			duration = BOTTLE_IMPACT.LIFETIME
			size = radius / BOTTLE_IMPACT.SHOCKWAVE_RADIUS_PIXELS
			offset = -BOTTLE_IMPACT.IMPACT_ANCHOR_OFFSET
			at = point
			columns = BOTTLE_IMPACT.COLUMNS
		"sk_corrosive_flask":
			texture = ACID_IMPACT
			duration = 0.49
			size = radius * 1.55 / 111.0
			at = point + Vector2.UP * radius * 0.18
		"sk_mithril_drop":
			texture = MITHRIL_IMPACT
		"sk_crystal_growth":
			texture = CRYSTAL_IMPACT
			duration = 0.54
			size = radius * 1.78 / 57.0
			at = point + Vector2.UP * radius * 0.64
		"sk_obsidian_blade":
			texture = OBSIDIAN_IMPACT
			duration = 0.32
			size = 0.85
		"sk_spirit_gel":
			texture = SPIRIT_GEL_IMPACT
			duration = ATLAS_FRAMES / SPIRIT_GEL_IMPACT_FPS
		_:
			return false
	var effect := AnimatedSprite2D.new()
	effect.sprite_frames = _fallback_frames(PALETTE.texture_for(texture, skill), duration, columns)
	effect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	effect.scale = Vector2.ONE * size
	effect.modulate = _mark_tint(side)
	effect.offset = offset
	effect.position = at
	parent.add_child(effect)
	effect.animation_finished.connect(effect.queue_free, CONNECT_ONE_SHOT)
	effect.play()
	return true

static func _fallback_frames(texture: Texture2D, duration: float, columns := ATLAS_COLUMNS) -> SpriteFrames:
	if not fallback_animations.has(texture):
		var animation := SpriteFrames.new()
		animation.set_animation_speed(&"default", ATLAS_FRAMES / duration)
		animation.set_animation_loop(&"default", false)
		var cell := texture.get_size() / Vector2(columns, ATLAS_FRAMES / columns)
		for frame in ATLAS_FRAMES:
			var origin := Vector2(frame % columns, floori(float(frame) / columns)) * cell
			animation.add_frame(&"default", _crop(texture, Rect2(origin, cell)))
		fallback_animations[texture] = animation
	return fallback_animations[texture]

class FallbackProjectile extends AnimatedSprite2D:
	var state: Dictionary
	func _process(_delta: float) -> void:
		visible = not state.get("finished", false)
		position = state.get("pos", Vector2.ZERO) + Vector2.UP * 24.0

static func fallback_projectile(skill: String, state: Dictionary) -> AnimatedSprite2D:
	var effect := FallbackProjectile.new()
	effect.state = state
	var texture: Texture2D = NEEDLE_FLIGHT
	var size := 1.2
	match skill:
		"sk_spirit_gel":
			texture = SPIRIT_GEL_FLIGHT
			size = 1.0
		"sk_mithril_drop":
			texture = MITHRIL_FLIGHT
			size = 2.3
		"sk_gravity_stone":
			texture = GRAVITY_FLIGHT
			size = 0.67
	effect.sprite_frames = _fallback_frames(PALETTE.texture_for(texture, skill), ATLAS_FRAMES / 34.0)
	effect.sprite_frames.set_animation_loop(&"default", true)
	effect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	effect.scale = Vector2.ONE * size
	effect.play()
	return effect

static func _world_at(point: Vector2) -> Vector3:
	return Vector3(point.x, 0.0, point.y) * WORLD_SCALE

func _elevation(point: Vector2) -> float:
	return float(sample_height.call(point)) * WORLD_SCALE if sample_height.is_valid() else 0.0

func _surface_at(point: Vector2) -> Vector3:
	return _world_at(point) + Vector3.UP * _elevation(point)
