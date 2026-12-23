extends "res://scripts/hd_outdoor_rig.gd"

const COTTAGE_ART := preload("res://scripts/hd_cottage.gd")
const HOUSE_3D := preload("res://scripts/hd_village_house3d.gd")
const WELL_3D := preload("res://scripts/hd_village_well3d.gd")
const V2_SCENERY := preload("res://scripts/hd_village_v2_layout.gd")
const V2_GAMEPLAY := preload("res://scripts/village_v2_gameplay_runtime.gd")

const LILITA := preload("res://scripts/lilita.gd")
const CHARACTER_ART := preload("res://scripts/hd2d/character_art.gd")
const TOWN_IDLE_FRAMES := 4
const TOWN_IDLE_FPS := 4.0
const TOWN_IDLE_PHASES := {&"V01": 0, &"V02": 1, &"soldier": 2, &"V04": 3}
# Alias only the authored nameplate templates; the source roster/card identity is NPC ID.
const TOWN_NAMEPLATE_ALIASES := {
	"npc_captain": &"V01", "npc_villager_01": &"V02",
	"npc_guard_stay": &"soldier", "npc_raziel_bench": &"V04",
}
# Village sightlines should keep adjacent people and street fronts clear.
const FOCUS_NEAR_CLEARANCE := 1.95
const FOCUS_FAR_CLEARANCE := 3.40
const NPC_FACE_ENTER_RADIUS := 1.35
const NPC_FACE_EXIT_RADIUS := 1.65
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

var walker: LILITA
var walker_card: Sprite3D
var _dodge_projection := preload("res://scripts/fx/lilita_afterimage.gd").TrailProjection.new()
var height_guide: MeshInstance3D
var scenery: V2_SCENERY
var mapping: V2_GAMEPLAY
var snow_materials: Array[ShaderMaterial] = []
var snow_cover := 0.0
var bridge_framing := 0.0
var focus := Vector3.ZERO
var dialogue_camera_amount := 0.0
var _dialogue_camera_aim := Vector3.ZERO
var _dialogue_camera_offset := Vector3.ZERO
var workshop_3d: HdVillageWorkshop3D
var warehouse_3d: HdVillageWarehouse3D
var facet_sample_house: HdVillageHouse3D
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
## T-5: GreyfordV2 scenery built off-tree during the prologue (menu.gd). Consumed once by setup().
static var prebuilt_scenery: Node3D

func setup(source: CharacterBody2D, _road: PackedVector2Array, state: RefCounted, field: Node2D) -> void:
	cottage_state = state
	village = field
	walker = source as LILITA
	mapping = village.village_layout
	environment_setup("VillageWeather")
	weather.enable_cottage_shelter()
	build_horizon()
	if is_instance_valid(prebuilt_scenery) and prebuilt_scenery.get_parent() == null:
		scenery = prebuilt_scenery
		prebuilt_scenery = null
		add_child(scenery)
	else:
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
	_dodge_projection.setup(self, mapping.world_at)
	if lighting:
		lighting.dress_actor(walker_card, 0.48)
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
	setup_puddles(puddle_ground_height, RandomNumberGenerator.new().randi())
	walker.footstep.connect(_on_ground_step)
	update_view(0.0)

func dry_surface_at(xz: Vector2) -> StringName:
	return scenery.grass_surface.dry_surface_at(xz)

func puddle_ground_height(xz: Vector2) -> float:
	return scenery.grass_surface.puddle_ground_height(xz)

func _on_ground_step() -> void:
	var feet := mapping.world_at(walker.position)
	var indoors: bool = cottage_state.interior_t >= 0.5
	play_ground_step(walker, feet, &"wood" if indoors else dry_surface_at(Vector2(feet.x, feet.z)), indoors)

func bind_cottage() -> void:
	# The reference building and its interactive interior share the same feet.
	var landmarks := scenery.full_layout
	cottage_art = COTTAGE_ART.new()
	cottage_art.name = "Cottage"
	add_child(cottage_art)
	cottage_art.position = mapping.anchors["Alchemy"]
	cottage_art.setup(self, 2.12, mapping)
	if cottage_art.roof_snow != null:
		snow_materials.append(cottage_art.roof_snow)
	landmarks.get_node("Alchemy/Card").hide()


