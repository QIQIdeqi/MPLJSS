extends "res://scripts/hd_outdoor_rig.gd"

const COTTAGE_ART := preload("res://scripts/hd_cottage.gd")
const HOUSE_3D := preload("res://scripts/hd_village_house3d.gd")
const WELL_3D := preload("res://scripts/hd_village_well3d.gd")
const V2_SCENERY := preload("res://scripts/hd_village_v2_layout.gd")
const V2_GAMEPLAY := preload("res://scripts/village_v2_gameplay_runtime.gd")

const LILITA := preload("res://scripts/lilita.gd")
const CAPTAIN := preload("res://art/village_hd/npcs/npc_captain_down_idle.png")
const TOWN_IDLE_FRAMES := 4
const TOWN_IDLE_FPS := 4.0
const TOWN_IDLE_PHASES := {&"V01": 0, &"V02": 1, &"soldier": 2, &"V04": 3}
const NPC_FACE_ENTER_RADIUS := 1.35
const NPC_FACE_EXIT_RADIUS := 1.65
const VILLAGER := preload("res://art/village_hd/npcs/npc_villager_01.png")
const SOLDIER := preload("res://art/village_hd/npcs/npc_guard_stay.png")
const RAZIEL := preload("res://art/village_hd/npcs/npc_raziel_bench.png")
const TOWN_NAMEPLATE := preload("res://ui/VillageNameplate.tscn")

@export var walker_height := 0.798
# 是否显示身高参考标尺（一根半透明立柱，高度 = walker_height，跟随角色，用于对比）。
@export var show_height_guide := false

var walker: CharacterBody2D
var walker_card: Sprite3D
var height_guide: MeshInstance3D
var scenery: V2_SCENERY
var mapping: V2_GAMEPLAY
var snow_materials: Array[ShaderMaterial] = []
var snow_cover := 0.0
var bridge_framing := 0.0
var focus := Vector3.ZERO
var foreground_cards: Dictionary[Sprite3D, Image] = {}
var workshop_3d: HdVillageWorkshop3D
var warehouse_3d: HdVillageWarehouse3D
var facet_sample_house: HdVillageHouse3D
var well_3d: WELL_3D

var cottage_state: RefCounted
var cottage_art: COTTAGE_ART
var village: Node2D
var town_markers: Dictionary[StringName, Sprite3D] = {}
var npc_facing_active: Dictionary[StringName, bool] = {}
var town_idle_time := 0.0
var captain_post: StringName = &""

func setup(source: CharacterBody2D, _road: PackedVector2Array, state: RefCounted, field: Node2D) -> void:
	cottage_state = state
	village = field
	walker = source
	mapping = village.village_layout
	environment_setup("VillageWeather")
	build_horizon()
	scenery = V2_SCENERY.new()
	scenery.name = "GreyfordV2"
	add_child(scenery)
	scenery.build()
	mapping.build_collision(field.get_node("WalkBoundaries"), scenery.full_layout)
	bind_cottage()
	scenery.bind_outdoor(self)
	walker_card = make_card(null, walker_height)
	walker_card.name = "LilitaCard"
	walker_card.rotation_degrees.x = 0.0
	walker_card.scale.y = 1.8
	walker_card.region_enabled = true
	walker_card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	# 保持原图集站姿占标尺的比例（204 / 256）。
	walker_card.pixel_size = walker_height * (204.0 / 256.0) / LILITA.STANDING_HEIGHT
	walker_card.offset.y = float(LILITA.FEET_OFFSET)
	add_child(walker_card)
	if show_height_guide:
		height_guide = make_height_guide(walker_height)
		add_child(height_guide)
	for key in ["Alchemy", "Runegate", "Well"]:
		add_lamp_at_world(mapping.anchors[key] + Vector3(0.50, 0.87, 0.20))
	add_particles(mapping.to_pixel(mapping.anchors["Runegate"]), true)
	add_particles(mapping.to_pixel(mapping.anchors["Well"]), false)
	add_particles(mapping.to_pixel(mapping.anchors["Watermill"]), false)
	if "--village-snow-preview" in OS.get_cmdline_user_args():
		weather.upcoming.assign([WEATHER.Kind.SNOW, WEATHER.Kind.CLEAR])
		preview_next_weather()
	setup_town_markers()
	update_view(0.0)

