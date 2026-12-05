extends "res://scripts/hd_outdoor_rig.gd"

const COTTAGE_ART := preload("res://scripts/hd_cottage.gd")
const HOUSE_3D := preload("res://scripts/hd_village_house3d.gd")
const WORKSHOP_3D := preload("res://scripts/hd_village_workshop3d.gd")
const WAREHOUSE_3D := preload("res://scripts/hd_village_warehouse3d.gd")
const WELL_3D := preload("res://scripts/hd_village_well3d.gd")
const PROPS_3D := preload("res://scripts/hd_village_props3d.gd")
const BUILDING := preload("res://scripts/hd_village_building.gd")
const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const ART_DIR := "res://art/village_hd/"
const DISTRICTS := preload("res://scripts/hd_village_districts.gd")
const GARDENS := preload("res://scripts/hd_village_gardens.gd")

const LILITA := preload("res://scripts/lilita.gd")
const TOWN_IDLE_FRAMES := 4
const TOWN_IDLE_FPS := 4.0
const TOWN_IDLE_PHASES := {&"V01": 0, &"V02": 1, &"soldier": 2, &"V04": 3}
# Alias only the authored nameplate templates; the source roster/card identity is NPC ID.
const TOWN_NAMEPLATE_ALIASES := {
	"npc_captain": &"V01", "npc_villager_01": &"V02",
	"npc_guard_stay": &"soldier", "npc_raziel_bench": &"V04",
}
const NPC_FACE_ENTER_RADIUS := 1.35
const NPC_FACE_EXIT_RADIUS := 1.65
const SOUTH_HOUSES_3D := {
	Vector2(1012, 565): {"name": "House3D_1012_565", "anchor": Vector2(1096, 634), "height": 1.06, "yaw": -48.7, "depth": 0.60, "sign": false, "awning": false, "tint": Color(1.0, 1.0, 1.0)},
	Vector2(1185, 659): {"name": "House3D_1185_659", "anchor": Vector2(1268, 678), "height": 1.12, "yaw": 41.3, "depth": 0.62, "sign": false, "awning": false, "tint": Color(0.97, 0.99, 0.95)},
	Vector2(505, 503): {"name": "House3D_505_503", "anchor": Vector2(695, 578), "height": 0.98, "yaw": 52.0, "depth": 0.55, "sign": false, "awning": false, "tint": Color(1.03, 0.99, 0.93)},
	Vector2(860, 732): {"name": "House3D_860_732", "anchor": Vector2(890, 714), "height": 1.22, "yaw": 45.0, "depth": 0.64, "sign": false, "awning": false, "tint": Color(1.04, 0.96, 0.91)},
}
const SOUTH_FENCE_POLYLINES := [
	[Vector2(628, 514), Vector2(684, 502), Vector2(736, 536)],
	[Vector2(993, 609), Vector2(1040, 573)],
	[Vector2(1158, 648), Vector2(1196, 678)],
	[Vector2(796, 666), Vector2(854, 644)],
	[Vector2(936, 728), Vector2(990, 754)],
]
const SOUTH_STONE_WALLS := [
	{"points": [Vector2(596, 540), Vector2(624, 516)], "height": 0.34, "thickness_ratio": 0.62},
	{"points": [Vector2(1196, 734), Vector2(1262, 762)], "height": 0.24, "thickness_ratio": 0.38},
]
const TOWN_NAMEPLATE := preload("res://ui/VillageNameplate.tscn")
const QUEST_HUD_ART := preload("res://ui/story_ui/quest_hud.gd")
const QUEST_TARGET_ICON_PATH := "res://ui/story_ui/quest_target.svg"
const QUEST_TARGET_SCREEN_SIZE := 34.0
const QUEST_NAME_HEAD_GAP := 13.0
const QUEST_BADGE_HEAD_GAP := 43.0
const QUEST_RING_MIN_RADIUS := 38.0
const QUEST_RING_CLEARANCE := 17.0