func setup_town_markers() -> void:
	var nameplates := TOWN_NAMEPLATE.instantiate()
	if ResourceLoader.exists(QUEST_TARGET_ICON_PATH, "Texture2D"):
		town_quest_target_texture = load(QUEST_TARGET_ICON_PATH) as Texture2D
	town_gate_marker = nameplates.get_node("soldier/Nameplate").duplicate() as Label3D
	town_gate_marker.name = "GateStoryTarget"
	town_gate_marker.text = "雾门"
	town_gate_marker.position = mapping.world_at(village.GATE) + Vector3(0.0, 0.72, 0.0)
	town_gate_marker.modulate = Color("#ffdd89")
	_style_story_name(town_gate_marker)
	add_child(town_gate_marker)
	for row: Dictionary in village.story_npc_views():
		var npc_id := str(row.id)
		if town_npc_cards.has(npc_id):
			continue
		var alias := StringName(TOWN_NAMEPLATE_ALIASES.get(npc_id, npc_id))
		var appearance := str(row.appearance)
		var texture := CHARACTER_ART.npc(appearance)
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
	card.position = mapping.world_at(at)
	if id == &"V01" or id == &"V04":
		card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	if id == &"V04":
		# Register the painted book above the tabletop at its fixed world position.
		card.position.y += 0.36
		card.offset.y -= 28.0
	add_child(card)
	town_markers[id] = card
	if lighting:
		lighting.dress_actor(card, 0.0 if id == &"V04" else 0.52)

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
	if ART_DIRECTION.enabled() and step > 0.00005:
		# Distant guards stand against the emissive sigils of the fog gate.
		# Limit the label's projected em to preserve contrast and headroom
		# across both camera angles. Keep its depth test and world anchor.
		var world_em := float(marker.font_size) * 0.004
		marker.pixel_size = clampf(world_em / step, 13.0, 16.0) * step / marker.font_size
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
	return camera.unproject_position(mapping.world_at(at))


func project_story_guide_target(at: Vector2) -> Dictionary:
	var world_point := mapping.world_at(at)
	var in_front := not camera.is_position_behind(world_point)
	if not in_front:
		# Project a mirrored depth, not a mirrored bearing. A point behind the
		# camera must not be mistaken for a visible central target.
		var local_point := camera.to_local(world_point)
		local_point.z = -maxf(absf(local_point.z), camera.near + 0.01)
		world_point = camera.to_global(local_point)
	return {"point": camera.unproject_position(world_point), "in_front": in_front}


func project_story_player_feet() -> Vector2:
	return camera.unproject_position(walker_card.global_position)


## Screen-space head derived from the same sprites as the nameplates.
func project_speech_head(npc_id: String, from_player: bool) -> Vector2:
	var card: Sprite3D = walker_card if from_player else town_npc_cards.get(npc_id)
	if not is_instance_valid(card) or not card.visible:
		return Vector2.INF
	var head := card.to_global(Vector3.UP * (float(LILITA.STANDING_HEIGHT) * card.pixel_size)) if from_player else _story_card_head_world(card)
	return Vector2.INF if camera.is_position_behind(head) else camera.unproject_position(head)


## Keep action prompts beside the actor's body, leaving the name, quest marker
## and one-line bubbles their headroom above the actor.
func project_town_action_anchor(npc_id: String, gate_position: Vector2 = Vector2.INF) -> Dictionary:
	if gate_position.is_finite():
		var foot := mapping.world_at(gate_position)
		var mid := foot + Vector3.UP * 0.72
		return {"point": Vector2.INF if camera.is_position_behind(mid) else camera.unproject_position(mid), "clearance":42.0}
	var card: Sprite3D = town_npc_cards.get(npc_id)
	if not is_instance_valid(card) or not card.visible or camera.is_position_behind(card.global_position):
		return {}
	var head := project_speech_head(npc_id, false)
	var foot := camera.unproject_position(card.global_position)
	if not head.is_finite():
		return {}
	return {"point":head.lerp(foot, 0.54), "clearance":maxf(23.0, absf(foot.y - head.y) * 0.46 + 12.0)}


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
		if lighting and alias != &"V04":
			# Foreshortening compensation matches the hero. An authored still
			# or the tabletop book retains its own framing.
			card.scale.y = walker_card.scale.y if card.hframes > 1 else 1.0
		var beat := StringName(row.step_id if not str(row.step_id).is_empty() else row.id)
		card.position = mapping.world_at(row.position)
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
		if ART_DIRECTION.enabled() and village.town_panel.visible:
			marker.hide()
		elif card.visible:
			_update_story_name_geometry(card, marker, badge)


func _set_story_card_appearance(card: Sprite3D, appearance: String) -> void:
	var texture := CHARACTER_ART.npc(appearance)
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