func bind_cottage() -> void:
	# The reference building and its interactive interior share the same feet.
	var landmarks := scenery.full_layout
	cottage_art = COTTAGE_ART.new()
	cottage_art.name = "Cottage"
	add_child(cottage_art)
	cottage_art.position = mapping.anchors["Alchemy"]
	cottage_art.setup(self, 2.12, mapping)
	snow_materials.append(cottage_art.roof_snow)
	landmarks.get_node("Alchemy/Card").hide()


func setup_town_markers() -> void:
	var nameplates := TOWN_NAMEPLATE.instantiate()
	for dialogue: Resource in village.TOWN_DIALOGUES:
		match dialogue.id:
			&"V01":
				add_town_marker(nameplates, dialogue.id, dialogue.location, dialogue.target, CAPTAIN, 0.76)
			&"V02":
				add_town_marker(nameplates, dialogue.id, dialogue.location, dialogue.target, VILLAGER, walker_height)
			&"V04":
				add_town_marker(nameplates, dialogue.id, dialogue.location, dialogue.target, RAZIEL, 0.41)
	var guard: Resource = village.TOWN_SOLDIER
	add_town_marker(nameplates, guard.id, guard.location, guard.target, SOLDIER, 0.76)
	nameplates.free()

func add_town_marker(nameplates: Node, id: StringName, at: Vector2, caption: String, texture: Texture2D, height: float) -> void:
	var card := make_card(texture, height)
	card.name = id
	card.rotation_degrees.x = 0.0
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	card.hframes = TOWN_IDLE_FRAMES
	card.frame = TOWN_IDLE_PHASES[id]
	card.offset.y = 103.0 - texture.get_height() * 0.5
	card.position = mapping.world_at(at)
	if id == &"V01" or id == &"V04":
		card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	if id == &"V04":
		card.position.y += 0.36
		# Register the painted book above the tabletop at its fixed world position.
		card.offset.y -= 28.0
	add_child(card)
	town_markers[id] = card

	var marker := nameplates.get_node("%s/Nameplate" % id) as Label3D
	marker.get_node("Background").owner = null
	marker.owner = null
	marker.get_parent().remove_child(marker)
	marker.text = caption
	card.add_child(marker)
	if id == &"V02":
		marker.position.y += walker_height - 0.798

func update_town_markers(delta: float) -> void:
	var indoor: bool = cottage_state.interior_t > 0.0
	var post: StringName = village.town_captain_post
	if post != captain_post:
		captain_post = post
		if not post.is_empty():
			var captain := town_markers[&"V01"]
			captain.position = mapping.world_at(village.town_dialogue_at(post).location)
			captain.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if post == &"V01" else SpriteBase3D.ALPHA_CUT_DISCARD
	town_idle_time = fposmod(town_idle_time + delta, TOWN_IDLE_FRAMES / TOWN_IDLE_FPS)
	var tick := int(town_idle_time * TOWN_IDLE_FPS)
	var book_awake: bool = village.town_done(&"V03")
	for id: StringName in town_markers:
		var card := town_markers[id]
		var beat := post if id == &"V01" else id
		card.frame = 0 if id == &"V04" and not book_awake else (tick + int(TOWN_IDLE_PHASES[id])) % TOWN_IDLE_FRAMES
		match id:
			&"V01":
				card.visible = (post == &"V01" and indoor) or post == &"V03"
			&"V04":
				card.visible = indoor
		var marker := card.get_node("Nameplate") as Label3D
		var selected: bool = not beat.is_empty() and (village.town_candidate == beat or (
			village.active_dialogue != null and village.active_dialogue.id == beat
		))
		var ready: bool = village.town_dialogue_ready(beat)
		if id != &"V04" and card.visible:
			var in_dialogue: bool = village.active_dialogue != null and village.active_dialogue.id == beat
			var dist := Vector2(walker_card.position.x - card.position.x, walker_card.position.z - card.position.z).length()
			var was_facing: bool = bool(npc_facing_active.get(id, false))
			var now_facing := in_dialogue or (dist <= (NPC_FACE_EXIT_RADIUS if was_facing else NPC_FACE_ENTER_RADIUS))
			npc_facing_active[id] = now_facing
			if now_facing:
				var dx := walker_card.position.x - card.position.x
				if absf(dx) > 0.08:
					card.flip_h = dx < 0.0
			else:
				card.flip_h = false
		var caption: String = village.town_dialogue_at(id).target
		if id == &"V04" and book_awake:
			caption = "拉结尔"
		marker.text = ("！" if ready else "") + caption
		marker.modulate = Color("#ffdd89") if ready else (Color("#fff3de") if selected else Color("#b9ad9b"))
		marker.outline_modulate = Color("#38291c") if selected else Color("#191411")


