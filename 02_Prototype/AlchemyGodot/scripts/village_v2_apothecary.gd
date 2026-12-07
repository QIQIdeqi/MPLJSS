extends Node3D

## Coordinates trace the unlabelled 1880 x 837 village painting. At the
## street pitch the painted seams meet; a moving camera can see each setback.
const OBJECT_FADE := preload("res://scripts/projected_object_fade.gd")
const REFERENCE := preload("res://art/village_v2/1796136164845-4e597154.jpg")
const ROOF_MASK := preload("res://art/village_v2/full_restoration/alchemy_roof_mask.svg")
const BUILDING := preload("res://scripts/hd_village_building.gd")
const VILLAGE_LAYOUT := preload("res://scripts/village_v2_gameplay_runtime.gd")
const SHELVES := preload("res://art/village_v2/full_restoration/alchemy_clean.png")
const ROOM_ART := preload("res://art/village_hd/cottage/Cottage_InteriorBase.png")
const STATE := preload("res://scripts/cottage_interior.gd")
const WALL_LAMP := preload("res://art/village_hd/Lantern.png")
const CONTACT := preload("res://art/village_v2/block1_sw/contact_shadow.png")
const PITCH := deg_to_rad(27.0)
const DOOR_PIXEL := Vector2(186, 270)
const PLANK_TOP := 0.03
const COUNTER_SET_OUT := 0.10
# The surveyed door is west of the terrace midpoint. The two wings have
# different wall lengths; retain the workshop depth and standing headroom.
const WEST_WING_X := 0.68

enum PaintAxis { ORIGINAL, HOUSE, CANOPY }

var scale_per_pixel: float
var door_light: OmniLight3D
var door_lettering: Label3D
var roof_snow: ShaderMaterial
var timber: ShaderMaterial
var faces: Array[MeshInstance3D] = []
var object_fade := OBJECT_FADE.new()
var sight_triangles: Dictionary[MeshInstance3D, PackedVector3Array] = {}
var shadows: Array[MeshInstance3D] = []
var last_opacity := -1.0

