extends "res://scripts/hd_outdoor_rig.gd"

enum ViewAngle { LOW, MID, OVERHEAD }

const LANDSCAPE := preload("res://scripts/hd_battle_landscape.gd")
const MODEL_FOOT := preload("res://scripts/hd2d/model_footprint.gd")
const GRANARY_CAMERA := preload("res://scripts/hd2d/granary_camera.gd")
const GRANARY := preload("res://scripts/hd2d/abandoned_granary.gd")
const PORTAL_LIGHT := preload("res://shaders/hd_battle_portal_light.gdshader")
const SURFACE_INK := preload("res://shaders/hd_battle_surface_ink.gdshader")
const EVENT_GROUND_SHADER := preload("res://shaders/hd_battle_event_ground.gdshader")
const COURT_BOUNDARY := preload("res://shaders/hd2d/court_boundary.gdshader")
const GLOW := preload("res://scenes/fx/glow.tres")
const FIELD_ENEMY := preload("res://scripts/field_enemy.gd")
const FAUNA := preload("res://scripts/field_fauna_art.gd")
const FAUNA_CONTACT_WIDTH := {
	FAUNA.Species.RADISH: 0.33, FAUNA.Species.MANTIS: 0.40, FAUNA.Species.BIRD: 0.29,
	FAUNA.Species.STOAT: 0.38, FAUNA.Species.CALF: 0.79,
}
const HD_HIT := preload("res://shaders/hd2d/combat_hit.gdshader")
const SNOW_INK := preload("res://shaders/hd2d/snow_enemy.gdshader")
const ACCENTS := preload("res://scripts/hd2d/combat/accents.gd")
const HD_ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const SIMPLE_FAMILY_FX := preload("res://scripts/simple_family_fx.gd")
const WORLD_PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const VOXEL_PROP := preload("res://scripts/hd2d/voxel.gd")
const FLOAT_TEXT := preload("res://scripts/fx/combat_float_text.gd")
const UNITS_PER_PIXEL := 0.01
const EVENT_RING_HEIGHT := 0.012
const EVENT_RING_SEGMENTS := 64
const ACTOR_CARD_TILT := WORLD_PROJECTION.BATTLE_CARD_TILT
const PLAYER_ART_LAYER := 2
const SOURCE_HIDDEN_LAYER := 4
# Bound includes the entire largest material aura and its little motes.
const LOOT_FRUSTUM_MARGIN := 0.88
const LOOT_CARD_POOL_LIMIT := 128
const ENEMY_CARD_WARM := 32
const ENEMY_CARD_RESERVE := preload("res://scripts/run/combat_object_pool.gd").MOBS

var field
var greyford_visuals := false
var player_lantern: OmniLight3D
var portal_beam: Sprite3D
var landscape: LANDSCAPE
var granary: GRANARY
var _had_intro := false
var _granary_silhouette: ShaderMaterial
var actor_cards: Dictionary[int, GeometryInstance3D] = {}
var _live_cards: Dictionary[int, bool] = {}
var _retired_cards: Array[int] = []
var _enemy_cards: Array[EnemyCard] = []
var _dodge_projection := preload("res://scripts/fx/lilita_afterimage.gd").TrailProjection.new()
var _stone_cards: Array[Sprite3D] = []
var _loot_card_pool: Array[LootCard] = []
var _loot_meshes: Dictionary[Array, QuadMesh] = {}
var raised_hits: Array[Node2D] = []
var attack_effects := Node3D.new()
var battle_accents: ACCENTS
var particle_mesh: QuadMesh
var battle_focus := Vector3.ZERO
var view_angle := ViewAngle.MID
# Outdoor stage transfers store the wheel setting, never a cinematic pose.
var wheel_pose: float:
	get:
		return world_zoom.target
	set(value):
		world_zoom.target = clampf(value, -1.0, 1.0)
		world_zoom.amount = world_zoom.target
var preview_environment_paused := false
var boundary: MeshInstance3D
var boundary_bounds := Rect2()
var ground_effect_overlay: MeshInstance3D
var rain_obstacles: Array[Rect2] = []
var rain_layout_seed: int
var event_ground_overlay: MeshInstance3D
var event_ring_mesh: ImmediateMesh
var event_ring_geometry: MeshInstance3D
var event_ring_material: StandardMaterial3D
var event_ground_active := false
var _previous_event_rings: Array[Dictionary] = []
var tracked_projectiles: Array[Dictionary] = []
var _idle_bolts: Array[Dictionary] = []
var _bolt_tails: Array[Dictionary] = []
var _idle_bursts: Array[Dictionary] = []
var _short_bursts: Array[Dictionary] = []
var damage_numbers: Array[Label3D] = []
var _popup_pool: FLOAT_TEXT
var quick_kettle: MeshInstance3D
var _region_site: Node3D
var _region_site_projection := WORLD_PROJECTION.new()
var _region_site_id: StringName
var _damage_serial := 0
var _snow_inks: Dictionary[Texture2D, ShaderMaterial] = {}
static var _warmed_combat := false
var _hit_burst_frame := -1
var _hit_bursts := 0

class LootCard extends MeshInstance3D:
	var sampled_at := Vector2.INF
	var revision := -1
	var base := Vector3.ZERO

class EnemyCard extends Sprite3D:
	var flash: ShaderMaterial
	var flash_texture: Texture2D
	var opacity := -1.0
	var grain := false
	var foot: MeshInstance3D
	var foot_width := -1.0

var _ground_patches: Array[MeshInstance3D] = []
var _surface_ink: ShaderMaterial
var _draped := false
var _ring_elevated := false
var _ring_heights := {}

static func world_at(point: Vector2) -> Vector3:
	return Vector3(point.x, 0.0, point.y) * UNITS_PER_PIXEL

# Absolute gameplay positions only. Directions and offsets use world_at().
func surface_at(point: Vector2) -> Vector3:
	var at := world_at(point)
	if field:
		at.y = field.surface_height_px(point)*UNITS_PER_PIXEL
	return at


# Surface patches belong to streamed ground instances, not the HUD. Reuse
# mesh RIDs and one shared shader per pass. Flat maps use the old single quad.
func register_surface_mesh(ground: MeshInstance3D) -> void:
	_ground_patches.append(ground)
	_previous_event_rings.clear()


func _overlay_patch(ground: MeshInstance3D, label: String, material: Material, lift: float) -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	patch.name = label
	patch.mesh = ground.mesh
	patch.position.y = lift - ground.position.y
	patch.material_override = material
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.add_child(patch)
	return patch


func _sync_ground_ink(player_at: Vector3) -> void:
	var elevated: bool = field.has_elevated_surface()
	var active := false
	for i in range(_ground_patches.size()-1,-1,-1):
		var ground := _ground_patches[i]
		if not is_instance_valid(ground):
			_ground_patches.remove_at(i)
			continue
		var fx := ground.get_node_or_null("SurfaceEffects") as MeshInstance3D
		var marks := ground.get_node_or_null("SurfaceHints") as MeshInstance3D
		if elevated and ground.is_visible_in_tree():
			active = true
			if not fx:
				if not _surface_ink:
					_surface_ink = ShaderMaterial.new()
					_surface_ink.shader = SURFACE_INK
					_surface_ink.render_priority = 1
					_surface_ink.set_shader_parameter("effects",ground_effect_overlay.mesh.material.albedo_texture)
					_surface_ink.set_shader_parameter("span",field.MAP.size*UNITS_PER_PIXEL)
				fx = _overlay_patch(ground,"SurfaceEffects",_surface_ink,0.035)
			if event_ground_active and not marks:
				marks = _overlay_patch(ground,"SurfaceHints",event_ground_overlay.material_override,0.014)
		if fx:
			fx.visible = elevated
		if marks:
			marks.visible = elevated and event_ground_active
	_draped = active
	if active:
		_surface_ink.set_shader_parameter("focus_xz",Vector2(player_at.x,player_at.z))
	ground_effect_overlay.visible = not active
	if event_ground_overlay:
		event_ground_overlay.visible = event_ground_active and not active