@export var walker_height := 0.798
# 是否显示身高参考标尺（一根半透明立柱，高度 = walker_height，跟随角色，用于对比）。
@export var show_height_guide := false

var walker: CharacterBody2D
var walker_card: Sprite3D
var height_guide: MeshInstance3D
var terrain: TERRAIN
var snow_materials: Array[ShaderMaterial] = []
var snow_cover := 0.0
var bridge_framing := 0.0
var focus := Vector3.ZERO
var foreground_cards: Dictionary[Sprite3D, Image] = {}
var foreground_houses_3d: Array[HdVillageHouse3D] = []
var workshop_3d: HdVillageWorkshop3D
var warehouse_3d: HdVillageWarehouse3D
var well_3d: WELL_3D

var cottage_state: RefCounted
var cottage_art: COTTAGE_ART
var village: Node2D
var town_markers: Dictionary[StringName, Sprite3D] = {}
var town_npc_cards: Dictionary[String, Sprite3D] = {}
var npc_facing_active: Dictionary[StringName, bool] = {}
var town_idle_time := 0.0
var town_gate_marker: Label3D
var town_gate_badge: Sprite3D
var town_quest_target_texture: Texture2D
var _town_card_images: Dictionary[Texture2D, Image] = {}
var _town_card_anchors: Dictionary[String, Vector2] = {}

