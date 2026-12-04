extends Node3D

const WATER_SHADER := preload("res://shaders/hd_village_water.gdshader")
const PIXEL_SIZE_128 := 1.0 / 128.0
const WALK_SPEED := 3.1
const FULL_LAYOUT := preload("res://scripts/village_v2_full_layout.gd")
const SPAWN := Vector3(-5.2, 0.06, 2.3)

# Dual-camera architecture sharing one world & one walker:
# 1) Optional schematic calibration camera matching 1880x837 reference framing
const SCHEMATIC_FOCUS := Vector3(-4.4, 0.25, 2.2)
const SCHEMATIC_PITCH_DEG := 33.5
const SCHEMATIC_FOV := 38.0
const SCHEMATIC_DIST := 10.6

# 2) Legacy town street perspective camera (hd_outdoor_rig.gd / hd_village.gd)
const STREET_OFFSET := Vector3(0.0, 2.90, 6.24) # 24.93 deg pitch, 6.881u distance
const STREET_FOV := 47.0
const FOCUS_HEIGHT := 0.42
const FOCUS_CLAMP_X := Vector2(-8.8, 1.4)
const FOCUS_CLAMP_Z := Vector2(-0.6, 5.2)

const CARD_TILT_DEG := -27.0
const FADE_ALPHA := 0.28
const RIVER_YAW_DEG := -20.5

# Shared seam anchor definitions for Block 2 (Diagonal River & Bridges)
const ANCHOR_WEST_BRIDGE_SW := Vector3(-9.2, 0.035, 0.15)
const ANCHOR_SOUTH_BRIDGE_SW := Vector3(-0.35, 0.0, 3.65)
const ANCHOR_WATERMILL_BASE := Vector3(-7.35, 0.0, 0.65)

@export var reference_image: Texture2D
@export var full_village_enabled := true
var full_layout: FULL_LAYOUT

@onready var walker: CharacterBody3D = $Walker
@onready var camera: Camera3D = $Camera
@onready var reference: TextureRect = $HUD/Reference
@onready var controls: Label = $HUD/Controls
@onready var coordinates: Label = $HUD/Coordinates

var sw_block: Node3D
var anchors_node: Node3D
var ground_node: Node3D
var props_l3: Node3D
var foreground_l4: Node3D

var street_mode := true
var overlay_enabled := false
var camera_focus := SCHEMATIC_FOCUS
var current_distance := SCHEMATIC_DIST
var texture_cache: Dictionary[String, Texture2D] = {}
var mat_cache: Dictionary[String, StandardMaterial3D] = {}
var fade_entries: Array[Dictionary] = []