func setup(source: Node2D, canvas_texture: Texture2D) -> void:
	field = source
	greyford_visuals = field.level_id in [&"greyford_01", &"greyford_01_boss"]
	var region: int = 5 if field.level_id == &"greyford_wilds" else LANDSCAPE.CATALOG.theme_for(field.layout_preset).surface
	environment_setup("BattleWeather", false, region)
	landscape = LANDSCAPE.new()
	landscape.practice = field.has_method("test_skills")
	landscape.grass_settings = field.layout_preset
	landscape.ground_noise_scale = field.layout_preset.ground_noise_scale
	if greyford_visuals:
		player_lantern = OmniLight3D.new()
		player_lantern.name = "PlayerLantern"
		player_lantern.light_color = Color("#ffd097")
		player_lantern.omni_range = 2.6
		player_lantern.omni_attenuation = 1.8
		player_lantern.light_cull_mask &= ~PLAYER_ART_LAYER
		add_child(player_lantern)
		local_lights.append(player_lantern)
	add_child(landscape)
	add_child(attack_effects)
	_dodge_projection.setup(self, surface_at)
	_prepare_popup_pool()
	battle_accents = ACCENTS.new()
	add_child(battle_accents)
	for i in 6:
		_idle_bolts.append(_make_bolt())
	# Match the simulation reserve during outdoor loading. Do not instantiate
	# textures, hit flashes or particle emitters until a card is actually used.
	var outdoor: bool = field.combat_pool.created >= ENEMY_CARD_RESERVE
	for i in (ENEMY_CARD_RESERVE if outdoor else ENEMY_CARD_WARM):
		_enemy_cards.append(_make_enemy_card())
	if outdoor:
		for i in LOOT_CARD_POOL_LIMIT:
			_loot_card_pool.append(_make_loot_card())
	rebuild()
	var overlay := MeshInstance3D.new()
	overlay.name = "GroundEffects"
	var quad := QuadMesh.new()
	quad.size = field.MAP.size * UNITS_PER_PIXEL
	var material := StandardMaterial3D.new()
	material.albedo_texture = canvas_texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.render_priority = 1
	material.disable_fog = true
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	quad.material = material
	overlay.mesh = quad
	overlay.rotation_degrees.x = -90.0
	overlay.position = surface_at(field.MAP.get_center()) + Vector3.UP * 0.035
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(overlay)
	ground_effect_overlay = overlay
	setup_puddles(puddle_ground_height, rain_layout_seed)
	_prepare_combat_materials()
	field.player.footstep.connect(_on_ground_step)
	update_view(0.0)

func dry_surface_at(xz: Vector2) -> StringName:
	var pixel := xz / UNITS_PER_PIXEL
	if granary:
		return &"dirt" if granary.bounds.has_point(pixel) else &""
	if field.has_method("authored_surface_at"):
		return field.authored_surface_at(pixel)
	var tiles: Array = field.tiles
	var bounds: Rect2 = field.MAP
	if field.is_infinite_field():
		var chunk: Dictionary = field.infinite_layout.active_chunks.get(field.infinite_layout.coordinate(pixel), {})
		if chunk.is_empty():
			return &""
		tiles = chunk.tiles
		bounds = chunk.bounds
	return LANDSCAPE.LevelLayout.tile_at(pixel, tiles, bounds).get("surface", &"")

func puddle_ground_height(xz: Vector2) -> float:
	if not field.player.movement_bounds.has_point(xz / UNITS_PER_PIXEL):
		return NAN
	var surface := dry_surface_at(xz)
	if surface not in [&"dirt", &"stone", &"grass"]:
		return NAN
	for area in rain_obstacles:
		if area.has_point(xz):
			return NAN
	return surface_at(xz / UNITS_PER_PIXEL).y

func _on_ground_step() -> void:
	if field.ended or field.world_controls_blocked():
		return
	var feet := surface_at(field.player.position)
	play_ground_step(field.player, feet, dry_surface_at(Vector2(feet.x, feet.z)))

## Place the display over the flat landscape, but keep it in the normal world depth test.
## Screen UV maps projected world links without putting them above actors or effects.
## Floating interaction UI does not use this depth-tested surface.
func install_event_ground(capture: Texture2D) -> void:
	event_ground_overlay = MeshInstance3D.new()
	event_ground_overlay.name = "WorldEventGroundHints"
	var plane := PlaneMesh.new()
	plane.size = Vector2(44.0, 44.0)
	event_ground_overlay.mesh = plane
	var overlay := ShaderMaterial.new()
	overlay.shader = EVENT_GROUND_SHADER
	overlay.set_shader_parameter("ground_ink", capture)
	overlay.render_priority = -100
	event_ground_overlay.material_override = overlay
	event_ground_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	event_ground_overlay.position = surface_at(field.player.position) + Vector3.UP * 0.014
	add_child(event_ground_overlay)

func set_event_ground_visible(active: bool) -> void:
	var changed := active != event_ground_active
	event_ground_active = active
	event_ground_overlay.visible = active and not _draped
	if changed and _draped:
		_sync_ground_ink(surface_at(field.player.position))
	if is_instance_valid(event_ring_geometry):
		event_ring_geometry.visible = active and not _previous_event_rings.is_empty()

## Real XZ geometry. No view transform or screen-space approximation is used for the radius.
## The feather and stroke are both on the inner side of the exact gameplay radius.
func set_event_ground_rings(rings: Array[Dictionary]) -> void:
	var elevated: bool = field != null and field.has_elevated_surface()
	if rings == _previous_event_rings and _ring_elevated == elevated:
		return
	_ring_elevated = elevated
	_ring_heights.clear()
	_previous_event_rings.assign(rings)
	if rings.is_empty():
		if is_instance_valid(event_ring_geometry):
			event_ring_geometry.hide()
		return
	if not is_instance_valid(event_ring_geometry):
		event_ring_geometry = MeshInstance3D.new()
		event_ring_geometry.name = "WorldEventRangeXZ"
		event_ring_geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		event_ring_mesh = ImmediateMesh.new()
		event_ring_geometry.mesh = event_ring_mesh
		event_ring_material = StandardMaterial3D.new()
		event_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		event_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		event_ring_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		event_ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		event_ring_material.vertex_color_use_as_albedo = true
		event_ring_material.vertex_color_is_srgb = true
		event_ring_material.disable_fog = true
		event_ring_material.render_priority = -101
		add_child(event_ring_geometry)
	event_ring_geometry.visible = event_ground_active
	# Mesh vertices are local to the nearest ring. Preserve precision on far streamed chunks.
	var origin := world_at(rings[0].center)
	event_ring_geometry.position = origin
	event_ring_mesh.clear_surfaces()
	event_ring_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, event_ring_material)
	for ring_data: Dictionary in rings:
		if ring_data.has("lines"):
			_event_boundary(ring_data.lines, origin, ring_data.width, ring_data.color)
			continue
		var center := world_at(ring_data.center) - origin + Vector3.UP * EVENT_RING_HEIGHT
		var outside: float = float(ring_data.radius) * UNITS_PER_PIXEL
		var shade: Color = ring_data.color
		var fill := Color(shade.darkened(0.35), float(ring_data.fill_alpha))
		var edge := Color(Color("#281e1a"), shade.a * 0.75)
		var width := minf(0.055, outside * 0.12)
		var feather := minf(0.010, width * 0.18)
		var inner := outside - width
		for segment in EVENT_RING_SEGMENTS:
			var a := Vector2.from_angle(TAU * float(segment) / EVENT_RING_SEGMENTS)
			var b := Vector2.from_angle(TAU * float(segment + 1) / EVENT_RING_SEGMENTS)
			var left := Vector3(a.x, 0.0, a.y)
			var right := Vector3(b.x, 0.0, b.y)
			if fill.a > 0.0:
				# Subdivide the fan on slopes so the centre cannot cut through a hill.
				var steps := maxi(1,ceili(inner / .24)) if elevated else 1
				var step := inner / steps
				_ring_vertex(center, fill)
				_ring_vertex(center + left * step, fill)
				_ring_vertex(center + right * step, fill)
				for j in range(1,steps):
					_ring_band(center,left,right,step*j,step*(j+1),fill,fill)
			_ring_band(center, left, right, inner, inner + feather, fill, edge)
			_ring_band(center, left, right, inner + feather, inner + feather * 2.0, edge, shade)
			_ring_band(center, left, right, inner + feather * 2.0, outside - feather * 2.0, shade, shade)
			_ring_band(center, left, right, outside - feather * 2.0, outside - feather, shade, edge)
			_ring_band(center, left, right, outside - feather, outside, edge, Color(edge, 0.0))
	event_ring_mesh.surface_end()
	_ring_heights.clear()

# Reuse the native ground mesh, depth testing and draw order of objective rings.
func _event_boundary(lines: PackedVector2Array, origin: Vector3, width: float, tint: Color) -> void:
	var fade := Color(tint, 0.0)
	var lift := Vector3.UP * EVENT_RING_HEIGHT - origin
	for i in range(0, lines.size(), 2):
		var a := world_at(lines[i]) + lift
		var b := world_at(lines[i + 1]) + lift
		var side := (b - a).normalized().cross(Vector3.UP) * width * UNITS_PER_PIXEL * 0.5
		for offset: Vector3 in [side, -side]:
			_ring_vertex(a, tint)
			_ring_vertex(b, tint)
			_ring_vertex(a + offset, fade)
			_ring_vertex(a + offset, fade)
			_ring_vertex(b, tint)
			_ring_vertex(b + offset, fade)