func setup(source: CharacterBody2D, road: PackedVector2Array, state: RefCounted, field: Node2D) -> void:
	cottage_state = state
	village = field
	walker = source
	terrain = TERRAIN.new()
	terrain.road_polygon = road
	add_child(terrain)
	environment_setup("VillageWeather")
	build_horizon()
	var objects := Node3D.new()
	objects.name = "VillageProps"
	add_child(objects)
	var masks: Dictionary[Texture2D, Image] = {}
	var zones := DISTRICTS.ZONES.duplicate()
	zones.merge(GARDENS.ZONES)
	for district_name: String in zones:
		var district := Node3D.new()
		district.name = district_name
		objects.add_child(district)
		if district_name == "WestBankGarden":
			GARDENS.build_terrace_edging(district)
			GARDENS.plant_terraces(district)
		elif district_name == "SouthHomes":
			for poly: Array in SOUTH_FENCE_POLYLINES:
				var fnode := PROPS_3D.build_fence_polyline(poly, 0.40, snow_materials)
				if fnode != null:
					district.add_child(fnode, true)
			for wspec: Dictionary in SOUTH_STONE_WALLS:
				var wnode := PROPS_3D.build_stone_wall_polyline(
					wspec["points"], float(wspec["height"]), snow_materials, float(wspec["thickness_ratio"])
				)
				if wnode != null:
					district.add_child(wnode, true)
		for spec: Array in zones[district_name]:
			if spec[0] == "Cottage":
				cottage_art = COTTAGE_ART.new()
				cottage_art.name = "Cottage"
				district.add_child(cottage_art)
				cottage_art.position = TERRAIN.world_at(spec[1])
				cottage_art.setup(self, spec[2])
				snow_materials.append(cottage_art.roof_snow)
				continue
			if spec[0] == "Workshop":
				workshop_3d = WORKSHOP_3D.new()
				workshop_3d.name = "Workshop3D"
				district.add_child(workshop_3d)
				var ws_mat := workshop_3d.setup(spec[1], float(spec[2]))
				if ws_mat:
					snow_materials.append(ws_mat)
				continue
			if spec[0] == "Warehouse":
				warehouse_3d = WAREHOUSE_3D.new()
				warehouse_3d.name = "Warehouse3D"
				district.add_child(warehouse_3d)
				var wh_mat := warehouse_3d.setup(spec[1], float(spec[2]))
				if wh_mat:
					snow_materials.append(wh_mat)
				continue
			if spec[0] == "Well":
				well_3d = WELL_3D.new()
				well_3d.name = "Well3D"
				district.add_child(well_3d)
				snow_materials.append(well_3d.setup(spec[1], float(spec[2])))
				continue
			if spec[0] == "House" and SOUTH_HOUSES_3D.has(spec[1]):
				var cfg: Dictionary = SOUTH_HOUSES_3D[spec[1]]
				var house_3d := HOUSE_3D.new()
				house_3d.name = String(cfg["name"])
				district.add_child(house_3d)
				var house_mat := house_3d.setup(
					cfg["anchor"], float(cfg.get("height", spec[2])), float(cfg["yaw"]),
					float(cfg["depth"]), bool(cfg["sign"]), cfg["tint"], bool(cfg.get("awning", false))
				)
				if house_mat:
					snow_materials.append(house_mat)
				foreground_houses_3d.append(house_3d)
				continue
			if district_name == "SouthHomes" and spec[0] == "Fence":
				continue
			if spec[0] in ["Oak", "Bush", "Crates", "Barrel", "Fence", "Lantern", "Bench", "Cross", "BankRock"]:
				var yaw_p: float = float(spec[3]) if spec.size() > 3 else (
					-48.7 if district_name == "SouthHomes" and spec[0] == "Fence" else 0.0
				)
				var prop3d := PROPS_3D.build_prop(spec[0], spec[1], spec[2], snow_materials, yaw_p)
				if prop3d != null:
					district.add_child(prop3d, true)
					continue
			var path: String = ART_DIR + spec[0] + ".png"
			var generated_path: String = ART_DIR + "generated/" + spec[0] + ".png"
			if ResourceLoader.exists(generated_path):
				path = generated_path
			var texture := load(path) as Texture2D
			var prop := make_card(texture, spec[2])
			prop.name = spec[0]
			district.add_child(prop, true)
			prop.position = TERRAIN.world_at(spec[1])
			if spec[0] == "TerraceTrough":
				add_bank_support(prop, spec[1], Vector2(0.71, 0.38), preload("res://art/cobblestone.png"), Color("#92846b"))
			if spec.size() > 3:
				prop.rotate_y(deg_to_rad(spec[3]))
			if spec[0] == "House":
				prop.offset.y = 231.0
				if spec[1] == Vector2(505, 503):
					add_bank_support(prop, spec[1], Vector2(0.86, 0.57), preload("res://art/cobblestone.png"), Color("#8b806b"))
			elif spec[0] == "Waterwheel":
				prop.offset.y = 217.0
				add_bank_support(prop, spec[1], Vector2(0.53, 0.41), preload("res://art/village_hd/WoodGrain.png"), Color("#896244"))
			var kind: String = spec[0]
			var snow_kind := ["Oak", "", "Warehouse", "Workshop", "House"].find(kind)
			if snow_kind >= 0:
				var material := BUILDING.snow_material(texture, snow_kind)
				prop.material_override = material
				snow_materials.append(material)
			var roof := BUILDING.add_volume(prop, kind)
			if roof:
				snow_materials.append(roof)
			if spec[0] in ["Oak", "House", "Lantern"]:
				if not masks.has(texture):
					var image := texture.get_image()
					if image.is_compressed():
						image.decompress()
					masks[texture] = image
				foreground_cards[prop] = masks[texture]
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
	for at in [
		Vector2(344, 210), Vector2(704, 177), Vector2(775, 346), Vector2(956, 252),
		Vector2(1042, 287), Vector2(1112, 295), Vector2(925, 608), Vector2(1098, 662)
	]:
		if at == Vector2(956, 252) and workshop_3d != null:
			add_lamp_at_world(workshop_3d.get_light_world_position(), 2.05)
		else:
			add_lamp(at)
	add_particles(Vector2(1170, 310), true)
	add_particles(Vector2(615, 411), false)
	add_particles(Vector2(363, 551), false)
	if "--village-snow-preview" in OS.get_cmdline_user_args():
		weather.upcoming.assign([WEATHER.Kind.SNOW, WEATHER.Kind.CLEAR])
		preview_next_weather()
	setup_town_markers()
	update_view(0.0)