func add_lamp_at_world(world_pos: Vector3, range_radius: float = 2.35) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#ffad5b")
	lamp.light_energy = 0.28
	lamp.omni_range = range_radius
	lamp.position = world_pos
	add_child(lamp)
	lamp.set_meta("quality_ambient_lamp",true)
	local_lights.append(lamp)
	return lamp

func add_particles(at: Vector2, mist: bool) -> void:
	var particles := CPUParticles3D.new()
	particles.amount = 16 if mist else 12
	particles.set_meta("quality_base_count",particles.amount)
	particles.add_to_group("quality_village_emitter")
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
	update_world_zoom(delta, not village.quest_ui_suppressed() and dialogue_camera_amount == 0.0)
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
	# Open the river vista only while standing on the western landing. The
	# overview, zoom preference, bridge transition and story angles stay intact.
	var deck_range := V2_GAMEPLAY.xz(at - scenery.riverside.LOOKOUT) * Vector2(0.83,1.50)
	var outlook := 1.0 - smoothstep(0.47,1.57,deck_range.length()) if street_view else 0.0
	goal += Vector3(-0.23,0.07,-0.65) * outlook
	var cottage_goal := mapping.world_at(cottage_state.CAMERA_CENTER)
	cottage_goal += Vector3(0, 0.65 if street_view else 0.42, -0.24)
	goal = goal.lerp(cottage_goal, 0.85 * cottage_state.interior_t)
	focus = goal if delta == 0.0 else focus.lerp(goal, 1.0 - exp(-7.0 * delta))
	var angle_blend := 1.0 if delta == 0.0 else 1.0 - exp(-7.0 * delta)
	var desired_offset := STREET_OFFSET + Vector3(0, 0.58, 0.30) * bridge_framing if street_view else OVERVIEW_OFFSET
	# Aim past the trellis at the near zoom limit.
	var sidestep := lerpf(0.16, -1.22, maxf(world_zoom.amount, 0.0))
	desired_offset += Vector3(sidestep,0.63,-0.12) * outlook
	# Cutaway can use the same saved zoom, but within a narrower movement range
	# so the roof/furniture relationship stays legible at the doorway.
	desired_offset = pose_with_world_zoom(desired_offset, lerpf(1.0, 0.35, float(cottage_state.interior_t)))
	if lighting:
		# Bring the lit shelves and speakers into the cutaway. This acts only
		# on the shot, so the user's zoom survives crossing the threshold.
		desired_offset *= lerpf(1.0, .665, float(cottage_state.interior_t))
	camera_offset = camera_offset.lerp(desired_offset, angle_blend)
	if cottage_state.active_building_id.is_empty():
		camera.fov = lerpf(camera.fov, 47.0 if street_view else 43.0, angle_blend)
		walker_card.scale.y = lerpf(walker_card.scale.y, 1.04 if street_view else 1.8, angle_blend)
	_dodge_projection.sync(walker.dodge_trail, walker_card)
	var speaker := _dialogue_camera_speaker()
	_update_dialogue_camera(at, speaker, delta)
	update_foreground(delta)
	var depth := -camera.to_local(at + Vector3.UP * 0.4).z
	var partner_depth := depth
	if speaker != null:
		var other := -camera.to_local(speaker.global_position + Vector3.UP * 0.35).z
		if other > camera.near:
			partner_depth = lerpf(depth, other, smoothstep(0.0, 1.0, dialogue_camera_amount))
	focus_play_area(minf(depth, partner_depth), maxf(depth, partner_depth), FOCUS_NEAR_CLEARANCE, FOCUS_FAR_CLEARANCE)
	# Painted cutaway slices and transparent furniture do not share the
	# opaque depth buffer. Fade out the outdoor lens as the roof opens.
	update_lens(1.0 - float(cottage_state.interior_t))
	if lighting:
		# Keep far boughs soft without spreading their colour over faces and sign lettering.
		lens.dof_blur_amount *= 0.21
	weather.advance(delta, at)
	scenery.riverside_art.apply_density(QUALITY.current().ambient_density)
	scenery.riverside_art.spring.listen(at, outdoor_visibility)
	update_puddles(at, delta)
	puddles.apply_to_grass(scenery.interactive_grass)
	scenery.interactive_grass.update_actor(at, delta, weather.snow_cover, 1.0 + weather.cloud_cover)
	scenery.set_snow_cover(weather.snow_cover)
	if not is_equal_approx(snow_cover, weather.snow_cover):
		snow_cover = weather.snow_cover
		for material in snow_materials:
			material.set_shader_parameter("snow_cover", snow_cover)
	update_time_of_day(delta)
	if not lighting:
		# Shared voxel additions also take snow and night light in the classic
		# village, even after switching art modes without restarting the engine.
		var rain := float(weather.current in [WEATHER.Kind.RAIN, WEATHER.Kind.STORM])
		var darkness := clampf(0.76 * dusk_amount + night_amount, 0.0, 1.0)
		RenderingServer.global_shader_parameter_set("hd2d_weather",
			Vector4(snow_cover, darkness, rain, dusk_amount))
		RenderingServer.global_shader_parameter_set("hd2d_air",
			Vector4(rain, QUALITY.current().decorative_density, weather.cloud_cover, outdoor_visibility))
		RenderingServer.global_shader_parameter_set("hd2d_sun", Vector4(0.0, 0.0, 0.0, clock))
	cottage_art.apply(cottage_state.interior_t)
	update_town_markers(delta)