func _ring_vertex(at: Vector3, color: Color) -> void:
	if _ring_elevated:
		var absolute := event_ring_geometry.position + at
		var point := Vector2(absolute.x,absolute.z) / UNITS_PER_PIXEL
		if not _ring_heights.has(point):
			_ring_heights[point] = field.surface_height_px(point)*UNITS_PER_PIXEL
		at.y += _ring_heights[point]
	event_ring_mesh.surface_set_color(color)
	event_ring_mesh.surface_add_vertex(at)

func _ring_band(center: Vector3, left: Vector3, right: Vector3, r0: float, r1: float, c0: Color, c1: Color) -> void:
	_ring_vertex(center + left * r0, c0)
	_ring_vertex(center + left * r1, c1)
	_ring_vertex(center + right * r1, c1)
	_ring_vertex(center + left * r0, c0)
	_ring_vertex(center + right * r1, c1)
	_ring_vertex(center + right * r0, c0)

func update_boundary(bounds: Rect2) -> void:
	if boundary and boundary_bounds == bounds:
		return
	if not boundary:
		boundary = MeshInstance3D.new()
		boundary.name = "BattleBoundary"
		boundary.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = COURT_BOUNDARY
		boundary.material_override = material
		add_child(boundary)
	boundary_bounds = bounds
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offsets := PackedFloat32Array([-3.5, -0.8, 0.8, 7.5])
	var opacity := PackedFloat32Array([0.0, 1.0, 1.0, 0.0])
	var perimeter := (bounds.size.x + bounds.size.y) * 2.0
	boundary.material_override.set_shader_parameter("perimeter", perimeter * UNITS_PER_PIXEL)
	for band in offsets.size() - 1:
		var inner := boundary_corners(bounds.grow(offsets[band]))
		var outer := boundary_corners(bounds.grow(offsets[band + 1]))
		var distance := 0.0
		for side in 4:
			var next := (side + 1) % 4
			var side_length := bounds.size.x if side % 2 == 0 else bounds.size.y
			var vertices := [inner[side], outer[side], outer[next], inner[side], outer[next], inner[next]]
			for i in vertices.size():
				var alpha := opacity[band] if i == 0 or i == 3 or i == 5 else opacity[band + 1]
				var at_end := i == 2 or i == 4 or i == 5
				surface.set_color(Color(1.0, 1.0, 1.0, alpha))
				var side_offset := offsets[band if i == 0 or i == 3 or i == 5 else band + 1]
				surface.set_uv(Vector2((distance + (side_length if at_end else 0.0)) / perimeter,
						side_offset * UNITS_PER_PIXEL))
				surface.add_vertex(surface_at(vertices[i]) + Vector3.UP * 0.024)
			distance += side_length
	boundary.mesh = surface.commit()

func boundary_corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y)])

func clear_skill_fx() -> void:
	if not is_instance_valid(attack_effects):
		return
	for effect in attack_effects.get_children():
		effect.queue_free()
	if battle_accents:
		battle_accents.clear()
	raised_hits.clear()
	for entry in tracked_projectiles:
		_hide_particle_fx(entry, _idle_bolts)
	for entry in _bolt_tails:
		_hide_particle_fx(entry, _idle_bolts)
	for entry in _short_bursts:
		_hide_particle_fx(entry, _idle_bursts)
	tracked_projectiles.clear()
	_bolt_tails.clear()
	_short_bursts.clear()
	if is_instance_valid(_popup_pool):
		_popup_pool.clear()
	_hit_burst_frame = -1
	_hit_bursts = 0

func rebuild() -> void:
	var next_seed: int = field.infinite_layout.seed_value if field.is_infinite_field() else field.terrain_seed
	if puddles and (not field.is_infinite_field() or next_seed != rain_layout_seed):
		puddles.invalidate_layout(next_seed)
	rain_layout_seed = next_seed
	rain_obstacles.clear()
	for block in field.blocks:
		var bounds := MODEL_FOOT.bounds(block)
		rain_obstacles.append(Rect2(bounds.position * UNITS_PER_PIXEL, bounds.size * UNITS_PER_PIXEL))
	if not field.is_infinite_field():
		clear_skill_fx()
	if field.level_id == &"greyford_01_boss" and field.stage_is_boss:
		# The granary supplies its own ground, voxel scenery and movement edge.
		return
	if field.has_method("build_authored_scenery"):
		field.build_authored_scenery(self, UNITS_PER_PIXEL)
		if boundary:
			boundary.hide()
	elif field.is_infinite_field():
		landscape.sync_chunks(field.infinite_layout.active_chunks)
		if boundary:
			boundary.hide()
	else:
		landscape.rebuild(field.tiles, field.props, field.MAP, field.terrain_seed, field.player.movement_bounds)
		update_boundary(field.player.movement_bounds)

func screen_at(point: Vector2, height := 0.0) -> Vector2:
	var target := surface_at(point) + Vector3.UP * height
	var projected := camera.unproject_position(target)
	if camera.is_position_behind(target):
		return get_viewport().get_visible_rect().size - projected
	return projected

func cycle_view_angle() -> void:
	view_angle = ((int(view_angle) + 1) % ViewAngle.size()) as ViewAngle

# D3D12 first-use costs are visible at the first hit, fading tree, death and
# route marker. Submit surfaces once, on no camera or shadow layer. No FX,
# damage, RNG, gameplay clock or hidden per-frame viewport is needed.
func _prepare_combat_materials() -> void:
	if _warmed_combat or DisplayServer.get_name() == "headless":
		return
	var staging := Node3D.new()
	staging.name = "CombatMaterialWarmup"
	add_child(staging)
	var quad := QuadMesh.new()
	for shader in [HD_HIT, HD_ATLAS.INK, VOXEL_PROP.FADE, SNOW_INK,
			preload("res://shaders/hd2d/route_landmark.gdshader"),
			preload("res://shaders/distillery_crystal.gdshader")]:
		var surface := MeshInstance3D.new()
		var ink := ShaderMaterial.new()
		ink.shader = shader
		surface.layers = 0
		surface.mesh = quad
		surface.material_override = ink
		staging.add_child(surface)
	# Sprite3D also owns native materials (fading enemies, stones, dash).
	for cut in [SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS, SpriteBase3D.ALPHA_CUT_DISCARD,
			SpriteBase3D.ALPHA_CUT_DISABLED]:
		var card := Sprite3D.new()
		card.layers = 0
		card.texture = GLOW
		card.shaded = cut == SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
		card.alpha_cut = cut
		card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		staging.add_child(card)
	var loot := MeshInstance3D.new()
	loot.layers = 0
	loot.mesh = quad
	loot.material_override = _loot_material(GLOW, Color.WHITE)
	loot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	staging.add_child(loot)
	# Constructing CPUParticles3D consumes a global RNG draw even when stopped.
	# Warm its exact material on the shared quad without changing the run seed.
	var sparks := MeshInstance3D.new()
	sparks.layers = 0
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.mesh = _particle_quad()
	staging.add_child(sparks)
	var number := Label3D.new()
	number.layers = 0
	number.font = FLOAT_TEXT.PIXEL_FONT.face()
	number.text = "8"
	number.outline_size = 0
	number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	number.no_depth_test = true
	number.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	staging.add_child(number)
	RenderingServer.frame_post_draw.connect(staging.queue_free, CONNECT_ONE_SHOT)
	_warmed_combat = true


# 资源已加载并不意味着驱动已编译出首个绘制管线。入场时在不透光的
# 泥地下提交一次受击、战斗图集和积水材质，避免首次降雨刚好撞上封垄。
func _prepare_granary_materials() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(0.08, 0.08)
	var shaders: Array[Shader] = [HD_HIT, PUDDLES.SHADER, HD_ATLAS.INK]
	for shader in shaders:
		var surface := MeshInstance3D.new()
		var ink := ShaderMaterial.new()
		ink.shader = shader
		surface.mesh = quad
		surface.material_override = ink
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surface.position = Vector3.DOWN
		granary.add_child(surface)
		RenderingServer.frame_post_draw.connect(surface.queue_free, CONNECT_ONE_SHOT)


func _sync_granary() -> void:
	# Wilds enters and leaves a remote room in place, including on resume.
	# There is no stage rebuild and the boss can already be gone at payout.
	var room := GRANARY.bounds_for(field)
	if granary:
		if granary.bounds == room:
			return
		for lamp in granary.lamps:
			local_lights.erase(lamp)
		granary.hide()
		granary.queue_free()
		granary = null
	elif not room.has_area():
		return
	if room.has_area():
		granary = GRANARY.new()
		granary.configure(room, UNITS_PER_PIXEL, field)
		add_child(granary)
		_prepare_granary_materials()
		local_lights.append_array(granary.lamps)
		_budget_time = 0.0
	if field.follows_player_combat_canvas():
		# Opposite ends of the chamber can be further apart than the
		# ordinary player-centred warning capture. Include both, plus bleed.
		var span: Vector2 = field.MAP.size
		if granary:
			span = span.max(room.size + Vector2(96, 96)).ceil()
		(ground_effect_overlay.mesh as QuadMesh).size = span * UNITS_PER_PIXEL