func make_card(texture: Texture2D, height: float) -> Sprite3D:
	var card := Sprite3D.new()
	card.texture = texture
	card.rotation_degrees.x = -27.0
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	card.alpha_scissor_threshold = 0.46
	card.shaded = true
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if texture:
		card.pixel_size = height / texture.get_height()
		card.offset.y = texture.get_height() * 0.5
	else:
		card.pixel_size = height / 512
	return card

func make_height_guide(height: float) -> MeshInstance3D:
	var guide := MeshInstance3D.new()
	guide.name = "HeightGuide"
	var box := BoxMesh.new()
	box.size = Vector3(0.08, height, 0.08)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.35, 0.2, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	box.material = material
	guide.mesh = box
	guide.position = Vector3.ZERO
	guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return guide

func add_lamp_at_world(world_pos: Vector3, range_radius: float = 2.35) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#ffad5b")
	lamp.light_energy = 0.28
	lamp.omni_range = range_radius
	lamp.position = world_pos
	add_child(lamp)
	local_lights.append(lamp)

func add_particles(at: Vector2, mist: bool) -> void:
	var particles := CPUParticles3D.new()
	particles.amount = 16 if mist else 12
	particles.lifetime = 3.0 if mist else 2.2
	particles.preprocess = particles.lifetime
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(0.42, 0.15, 0.33)
	particles.direction = Vector3(0.6, 1, 0.1)
	particles.spread = 37.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = 0.08
	particles.initial_velocity_max = 0.29
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (0.30 if mist else 0.038)
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.75, 0.94, 0.86, 0.32) if mist else Color(1.0, 0.85, 0.40, 0.9), Color.TRANSPARENT])
	var radial := GradientTexture2D.new()
	radial.gradient = gradient
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5, 0.5)
	radial.fill_to = Vector2(1.0, 0.5)
	material.albedo_texture = radial
	quad.material = material
	particles.mesh = quad
	particles.position = mapping.world_at(at) + Vector3.UP * 0.12
	add_child(particles)

