extends "res://scripts/village_v2_geometry.gd"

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
var projection := preload("res://scripts/projected_scenery/world_projection.gd").new()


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
		preload("res://scripts/hd2d/outdoor_light.gd").horizon(self)
	_bind_fades()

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
	projection.update(camera.global_position, walker.global_position, .73, delta)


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


func _bind_fades() -> void:
	projection.occluded_coverage = FADE_ALPHA
	var seen := {}
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if not part.has_meta("voxel_id") or part.get_parent() in seen:
			continue
		var design: String = part.get_meta("voxel_id")
		if design in ["common/fir_far", "village/alpine", "village/rotor", "village/pier"]:
			continue
		if part.get_aabb().size.y * part.scale.y < .55:
			continue
		seen[part.get_parent()] = true
		projection.register_mesh_group(part.get_parent(), VOX.FADE)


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
	# Scarecrow & blue stone water trough in center garden
	preview_model(props_l3, "Scarecrow", "village/scarecrow", Vector3(-4.55, 0.0, 2.75), 0.9, true)
	preview_model(props_l3, "StoneTrough", "village/trough", Vector3(-6.05, 0.0, 3.25), 0.36, true)

	# West entrance lamp post with warm local point light + barrels
	preview_model(props_l3, "WestLampPost", "common/lantern", Vector3(-8.95, 0.0, 1.05), 1.16, true)
	var lamp := OmniLight3D.new()
	lamp.name = "WestLampLight"
	lamp.position = Vector3(-8.85, 0.92, 1.05)
	# Fixed clear-day baseline from hd_village.add_lamp_at_world; no automatic TOD in this whitebox.
	lamp.light_color = Color("#ffad5b")
	lamp.light_energy = 0.28
	lamp.omni_range = 2.35
	lamp.shadow_enabled = false
	props_l3.add_child(lamp)
	preview_model(props_l3, "Barrels", "common/barrel", Vector3(-6.85, 0.0, 4.15), 0.5, true)

	# Crops lie on the 0.036u soil surface and follow each plot's local X axis.
	for plot_name in ["WestFencedPlot", "CenterPlotA", "CenterPlotB"]:
		var plot: Node3D = ground_node.get_node("FarmPlots/" + plot_name)
		for i in range(3):
			var local_offset := Vector3((float(i) - 1.0) * 0.48, 0.0, 0.0)
			var pos := plot.position + Basis(Vector3.UP, deg_to_rad(RIVER_YAW_DEG)) * local_offset
			pos.y = 0.038 # 2mm above the soil to avoid z-fighting.
			preview_model(props_l3, "%s_Crop_%d" % [plot_name, i], "village/cabbage", pos, .19, false, RIVER_YAW_DEG)
	preview_model(props_l3, "FlowerBedA", "common/flowers", Vector3(-2.65, 0.036, 4.25), 0.37, false)
	preview_model(props_l3, "FlowerBedB", "common/flowers", Vector3(-1.95, 0.036, 4.65), 0.37, false)

	# Staggered wooden fences along diagonal riverbank & gardens (yaw=0, footpoints follow slope)
	var fence_pts := [
		Vector3(-7.7, 0.0, 1.05), Vector3(-6.75, 0.0, 1.38), Vector3(-5.8, 0.0, 1.72),
		Vector3(-4.85, 0.0, 2.05), Vector3(-3.9, 0.0, 2.38), Vector3(-2.95, 0.0, 2.72),
		Vector3(-9.2, 0.0, 2.65), Vector3(-8.2, 0.0, 3.05),
		Vector3(-2.85, 0.0, 4.95), Vector3(-1.85, 0.0, 5.15),
	]
	for idx in range(fence_pts.size()):
		preview_model(props_l3, "Fence_%d" % idx, "common/fence", fence_pts[idx], 0.37, true, RIVER_YAW_DEG, .94)

	# Riverbank bushes & left/bottom framing hedges (eliminates edge void in street view)
	for pos in [Vector3(-6.2, 0.0, 1.15), Vector3(-3.3, 0.0, 2.25), Vector3(-1.4, 0.0, 2.95), Vector3(-0.6, 0.0, 4.35)]:
		preview_model(props_l3, "BankBush", "common/bush", pos, 0.42, false)
	for hpos in [
		Vector3(-10.6, 0.0, 1.8), Vector3(-10.6, 0.0, 3.4), Vector3(-10.4, 0.0, 5.0),
		Vector3(-8.8, 0.0, 6.2), Vector3(-6.6, 0.0, 6.3), Vector3(-4.2, 0.0, 6.3), Vector3(-1.8, 0.0, 6.2),
	]:
		preview_model(props_l3, "BorderHedge", "common/bush", hpos, 0.7, false)


func _build_l4_foreground() -> void:
	preview_model(foreground_l4, "SWCornerHouse", "village/corner", Vector3(-7.75, 0, 4.85), 1.88, true)
	preview_model(foreground_l4, "SECanopyFoot", "common/oak_b", Vector3(-.95, 0, 5.25), 2.48, true, -26.)


func _ensure_child(parent: Node, child_name: String) -> Node3D:
	var existing := parent.get_node_or_null(child_name) as Node3D
	if existing != null:
		return existing
	var node := Node3D.new()
	node.name = child_name
	parent.add_child(node)
	return node