func update_view(delta: float) -> void:
	var previous_yard := granary
	_sync_granary()
	var in_intro: bool = granary != null and field.manor_intro != null
	var intro_time := float(field.manor_intro.time) if in_intro else GRANARY_CAMERA.END
	update_world_zoom(delta, not in_intro and field.stage_active and not field.ended and not field.boss_death
			and not is_instance_valid(field.boss_victory) and not field.world_controls_blocked()
			and not preview_environment_paused)
	var player_at := surface_at(field.player.position)
	if granary:
		granary.play_intro(intro_time)
		granary.play_duel(field.boss.manor if is_instance_valid(field.boss) else null, field.player.position)
		var local_feet := player_at - granary.position
		granary.material_override.set_shader_parameter("feet", Vector2(local_feet.x, local_feet.z))
	if player_lantern:
		player_lantern.position = player_at + Vector3(0.24, 0.69, 0.22)
	if field.follows_player_combat_canvas() and ground_effect_overlay:
		ground_effect_overlay.position = (granary.position if granary else player_at) + Vector3.UP * 0.035
	if event_ground_overlay:
		event_ground_overlay.position = player_at + Vector3.UP * 0.014
	if ground_effect_overlay and (not _ground_patches.is_empty() or _draped):
		_sync_ground_ink(player_at)
	var player_focus := player_at + Vector3.UP * 0.39
	var boss_focus := player_focus
	var goal := player_focus
	var distance_scale := 1.0
	if is_instance_valid(field.boss_victory):
		goal = player_focus.lerp(surface_at(field.boss_victory.origin) + Vector3.UP * 0.67, 0.71)
		distance_scale = 1.13
	elif granary and is_instance_valid(field.boss) and field.boss.manor and field.boss.manor.duel \
			and field.boss.manor.duel.phase != "stun" and is_instance_valid(field.boss.body) and not field.ended:
		# A missed charge puts the boss on the near edge of the court. Pan
		# towards both feet only when their separation would lose a subject.
		# The front-edge allowance is larger because of perspective. Keep
		# the road's normal pitch, wheel travel and easing through the swap.
		var gap: Vector3 = surface_at(field.boss.body.position) - player_at
		var across := smoothstep(2.8, 5.0, absf(gap.x))
		var along := smoothstep(0.9, 3.05, absf(gap.z))
		goal.x += gap.x * 0.5 * across
		goal.z += gap.z * (0.62 if gap.z > 0 else 0.38) * along
	elif not granary and is_instance_valid(field.boss) and is_instance_valid(field.boss.body) and not field.ended:
		var boss_at := surface_at(field.boss.body.position)
		var spacing := player_at.distance_to(boss_at)
		if field.boss.preparation > 0.0 or spacing < 3.2:
			boss_focus = boss_at + Vector3.UP * 0.48
			goal = (player_at + boss_at) * 0.5 + Vector3.UP * 0.43
			distance_scale += clampf((spacing - 1.8) * 0.13, 0.0, 0.42)
	# A Wilds gate teleports across distant chunks. Never ease through the
	# empty gap or let the entry shot bleed into the player's saved zoom.
	var snap := delta <= 0.0 or previous_yard != granary or in_intro or _had_intro
	_had_intro = in_intro
	var weight := 1.0 if snap else 1.0 - exp(-7.0 * delta)
	var angle_blend := float(view_angle) / float(ViewAngle.OVERHEAD)
	# When the encounter deliberately frames both characters, honor the wheel
	# but limit how close it can override that two-character composition.
	var boss_two_shot := not boss_focus.is_equal_approx(player_focus)
	var zoom_strength := 0.55 if boss_two_shot and world_zoom.amount > 0.0 else 1.0
	# The granary used to fix the pitch and pull towards the room centre.
	# In combat it now uses the same player anchor, scale and dolly as C01.
	battle_focus = battle_focus.lerp(goal, weight)
	camera_offset = camera_offset.lerp(STREET_OFFSET.lerp(OVERVIEW_OFFSET, angle_blend) * distance_scale, weight)
	var offset := pose_with_world_zoom(camera_offset, zoom_strength)
	var fov := lerpf(47.0, 43.0, angle_blend)
	if in_intro:
		GRANARY_CAMERA.frame(camera, intro_time, granary.position, -0.5 * granary.bounds.size.y * UNITS_PER_PIXEL,
				battle_focus, offset, fov)
	else:
		camera.position = battle_focus + offset
		camera.fov = lerpf(camera.fov, fov, weight)
		camera.look_at(battle_focus)
	var player_depth := -camera.to_local(player_focus).z
	var boss_depth := -camera.to_local(boss_focus).z
	var shake: Vector2 = field.level_camera_shake()
	var units_per_screen_pixel := 2.0 * player_depth * tan(deg_to_rad(camera.fov) * 0.5) \
		/ maxf(1.0, get_viewport().get_visible_rect().size.y)
	camera.h_offset = -shake.x * units_per_screen_pixel
	camera.v_offset = shake.y * units_per_screen_pixel
	if field.is_infinite_field():
		landscape.update_camera_ground(camera, field.infinite_layout)
	if granary:
		# Both sides of the room, including distant windups, must remain sharp.
		focus_play_area(minf(player_depth, boss_depth), maxf(player_depth, boss_depth), 8.0, 8.0)
	else:
		focus_play_area(minf(player_depth, boss_depth), maxf(player_depth, boss_depth))
	var advancing: bool = not field.ended and not field.world_controls_blocked()
	if advancing and not preview_environment_paused:
		# The campaign restores weather.current after attaching the view,
		# without going through next_weather(). Resume the existing storm.
		if granary and field.stage_is_boss:
			weather.rain.emitting = weather.current in [WEATHER.Kind.RAIN, WEATHER.Kind.STORM]
			weather.snow.emitting = weather.current == WEATHER.Kind.SNOW
		weather.advance(delta, player_at)
		update_time_of_day(delta)
	if granary:
		granary.material_override.set_shader_parameter("snow_cover", weather.snow_cover)
		granary.projection.update_battle(camera.get_camera_transform().origin, player_at, 0.64 * GRANARY.ACTOR_SCALE, delta)
	update_puddles(player_at, delta if advancing and not preview_environment_paused else 0.0)
	for grass in landscape.grass_fields:
		puddles.apply_to_grass(grass)
	landscape.set_snow_cover(weather.snow_cover)
	landscape.update_grass_actor(player_at, delta if advancing else 0.0, 1.0 + weather.cloud_cover)
	landscape.projected_scenery.update_battle(camera.get_camera_transform().origin, player_at, 0.64, delta)
	# The wider combat area and moving enemies need a higher floor for night lighting.
	atmosphere.ambient_light_energy = maxf(0.34, atmosphere.ambient_light_energy)
	sun.light_energy = maxf(0.19, sun.light_energy)
	battle_accents.begin_view(camera.global_basis, delta if advancing else 0.0)
	update_actor_cards()
	_sync_quick_kettle()
	if is_instance_valid(_region_site) or quick_kettle:
		# Cast from the camera's rendered transform, including view shake.
		# The shared occlusion path tests depth and actual occupied voxels;
		# merely standing near an event is not a fade trigger.
		_region_site_projection.update_battle(camera.get_camera_transform().origin, player_at, 0.64, delta)
	if is_instance_valid(field.boss) and not field.boss.dying:
		for shot: Dictionary in field.boss.shots:
			var fade := 1.0 if shot.fade < 0.0 else clampf(float(shot.fade) / 0.15, 0.0, 1.0)
			battle_accents.missile(surface_at(shot.point),shot.direction,fade)
	battle_accents.end_view()
	attack_effects.process_mode = Node.PROCESS_MODE_INHERIT if advancing else Node.PROCESS_MODE_DISABLED
	_update_tracked_fx(delta if advancing else 0.0)