func _ready() -> void:
	sw_block = _ensure_child(self, "SouthwestRiverbank")
	anchors_node = _ensure_child(sw_block, "Anchors")
	ground_node = _ensure_child(sw_block, "Ground")
	props_l3 = _ensure_child(sw_block, "PropsL3")
	foreground_l4 = _ensure_child(sw_block, "ForegroundL4")

	if full_village_enabled:
		full_layout = FULL_LAYOUT.new()
		full_layout.name = "FullVillage"
		add_child(full_layout)
		full_layout.build(self)
	else:
		_build_seam_anchors()
		_build_ground_and_bridges()
		_build_l3_props()
		_build_l4_foreground()
		_build_parallax_backdrop()

	walker.position = _spawn_position()
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color("#ffde59")
	$Walker/Body.material_override = body_mat
	reference.texture = reference_image

	_apply_camera_immediate()
	_update_controls()
	_update_coordinates()


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var heading := Vector3(input.x, 0.0, input.y)
	walker.velocity.x = heading.x * WALK_SPEED
	walker.velocity.z = heading.z * WALK_SPEED
	walker.velocity.y -= 12.0 * delta
	walker.move_and_slide()
	if walker.position.y < -0.85:
		_reset_walker()
	_update_coordinates()
	_update_camera(delta)
	_update_foreground_fade(delta)
	if full_layout != null:
		for building in full_layout.landmark_facets:
			building.update_fade(camera.position,walker.position,delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_V:
			street_mode = not street_mode
			_apply_camera_immediate()
		KEY_O:
			overlay_enabled = not overlay_enabled
			reference.visible = overlay_enabled and reference.texture != null
		KEY_R:
			_reset_walker()
		_:
			return
	_update_controls()
	get_viewport().set_input_as_handled()


func _spawn_position() -> Vector3:
	return FULL_LAYOUT.vec(full_layout.layout.loop[15]) + Vector3.UP*0.08 if full_layout != null else SPAWN

func _reset_walker() -> void:
	walker.position = _spawn_position()
	walker.velocity = Vector3.ZERO
	walker.reset_physics_interpolation()
	_update_coordinates()
	if street_mode:
		camera_focus = _desired_street_focus()
		current_distance = STREET_OFFSET.length()
		_apply_camera_immediate()


func _update_coordinates() -> void:
	var world := walker.global_position
	coordinates.text = "World  X: %.2f   Z: %.2f   Y: %.2f" % [world.x, world.z, world.y]


func _desired_street_focus() -> Vector3:
	return Vector3(
		clampf(walker.position.x, -12.0, 13.0) if full_village_enabled else clampf(walker.position.x, FOCUS_CLAMP_X.x, FOCUS_CLAMP_X.y),
		walker.position.y + FOCUS_HEIGHT,
		clampf(walker.position.z, -9.0, 8.0) if full_village_enabled else clampf(walker.position.z, FOCUS_CLAMP_Z.x, FOCUS_CLAMP_Z.y)
	)


func _apply_camera_immediate() -> void:
	if street_mode:
		camera_focus = _desired_street_focus()
		current_distance = STREET_OFFSET.length()
		var dir := STREET_OFFSET.normalized()
		camera.fov = STREET_FOV
		camera.position = camera_focus + dir * current_distance
		camera.look_at(camera_focus, Vector3.UP)
	elif full_layout != null:
		var shot: Dictionary = full_layout.layout.camera
		camera_focus = FULL_LAYOUT.vec(shot.target)
		camera.position = FULL_LAYOUT.vec(shot.position)
		camera.fov = shot.fov
		camera.look_at(camera_focus,Vector3.UP)
	else:
		camera_focus = SCHEMATIC_FOCUS
		current_distance = SCHEMATIC_DIST
		var rad := deg_to_rad(SCHEMATIC_PITCH_DEG)
		var dir := Vector3(0.0, sin(rad), cos(rad))
		camera.fov = SCHEMATIC_FOV
		camera.position = camera_focus + dir * current_distance
		camera.look_at(camera_focus, Vector3.UP)


func _update_camera(delta: float) -> void:
	if not street_mode:
		return
	var blend := 1.0 - exp(-7.0 * delta)
	camera_focus = camera_focus.lerp(_desired_street_focus(), blend)
	var base_dist := STREET_OFFSET.length()
	var d_south := Vector2(walker.position.x, walker.position.z).distance_to(Vector2(ANCHOR_SOUTH_BRIDGE_SW.x, ANCHOR_SOUTH_BRIDGE_SW.z))
	var d_west := Vector2(walker.position.x, walker.position.z).distance_to(Vector2(ANCHOR_WEST_BRIDGE_SW.x, ANCHOR_WEST_BRIDGE_SW.z))
	var bridge_t := clampf(1.0 - minf(d_south, d_west) / 2.6, 0.0, 1.0)
	current_distance = lerpf(current_distance, base_dist + bridge_t * 0.45, blend)
	var dir := STREET_OFFSET.normalized()
	camera.fov = STREET_FOV
	camera.position = camera_focus + dir * current_distance
	camera.look_at(camera_focus, Vector3.UP)


func _update_foreground_fade(delta: float) -> void:
	# Guardrail 1: switch alpha_cut off while translucent to prevent hard pop-out at 0.46
	var blend := 1.0 - exp(-10.0 * delta)
	var wx := walker.position.x
	var wz := walker.position.z
	for entry in fade_entries:
		var sprite: Sprite3D = entry["sprite"]
		var half_w: float = entry["half_w"]
		var depth_span: float = entry["depth_span"]
		var cx: float = entry["x"]
		var cz: float = entry["z"]
		var occluded := (wz < cz - 0.05) and (wz > cz - depth_span) and (absf(wx - cx) <= half_w)
		var target_a := FADE_ALPHA if occluded else 1.0
		var col := sprite.modulate
		col.a = lerpf(col.a, target_a, blend)
		sprite.modulate = col
		# modulate already supplies opacity; transparency would multiply it a second time.
		sprite.transparency = 0.0
		if col.a < 0.98:
			sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		else:
			sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			sprite.alpha_scissor_threshold = 0.46


func _update_controls() -> void:
	var cam_label := "老城镇街景 24.9° / FOV 47°" if street_mode else "示意图校位 %.1f° / FOV %.0f°" % [35.0 if full_village_enabled else SCHEMATIC_PITCH_DEG, SCHEMATIC_FOV]
	var ov_label := " · 叠图开" if overlay_enabled else ""
	controls.text = "WASD 行走   V 切换老城镇视角   O 叠图   R 复位   |   %s%s" % [cam_label, ov_label]


func _build_seam_anchors() -> void:
	_make_anchor("Anchor_WestBridgeSW", ANCHOR_WEST_BRIDGE_SW, {
		"road_left": ANCHOR_WEST_BRIDGE_SW + Vector3(-0.35, 0.0, -0.65),
		"road_right": ANCHOR_WEST_BRIDGE_SW + Vector3(0.35, 0.0, 0.65),
		"elevation": 0.035,
	})
	_make_anchor("Anchor_SouthBridgeSW", ANCHOR_SOUTH_BRIDGE_SW, {
		"road_left": ANCHOR_SOUTH_BRIDGE_SW + Vector3(-0.68, 0.0, 0.25),
		"road_right": ANCHOR_SOUTH_BRIDGE_SW + Vector3(0.68, 0.0, -0.25),
		"elevation": 0.0,
		"ramp_top": 0.36,
	})
	_make_anchor("Anchor_WatermillBase", ANCHOR_WATERMILL_BASE, {
		"elevation": 0.0,
		"note": "Watermill building deferred to Block 2; Block 1 owns south courtyard & fence",
	})


func _make_anchor(anchor_name: String, pos: Vector3, meta: Dictionary) -> Marker3D:
	var m := Marker3D.new()
	m.name = anchor_name
	m.position = pos
	for k in meta.keys():
		m.set_meta(k, meta[k])
	anchors_node.add_child(m)
	return m


func _build_ground_and_bridges() -> void:
	# Walkable pixel grass terrace aligned to the diagonal south bank (zero river-water clipping)
	var sw_terrace := _group(ground_node, "SWDiagonalTerrace", Vector3(-3.8, 0.0, 1.15))
	sw_terrace.rotation_degrees.y = RIVER_YAW_DEG
	_textured_box(sw_terrace, "GrassBase", Vector3(-0.6, -0.35, 4.65), Vector3(16.5, 0.70, 9.2), "tile_grass.png", true, 0.0)
	_textured_box(ground_node, "OuterApron", Vector3(-4.0, -0.95, 1.5), Vector3(42.0, 0.12, 32.0), "tile_grass.png", false, 0.0)

	# Diagonal river channel (top-left -> bottom-right) & south stone embankment
	var river_group := _group(ground_node, "DiagonalRiver", Vector3(-3.8, 0.0, 1.15))
	river_group.rotation_degrees.y = RIVER_YAW_DEG
	_build_river_water(river_group)
	_textured_box(river_group, "SouthEmbankment", Vector3(-0.2, -0.14, -0.10), Vector3(15.0, 0.34, 0.55), "tile_stone_bank.png", true, 0.0)

	# Main diagonal dirt road along the south riverbank + branch road around SW corner house
	var road_group := _group(ground_node, "Roads", Vector3.ZERO)
	var main_road := _textured_box(road_group, "SouthBankMainRoad", Vector3(-4.5, 0.012, 1.92), Vector3(11.2, 0.02, 1.38), "tile_dirt_road.png", false, RIVER_YAW_DEG)
	main_road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sw_branch := _textured_box(road_group, "SWCornerBranchRoad", Vector3(-6.2, 0.011, 3.65), Vector3(3.4, 0.02, 1.15), "tile_dirt_road.png", false, 24.0)
	sw_branch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var south_fork := _textured_box(road_group, "SouthBridgeFork", Vector3(-1.35, 0.013, 3.55), Vector3(2.8, 0.02, 1.25), "tile_dirt_road.png", false, -12.0)
	south_fork.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Three furrowed farm / flower garden plots aligned to the diagonal bank
	var plots := _group(ground_node, "FarmPlots", Vector3.ZERO)
	_textured_box(plots, "WestFencedPlot", Vector3(-8.45, 0.018, 2.25), Vector3(2.1, 0.036, 1.55), "tile_soil_furrow.png", false, RIVER_YAW_DEG)
	_textured_box(plots, "CenterPlotA", Vector3(-5.25, 0.018, 2.85), Vector3(1.85, 0.036, 1.45), "tile_soil_furrow.png", false, RIVER_YAW_DEG)
	_textured_box(plots, "CenterPlotB", Vector3(-3.85, 0.018, 3.45), Vector3(1.85, 0.036, 1.45), "tile_soil_furrow.png", false, RIVER_YAW_DEG)
	_textured_box(plots, "SouthFlowerPlot", Vector3(-2.35, 0.018, 4.45), Vector3(2.15, 0.036, 1.35), "tile_soil_furrow.png", false, RIVER_YAW_DEG)

	# Watermill south courtyard foundation pad (building itself belongs to Block 2)
	_textured_box(ground_node, "WatermillCourtyardPad", ANCHOR_WATERMILL_BASE + Vector3(0.0, 0.02, 0.25), Vector3(1.8, 0.04, 1.0), "tile_stone_bank.png", false, RIVER_YAW_DEG)

	# Bridgehead 1: West Flat Bridge SW approach (walkable tread + collision shared)
	var west_head := _group(ground_node, "WestBridgeSWApproach", ANCHOR_WEST_BRIDGE_SW)
	west_head.rotation_degrees.y = RIVER_YAW_DEG + 90.0
	_textured_box(west_head, "Deck", Vector3(0.0, 0.015, 0.0), Vector3(1.9, 0.10, 1.32), "tile_bridge_plank.png", true, 0.0)

	# Bridgehead 2: South Arch Bridge SW ramp approach (walkable slope + collision shared)
	var south_head := _group(ground_node, "SouthBridgeSWRamp", ANCHOR_SOUTH_BRIDGE_SW)
	south_head.rotation_degrees.y = RIVER_YAW_DEG + 90.0
	var ramp := _textured_box(south_head, "RampDeck", Vector3(0.72, 0.14, 0.0), Vector3(1.65, 0.12, 1.35), "tile_bridge_plank.png", true, 0.0)
	ramp.rotation_degrees.z = 11.5
	_textured_box(south_head, "LandingDeck", Vector3(1.62, 0.29, 0.0), Vector3(0.55, 0.12, 1.35), "tile_bridge_plank.png", true, 0.0)


func _build_river_water(parent: Node3D) -> void:
	# Match hd_village_terrain: U is downstream distance in world units, V spans both banks.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv in [Vector2(0, 0), Vector2(20, 0), Vector2(0, 1), Vector2(20, 1)]:
		surface.set_normal(Vector3.UP)
		surface.set_uv(uv)
		surface.add_vertex(Vector3(uv.x - 10.0, -0.18, -2.95 + uv.y * 2.8))
	for index in [0, 1, 2, 2, 1, 3]:
		surface.add_index(index)
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	var water := MeshInstance3D.new()
	water.name = "WaterSurface"
	water.mesh = surface.commit()
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(water)


func _build_l3_props() -> void:
	# Guardrail 2 & 3: all cards locked to pixel_size = 1/128, yaw = 0, tilt = -27 deg
	# Scarecrow & blue stone water trough in center garden
	_make_prop_128(props_l3, "Scarecrow", "prop_scarecrow.png", Vector3(-4.55, 0.0, 2.75), true, Vector3(0.28, 0.9, 0.28))
	_make_prop_128(props_l3, "StoneTrough", "prop_stone_trough.png", Vector3(-6.05, 0.0, 3.25), true, Vector3(0.75, 0.5, 0.45))

	# West entrance lamp post with warm local point light + barrels
	_make_prop_128(props_l3, "WestLampPost", "prop_lamp_post.png", Vector3(-8.95, 0.0, 1.05), true, Vector3(0.22, 1.0, 0.22))
	var lamp := OmniLight3D.new()
	lamp.name = "WestLampLight"
	lamp.position = Vector3(-8.85, 0.92, 1.05)
	# Fixed clear-day baseline from hd_village.add_lamp_at_world; no automatic TOD in this whitebox.
	lamp.light_color = Color("#ffad5b")
	lamp.light_energy = 0.28
	lamp.omni_range = 2.35
	lamp.shadow_enabled = false
	props_l3.add_child(lamp)
	_make_prop_128(props_l3, "Barrels", "prop_barrel_cluster.png", Vector3(-6.85, 0.0, 4.15), true, Vector3(0.55, 0.5, 0.40))

	# Crops lie on the 0.036u soil surface and follow each plot's local X axis.
	for plot_name in ["WestFencedPlot", "CenterPlotA", "CenterPlotB"]:
		var plot: Node3D = ground_node.get_node("FarmPlots/" + plot_name)
		for i in range(3):
			var local_offset := Vector3((float(i) - 1.0) * 0.48, 0.0, 0.0)
			var pos := plot.position + Basis(Vector3.UP, deg_to_rad(RIVER_YAW_DEG)) * local_offset
			pos.y = 0.038 # 2mm above the soil to avoid z-fighting.
			var crop := _make_sprite_128(props_l3, "%s_Crop_%d" % [plot_name, i],
				_load_block1_tex("prop_crop_cabbage.png"), pos, false)
			crop.offset = Vector2.ZERO
			crop.rotation_degrees = Vector3(-90.0, RIVER_YAW_DEG, 0.0)
	_make_prop_128(props_l3, "FlowerBedA", "prop_flower_bed.png", Vector3(-2.65, 0.036, 4.25), false)
	_make_prop_128(props_l3, "FlowerBedB", "prop_flower_bed.png", Vector3(-1.95, 0.036, 4.65), false)

	# Staggered wooden fences along diagonal riverbank & gardens (yaw=0, footpoints follow slope)
	var fence_pts := [
		Vector3(-7.7, 0.0, 1.05), Vector3(-6.75, 0.0, 1.38), Vector3(-5.8, 0.0, 1.72),
		Vector3(-4.85, 0.0, 2.05), Vector3(-3.9, 0.0, 2.38), Vector3(-2.95, 0.0, 2.72),
		Vector3(-9.2, 0.0, 2.65), Vector3(-8.2, 0.0, 3.05),
		Vector3(-2.85, 0.0, 4.95), Vector3(-1.85, 0.0, 5.15),
	]
	for idx in range(fence_pts.size()):
		_make_prop_128(props_l3, "Fence_%d" % idx, "prop_fence_seg.png", fence_pts[idx], false)

	# Riverbank bushes & left/bottom framing hedges (eliminates edge void in street view)
	for pos in [Vector3(-6.2, 0.0, 1.15), Vector3(-3.3, 0.0, 2.25), Vector3(-1.4, 0.0, 2.95), Vector3(-0.6, 0.0, 4.35)]:
		_make_prop_128(props_l3, "BankBush", "prop_bank_bush.png", pos, false)
	for hpos in [
		Vector3(-10.6, 0.0, 1.8), Vector3(-10.6, 0.0, 3.4), Vector3(-10.4, 0.0, 5.0),
		Vector3(-8.8, 0.0, 6.2), Vector3(-6.6, 0.0, 6.3), Vector3(-4.2, 0.0, 6.3), Vector3(-1.8, 0.0, 6.2),
	]:
		_make_prop_128(props_l3, "BorderHedge", "prop_hedge_border.png", hpos, false)


func _build_l4_foreground() -> void:
	# Plan B: one intact house card; contact shadow and collision never fade.
	var house_pos := Vector3(-7.75, 0.0, 4.85)
	var house_group := _group(foreground_l4, "SWCornerHouse", house_pos)
	_add_contact_shadow(house_group, 2.35, 1.10)
	var house_tex := _load_block1_tex("building_sw_corner_full.png")
	var house_sprite := _make_sprite_128(house_group, "Full", house_tex, Vector3.ZERO, false)
	_solid(house_group, "Body", Vector3(0.0, 0.55, 0.0), Vector3(2.0, 1.1, 1.1))
	fade_entries.append({
		"name": "SWCornerHouseFull",
		"sprite": house_sprite,
		"x": house_pos.x,
		"z": house_pos.z,
		"half_w": 1.25,
		"depth_span": 2.4,
	})

	# SE Bottom Canopy: smooth fade foreground tree, cast_shadow OFF
	var tree_pos := Vector3(-0.95, 0.0, 5.25)
	var tree_tex := _load_block1_tex("prop_se_canopy.png")
	var tree_shadow := _group(foreground_l4, "SECanopyFoot", tree_pos)
	_add_contact_shadow(tree_shadow, 1.45, 0.70)
	var tree_sprite := _make_sprite_128(foreground_l4, "SECanopy", tree_tex, tree_pos, false)
	fade_entries.append({
		"name": "SECanopy",
		"sprite": tree_sprite,
		"x": tree_pos.x,
		"z": tree_pos.z,
		"half_w": 0.95,
		"depth_span": 2.3,
	})


func _build_parallax_backdrop() -> void:
	var backdrop := _ensure_child(self, "Backdrop")
	# Net pixel cards, independent of the reference overlay and its baked buildings.
	for layer in range(2):
		var mountain := _make_sprite_128(backdrop, "FarMountains%d" % layer,
			_load_block1_tex("bg_far_mountain.png"), Vector3(-4.0 + layer * 1.8, -0.7, -18.0 + layer * 6.0), false)
		mountain.shaded = false
		mountain.modulate = Color(0.88, 0.93, 1.0) if layer == 0 else Color.WHITE
	for layer in range(2):
		var forest := _make_sprite_128(backdrop, "FarForest%d" % layer,
			_load_block1_tex("bg_far_pine.png"), Vector3(-4.0 + layer * 1.8, -0.3, -7.0 + layer * 3.0), false)
		forest.shaded = false
		forest.modulate = Color(0.88, 0.93, 1.0) if layer == 0 else Color.WHITE


func _make_prop_128(parent: Node3D, prop_name: String, file_name: String, pos: Vector3, cast_shadows: bool, collider_size := Vector3.ZERO) -> Node3D:
	var g := _group(parent, prop_name, pos)
	var tex := _load_block1_tex(file_name)
	var w := float(tex.get_width()) * PIXEL_SIZE_128 if tex != null else 0.8
	_add_contact_shadow(g, w * 0.82, maxf(0.28, w * 0.36))
	_make_sprite_128(g, "Card", tex, Vector3.ZERO, cast_shadows)
	if collider_size.length_squared() > 0.001:
		_solid(g, "Body", Vector3(0.0, collider_size.y * 0.5, 0.0), collider_size)
	return g


func _make_sprite_128(parent: Node3D, node_name: String, tex: Texture2D, pos: Vector3, cast_shadows: bool) -> Sprite3D:
	var s := Sprite3D.new()
	s.name = node_name
	s.pixel_size = PIXEL_SIZE_128 # Guardrail 2: strictly locked 128 px/u
	if tex != null:
		s.texture = tex
		s.offset = Vector2(0.0, float(tex.get_height()) * 0.5 - float(tex.get_meta("foot_padding_px", 0.0)))
	s.position = pos
	s.rotation_degrees = Vector3(CARD_TILT_DEG, 0.0, 0.0) # Guardrail 3: yaw=0, tilt=-27 deg
	s.shaded = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.alpha_scissor_threshold = 0.46
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(s)
	return s


func _add_contact_shadow(parent: Node3D, w: float, d: float) -> void:
	var tex := _load_block1_tex("contact_shadow.png")
	if tex == null:
		return
	var s := Sprite3D.new()
	s.name = "ContactShadow"
	s.texture = tex
	s.pixel_size = w / maxf(1.0, float(tex.get_width()))
	s.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	s.position = Vector3(0.0, 0.012, 0.0)
	s.scale = Vector3(1.0, d / maxf(0.01, w * (float(tex.get_height()) / maxf(1.0, float(tex.get_width())))), 1.0)
	s.shaded = false
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	parent.add_child(s)


func _textured_box(parent: Node3D, part_name: String, center: Vector3, size: Vector3, tex_file: String, solid: bool, yaw_deg: float) -> Node3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = _tiled_mat(tex_file, size)
	if solid:
		var body := _solid(parent, part_name, center, size)
		body.rotation_degrees.y = yaw_deg
		body.add_child(part)
		return body
	part.name = part_name
	part.position = center
	part.rotation_degrees.y = yaw_deg
	parent.add_child(part, true)
	return part


func _tiled_mat(tex_file: String, size: Vector3) -> StandardMaterial3D:
	# 128 px/u world-space triplanar tiling so ground pixel density matches Sprite3D 1:1
	var key := tex_file
	if not mat_cache.has(key):
		var m := StandardMaterial3D.new()
		var tex := _load_block1_tex(tex_file)
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(1.0, 1.0, 1.0) # 128px texture covers 1.0u = 128 px/u
		m.roughness = 0.95
		mat_cache[key] = m
	return mat_cache[key]


func _load_block1_tex(file_name: String) -> Texture2D:
	if texture_cache.has(file_name):
		return texture_cache[file_name]
	var res_path := "res://art/village_v2/block1_sw/" + file_name
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	var img: Image = tex.get_image() if tex != null else null
	if img == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			img = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		push_error("Missing V2 texture: " + res_path)
		return null
	if img.is_compressed():
		img.decompress()
	# Source PNGs may not have import sidecars yet; keep the same filtering contract in F6 and exports.
	if not img.has_mipmaps():
		img.fix_alpha_edges()
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	elif tex == null:
		tex = ImageTexture.create_from_image(img)
	# Ignore alpha fringes discarded by the same 0.46 threshold as the cards.
	var visible_bottom := 0
	for y in range(img.get_height() - 1, -1, -1):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a >= 0.46:
				visible_bottom = y + 1
				break
		if visible_bottom > 0:
			break
	tex.set_meta("foot_padding_px", img.get_height() - visible_bottom)
	texture_cache[file_name] = tex
	return tex


func _ensure_child(parent: Node, child_name: String) -> Node3D:
	var existing := parent.get_node_or_null(child_name) as Node3D
	if existing != null:
		return existing
	var node := Node3D.new()
	node.name = child_name
	parent.add_child(node)
	return node


func _group(parent: Node3D, group_name: String, center: Vector3) -> Node3D:
	var group := Node3D.new()
	group.name = group_name
	group.position = center
	parent.add_child(group, true)
	return group


func _solid(parent: Node3D, body_name: String, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = center
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body, true)
	return body