func build(height: float, threshold: Vector3, mapping: VILLAGE_LAYOUT) -> void:
	scale_per_pixel = height / 166.0
	position = threshold
	var west := VILLAGE_LAYOUT.vec(mapping.layout.platform[3])
	var east := VILLAGE_LAYOUT.vec(mapping.layout.platform[2])
	var edge := east - west
	rotation.y = atan2(-edge.z, edge.x)
	scale.y = 0.94
	timber = BUILDING.snow_material(REFERENCE, 9)
	roof_snow = BUILDING.snow_material(REFERENCE, 9)
	roof_snow.set_shader_parameter("snow_mask_texture", ROOF_MASK)
	build_porch()

	# The ridge and eaves are shared by both slopes and the right gable.
	var ridge_l := Vector2(108, 135)
	var ridge_r := Vector2(211, 147)
	var eave_l := Vector2(77, 204)
	var eave_r := Vector2(179, 216)
	face("RoofBack", [ridge_l, ridge_r, Vector2(233, 179), Vector2(129, 166)],
		[-0.92, -0.70, -1.24, -1.46], Vector3.UP, roof_snow,
		[ridge_l, ridge_r, eave_r, eave_l], PaintAxis.HOUSE)
	face("TiledRoof", [ridge_l, ridge_r, eave_r, eave_l],
		[-0.92, -0.70, 0.14, -0.08], Vector3.UP, roof_snow, [], PaintAxis.HOUSE)
	face("RightGable", [ridge_r, Vector2(233, 179), Vector2(198, 204), eave_r],
		[-0.70, -1.24, -0.25, 0.14], Vector3.RIGHT, timber, [], PaintAxis.HOUSE)
	face("RidgeChimney", [Vector2(170,145), Vector2(171,132), Vector2(169,130),
		Vector2(169,124), Vector2(179,120), Vector2(185,119), Vector2(198,122),
		Vector2(200,126), Vector2(197,130), Vector2(198,146)],
		[-0.79], Vector3.BACK, timber, [], PaintAxis.HOUSE)

	# The counter and stoneware are cut along their silhouettes. A recessed
	# timber backing below window level closes the space behind the counters.
	face("ShopWall", [eave_l, Vector2(147,212.24), Vector2(147,232.3),
		Vector2(135,238), Vector2(110,240), Vector2(83,236)],
		[-0.08, 0.071, 0.065, 0.04, -0.02, -0.08], Vector3.BACK, timber, [], PaintAxis.HOUSE)
	face("WorkshopCanopy", [Vector2(194,185), Vector2(243,174), Vector2(260,173),
		Vector2(309,184), Vector2(309,187), Vector2(197,199)],
		[-0.77,-0.84,-0.83,0.05,0.06,0.17], Vector3.UP, roof_snow, [], PaintAxis.CANOPY)
	face("CanopyBeam", [Vector2(197,199), Vector2(309,187), Vector2(309,193),
		Vector2(197,205)], [0.17,0.06,0.06,0.17], Vector3.BACK, timber,
		[Vector2(197,199), Vector2(309,187), Vector2(307,196), Vector2(198,204)], PaintAxis.CANOPY)
	face("PorchPost", [Vector2(245,197), Vector2(252,196), Vector2(253,263),
		Vector2(247,264)], [-0.15], Vector3.BACK, timber, [], PaintAxis.CANOPY, 263)
	face("GuildBanner", [Vector2(277,194), Vector2(309,193), Vector2(310,197),
		Vector2(306,197), Vector2(306,239), Vector2(291,228), Vector2(279,240),
		Vector2(279,198), Vector2(277,198)], [0.10], Vector3.BACK, timber, [], PaintAxis.CANOPY)

	face("EaveWisteria", [Vector2(59,204),Vector2(61,199),Vector2(70,194),
		Vector2(75,188),Vector2(84,191),Vector2(89,195),Vector2(99,196),
		Vector2(109,201),Vector2(111,216),Vector2(108,220),Vector2(104,208),
		Vector2(98,208),Vector2(95,227),Vector2(91,233),Vector2(88,226),
		Vector2(89,213),Vector2(82,214),Vector2(79,226),Vector2(75,228),
		Vector2(75,239),Vector2(72,245),Vector2(69,238),Vector2(70,220),
		Vector2(67,214),Vector2(64,218),Vector2(64,206)], [0.03], Vector3.BACK, timber, [], PaintAxis.HOUSE)
	face("PorchWisteria", [Vector2(234,181),Vector2(244,175),Vector2(250,169),
		Vector2(255,172),Vector2(263,168),Vector2(270,174),Vector2(278,173),
		Vector2(284,179),Vector2(287,185),Vector2(284,188),Vector2(277,184),
		Vector2(277,198),Vector2(274,202),Vector2(270,191),Vector2(267,188),
		Vector2(263,196),Vector2(260,207),Vector2(255,216),Vector2(251,211),
		Vector2(251,197),Vector2(246,190),Vector2(242,202),Vector2(238,204),
		Vector2(239,190),Vector2(234,188)], [0.20], Vector3.BACK, timber, [], PaintAxis.CANOPY)
	for x in [215,232]:
		var drop := 25
		face("DryingHerbs%d" % x, [Vector2(x-2,203),Vector2(x+2,203),
			Vector2(x+5,218),Vector2(x+1,203+drop),Vector2(x-2,201+drop),
			Vector2(x-5,217)], [0.09], Vector3.BACK, timber, [], PaintAxis.CANOPY)

	face("VialTable", [Vector2(115,251),Vector2(119,249),Vector2(120,241),
		Vector2(124,239),Vector2(125,249),Vector2(130,246),Vector2(132,239),
		Vector2(136,238),Vector2(138,245),Vector2(144,248),Vector2(148,237),
		Vector2(151,237),Vector2(154,247),Vector2(155,236),Vector2(158,230),
		Vector2(163,230),Vector2(165,242),Vector2(170,246),Vector2(169,254),
		Vector2(178,256),Vector2(179,261),Vector2(176,263),Vector2(176,274),
		Vector2(172,276),Vector2(171,264),Vector2(161,266),Vector2(158,278),
		Vector2(155,278),Vector2(155,266),Vector2(141,263),Vector2(139,275),
		Vector2(136,275),Vector2(136,262),Vector2(125,260),Vector2(124,270),
		Vector2(120,269),Vector2(120,258),Vector2(115,256)], [0.24], Vector3.BACK, timber, [], PaintAxis.ORIGINAL, 269)
	face("StillCounter", [Vector2(193,248),Vector2(199,244),Vector2(207,244),
		Vector2(211,246),Vector2(216,243),Vector2(222,244),Vector2(225,254),
		Vector2(226,260),Vector2(230,259),Vector2(232,251),Vector2(235,249),
		Vector2(239,256),Vector2(244,255),Vector2(240,247),Vector2(240,242),
		Vector2(247,236),Vector2(248,227),Vector2(251,225),Vector2(263,226),
		Vector2(273,234),Vector2(275,241),Vector2(271,241),Vector2(269,235),
		Vector2(256,227),Vector2(251,229),Vector2(254,238),Vector2(260,244),
		Vector2(261,254),Vector2(257,260),Vector2(265,260),Vector2(265,266),
		Vector2(261,269),Vector2(260,279),Vector2(257,280),Vector2(257,268),
		Vector2(231,273),Vector2(227,286),Vector2(223,286),Vector2(223,273),
		Vector2(208,270),Vector2(204,280),Vector2(201,279),Vector2(201,266),
		Vector2(195,266),Vector2(196,260)], [0.42], Vector3.BACK, timber, [], PaintAxis.ORIGINAL, 279)
	face("GlassReceiver", [Vector2(270,242),Vector2(275,242),Vector2(275,248),
		Vector2(281,255),Vector2(281,263),Vector2(285,266),Vector2(284,278),
		Vector2(272,281),Vector2(265,278),Vector2(265,267),Vector2(262,264),
		Vector2(263,257),Vector2(269,250)], [0.33], Vector3.BACK, timber, [], PaintAxis.ORIGINAL, 278)
	get_node("StillCounter").position.z = COUNTER_SET_OUT - 0.28
	get_node("VialTable").position.z = COUNTER_SET_OUT - 0.15
	get_node("GlassReceiver").position.z = COUNTER_SET_OUT - 0.24
	# Keep painted objects, structural feet and contact shadows on the same counters.
	for part: String in ["VialTable", "VialTableFrame", "VialTableFrameShadow",
			"StillCounter", "GlassReceiver", "StillCounterFrame", "StillCounterFrameShadow"]:
		var item := get_node(part) as Node3D
		var west_counter := part.begins_with("Vial")
		var width := 0.84 if west_counter else 0.76
		item.scale.x *= width
		item.position.x = item.position.x * width + (-0.36 if west_counter else 0.34)