func update_actor_cards() -> void:
	var live := _live_cards
	live.clear()
	var player_card := update_card(field.player.art, field.player.position, live)
	if player_card and not _dodge_projection.cards.is_empty():
		_dodge_projection.sync(field.player.dodge_trail, player_card)
	if player_lantern and player_card:
		player_card.layers = PLAYER_ART_LAYER
	if player_card and granary:
		if not _granary_silhouette:
			_granary_silhouette = ShaderMaterial.new()
			_granary_silhouette.shader = preload("res://shaders/hd2d/granary_silhouette.gdshader")
			_granary_silhouette.render_priority = 2
		_granary_silhouette.set_shader_parameter("portrait", player_card.texture)
		player_card.material_overlay = _granary_silhouette
	elif _granary_silhouette:
		if player_card and player_card.material_overlay == _granary_silhouette:
			player_card.material_overlay = null
		_granary_silhouette = null
	for entry in field.enemies:
		if not is_instance_valid(entry.body) or entry.body.is_queued_for_deletion():
			continue
		# Single-boss practice assigns boss rules to a normal training dummy.
		var source: Sprite2D = field.boss.art if entry.boss and is_instance_valid(field.boss) else entry.body.art
		if entry.boss and field.manor_intro and not source.visible:
			continue
		update_enemy_card(source, entry.body.position, live, entry.has("spawn_grace_left"))
		if not field.manor_intro and (entry.boss or entry.get("elite", false) \
				or entry.get("expedition_elite", false) or entry.get("event_role", "") == "elite") \
				and float(entry.get("hp",0.0)) > 0.0 and is_instance_valid(source) and source.visible:
			battle_accents.opponent(self,entry.body.position,entry.boss,source.modulate.a)
	for body: Node2D in field.defeated_art:
		if not body.is_queued_for_deletion():
			update_enemy_card(field.defeated_art[body], body.position, live)
	_update_stone_cards()
	var gather=field.get("quality_gathering")
	if gather and gather.witness and gather.witness.sprite.visible:
		var actor:Sprite2D=gather.witness.sprite
		update_card(actor,actor.position,live)
	var region_prop_active := _sync_region_event_site()
	if not region_prop_active and field.world_events and field.world_events.defending_site():
		landscape.show_objective(surface_at(field.world_events.center))
	else:
		landscape.clear_objective()
	_update_loot_cards(live)
	for source in get_tree().get_nodes_in_group(&"family_trait_visual"):
		if source.is_queued_for_deletion() or not field.is_ancestor_of(source):
			continue
		var floor_fx: bool = source.floor_ratio > 0.0
		var card := update_card(source, source.global_position, live, true, 0.04, floor_fx)
		if card.alpha_cut != SpriteBase3D.ALPHA_CUT_DISABLED:
			card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		var priority := -1 if floor_fx else 1
		if card.render_priority != priority:
			card.render_priority = priority
		HD_ATLAS.dress(card)
	for i in range(raised_hits.size() - 1, -1, -1):
		var hit: Node2D = raised_hits[i]
		if not is_instance_valid(hit) or hit.is_queued_for_deletion():
			raised_hits.remove_at(i)
			continue
		update_effect_cards(hit, live, 0.19)
	# PixelFX remains the magical light inside the actual hinged entrance.
	for entrance in field.active_thresholds:
		var effect := entrance.get_parent() as Node2D
		entrance.project(self, surface_at(effect.position))
		entrance.projection.update_battle(camera.get_camera_transform().origin,
				surface_at(field.player.position), .64, get_process_delta_time())
		if entrance.door.fraction > .05:
			update_effect_cards(effect, live, .03, true)
	if is_instance_valid(field.portal):
		if not portal_beam:
			portal_beam = make_portal_beam()
		var strike := pow(1.0 - clampf(field.boss_gate_reveal_age / 1.02, 0.0, 1.0), 2.0)
		portal_beam.position = surface_at(field.portal.position) + Vector3.UP * lerpf(1.9, 3.0, strike)
		portal_beam.scale = Vector3(lerpf(2.5, 7.8, strike), lerpf(20.0, 38.0, strike), 1.0)
		portal_beam.modulate = Color(0.61, 0.95, 1.0, lerpf(0.31, 0.88, strike))
	if portal_beam:
		portal_beam.visible = is_instance_valid(field.portal)
	if actor_cards.size() == live.size():
		return
	_retired_cards.clear()
	for id in actor_cards:
		if not live.has(id):
			_retired_cards.append(id)
	for id in _retired_cards:
		var card := actor_cards[id]
		actor_cards.erase(id)
		if card is EnemyCard and _enemy_cards.size() < ENEMY_CARD_RESERVE:
			card.hide()
			card.material_override = null
			_enemy_cards.append(card)
		elif card is LootCard:
			_recycle_loot_card(card)
		else:
			card.queue_free()


## The field runtime owns placement, residency and the entire result display interval.
## Keep the child transform local so the existing voxel occluder can test the group.
func _sync_quick_kettle() -> void:
	var runtime = field.field_events
	var point: Vector2 = Vector2.INF
	if runtime and not field.ended:
		point = runtime.points.get(runtime.QUICK_POINT, Vector2.INF)
	if not point.is_finite():
		if quick_kettle:
			var scope := quick_kettle.get_parent_node_3d()
			_region_site_projection.remove_scope(scope)
			scope.hide()
			scope.queue_free()
			quick_kettle = null
		return
	if not quick_kettle:
		var group := Node3D.new()
		group.name = "QuickAlchemyOccluder"
		add_child(group)
		quick_kettle = VOXEL_PROP.create("quick_alchemy/moon")
		quick_kettle.name = "QuickAlchemyKettle"
		quick_kettle.scale = Vector3.ONE * 0.76
		group.add_child(quick_kettle)
		_region_site_projection.register_mesh_group(group, VOXEL_PROP.FADE)
		# The result timer also expires during a pause, when update_view is asleep.
		if not runtime.quick_ink.visibility_changed.is_connected(_sync_quick_kettle):
			runtime.quick_ink.visibility_changed.connect(_sync_quick_kettle)
	quick_kettle.get_parent_node_3d().position = surface_at(point) - Vector3.UP * 0.018


## One actual terrain-height mesh shared by the offer and encounter (including defense).
func _sync_region_event_site() -> bool:
	if not field.world_events or not field.world_events.region_prop_visible() \
			or (field.world_events.has_method("quiet_offer") and field.world_events.quiet_offer()):
		if is_instance_valid(_region_site): _region_site.hide()
		return false
	var key := StringName(field.level_id)
	if _region_site_id != key:
		_region_site_id = key
		if is_instance_valid(_region_site):
			_region_site_projection.remove_scope(_region_site)
			_region_site.queue_free()
		_region_site = null
		var id := "campaign_v5/%s/event" % key
		if ResourceLoader.exists("res://art/hd2d/models/" + id + ".res"):
			_region_site = Node3D.new()
			_region_site.name = "RegionalEventOccluder"
			add_child(_region_site)
			var mesh := VOXEL_PROP.create(id)
			mesh.name = "RegionalEventSite"
			_region_site.add_child(mesh)
			_region_site_projection.register_mesh_group(_region_site, VOXEL_PROP.FADE)
	if not is_instance_valid(_region_site): return false
	_region_site.position = surface_at(field.world_events.center)
	_region_site.show()
	return true

func _update_loot_cards(live: Dictionary[int, bool]) -> void:
	if field.pickups.is_empty() and field.material_drops.is_empty():
		return
	# Test the actual current camera, not gameplay distance. An aura, a
	# fountain arc, or XP motes crossing the frame edge still need a card.
	var planes: Array[Plane] = []
	if is_instance_valid(camera) and camera.is_inside_tree():
		planes = camera.get_frustum()
	# The inscribed sphere is wholly inside the padded frustum. For large
	# piles near the player, test one squared distance instead of six planes.
	# Recompute every draw so camera cuts and flying drops stay exact.
	var center := Vector3.ZERO
	var inner_sq := 0.0
	if not planes.is_empty() and field.pickups.size() + field.material_drops.size() >= 32:
		center = surface_at(field.player.position) + Vector3.UP * 0.12
		var radius := INF
		for plane in planes:
			radius = minf(radius, LOOT_FRUSTUM_MARGIN - plane.distance_to(center))
		radius = maxf(0.0, radius - 0.01)
		inner_sq = radius * radius
	var xp_clock: float = field.run_time * 7.0
	var revision: int = field.surface_revision if field.has_elevated_surface() else -1
	var pickups: Array = field.pickups
	for i in pickups.size():
		var pickup: Dictionary = pickups[i]
		var source: Sprite2D = pickup.sprite
		if not is_instance_valid(source) or source.is_queued_for_deletion():
			continue
		var height := (5.0 + 2.5 * sin(xp_clock + i) + float(pickup.get("height", 0.0))) * UNITS_PER_PIXEL
		_update_loot_card(source, height + 0.07, live, planes, revision, center, inner_sq, pickup.motes)
	var clock: float = field.material_drop_float * 5.0
	for drop: Dictionary in field.material_drops:
		var source: Sprite2D = drop.sprite
		if not is_instance_valid(source) or source.is_queued_for_deletion():
			continue
		var height := 0.11 + 0.03 * sin(clock + source.position.x) + float(drop.get("height", 0.0)) * UNITS_PER_PIXEL
		_update_loot_card(source, height, live, planes, revision, center, inner_sq)