func _dialogue_camera_speaker() -> Sprite3D:
	# Full dialogue owns the shot; NPC barks and interaction hints never claim it.
	if village.active_dialogue == null or not village.town_panel.visible or cottage_state.transitioning():
		return null
	var speaker: Sprite3D = town_npc_cards.get(str(village.active_dialogue.npc_id))
	return speaker if is_instance_valid(speaker) and speaker.visible else null


func _update_dialogue_camera(player_at: Vector3, speaker: Sprite3D, delta: float) -> void:
	if speaker != null:
		var partner_at := speaker.global_position
		var between := partner_at - player_at
		# The dialog UI starts near the bottom third. Aim a little lower than
		# body center so both participants clear it, even as the shot pushes in.
		var two_shot := (player_at + partner_at) * 0.5 + Vector3.UP * 0.20
		var horizontal_gap := Vector2(between.x, between.z).length()
		var yaw := 0.0
		if horizontal_gap > 0.12 and absf(between.x) < 0.24:
			# Head-to-tail pairs otherwise stack in this fixed-camera baseline.
			# A shallow yaw reveals both without orbiting far around the art.
			var side := -1.0 if between.x < -0.04 else 1.0
			yaw = -signf(between.z) * side * deg_to_rad(12.0) * (1.0 - smoothstep(0.04, 0.24, absf(between.x)))
		var direction := camera_offset.normalized().rotated(Vector3.UP, yaw)
		var aspect := maxf(camera.get_viewport().get_visible_rect().size.aspect(), 0.6)
		var tan_half := tan(deg_to_rad(camera.fov) * 0.5)
		var right := Vector3.UP.cross(direction).normalized()
		var spread := absf(between.dot(right))
		var minimum_distance := (spread + 0.8) * 0.5 / (tan_half * aspect * 0.68) + absf(between.dot(direction)) * 0.5
		var normal_distance := camera_offset.length()
		var desired_distance := minf(normal_distance, maxf(minimum_distance,
			normal_distance * lerpf(0.62, 0.72, float(cottage_state.interior_t))))
		var close_offset := direction * desired_distance
		# Keep the current endpoint if dialogue closes mid-transition, and ease to
		# a new one if another full exchange starts before the first shot returns.
		var tracking := 1.0 if dialogue_camera_amount == 0.0 else 1.0 - exp(-10.0 * delta)
		_dialogue_camera_aim = _dialogue_camera_aim.lerp(two_shot, tracking)
		_dialogue_camera_offset = _dialogue_camera_offset.lerp(close_offset, tracking)
	dialogue_camera_amount = move_toward(dialogue_camera_amount, 1.0 if speaker != null else 0.0,
		delta / (0.44 if speaker != null else 0.40))
	var mix := smoothstep(0.0, 1.0, dialogue_camera_amount)
	var aim := focus.lerp(_dialogue_camera_aim, mix)
	camera.position = aim + camera_offset.lerp(_dialogue_camera_offset, mix)
	camera.look_at(aim)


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
	var projected: Node3D = scenery.riverside_facets.get("RiversideHouse")
	if projected != null:
		projected.visible = not facet_sample_house.visible
	original.visible = projected == null and not facet_sample_house.visible
	update_foreground(0.0)

func update_foreground(delta: float) -> void:
	var body_h := 0.73 * walker_card.scale.y
	scenery.update_occlusion(camera.global_position, walker_card.global_position, delta)
	cottage_art.update_exterior_occlusion(camera.global_position, walker_card.global_position, body_h, delta)
	if facet_sample_house and facet_sample_house.visible and facet_sample_house.native_facets:
		facet_sample_house.native_facets.update_occlusion(camera.global_position, walker_card.global_position, body_h, delta)