func setup_town_markers() -> void:
	var nameplates := TOWN_NAMEPLATE.instantiate()
	if ResourceLoader.exists(QUEST_TARGET_ICON_PATH, "Texture2D"):
		town_quest_target_texture = load(QUEST_TARGET_ICON_PATH) as Texture2D
	town_gate_marker = nameplates.get_node("soldier/Nameplate").duplicate() as Label3D
	town_gate_marker.name = "GateStoryTarget"
	town_gate_marker.text = "雾门"
	town_gate_marker.position = TERRAIN.world_at(village.GATE) + Vector3(0.0, 0.72, 0.0)
	town_gate_marker.modulate = Color("#ffdd89")
	_style_story_name(town_gate_marker)
	add_child(town_gate_marker)
	for row: Dictionary in village.story_npc_views():
		var npc_id := str(row.id)
		if town_npc_cards.has(npc_id):
			continue
		var alias := StringName(TOWN_NAMEPLATE_ALIASES.get(npc_id, npc_id))
		var appearance := str(row.appearance)
		var texture := load(appearance) as Texture2D if not appearance.is_empty() and ResourceLoader.exists(appearance) else null
		var height := walker_height if alias == &"V02" else 0.41 if alias == &"V04" else 0.76
		var card := add_town_marker(nameplates, alias, row.position, row.name, texture, height)
		var default_appearance := str(village.story_plan.find_npc(npc_id).get("appearance", ""))
		card.set_meta("story_default", default_appearance)
		card.set_meta("story_height", height)
		card.set_meta("story_appearance", appearance)
		if appearance != default_appearance:
			_set_story_card_appearance(card, appearance)
		town_npc_cards[npc_id] = card
	# Finish cloning nameplates first; an NPC fallback must never inherit the
	# fog gate's own icon as a second child.
	town_gate_badge = _add_story_target_badge(town_gate_marker)
	nameplates.free()

func add_town_marker(nameplates: Node, id: StringName, at: Vector2, caption: String, texture: Texture2D, height: float) -> Sprite3D:
	var card := make_card(texture, height)
	card.name = id
	card.rotation_degrees.x = 0.0
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var legacy_atlas := texture != null and TOWN_IDLE_PHASES.has(id)
	card.hframes = TOWN_IDLE_FRAMES if legacy_atlas else 1
	card.frame = int(TOWN_IDLE_PHASES.get(id, 0)) if legacy_atlas else 0
	if legacy_atlas:
		card.offset.y = 103.0 - texture.get_height() * 0.5
	card.position = TERRAIN.world_at(at)
	if id == &"V01" or id == &"V04":
		card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	if id == &"V04":
		# Register the painted book above the tabletop at its fixed world position.
		card.position.y += 0.36
		card.offset.y -= 28.0
	add_child(card)
	town_markers[id] = card

	var marker := nameplates.get_node_or_null("%s/Nameplate" % id) as Label3D
	if marker == null:
		marker = town_gate_marker.duplicate() as Label3D
		marker.name = "Nameplate"
		marker.position = Vector3(0.0, 0.91, 0.0)
		marker.modulate = Color.WHITE
	else:
		marker.owner = null
		marker.get_parent().remove_child(marker)
	marker.text = caption
	_style_story_name(marker)
	card.add_child(marker)
	_add_story_target_badge(marker)
	return card

func _style_story_name(marker: Label3D) -> void:
	# The editor template's legacy filled plate is not a runtime backdrop.
	# A measured, softly fading scrim only helps the text over bright roofs.
	var background := marker.get_node_or_null("Background")
	if background != null:
		marker.remove_child(background)
		background.queue_free()
	marker.outline_size = 5
	if marker.has_node("NameScrim"):
		return
	var scrim := Sprite3D.new()
	scrim.name = "NameScrim"
	scrim.texture = QUEST_HUD_ART._get_scrim()
	scrim.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	scrim.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	scrim.shaded = false
	scrim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scrim.render_priority = -1
	marker.add_child(scrim)