func update_view(delta: float) -> void:
	var at := mapping.world_at(walker.position)
	walker_card.position = at
	if height_guide:
		height_guide.position = at + Vector3(0.32, walker_height * 0.5, -0.06)
	var crossing: bool = cottage_state.transitioning() or (
		cottage_state.interior_t == 0.0 and cottage_state.at_door(walker.position)
		and absf(walker.position.y - cottage_state.DOOR.y) <= 24.0
	)
	# The roof and front wall share the doorway pixels during the dissolve.
	walker_card.render_priority = 5 if crossing else 0
	walker_card.no_depth_test = crossing
	var cut: SpriteBase3D.AlphaCutMode = SpriteBase3D.ALPHA_CUT_DISABLED if crossing or cottage_state.interior_t > 0.0 else SpriteBase3D.ALPHA_CUT_DISCARD
	if walker_card.alpha_cut != cut:
		walker_card.alpha_cut = cut
	var art: Sprite2D = walker.get_node("Art")
	if walker_card.texture != art.texture:
		walker_card.texture = art.texture
	if walker_card.region_rect != art.region_rect:
		walker_card.region_rect = art.region_rect
	walker_card.flip_h = art.flip_h
	var goal := at + Vector3(0, 0.65 if street_view else 0.42, -0.24)
	var bridge_center := at
	var bridge_distance := INF
	for row: Dictionary in mapping.layout.bridges:
		var start := V2_GAMEPLAY.vec(row.a)
		var finish := V2_GAMEPLAY.vec(row.b)
		var nearest := Geometry2D.get_closest_point_to_segment(V2_GAMEPLAY.xz(at), V2_GAMEPLAY.xz(start), V2_GAMEPLAY.xz(finish))
		var distance := nearest.distance_to(V2_GAMEPLAY.xz(at))
		if distance < bridge_distance:
			bridge_distance = distance
			bridge_center = (start + finish) * 0.5
	bridge_framing = 1.0 - smoothstep(0.28, 1.35, bridge_distance) if street_view else 0.0
	goal = goal.lerp(bridge_center + Vector3(0, 0.42, 0), 0.55 * bridge_framing)
	var cottage_goal := mapping.world_at(cottage_state.CAMERA_CENTER)
	cottage_goal += Vector3(0, 0.65 if street_view else 0.42, -0.24)
	goal = goal.lerp(cottage_goal, 0.85 * cottage_state.interior_t)
	focus = goal if delta == 0.0 else focus.lerp(goal, 1.0 - exp(-7.0 * delta))
	var angle_blend := 1.0 if delta == 0.0 else 1.0 - exp(-7.0 * delta)
	var desired_offset := STREET_OFFSET + Vector3(0, 0.58, 0.30) * bridge_framing if street_view else OVERVIEW_OFFSET
	camera_offset = camera_offset.lerp(desired_offset, angle_blend)
	camera.position = focus + camera_offset
	if cottage_state.active_building_id.is_empty():
		camera.fov = lerpf(camera.fov, 47.0 if street_view else 43.0, angle_blend)
		walker_card.scale.y = lerpf(walker_card.scale.y, 1.04 if street_view else 1.8, angle_blend)
	camera.look_at(focus)
	update_foreground(delta)
	var depth := (camera.to_local(at + Vector3.UP * 0.4)).z * -1.0
	lens.dof_blur_far_distance = depth + 1.23
	lens.dof_blur_near_distance = maxf(0.1, depth - 1.12)
	weather.advance(delta, at)
	scenery.set_snow_cover(weather.snow_cover)
	if not is_equal_approx(snow_cover, weather.snow_cover):
		snow_cover = weather.snow_cover
		for material in snow_materials:
			material.set_shader_parameter("snow_cover", snow_cover)
	update_time_of_day(delta)
	cottage_art.apply(cottage_state.interior_t)
	update_town_markers(delta)

func toggle_facet_sample() -> void:
	var original := scenery.full_layout.get_node("RiversideHouse/Card") as Sprite3D
	if facet_sample_house == null:
		facet_sample_house = HOUSE_3D.new()
		facet_sample_house.name = "RiversideFacetSample"
		add_child(facet_sample_house)
		var tint := Color(1.04, 0.96, 0.91)
		snow_materials.append(facet_sample_house.setup(Vector2.ZERO, 1.54, 45.0, 0.64, false, tint, false, true))
		facet_sample_house.position = mapping.anchors["RiversideHouse"]
		facet_sample_house.toggle_native_facets(1.54, 0.64, tint)
		if facet_sample_house.native_facets:
			var material := facet_sample_house.native_facets.material
			snow_materials.append(material)
			material.set_shader_parameter("snow_cover", snow_cover)
	else:
		facet_sample_house.visible = not facet_sample_house.visible
	original.visible = not facet_sample_house.visible
	update_foreground(0.0)

func update_foreground(delta: float) -> void:
	var body_h := 0.73 * walker_card.scale.y
	fade_foreground(foreground_cards, walker_card.global_position, body_h, delta)
	scenery.update_occlusion(camera.global_position, walker_card.global_position, delta)
	if facet_sample_house and facet_sample_house.visible and facet_sample_house.native_facets:
		facet_sample_house.native_facets.update_occlusion(camera.global_position, walker_card.global_position, body_h, delta)