func _update_loot_card(source: Sprite2D, height: float, live: Dictionary[int, bool],
		planes: Array[Plane], revision: int, center: Vector3, inner_sq: float, motes_2d: CPUParticles2D = null) -> void:
	if source.visibility_layer != SOURCE_HIDDEN_LAYER:
		source.visibility_layer = SOURCE_HIDDEN_LAYER
	if is_instance_valid(motes_2d):
		# Only the HD proxy emits here; the 2D fallback has its own renderer.
		if motes_2d.visibility_layer != SOURCE_HIDDEN_LAYER:
			motes_2d.visibility_layer = SOURCE_HIDDEN_LAYER
		if motes_2d.emitting:
			motes_2d.emitting = false
	if not source.visible or not source.texture:
		return
	var id := source.get_instance_id()
	var card := actor_cards.get(id) as LootCard
	var at := source.position
	# Bob and flight are dynamic. Keep the stationary base until terrain
	# changes, including when entering or leaving an elevated area.
	var base: Vector3
	var cached := card != null and card.revision == revision and card.sampled_at == at
	if cached:
		base = card.base
	else:
		base = world_at(at)
		if revision >= 0:
			base.y = field.surface_height_px(at) * UNITS_PER_PIXEL
	var pos := base + Vector3.UP * height
	if inner_sq <= 0.0 or center.distance_squared_to(pos) >= inner_sq:
		for plane in planes:
			if plane.distance_to(pos) > LOOT_FRUSTUM_MARGIN:
				return
	live[id] = true
	if not is_instance_valid(card):
		card = _acquire_loot_card(source, pos, motes_2d)
		actor_cards[id] = card
	else:
		# Appearance is immutable after a drop is mounted. Bob/flight/magnet
		# only move the same world position; static art is not reuploaded.
		card.position = pos
	if not cached:
		card.sampled_at = at
		card.revision = revision
		card.base = base