func _add_story_target_badge(marker: Label3D) -> Sprite3D:
	var badge := Sprite3D.new()
	badge.name = "StoryTargetBadge"
	badge.texture = town_quest_target_texture
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	badge.shaded = false
	badge.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	badge.modulate = Color.WHITE
	badge.hide()
	# The node sits here for visibility/ownership only; its transform will be
	# positioned from the actor's head, never from the label's text bounds.
	marker.add_child(badge)
	return badge


func _story_card_head_world(card: Sprite3D) -> Vector3:
	var texture := card.texture
	if texture == null:
		return card.to_global(Vector3.UP * float(card.get_meta("story_height", 0.76)))
	var source := Rect2i(Vector2i.ZERO, Vector2i(texture.get_size()))
	if card.region_enabled:
		source = Rect2i(card.region_rect)
	var size := Vector2i(floori(float(source.size.x) / card.hframes), floori(float(source.size.y) / card.vframes))
	if size.x <= 0 or size.y <= 0:
		return card.global_position
	var frame_origin := source.position + card.frame_coords * size
	var key := "%s:%s:%s" % [texture.get_instance_id(), frame_origin, size]
	if not _town_card_anchors.has(key):
		_town_card_anchors[key] = _story_card_head_in_frame(texture, Rect2i(frame_origin, size))
	var head: Vector2 = _town_card_anchors[key]
	var frame_x := head.x - float(size.x) * 0.5
	if card.flip_h:
		frame_x = -frame_x
	var local_pixels := Vector2(frame_x, float(size.y) * 0.5 - head.y) + card.offset
	return card.to_global(Vector3(local_pixels.x, local_pixels.y, 0.0) * card.pixel_size)


func _story_card_head_in_frame(texture: Texture2D, source: Rect2i) -> Vector2:
	var empty_fallback := Vector2(float(source.size.x) * 0.5, 0.0)
	var image: Image = _town_card_images.get(texture)
	if image == null:
		image = texture.get_image()
		if image == null or (image.is_compressed() and image.decompress() != OK):
			return empty_fallback
		_town_card_images[texture] = image
	if not Rect2i(Vector2i.ZERO, image.get_size()).encloses(source):
		return empty_fallback
	var first_row := source.size.y
	# Start at the actual opaque silhouette, not the outer padded atlas cell.
	# Average the upper quarter's ink, which avoids following a hand or weapon
	# on the body. Each texture/frame is sampled once, not every frame render.
	for y in source.size.y:
		for x in source.size.x:
			if image.get_pixel(source.position.x + x, source.position.y + y).a >= 0.48:
				first_row = y
				break
		if first_row < source.size.y:
			break
	if first_row >= source.size.y:
		return empty_fallback
	var stripe_end := mini(source.size.y, first_row + maxi(3, floori(source.size.y * 0.24)))
	var x_sum := 0.0
	var samples := 0
	for y in range(first_row, stripe_end):
		for x in source.size.x:
			if image.get_pixel(source.position.x + x, source.position.y + y).a >= 0.48:
				x_sum += float(x) + 0.5
				samples += 1
	return Vector2(x_sum / maxi(1, samples), float(first_row))


func _update_story_name_geometry(card: Sprite3D, marker: Label3D, badge: Sprite3D) -> void:
	var head := _story_card_head_world(card)
	var point := camera.unproject_position(head)
	var depth := -camera.to_local(head).z
	if not point.is_finite() or depth <= camera.near:
		marker.hide()
		return
	marker.show()
	var name_point := point - Vector2(0.0, QUEST_NAME_HEAD_GAP)
	marker.global_position = camera.project_position(name_point, depth)
	_place_story_name_scrim(marker, name_point, depth)
	_place_story_badge(badge, point - Vector2(0.0, QUEST_BADGE_HEAD_GAP), depth)