func build_porch() -> void:
	var oak := BUILDING.snow_material(BUILDING.WOOD, 9)
	oak.set_shader_parameter("tint", Color("#b19a79"))
	var frame := BUILDING.snow_material(BUILDING.WOOD, 9)
	frame.set_shader_parameter("tint", Color("#735d49"))
	var shelf := BUILDING.snow_material(SHELVES, 9)
	shelf.set_shader_parameter("tint", Color("#ad9581"))
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		box(deck, Vector3(0.005,PLANK_TOP/2,-0.83+(i+0.5)*0.11), Vector3(2.71,PLANK_TOP,0.106))
	add_mesh("PlankedGallery", deck.commit(), oak)

	# A low solid skirt and the house's side wall meet the ground even when
	# the overview looks down behind the front counter or across its gable.
	var framing := SurfaceTool.new()
	framing.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(framing, Vector3(-0.95,0.36,-0.085),Vector3(0.82,0.70,0.085))
	box(framing, Vector3(0.82,0.46,-0.68),Vector3(0.94,0.86,0.09))
	box(framing, Vector3(1.23,0.19,-0.31),Vector3(0.09,0.33,0.67))
	box(framing, Vector3(1.22,0.46,-0.015),Vector3(0.065,0.87,0.075))
	box(framing, Vector3(1.22,0.10,-0.015),Vector3(0.099,0.17,0.098))
	add_mesh("GalleryWallsAndPosts", framing.commit(), frame)
	build_door(oak, frame)

	var rear := QuadMesh.new()
	rear.size = Vector2(0.85,0.67)
	var shelves := add_mesh("WorkshopRear",rear,shelf)
	shelves.position = Vector3(0.84,0.425,-0.62)
	shelf.set_shader_parameter("texture_scale",Vector2(64,56)/SHELVES.get_size())
	shelf.set_shader_parameter("texture_offset",Vector2(150,157)/SHELVES.get_size())
	for pair in [["VialTableFrame",-0.505,0.75,0.32],["StillCounterFrame",0.55,0.82,0.31]]:
		var counter := SurfaceTool.new()
		counter.begin(Mesh.PRIMITIVE_TRIANGLES)
		var x: float = pair[1]
		var w: float = pair[2]
		var h: float = pair[3]
		box(counter, Vector3(x,h,-0.02),Vector3(w,0.045,0.275))
		for side in [-1.0,1.0]:
			for z in [-0.135,0.085]:
				box(counter, Vector3(x+side*(w/2-0.053),h/2,z),Vector3(0.042,h,0.042))
		add_mesh(pair[0],counter.commit(),frame).position = Vector3(0,PLANK_TOP,COUNTER_SET_OUT)
		var plane := PlaneMesh.new()
		plane.size = Vector2(wing_x(x+(w+0.21)/2)-wing_x(x-(w+0.21)/2),0.43)
		var stain := StandardMaterial3D.new()
		stain.albedo_texture = CONTACT
		stain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		stain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var shadow := MeshInstance3D.new()
		shadow.name = str(pair[0])+"Shadow"
		shadow.mesh = plane
		shadow.material_override = stain
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shadow.position = Vector3(wing_x(x),PLANK_TOP+0.003,COUNTER_SET_OUT-0.02)
		add_child(shadow)
		shadows.append(shadow)