static func _loot_material(texture: Texture2D, tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mat.texture_repeat = false
	mat.albedo_texture = texture
	mat.albedo_color = tint
	return mat


# Drops keep independent transforms and transparent depth sorting. A whole
# pile with the same artwork needs only one immutable quad and material.
func _loot_mesh(source: Sprite2D) -> QuadMesh:
	var scale_px := source.global_scale.abs() * UNITS_PER_PIXEL
	var key := [source.texture, scale_px, source.offset.x, source.centered, source.modulate]
	var quad := _loot_meshes.get(key) as QuadMesh
	if quad == null:
		quad = QuadMesh.new()
		quad.size = source.texture.get_size() * scale_px
		quad.center_offset.x = source.offset.x * scale_px.x
		if not source.centered:
			quad.center_offset += Vector3(quad.size.x, quad.size.y, 0.0) * 0.5
		quad.material = _loot_material(source.texture, source.modulate)
		_loot_meshes[key] = quad
	return quad


func _make_loot_card() -> LootCard:
	var card := LootCard.new()
	card.hide()
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.rotation.x = ACTOR_CARD_TILT
	add_child(card)
	return card


func _acquire_loot_card(source: Sprite2D, pos: Vector3, motes_2d: CPUParticles2D) -> LootCard:
	var card: LootCard = _make_loot_card() if _loot_card_pool.is_empty() else _loot_card_pool.pop_back()
	card.position = pos
	card.mesh = _loot_mesh(source)
	card.show()
	var motes: CPUParticles3D = card.get_meta(&"loot_motes") if card.has_meta(&"loot_motes") else null
	if is_instance_valid(motes_2d):
		if not is_instance_valid(motes):
			motes = add_particles(card, motes_2d.color_ramp)
			card.set_meta(&"loot_motes", motes)
			motes.top_level = true
			motes.amount = 9
			motes.lifetime = 0.68
			motes.direction = Vector3.UP
			motes.spread = 27.0
			motes.gravity = Vector3.UP * 0.18
			motes.initial_velocity_min = 0.2
			motes.initial_velocity_max = 0.45
		motes.global_position = card.global_position + Vector3.UP * 0.1
		motes.show()
		motes.restart()
		motes.emitting = true
	return card


func _recycle_loot_card(card: LootCard) -> void:
	card.hide()
	var motes: CPUParticles3D = card.get_meta(&"loot_motes") if card.has_meta(&"loot_motes") else null
	if is_instance_valid(motes):
		motes.emitting = false
		motes.hide()
	if _loot_card_pool.size() < LOOT_CARD_POOL_LIMIT:
		_loot_card_pool.append(card)
	else:
		card.queue_free()


# Only live shots own a visible card. Interception, expiration and pauses all
# follow the 2D projectile simulation, with no second clock or flight tween.
func _update_stone_cards() -> void:
	var used := 0
	for shot: Dictionary in field.web_shots:
		if not shot.get("stone", false):
			continue
		if used == _stone_cards.size():
			var sprite := Sprite3D.new()
			var grid: Vector2i = FAUNA.GRIDS[&"stone"]
			sprite.texture = FAUNA.stone_texture()
			sprite.hframes = grid.x
			sprite.vframes = grid.y
			sprite.pixel_size = FAUNA.STONE_SCALE * UNITS_PER_PIXEL
			sprite.rotation.x = ACTOR_CARD_TILT
			sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			sprite.shaded = false
			sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(sprite)
			_stone_cards.append(sprite)
		var card := _stone_cards[used]
		used += 1
		var at: Vector2 = field.actors.to_local(shot.position)
		var height := float(shot.get("height", FAUNA.STONE_RELEASE_HEIGHT))
		card.position = surface_at(at)
		card.offset = Vector2(-FAUNA.STONE_OFFSET.x, FAUNA.STONE_OFFSET.y + height / FAUNA.STONE_SCALE)
		card.flip_h = shot.direction.x > 0.0
		card.frame = int(float(shot.get("age", 0.0)) * FAUNA.FPS) % FAUNA.frame_count(&"stone")
		card.show()
	for i in range(used, _stone_cards.size()):
		_stone_cards[i].hide()


func make_portal_beam() -> Sprite3D:
	var beam := Sprite3D.new()
	beam.name = "PortalBeam"
	beam.texture = GLOW
	beam.pixel_size = UNITS_PER_PIXEL
	beam.scale = Vector3(2.4, 17.5, 1.0)
	beam.modulate = Color(0.72, 0.95, 1.0, 0.35)
	beam.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	beam.shaded = false
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	return beam

func _make_enemy_card() -> EnemyCard:
	var card := EnemyCard.new()
	card.hide()
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	card.alpha_scissor_threshold = 0.35
	card.rotation.x = ACTOR_CARD_TILT
	card.shaded = true
	add_child(card)
	if lighting:
		card.layers = OUTDOOR_LIGHT.PORTRAITS
		card.foot = lighting.add_contact_shadow(card, 0.41)
	return card

func update_enemy_card(source: Sprite2D, at: Vector2, live: Dictionary[int, bool], arriving := false) -> void:
	if not is_instance_valid(source) or not source.texture:
		return
	var id := source.get_instance_id()
	live[id] = true
	var card := actor_cards.get(id) as EnemyCard
	if not card:
		card = _enemy_cards.pop_back() if not _enemy_cards.is_empty() else _make_enemy_card()
		actor_cards[id] = card
		card.show()
	if source.visibility_layer != SOURCE_HIDDEN_LAYER:
		source.visibility_layer = SOURCE_HIDDEN_LAYER
	var factor := GRANARY.ACTOR_SCALE if granary else 1.0
	var changed := _sync_sprite(card, source, at, factor)
	if card.foot:
		var enemy := source.get_parent() as FIELD_ENEMY
		var width := 0.41 if enemy else 0.86
		if enemy and not granary:
			width = float(FAUNA_CONTACT_WIDTH[enemy.species]) * absf(source.global_scale.y) / FAUNA.BASE_SCALE
		width *= factor
		if card.foot_width != width or changed:
			card.foot_width = width
			OUTDOOR_LIGHT.fit_contact_shadow(card, card.foot, width)
	# Transparent arrivals should not cast solid shadows. The granary keeps
	# one cutout variant even during recall to avoid compiling during combat.
	var tint := source.modulate
	var fading := tint.a < 0.999
	var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if arriving and fading else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if card.cast_shadow != shadow:
		card.cast_shadow = shadow
	var cut := SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS if not granary and fading else SpriteBase3D.ALPHA_CUT_DISCARD
	if card.alpha_cut != cut:
		card.alpha_cut = cut
	if tint.r <= 1.5 and not (granary and fading):
		var ink: ShaderMaterial
		if is_instance_valid(weather) and weather.snow_cover > .08 and not fading and not granary and not source.region_enabled:
			ink = _snow_inks.get(source.texture)
			if not ink:
				ink = ShaderMaterial.new()
				ink.shader = SNOW_INK
				ink.set_shader_parameter("sprite_texture", source.texture)
				ink.set_shader_parameter("cells", Vector2i(source.hframes, source.vframes))
				_snow_inks[source.texture] = ink
		if card.material_override != ink:
			card.material_override = ink
		return
	if not card.flash:
		card.flash = ShaderMaterial.new()
		card.flash.shader = HD_HIT
		card.flash_texture = null
		card.opacity = -1.0
		card.grain = false
	if card.flash_texture != source.texture:
		card.flash_texture = source.texture
		card.flash.set_shader_parameter("sprite_texture", source.texture)
	if card.opacity != tint.a:
		card.opacity = tint.a
		card.flash.set_shader_parameter("opacity", tint.a)
	var grain: bool = granary != null and fading and tint.r <= 1.5
	if card.grain != grain:
		card.grain = grain
		card.flash.set_shader_parameter("grain_fade", grain)
	if card.material_override != card.flash:
		card.material_override = card.flash

func update_effect_cards(effect: Node2D, live: Dictionary[int, bool], height: float, grounded_portal := false) -> void:
	for i in effect.cards.size():
		var card := update_card(effect.cards[i], effect.global_position, live, true, height)
		if not card:
			continue
		if grounded_portal:
			# The Portal atlas artwork ends near row 108 of its 116px frame.
			# Anchor that painted foot to the actual event center in 3D.
			card.centered = true
			card.offset = Vector2(0.0, 50.0)
		if card.alpha_cut != SpriteBase3D.ALPHA_CUT_DISABLED:
			card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		if card.render_priority != i:
			card.render_priority = i
		if not card.material_override and card.texture.resource_path.ends_with("Light.png"):
			var light := ShaderMaterial.new()
			light.shader = PORTAL_LIGHT
			light.set_shader_parameter("light_atlas", card.texture)
			light.render_priority = i
			card.material_override = light

func raise_attack(impact: Node2D, from: Vector2, at: Vector2, tint: Color) -> void:
	for source in impact.cards:
		source.visibility_layer = SOURCE_HIDDEN_LAYER
	raised_hits.append(impact)
	var fade := Gradient.new()
	fade.colors = PackedColorArray([tint, Color(tint, 0.0)])
	var trail := add_particles(attack_effects, fade)
	trail.position = surface_at(from) + Vector3.UP * 0.34
	trail.amount = 14
	trail.lifetime = 0.25
	trail.spread = 180.0
	trail.initial_velocity_min = 0.06
	trail.initial_velocity_max = 0.26
	trail.emitting = true
	var travel := trail.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	travel.tween_property(trail, "position", surface_at(at) + Vector3.UP * 0.24, 0.18)
	travel.tween_callback(trail.set_emitting.bind(false))
	travel.tween_interval(trail.lifetime)
	travel.tween_callback(trail.queue_free)

# 技能系统的视觉桥接。技能伤害仍在 2D 逻辑层结算；这里仅在 HD 战斗
# 视图中呈现同一次施法，避免效果被地面捕获画布压暗或遮挡。
func show_skill_fx(info: Dictionary) -> void:
	if info.get("event") in ["distill", "distill_hit"]:
		preload("res://scripts/fx/distillery_paint.gd").start_world(attack_effects, info)
		return
	if battle_accents:
		battle_accents.cast(self,info)
	var skill_id := String(info.get("skill_id", ""))
	if SIMPLE_FAMILY_FX.supports(skill_id):
		var effect := SIMPLE_FAMILY_FX.new()
		effect.start(attack_effects,info)
		return
	var event_name := String(info.get("event", "cast"))
	var from: Vector2 = info.get("from", Vector2.ZERO)
	var target: Vector2 = info.get("target", from)
	var tint: Color = info.get("color", Color.WHITE)
	var state: Dictionary = info.get("state", {})
	if skill_id == "magic_bolt":
		# Flight follows the basic projectile. Damage playback owns the hit.
		if event_name == "cast" and state.get("kind", "") == "projectile":
			_track_projectile(state, tint)
	elif event_name == "cast":
		_skill_travel(from, target, tint, 0.24, 14, 0.48)
	elif event_name == "impact":
		_skill_burst(target, tint, 12, 0.56)

func _make_bolt() -> Dictionary:
	var node := Node3D.new()
	node.name = "SkillProjectile"
	node.hide()
	add_child(node)
	var core := Sprite3D.new()
	core.texture = GLOW
	core.pixel_size = 18.0 * UNITS_PER_PIXEL / GLOW.get_width()
	core.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	core.shaded = false
	core.no_depth_test = true
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(core)
	var trail := add_particles(node, _skill_fade(Color.WHITE))
	trail.amount = 10
	trail.lifetime = 0.16
	trail.spread = 180.0
	trail.initial_velocity_min = 0.02
	trail.initial_velocity_max = 0.08
	trail.scale_amount_min = 0.36
	trail.scale_amount_max = 0.62
	return {"state": null, "generation": 0, "node": node, "core": core, "particles": trail, "left": 0.0}

func _track_projectile(state: Dictionary, tint: Color) -> void:
	var entry: Dictionary = _idle_bolts.pop_back() if not _idle_bolts.is_empty() else _make_bolt()
	entry.state = state
	entry.generation = state.get("_pool_generation", 0)
	entry.node.position = surface_at(state.pos) + Vector3.UP * 0.34
	entry.core.modulate = tint
	entry.core.show()
	_start_particle_fx(entry, tint)
	tracked_projectiles.append(entry)

func _start_particle_fx(entry: Dictionary, tint: Color) -> void:
	var particles: CPUParticles3D = entry.particles
	particles.color_ramp.set_color(0, Color(tint, 0.95))
	particles.color_ramp.set_color(1, Color(tint, 0.0))
	particles.speed_scale = 1.0
	entry.node.show()
	particles.restart()
	particles.emitting = true

func _hide_particle_fx(entry: Dictionary, pool: Array[Dictionary]) -> void:
	entry.state = null
	entry.particles.emitting = false
	entry.node.hide()
	pool.append(entry)

func _advance_particle_fx(active: Array[Dictionary], pool: Array[Dictionary], delta: float) -> void:
	for i in range(active.size() - 1, -1, -1):
		var entry := active[i]
		entry.particles.speed_scale = 1.0 if delta > 0.0 else 0.0
		entry.left -= delta
		if entry.left <= 0.0:
			_hide_particle_fx(entry, pool)
			active.remove_at(i)

func _update_tracked_fx(delta: float) -> void:
	_advance_particle_fx(_bolt_tails, _idle_bolts, delta)
	_advance_particle_fx(_short_bursts, _idle_bursts, delta)
	for i in range(tracked_projectiles.size() - 1, -1, -1):
		var entry := tracked_projectiles[i]
		var state: Dictionary = entry.state
		entry.particles.speed_scale = 1.0 if delta > 0.0 else 0.0
		if bool(state.get("finished", false)) or state.get("_pool_generation", 0) != entry.generation or not state.has("pos"):
			# Keep only the old trail, even if a recycled projectile has a new owner.
			entry.core.hide()
			entry.particles.emitting = false
			entry.state = null
			entry.left = 0.18
			_bolt_tails.append(entry)
			tracked_projectiles.remove_at(i)
			continue
		entry.node.position = surface_at(state.pos) + Vector3.UP * 0.34

func show_damage_feedback(at: Vector2, amount: float, basic_hit := 3.0, critical := false, key := "", now := 0.0, popup_height := 0.0) -> void:
	if amount <= 0.0:
		return
	# Hit feedback belongs to every target. Only secondary motes are budgeted.
	var frame := Engine.get_process_frames()
	if frame != _hit_burst_frame:
		_hit_burst_frame = frame
		_hit_bursts = 0
	var density := float(QUALITY.current().decorative_density)
	if _hit_bursts < maxi(2, roundi(8.0*density)):
		_hit_bursts += 1
		if battle_accents:
			battle_accents.burst(surface_at(at),roundi(6*density))
	var look := FLOAT_TEXT.damage_look(damage_numbers,amount,basic_hit,critical,key,now)
	if not look.is_empty():
		if popup_height > 0.0:
			look.popup_height = popup_height
		show_combat_text(at,look.text,look.ink,look)

func _prepare_popup_pool() -> void:
	if not is_instance_valid(_popup_pool):
		_popup_pool = FLOAT_TEXT.new()
		_popup_pool.setup(self, damage_numbers, true)

func show_combat_text(at: Vector2, message: String, color: Color, look := {}) -> void:
	var tier := int(look.get("tier",FLOAT_TEXT.Tier.STATUS))
	_prepare_popup_pool()
	var number := _popup_pool.acquire(tier) as Label3D
	if not number:
		return
	if look.has("rune_receipt"):
		number.set_meta(&"rune_receipt",look.rune_receipt)
	number.text = message
	var pixel := FLOAT_TEXT.pixel_text(message)
	number.font_size = roundi(28.0 * float(look.get("size",1.0)))
	number.outline_size = 0 if pixel else 5
	number.render_priority = FLOAT_TEXT.FIRST_LAYER + tier * 2
	number.outline_render_priority = number.render_priority - 1
	if pixel:
		number.font = FLOAT_TEXT.PIXEL_FONT.face()
		number.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	else:
		number.font = null
		number.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	number.modulate = color
	var side := FLOAT_TEXT.drift(_damage_serial) * UNITS_PER_PIXEL if tier != FLOAT_TEXT.Tier.STATUS else 0.0
	_damage_serial += 1
	var camera_right := camera.global_transform.basis.x if is_instance_valid(camera) else Vector3.RIGHT
	var camera_up := camera.global_transform.basis.y if is_instance_valid(camera) else Vector3.UP
	# A world-vertical offset projects onto the calf's gauge at high camera angles.
	var lift := camera_up * float(look.popup_height) * UNITS_PER_PIXEL if look.has("popup_height") else Vector3.UP * 0.85
	number.position = surface_at(at) + lift + camera_right * side
	var anchor: Vector2 = look.get("offset",Vector2.ZERO)
	number.position += (camera_right * anchor.x - camera_up * anchor.y) * UNITS_PER_PIXEL
	var font_size_px := number.font_size * number.pixel_size / UNITS_PER_PIXEL
	var extent := Vector2(maxf(20, message.length() * font_size_px * 0.72 + 6.0), font_size_px + 5.0)
	number.set_meta(&"popup_extent", extent)
	var occupied := _popup_pool.occupied
	for previous in damage_numbers:
		var relative := (previous.position - number.position) / UNITS_PER_PIXEL
		var center := Vector2(relative.dot(camera_right), -relative.dot(camera_up))
		var size_px: Vector2 = previous.get_meta(&"popup_extent")
		occupied.append(Rect2(center - size_px * 0.5, size_px))
	var lane := FLOAT_TEXT.clear_lane(extent, occupied)
	number.position += (camera_right * lane.x - camera_up * lane.y) * UNITS_PER_PIXEL
	var rise: float = .30 if tier == FLOAT_TEXT.Tier.STATUS else FLOAT_TEXT.RISE[tier]*UNITS_PER_PIXEL
	var drift := camera_right * side * .44
	var travel := camera_up * rise + drift
	if look.has("travel"):
		var delta: Vector2 = look.travel
		travel = (camera_right * delta.x - camera_up * delta.y) * UNITS_PER_PIXEL
	_popup_pool.animate(number,number.position + travel,
		tier,float(look.get("lifetime",.46)),drift,float(look.get("punch",1.0)))

func _skill_travel(from: Vector2, to: Vector2, tint: Color, duration: float, amount: int,
		scale: float) -> void:
	var trail := add_particles(attack_effects, _skill_fade(tint))
	trail.position = surface_at(from) + Vector3.UP * 0.34
	trail.amount = amount
	trail.lifetime = maxf(duration, 0.08)
	trail.spread = 22.0
	trail.initial_velocity_min = 0.02
	trail.initial_velocity_max = 0.10
	trail.scale_amount_min = scale * 0.72
	trail.scale_amount_max = scale
	var travel := trail.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	travel.tween_callback(trail.set_emitting.bind(true))
	travel.tween_property(trail, "position", surface_at(to) + Vector3.UP * 0.30, maxf(duration, 0.08))
	travel.tween_callback(trail.set_emitting.bind(false))
	travel.tween_interval(trail.lifetime)
	travel.tween_callback(trail.queue_free)

func _make_burst() -> Dictionary:
	var burst := add_particles(self, _skill_fade(Color.WHITE))
	burst.hide()
	burst.spread = 180.0
	burst.initial_velocity_min = 0.10
	burst.initial_velocity_max = 0.42
	return {"state": null, "particles": burst, "node": burst, "left": 0.0}

func _skill_burst(at: Vector2, tint: Color, amount: int, scale: float, lifetime := 0.36) -> void:
	var entry: Dictionary = _idle_bursts.pop_back() if not _idle_bursts.is_empty() else _make_burst()
	var burst: CPUParticles3D = entry.particles
	burst.position = surface_at(at) + Vector3.UP * 0.27
	if burst.amount != amount:
		burst.amount = amount
	burst.lifetime = lifetime
	burst.scale_amount_min = scale * 0.70
	burst.scale_amount_max = scale
	entry.left = lifetime * 1.35
	_start_particle_fx(entry, tint)
	_short_bursts.append(entry)

func _skill_fade(tint: Color) -> Gradient:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(tint, 0.95), Color(tint, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 1.0])
	return fade