func _place_story_name_scrim(marker: Label3D, screen: Vector2, depth: float) -> void:
	var scrim := marker.get_node_or_null("NameScrim") as Sprite3D
	if scrim == null or not screen.is_finite() or depth <= camera.near:
		return
	scrim.visible = not marker.text.strip_edges().is_empty()
	if not scrim.visible:
		return
	var font := marker.font if marker.font != null else ThemeDB.fallback_font
	if marker.get_meta("scrim_caption", "") != marker.text:
		marker.set_meta("scrim_caption", marker.text)
		marker.set_meta("scrim_text_width", font.get_string_size(marker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, marker.font_size).x)
	var step := camera.project_position(screen + Vector2.RIGHT, depth).distance_to(marker.global_position)
	var text_world_width := float(marker.get_meta("scrim_text_width", 0.0)) * marker.pixel_size
	var text_world_height := font.get_height(marker.font_size) * marker.pixel_size
	var texture_size := scrim.texture.get_size()
	scrim.pixel_size = maxf(0.00005, step)
	var w := text_world_width / scrim.pixel_size + 18.0
	var h := text_world_height / scrim.pixel_size + 12.0
	scrim.scale = Vector3(w / texture_size.x, h / texture_size.y, 1.0)
	scrim.modulate.a = 0.72 * marker.modulate.a


func _place_story_badge(badge: Sprite3D, screen: Vector2, depth: float) -> void:
	if badge.texture == null or depth <= camera.near or not screen.is_finite():
		return
	var position_on_ray := camera.project_position(screen, depth)
	var edge := camera.project_position(screen + Vector2(QUEST_TARGET_SCREEN_SIZE, 0.0), depth)
	var texture_width := maxf(1.0, badge.texture.get_width())
	badge.global_position = position_on_ray
	badge.pixel_size = position_on_ray.distance_to(edge) / texture_width


## HUD projection helpers; the full-rect HD viewport and the overlaid 2D
## controls share the same content-space pixels, independent of monitor scale.
func project_story_ground(at: Vector2) -> Vector2:
	return camera.unproject_position(TERRAIN.world_at(at))


func project_story_player_feet() -> Vector2:
	return camera.unproject_position(walker_card.global_position)


## Body-centered ring uses projected standing height to clear the sprite even
## in street-view or indoor close-ups. The direction still comes from the
## projected ground points, so lifting the ring does not skew the bearing.
func project_story_player_navigation() -> Dictionary:
	var feet := project_story_player_feet()
	var stance := walker_card.to_global(Vector3.UP * (float(LILITA.STANDING_HEIGHT) * walker_card.pixel_size))
	var head := camera.unproject_position(stance)
	var height := feet.distance_to(head)
	return {"feet": feet, "head": head, "center": (feet + head) * 0.5,
		"radius": maxf(QUEST_RING_MIN_RADIUS, height * 0.5 + QUEST_RING_CLEARANCE)}