func build_door(oak: Material, frame: Material) -> void:
	var west := (STATE.DOOR_LEFT - STATE.DOOR.x) / VILLAGE_LAYOUT.PIXELS_PER_METER
	var east := (STATE.DOOR_RIGHT - STATE.DOOR.x) / VILLAGE_LAYOUT.PIXELS_PER_METER
	var center := (west + east) * 0.5
	var width := east - west
	var head := 0.80
	var post := 0.075
	var half_height := (PLANK_TOP + head) * 0.5
	var post_size := Vector3(post, head - PLANK_TOP, 0.12)
	door_box("DoorJambWest", Vector3(west-post/2,half_height,0), post_size, oak)
	door_box("DoorJambEast", Vector3(east+post/2,half_height,0), post_size, oak)
	door_box("DoorLintel", Vector3(center,head+0.027,0.04), Vector3(width+post*2,0.054,0.11), oak)
	# A small sign on the actual lintel stays legible from either staircase.
	var plaque_at := Vector3(center,head+0.045,0.125)
	door_box("ApothecarySign", plaque_at, Vector3(0.39,0.164,0.034), frame)
	door_lettering = Label3D.new()
	door_lettering.name = "DoorLettering"
	door_lettering.text = "药房"
	door_lettering.position = plaque_at + Vector3(0,0,0.021)
	door_lettering.font_size = 36
	door_lettering.pixel_size = 0.004
	door_lettering.modulate = Color("#ffe5a4")
	door_lettering.outline_modulate = Color("#382715")
	door_lettering.outline_size = 2
	door_lettering.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(door_lettering)
	var stone := BUILDING.snow_material(BUILDING.STONE, 9)
	stone.set_shader_parameter("tint", Color("#dfc8a1"))
	door_box("DoorSill",Vector3(center,PLANK_TOP+0.009,0.02),Vector3(width,0.018,0.16),stone)
	for side in [-1, 1]:
		var x: float = west-post/2 if side < 0 else east+post/2
		var suffix := "West" if side < 0 else "East"
		door_box("JambFoot"+suffix,Vector3(x,PLANK_TOP+0.075,0),Vector3(post,0.15,0.145),stone)
		if side < 0:
			x -= 0.17 # Pocket for the leaf resting along the inner wall.
		door_box("DoorReveal"+suffix,Vector3(x,half_height,-0.35),Vector3(post,head-PLANK_TOP,0.64),frame)
	door_box("VestibuleCeiling",Vector3(center-0.065,head+0.03,-0.35),Vector3(width+0.15,0.06,0.64),frame)
	var hinge := Transform3D(Basis(Vector3.UP,deg_to_rad(86.0)),Vector3(west-0.105,PLANK_TOP,-0.035))
	var leaf := BUILDING.snow_material(BUILDING.WOOD, 9)
	leaf.set_shader_parameter("tint",Color("#a17449"))
	var iron := BUILDING.snow_material(BUILDING.WOOD, 9)
	iron.set_shader_parameter("tint",Color("#54515b"))
	door_box("OpenWoodenDoor",Vector3(0.30,0.37,0),Vector3(0.60,0.74,0.04),leaf,hinge)
	for height: float in [0.16,0.59]:
		door_box("DoorStrap",Vector3(0.165,height,0.025),Vector3(0.33,0.036,0.012),iron,hinge)
		door_box("DoorHinge",Vector3(0.014,height,0.028),Vector3(0.034,0.070,0.030),iron,hinge)
	var brass := BUILDING.snow_material(BUILDING.STONE, 9)
	brass.set_shader_parameter("tint",Color("#f6c172"))
	door_box("DoorLatch",Vector3(0.51,0.32,0.034),Vector3(0.054,0.066,0.03),iron,hinge)
	var knob := SphereMesh.new()
	knob.radius = 0.031
	knob.height = 0.062
	add_mesh("DoorHandle",knob,brass).transform = hinge.translated_local(Vector3(0.51,0.32,0.061))
	# The hearth on the back wall is sampled from the very room entered here.
	# The recess, timber returns and light all sit behind the walk-in threshold.
	var inside := cropped_material(ROOM_ART, Rect2(304,359,145,91))
	inside.set_shader_parameter("tint",Color("#71636a"))
	var back := QuadMesh.new()
	back.size = Vector2(width+post+0.17,head)
	add_mesh("VestibuleBack",back,inside).position = Vector3(center-0.085,head/2,-0.66)
	var lantern := QuadMesh.new()
	lantern.size = Vector2(0.13,0.24)
	add_mesh("DoorLantern",lantern,cropped_material(WALL_LAMP,Rect2(259,163,110,177))).position = Vector3(east+post,0.68,0.09)
	door_light = OmniLight3D.new()
	door_light.name = "EntryLamplight"
	door_light.position = Vector3(east-0.08,0.60,0.05)
	door_light.light_color = Color("#ffc88c")
	door_light.omni_range = 0.9
	add_child(door_light)