func _particle_quad() -> QuadMesh:
	if not particle_mesh:
		var glow := StandardMaterial3D.new()
		glow.albedo_texture = GLOW
		glow.vertex_color_use_as_albedo = true
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		particle_mesh = QuadMesh.new()
		particle_mesh.size = Vector2(0.11, 0.11)
		particle_mesh.material = glow
	return particle_mesh

func add_particles(parent: Node3D, fade: Gradient) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.gravity = Vector3.ZERO
	particles.local_coords = false
	particles.lifetime_randomness = 0.26
	particles.scale_amount_min = 0.42
	particles.scale_amount_max = 0.82
	particles.color_ramp = fade
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.mesh = _particle_quad()
	parent.add_child(particles)
	return particles

func update_card(source: Sprite2D, at: Vector2, live: Dictionary[int, bool], pickup := false,
		lift := 0.0, floor_fx := false) -> Sprite3D:
	if not is_instance_valid(source) or not source.texture:
		return null
	var id := source.get_instance_id()
	live[id] = true
	var card := actor_cards.get(id) as Sprite3D
	if not card:
		card = Sprite3D.new()
		card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		card.alpha_scissor_threshold = 0.35
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if pickup else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(card)
		actor_cards[id] = card
		source.visibility_layer = SOURCE_HIDDEN_LAYER
	var tilt := -PI * 0.5 if floor_fx else ACTOR_CARD_TILT
	if not is_equal_approx(card.rotation.x, tilt):
		card.rotation.x = tilt
	if card.shaded == pickup:
		card.shaded = not pickup
	var actor_scale := GRANARY.ACTOR_SCALE if granary and not pickup else 1.0
	_sync_sprite(card, source, at, actor_scale, lift)
	if not pickup and lighting and card.layers != OUTDOOR_LIGHT.PORTRAITS:
		var is_boss: bool = is_instance_valid(field.boss) and field.boss.art == source
		var width := 0.86 if is_boss else (0.50 if source == field.player.art else 0.41)
		var enemy := source.get_parent() as FIELD_ENEMY
		if enemy and not is_boss and not granary:
			width = float(FAUNA_CONTACT_WIDTH[enemy.species]) * absf(source.global_scale.y) / FAUNA.BASE_SCALE
		lighting.dress_actor(card, width if source == field.player.art else width * actor_scale)
	return card

# Sprite3D marks its textured quad dirty on many property setters. Keep
# unchanged sprite sheets and animation frames off that path entirely.
func _sync_sprite(card: Sprite3D, source: Sprite2D, at: Vector2, actor_scale: float, lift := 0.0) -> bool:
	var ground := surface_at(at)
	ground.y += lift
	if card.position != ground:
		card.position = ground
	var stretch := source.global_scale.abs()
	var unit := maxf(stretch.y, 0.0001)
	var pixel := unit * UNITS_PER_PIXEL * actor_scale
	if not is_equal_approx(card.pixel_size, pixel):
		card.pixel_size = pixel
	var aspect := stretch.x / unit
	var changed := not is_equal_approx(card.scale.x, aspect)
	if changed:
		card.scale.x = aspect
	var anchor := Vector2(source.offset.x, -source.offset.y - (source.global_position.y - at.y) / unit)
	if card is EnemyCard:
		# Keep ground shadows anchored while the artwork kicks away from a hit.
		anchor.x += source.position.x / unit
	if card.offset != anchor:
		card.offset = anchor
	if card.centered != source.centered:
		card.centered = source.centered
	if card.texture != source.texture:
		card.texture = source.texture
	if card.hframes != source.hframes or card.vframes != source.vframes:
		card.frame = 0
		card.hframes = source.hframes
		card.vframes = source.vframes
	if card.region_enabled != source.region_enabled:
		card.region_enabled = source.region_enabled
	if source.region_enabled:
		if card.region_rect != source.region_rect:
			card.region_rect = source.region_rect
	elif card.frame != source.frame:
		card.frame = source.frame
	if card.flip_h != source.flip_h:
		card.flip_h = source.flip_h
	if card.flip_v != source.flip_v:
		card.flip_v = source.flip_v
	if card.modulate != source.modulate:
		card.modulate = source.modulate
	return changed