func update_town_markers(delta: float) -> void:
	var indoor: bool = cottage_state.interior_t > 0.0
	town_idle_time = fposmod(town_idle_time + delta, TOWN_IDLE_FRAMES / TOWN_IDLE_FPS)
	var tick := int(town_idle_time * TOWN_IDLE_FPS)
	var book_awake: bool = village.town_done(&"V03")
	var target: String = village.town_task_target()
	var tracking_visible: bool = not village.has_method("quest_ui_suppressed") or not village.quest_ui_suppressed()
	var gate_tracked: bool = target == "gate" and (not village.has_method("town_task_tracks_fog_gate") or village.town_task_tracks_fog_gate())
	town_gate_marker.visible = tracking_visible and not indoor and gate_tracked
	town_gate_badge.visible = town_gate_marker.visible and town_gate_badge.texture != null
	if town_gate_badge.visible:
		var gate_position := town_gate_marker.global_position
		var gate_screen := camera.unproject_position(gate_position)
		var gate_depth := -camera.to_local(gate_position).z
		_place_story_name_scrim(town_gate_marker, gate_screen, gate_depth)
		_place_story_badge(town_gate_badge, gate_screen - Vector2(0.0, 29.0), gate_depth)
	for row: Dictionary in village.story_npc_views():
		var card: Sprite3D = town_npc_cards.get(row.id)
		if card == null:
			continue
		var alias: StringName = card.name
		var appearance := str(row.appearance)
		if str(card.get_meta("story_appearance", "")) != appearance:
			_set_story_card_appearance(card, appearance)
		var beat := StringName(row.step_id if not str(row.step_id).is_empty() else row.id)
		card.position = TERRAIN.world_at(row.position)
		if alias == &"V04":
			card.position.y += 0.36
		var row_indoor: bool = row.area == "interior"
		card.visible = row.visible and (not row_indoor or indoor)
		card.modulate.a = float(row.alpha)
		card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if row_indoor or row.departing else SpriteBase3D.ALPHA_CUT_DISCARD
		if row.departing and not row_indoor and cottage_state.interior_t == 1.0:
			card.visible = false
		if card.hframes > 1:
			card.frame = 0 if alias == &"V04" and not book_awake else (tick + int(TOWN_IDLE_PHASES.get(alias, 0))) % card.hframes
		var marker := card.get_node("Nameplate") as Label3D
		var selected: bool = (village.town_candidate == beat or (
			village.active_dialogue != null and village.active_dialogue.id == beat
		)) and not row.departing
		if row.departing:
			var direction: Vector2 = row.departure_direction
			card.flip_h = direction.x < 0.0
			card.position.y += absf(sin(float(row.alpha) * TAU * 3.0)) * 0.04
		elif alias != &"V04" and card.visible:
			var in_dialogue: bool = village.active_dialogue != null and village.active_dialogue.id == beat
			var dist := Vector2(walker_card.position.x - card.position.x, walker_card.position.z - card.position.z).length()
			var was_facing: bool = bool(npc_facing_active.get(alias, false))
			var now_facing := in_dialogue or (dist <= (NPC_FACE_EXIT_RADIUS if was_facing else NPC_FACE_ENTER_RADIUS))
			npc_facing_active[alias] = now_facing
			if now_facing:
				var dx := walker_card.position.x - card.position.x
				if absf(dx) > 0.08:
					card.flip_h = dx < 0.0
			else:
				card.flip_h = false
		var dialogue: Resource = village.town_dialogue_at(beat)
		var caption: String = dialogue.target if dialogue != null else str(row.name)
		if alias == &"V04" and book_awake:
			caption = "拉结尔"
		marker.text = caption
		marker.modulate = Color("#fff3de") if selected else Color("#e5d9bd")
		marker.modulate.a = float(row.alpha)
		marker.outline_modulate = Color("#38291c") if selected else Color("#191411")
		marker.outline_modulate.a = 0.94 * float(row.alpha)
		var badge := marker.get_node("StoryTargetBadge") as Sprite3D
		var npc_tracked: bool = target == str(row.id) and (not village.has_method("town_task_tracks_npc") or village.town_task_tracks_npc(str(row.id)))
		badge.visible = tracking_visible and npc_tracked and card.visible and badge.texture != null
		badge.modulate = Color(Color.WHITE, float(row.alpha))
		if card.visible:
			_update_story_name_geometry(card, marker, badge)