func door_box(part: String, at: Vector3, size: Vector3, material: Material, pivot := Transform3D.IDENTITY) -> void:
	var shape := BoxMesh.new()
	shape.size = size
	add_mesh(part,shape,material).transform = pivot.translated_local(at)

func cropped_material(texture: Texture2D, region: Rect2) -> ShaderMaterial:
	var material := BUILDING.snow_material(texture, 9)
	material.set_shader_parameter("texture_scale",region.size/texture.get_size())
	material.set_shader_parameter("texture_offset",region.position/texture.get_size())
	return material

func box(surface: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var start := wing_x(center.x - size.x * 0.5)
	var end := wing_x(center.x + size.x * 0.5)
	center.x = (start + end) * 0.5
	size.x = end - start
	var body := BoxMesh.new()
	body.size = size
	surface.append_from(body,0,Transform3D(Basis.IDENTITY,center))

func wing_x(x: float) -> float:
	return x * WEST_WING_X if x < 0.0 else x

func add_mesh(part: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var surface := MeshInstance3D.new()
	surface.name = part
	surface.mesh = mesh
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	faces.append(surface)
	sight_triangles[surface] = mesh.get_faces()
	return surface

func vertex_at(pixel: Vector2, depth: float, axis: PaintAxis, foot_pixel_y: float) -> Vector3:
	var x := (pixel.x - DOOR_PIXEL.x) * scale_per_pixel
	var y := (DOOR_PIXEL.y - pixel.y) * scale_per_pixel / cos(PITCH) + depth * tan(PITCH)
	if axis == PaintAxis.HOUSE:
		# The painted front eave falls 12 px over its 102 px run. Remove that
		# baked perspective before the scene camera projects the upright house.
		var run := (pixel.x - DOOR_PIXEL.x) / 102.0
		y += run * (12.0 * scale_per_pixel / cos(PITCH) - 0.22 * tan(PITCH))
		depth -= run * 0.22
	elif axis == PaintAxis.CANOPY:
		# The original right awning rises 12 pixels while receding by 0.11 m.
		var run := (pixel.x - 197.0) / 112.0
		y -= run * (12.0 * scale_per_pixel / cos(PITCH) - 0.11 * tan(PITCH))
		depth += run * 0.11
	if pixel.y >= foot_pixel_y:
		y = PLANK_TOP
	return Vector3(wing_x(x), y, depth)

func face(part: String, pixels: PackedVector2Array, depths: PackedFloat32Array,
		outward: Vector3, material: Material, texels := PackedVector2Array(),
		axis := PaintAxis.ORIGINAL, foot_pixel_y := INF) -> void:
	var triangles := Geometry2D.triangulate_polygon(pixels)
	assert(not triangles.is_empty(), part)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, triangles.size(), 3):
		var indices := [triangles[i], triangles[i+1], triangles[i+2]]
		var points: Array[Vector3] = []
		for j: int in indices:
			points.append(vertex_at(pixels[j], depths[0] if depths.size() == 1 else depths[j], axis, foot_pixel_y))
		var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
		if normal.dot(outward) < 0:
			normal = -normal
		else:
			indices.reverse()
			points.reverse()
		for j in 3:
			var texel := pixels[indices[j]] if texels.is_empty() else texels[indices[j]]
			builder.set_uv(texel / REFERENCE.get_size())
			builder.set_normal(normal)
			builder.add_vertex(points[j])
	add_mesh(part,builder.commit(),material)

func set_opacity(opacity: float) -> void:
	if is_equal_approx(last_opacity, opacity):
		return
	last_opacity = opacity
	apply_visibility()


func apply_visibility() -> void:
	var opacity := last_opacity * object_fade.coverage
	door_lettering.visible = opacity > 0.0
	door_lettering.modulate.a = opacity
	door_lettering.outline_modulate.a = opacity
	door_light.visible = opacity > 0.0
	door_light.light_energy = opacity * 0.36
	for surface in faces:
		surface.visible = opacity > 0.0
		surface.set_instance_shader_parameter("card_opacity", opacity)
	for shadow in shadows:
		shadow.visible = opacity > 0.0
		(shadow.material_override as StandardMaterial3D).albedo_color = Color(1,1,1,0.65*opacity)

func update_occlusion(eye: Vector3, feet: Vector3, body_height: float, delta: float) -> void:
	var blocked := false
	if global_position.distance_squared_to(feet) <= 25.0:
		for fraction: float in [0.32, 0.68, 0.92]:
			if blocks_view(eye, feet + Vector3.UP * body_height * fraction):
				blocked = true
				break
	var previous := object_fade.coverage
	object_fade.update(blocked, delta)
	if previous != object_fade.coverage:
		apply_visibility()


func blocks_view(eye: Vector3, sample: Vector3) -> bool:
	# Use the real porch and counter silhouettes so rays can pass through the doorway.
	for surface in faces:
		var start := surface.to_local(eye)
		var end := surface.to_local(sample)
		if surface.get_aabb().grow(0.001).intersects_segment(start, end) == null:
			continue
		var triangles := sight_triangles[surface]
		for i in range(0, triangles.size(), 3):
			if Geometry3D.segment_intersects_triangle(start, end,
					triangles[i], triangles[i + 1], triangles[i + 2]) != null:
				return true
	return false