func _set_story_card_appearance(card: Sprite3D, appearance: String) -> void:
	var texture := load(appearance) as Texture2D if not appearance.is_empty() and ResourceLoader.exists(appearance, "Texture2D") else null
	card.texture = texture
	var alias: StringName = card.name
	var is_atlas := texture != null and TOWN_IDLE_PHASES.has(alias) and appearance == str(card.get_meta("story_default", ""))
	card.hframes = TOWN_IDLE_FRAMES if is_atlas else 1
	card.frame = int(TOWN_IDLE_PHASES.get(alias, 0)) if is_atlas else 0
	var height := float(card.get_meta("story_height", 0.76))
	if texture != null:
		card.pixel_size = height / maxf(1.0, texture.get_height())
		card.offset.y = 103.0 - texture.get_height() * 0.5 if is_atlas else texture.get_height() * 0.5
	else:
		card.pixel_size = height / 512
		card.offset.y = 0.0
	if alias == &"V04":
		card.offset.y -= 28.0
	card.set_meta("story_appearance", appearance)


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

func add_bank_support(card: Sprite3D, at: Vector2, size: Vector2, texture: Texture2D, tint: Color) -> void:
	var footing := MeshInstance3D.new()
	footing.name = "BankFooting"
	var top := card.position.y + 0.015
	var lowest := top
	for x in [-0.5, 0.5]:
		for z in [-1.0, 0.0]:
			var sample := at + Vector2(size.x * x, size.y * z) * TERRAIN.SCALE
			lowest = minf(lowest, TERRAIN.ground_height(sample, TERRAIN.river_distance(sample)))
	var bottom := lowest - 0.12
	var block := BoxMesh.new()
	block.size = Vector3(size.x, top - bottom, size.y)
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.albedo_color = tint
	material.roughness = 0.95
	block.material = material
	footing.mesh = block
	card.add_child(footing)
	footing.rotation.x = -card.rotation.x
	footing.position = card.basis.inverse() * Vector3(0, (top + bottom) * 0.5 - card.position.y, -size.y * 0.5)

func add_lamp(at: Vector2) -> void:
	add_lamp_at_world(TERRAIN.world_at(at) + Vector3(0, 0.9, 0.22), 2.35)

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
	particles.position = TERRAIN.world_at(at) + Vector3.UP * 0.12
	add_child(particles)

func update_view(delta: float) -> void:
	var at := TERRAIN.world_at(walker.position)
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
	var goal := Vector3(clampf(at.x, -4.6, 4.6), at.y + (0.65 if street_view else 0.42), clampf(at.z - 0.24, -2.1, 2.3))
	var on_bridge := Geometry2D.get_closest_point_to_segment(walker.position, TERRAIN.BRIDGE_START, TERRAIN.BRIDGE_END)
	bridge_framing = 1.0 - smoothstep(28.0, 135.0, walker.position.distance_to(on_bridge)) if street_view else 0.0
	var bridge_center := TERRAIN.world_at(TERRAIN.BRIDGE_START.lerp(TERRAIN.BRIDGE_END, 0.5))
	goal = goal.lerp(bridge_center + Vector3(0, 0.42, 0), 0.55 * bridge_framing)
	var cottage_goal := TERRAIN.world_at(cottage_state.CAMERA_CENTER)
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
	terrain.set_snow_cover(weather.snow_cover)
	if not is_equal_approx(snow_cover, weather.snow_cover):
		snow_cover = weather.snow_cover
		for material in snow_materials:
			material.set_shader_parameter("snow_cover", snow_cover)
	update_time_of_day(delta)
	cottage_art.apply(cottage_state.interior_t)
	update_town_markers(delta)

func update_foreground(delta: float) -> void:
	var body_h := 0.73 * walker_card.scale.y
	fade_foreground(foreground_cards, walker_card.global_position, body_h, delta)
	for house_3d in foreground_houses_3d:
		house_3d.update_occlusion(camera.global_position, walker_card.global_position, body_h, delta)
	if workshop_3d != null:
		workshop_3d.update_occlusion(camera.global_position, walker_card.global_position, body_h, delta)
	if warehouse_3d != null:
		warehouse_3d.update_occlusion(camera.global_position, walker_card.global_position, body_h, delta)
	if well_3d != null:
		well_3d.update_occlusion(camera.global_position, walker_card.global_position, body_h, delta)
