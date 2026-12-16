extends Node3D

const HD_ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const SKILL_LIGHT := preload("res://scripts/v2_skill_light.gd")
const DETAILS := preload("res://scripts/expansion_motion.gd")
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const SPLIT_FX := preload("res://scripts/split_alchemy_fx.gd")
const AREA_WORLD := preload("res://shaders/expansion_area.gdshader")
const AREA_CANVAS := preload("res://shaders/expansion_area_canvas.gdshader")
const ICE_SEAL := preload("res://art/vfx/pixelfx_ice_wind/ice_seal.png")
const WIND_EDGE := preload("res://art/vfx/skill_expansion/wind_flask.png")
const DEW_BEAD := preload("res://art/vfx/eleven/sheets/distill_dew.png")
enum Ground { OIL, MERCURY, FROST, WIND, RENEWAL }
const SCALE := 0.01
const FLOOR := 0.064
const COLUMNS := 8
const ROWS := 3
const FRAMES := COLUMNS * ROWS
const SHEETS := {
	"sk_thunder_salt": preload("res://art/vfx/skill_expansion/thunder_salt.png"),
	"sk_fire_oil": preload("res://art/vfx/skill_expansion/fire_oil.png"),
	"sk_mercury_ring": preload("res://art/vfx/skill_expansion/mercury_ring.png"),
	"sk_frost_powder": preload("res://art/vfx/pixelfx_ice_wind/frost_nova.png"),
	"sk_wind_flask": preload("res://art/vfx/pixelfx_ice_wind/wind_burst.png"),
	"sk_feather_draught": preload("res://art/vfx/skill_expansion/feather_draught.png"),
	"sk_wind_boots": preload("res://art/vfx/skill_expansion/wind_boots.png"),
	"sk_return_wind_powder": preload("res://art/vfx/skill_expansion/return_wind.png"),
	"sk_renewal_flask": preload("res://art/vfx/skill_expansion/renewal_flask.png"),
	"sk_dew_tonic": preload("res://art/vfx/skill_expansion/dew_tonic.png"),
}

static var _stroke_mesh := BoxMesh.new()
static var _parcels: Dictionary = {}

var _info: Dictionary
var _sample_height := Callable()
var _state: Dictionary
var _style: Dictionary
var _card: Sprite3D
var _accent: Color
var _card_tint: Color
var _ground: MeshInstance3D
var _ground_ink: ShaderMaterial
var _dash_ribbon: Sprite3D
var _landed_at := -1.0
var _thaw := -1.0
var _ring_tail := 0.0
var _feature_materials: Array[StandardMaterial3D] = []
var _heal_mark: Node3D
var _heal_origin: Vector3
var _age := 0.0
var _lifetime := 0.0
var _motion := DETAILS.new()


static func supports(skill_id: String) -> bool:
	return SHEETS.has(skill_id)

static func extend_oil(patch: Dictionary) -> bool:
	var lane: Dictionary = patch.get("oil_path",{})
	var ref: WeakRef = lane.get("painter")
	var painter = ref.get_ref() if ref else null
	return painter != null and painter.append_oil(patch)


func start(info: Dictionary) -> void:
	_info = info
	_sample_height = info.get("surface_y",Callable())
	_state = info.get("state", {})
	_style = _profile(info)
	if _style.is_empty() or (_style.kind == "freeze" and not _bind_seal(_state, self)):
		set_process(false)
		queue_free()
		return
	var skill_id := String(info.skill_id)
	var kind: String = _style.kind
	_lifetime = _duration(info, _state, _style)
	var side := int(info.get("split_side", _state.get("split_side", 0)))
	_accent = PALETTE.light_color(skill_id) if side == 0 else SPLIT_FX.branch_color(side)
	_card_tint = Color.WHITE if side == 0 else Color.WHITE.lerp(_accent, 0.34)
	_motion.bind(self, info, kind, _heading(info, _state), Motion.radius(info, _state), _card_tint)
	if side != 0:
		set_meta("split_side", side)
	var point := Motion.anchor(_info, _state, kind, 0.0)
	position = _surface_at(point)
	var texture := _event_texture(skill_id, kind)
	_card = Sprite3D.new()
	_card.texture = texture
	_card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_card.shaded = false
	_card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_card.pixel_size = float(_style.get("size", 0.8)) / _width(texture, kind)
	_card.position.y = float(_style.get("height", FLOOR))
	var offset: Vector2 = _style.get("offset", Vector2.ZERO)
	_card.offset = Vector2(offset.x, -offset.y)
	_card.modulate = _card_tint
	_card.visible = not _ground_only(_style)
	if kind not in ["arc", "spark"]:
		_card.hframes = Motion.columns(kind)
		_card.vframes = FRAMES / _card.hframes
	elif texture is AtlasTexture and HD_ATLAS.ART.enabled():
		# These parcels are exactly one 6 x 4 sheet cell. Preserve the
		# cropped width used above and pass the original UVs to the shader.
		_card.texture = texture.atlas
		_card.region_enabled = true
		_card.region_rect = texture.region
	add_child(_card)
	if _style.has("ground"):
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * (2.0 * SCALE * Motion.radius(info, _state))
		_ground_ink = _area_material(AREA_WORLD, _style.ground, info, _state, side)
		if _style.ground == Ground.RENEWAL:
			_motion.bind_renewal(_ground_ink)
		_ground_ink.render_priority = -1 if kind == "oil_flare" else -2
		_ground = MeshInstance3D.new()
		_ground.name = "AreaFootprint"
		_ground.mesh = quad
		_ground.material_override = _ground_ink
		_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ground.rotation.x = -PI * 0.5
		_ground.position.y = 0.055 if kind == "oil_flare" else 0.04
		add_child(_ground)
	if kind == "dash":
		_card.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		_card.rotation.x = -PI * 0.5
		_card.rotation.y = -_heading(info, _state).angle()
		_dash_ribbon = _card.duplicate() as Sprite3D
		_dash_ribbon.pixel_size = SCALE
		add_child(_dash_ribbon)
		HD_ATLAS.dress(_dash_ribbon)
	HD_ATLAS.dress(_card)
	if kind == "heal" and skill_id == "sk_dew_tonic":
		_add_heal_mark(side)
	if _style.has("light"):
		SKILL_LIGHT.add(self, Vector3.UP * maxf(_card.position.y, 0.13), float(_style.light),
			Color(_accent, 0.58), minf(_lifetime, 0.32), 0.53)
	_process(0.0)


func _process(delta: float) -> void:
	_age += delta
	if not _motion.oil.is_empty():
		if not _motion.paint_oil(_age,_ground,_ground_ink):
			queue_free()
		return
	var time := _lifetime
	var kind: String = _style.kind
	if Motion.thawing(kind, _state):
		_thaw = maxf(_thaw, 0.0) + delta
		if _thaw < 0.14:
			_card.frame = mini(23, 13 + floori(_thaw * 76))
			_card.modulate.a = 1.0 - _thaw / 0.14
			return
	elif _thaw >= 0.0:
		_thaw = -1.0
	if Motion.expired(_age, time, kind, _state):
		if not Motion.reached_ring_edge(kind, _state) or _ring_tail >= Motion.RING_SETTLE:
			queue_free()
			return
		_ring_tail += delta
	var phase := clampf(_age / time, 0.0, 1.0)
	var anchor := Motion.anchor(_info, _state, kind, phase)
	position = _surface_at(anchor)
	if kind == "arc":
		var source: Vector2 = _info.get("from",anchor)
		var goal: Vector2 = _info.get("target",anchor)
		var progress := clampf(source.distance_to(anchor) / maxf(source.distance_to(goal),1.0),0.0,1.0)
		position.y = lerpf(_surface_at(source).y,_surface_at(goal).y,progress)
	var fade := Motion.fade(_age, time, kind, _ring_tail)
	_card.modulate = Color(_card_tint, fade * float(_style.get("opacity", 0.88)))
	if kind == "spark":
		var camera := get_viewport().get_camera_3d()
		if camera and camera.is_inside_tree():
			var center := _card.global_position
			var ahead := center + _world(_heading(_info, _state) * 28.0)
			var projected := camera.unproject_position(ahead) - camera.unproject_position(center)
			if _card.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
				_card.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				HD_ATLAS.dress(_card)
			_card.global_basis = camera.global_basis * Basis(Vector3.BACK, -projected.angle())
	elif kind == "arc":
		_card.position.y = Motion.arc_height(_state, phase)
	else:
		_card.frame = Motion.frame(kind, phase, _age)
	if kind in ["charge", "spill", "recovery"]:
		var pose := Motion.dew_pose(kind, phase, _state)
		_card.position = Vector3(pose.x * SCALE, pose.y * SCALE, 0.0)
		_card.scale = Vector3.ONE * pose.z
	var radius := Motion.radius(_info, _state)
	_motion.play(_age, phase, fade, _card.position.y / SCALE,
		Motion.dash_offset(_info, _state, _age) if kind == "dash" else Vector2.ZERO,
		Motion.ring_radius(_state, _info, _age) if kind == "ring" else 0.0, Vector2(position.x, position.z) / SCALE)
	if _ground:
		_ground_ink.set_shader_parameter("atlas_frame", _card.frame)
		_ground_ink.set_shader_parameter("opacity", 1.0 if kind == "zone" else fade)
		if kind == "oil_flare":
			_ground_ink.set_shader_parameter("oil_flash", phase)
	if kind == "ring":
		var current := Motion.ring_radius(_state, _info, _age)
		_ground.visible = current > 0.0
		_ground.scale = Vector3.ONE * maxf(current / radius, 0.0001)
		_ground_ink.set_shader_parameter("ring_inner", Motion.ring_inner(_state, current))
		_ground_ink.set_shader_parameter("wake_width", Motion.wake_width(current,fade))
	elif kind == "dash":
		var traced := Motion.dash_offset(_info, _state, _age)
		_card.position = _surface_at(anchor+traced) - position + Vector3.UP * 0.12
		if _state.get("closed", false) and _landed_at < 0.0:
			_landed_at = _age
			_card.texture = PALETTE.texture_for(WIND_EDGE, _info.skill_id)
			HD_ATLAS.dress(_card)
			_card.pixel_size = 0.70 / _width(_card.texture, kind)
		var foot := Motion.dash_head(_age, _landed_at)
		_card.scale = Vector3(foot.x, foot.y, 1.0)
		_card.frame = int(foot.z)
		var axis := _world(traced)
		_dash_ribbon.visible = axis.length() > 0.02
		if _dash_ribbon.visible:
			var along := axis.normalized()
			var crosswise := Vector3(-along.z, 0.0, along.x)
			var cell := _dash_ribbon.texture.get_size() / Vector2(COLUMNS, ROWS)
			_dash_ribbon.transform = Transform3D(Basis(axis / (cell.x * SCALE),
					-crosswise * (19.0 / cell.y), Vector3.UP), axis * 0.5 + Vector3.UP * 0.08)
			_dash_ribbon.frame = mini(16, 4 + floori(phase * 14))
			_dash_ribbon.modulate = Color(_card_tint, fade * 0.85)
	elif kind == "heal":
		_card.position.y = float(_style.height) + phase * 0.25
		if _heal_mark:
			_heal_mark.position = _heal_origin + Vector3.UP * phase * 0.31
	for material in _feature_materials:
		var tint := material.albedo_color
		tint.a = fade
		material.albedo_color = tint


static func _ground_only(style: Dictionary) -> bool:
	return style.kind == "ring_hit" or style.get("ground", -1) in [Ground.MERCURY, Ground.WIND, Ground.RENEWAL, Ground.OIL, Ground.FROST]


static func _area_material(shader: Shader, motif: int, info: Dictionary, state: Dictionary, side: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var skill_id := String(info.skill_id)
	mat.set_shader_parameter("effect_atlas", PALETTE.texture_for(SHEETS[skill_id], skill_id))
	var color := PALETTE.main_color(skill_id)
	if side != 0:
		color = color.lerp(SPLIT_FX.branch_color(side), 0.42)
	mat.set_shader_parameter("ink", color)
	mat.set_shader_parameter("branch_palette", side != 0)
	mat.set_shader_parameter("motif", motif)
	if motif == Ground.WIND:
		mat.set_shader_parameter("wind_edge_atlas", WIND_EDGE)
		mat.set_shader_parameter("heading", _heading(info, state))
		mat.set_shader_parameter("half_angle", float(state.get("half_angle", deg_to_rad(35.0))))
	return mat


func _add_heal_mark(side: int) -> void:
	_heal_mark = Node3D.new()
	add_child(_heal_mark)
	var camera := get_viewport().get_camera_3d()
	var right := camera.global_basis.x.normalized() if is_instance_valid(camera) else Vector3.RIGHT
	var up := camera.global_basis.y.normalized() if is_instance_valid(camera) else Vector3.UP
	var toward_camera := camera.global_basis.z.slide(Vector3.UP).normalized() if is_instance_valid(camera) else Vector3.BACK
	var side_offset := -0.21 if side < 0 else 0.28
	_heal_origin = Vector3.UP * 0.76 + right * side_offset + toward_camera * 0.27
	_heal_mark.position = _heal_origin
	var gold := _ink(Color("#ffe192") if side == 0 else _accent.lightened(0.21))
	var core := _ink(Color("#fff6cb"))
	_stroke(_heal_mark, -right * 0.14, right * 0.14, 0.077, gold)
	_stroke(_heal_mark, -up * 0.14, up * 0.14, 0.077, gold)
	_stroke(_heal_mark, -right * 0.10, right * 0.10, 0.041, core)
	_stroke(_heal_mark, -up * 0.10, up * 0.10, 0.041, core)
	var droplet := right * 0.18 + up * 0.105
	_stroke(_heal_mark, droplet - up * 0.025, droplet + up * 0.026, 0.047, gold)


func _ink(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	_feature_materials.append(material)
	return material


func _stroke(parent: Node3D, from: Vector3, to: Vector3, width: float, material: StandardMaterial3D) -> void:
	var axis := from.direction_to(to)
	if axis.is_zero_approx():
		return
	var mesh := MeshInstance3D.new()
	mesh.mesh = _stroke_mesh
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.material_override = material
	var up := Vector3.UP if absf(axis.y) < 0.98 else Vector3.FORWARD
	mesh.transform = Transform3D(Basis.looking_at(axis, up).scaled_local(Vector3(width, width, from.distance_to(to))), from.lerp(to, 0.5))
	parent.add_child(mesh)


static func _profile(info: Dictionary) -> Dictionary:
	var event := String(info.get("event", ""))
	var state: Dictionary = info.get("state", {})
	var diameter := Motion.radius(info, state) * 2.0 * SCALE
	match String(info.skill_id):
		"sk_thunder_salt":
			if event == "flight" and state.get("rune_flight") == "bounce":
				return {"kind":"spark", "time":0.34, "size":0.47, "height":0.28, "opacity":1.0}
			if event in ["cast", "flight"]:
				return {"kind":"arc", "time":0.32, "size":0.30}
			if event == "impact":
				return {"kind":"burst", "time":0.38, "size":1.44, "height":FLOOR,
					"offset":Vector2(0, -96), "opacity":0.43, "light":0.86}
		"sk_fire_oil":
			if event == "cast":
				return {"kind":"burst", "time":0.24, "size":0.62, "height":0.16, "light":0.33}
			if event == "zone_start":
				return {"kind":"zone", "ground":Ground.OIL, "time":1.8, "size":diameter * 0.72, "height":diameter * 0.13}
			if event == "oil_flare":
				return {"kind":"oil_flare", "ground":Ground.OIL, "time":0.22, "size":diameter}
		"sk_mercury_ring":
			if event in ["zone_start", "ring_start"]:
				return {"kind":"ring", "ground":Ground.MERCURY, "time":0.4, "size":diameter, "light":0.45}
			if event == "ring_hit":
				return {"kind":"ring_hit", "time":0.25}
		"sk_frost_powder":
			if event in ["cast", "flight"]:
				return {"kind":"arc", "time":0.32, "size":0.36}
			if event == "impact":
				return {"kind":"burst", "ground":Ground.FROST, "time":0.32, "light":0.28}
			if event == "freeze_start":
				return {"kind":"freeze", "time":0.8, "size":0.77, "height":0.23, "opacity":1.0}
		"sk_wind_flask":
			if event == "impact":
				return {"kind":"cone", "ground":Ground.WIND, "time":0.36, "light":0.42}
		"sk_feather_draught":
			if event in ["buff_start", "buff_pulse", "boost"]:
				return {"kind":"follow", "time":2.0, "size":0.90, "height":0.20, "opacity":0.78}
		"sk_wind_boots":
			if event in ["dash", "boost"]:
				return {"kind":"dash", "time":0.46, "size":0.88, "height":0.18, "light":0.38}
		"sk_return_wind_powder":
			if event == "ready":
				return {"kind":"return_ready", "time":0.35, "size":0.26, "height":0.08, "opacity":0.92}
			if event in ["dash", "boost"]:
				return {"kind":"dash", "time":0.46, "size":0.97, "height":0.23, "light":0.43}
		"sk_renewal_flask":
			if event == "zone_start":
				return {"kind":"zone", "ground":Ground.RENEWAL, "time":3.0, "size":diameter}
			if event == "heal":
				return {"kind":"recovery", "time":0.29, "size":0.53, "height":0.12, "light":0.30}
		"sk_dew_tonic":
			if event == "charge":
				return {"kind":"charge", "time":2.0, "size":0.42, "opacity":0.95}
			if event == "spill":
				return {"kind":"spill", "time":0.17, "size":0.35, "opacity":0.86}
			if event == "heal":
				return {"kind":"heal", "time":0.44, "size":0.77, "height":0.71, "light":0.48}
	return {}


static func _duration(info: Dictionary, state: Dictionary, style: Dictionary) -> float:
	# A heal event can carry its parent pool state. Only its own pulse lifetime applies.
	var base := float(style.time)
	if style.kind in ["arc", "ring", "zone", "freeze"]:
		base = float(state.get("duration", state.get("left", base)))
	var duration := float(info.get("duration", 0.0))
	return maxf(duration if duration > 0.0 else base, 0.03)


static func _heading(info: Dictionary, state: Dictionary) -> Vector2:
	var origin: Vector2 = info.get("from", Vector2.ZERO)
	var target: Vector2 = info.get("target", origin)
	var heading: Vector2 = state.get("direction", origin.direction_to(target))
	return Vector2.RIGHT if heading.is_zero_approx() else heading.normalized()


static func _width(texture: Texture2D, kind: String) -> float:
	return float(texture.get_width()) / (1.0 if kind in ["arc", "spark"] else float(Motion.columns(kind)))


func _surface_at(point: Vector2) -> Vector3:
	var elevation := float(_sample_height.call(point)) if _sample_height.is_valid() else 0.0
	return _world(point) + Vector3.UP * elevation * SCALE


static func _world(point: Vector2) -> Vector3:
	return Vector3(point.x, 0.0, point.y) * SCALE


static func _event_texture(skill_id: String, kind: String) -> Texture2D:
	var texture: Texture2D = SHEETS[skill_id]
	if kind == "spark":
		return _parcel_texture("rune_spark")
	if kind == "arc":
		return _parcel_texture(skill_id)
	elif kind == "freeze":
		texture = ICE_SEAL
	elif kind == "return_ready":
		texture = DETAILS.EXTRA["water_bead"]
	elif kind in ["charge", "spill", "recovery"]:
		texture = DEW_BEAD
	return PALETTE.texture_for(texture, skill_id)


static func _parcel_texture(skill_id: String) -> Texture2D:
	if _parcels.has(skill_id):
		return _parcels[skill_id]
	var salt := skill_id != "sk_frost_powder"
	var key := "salt_charge" if skill_id == "rune_spark" else ("star_coal" if salt else "crystal_prism")
	var source: Texture2D = DETAILS.EXTRA[key] if DETAILS.EXTRA.has(key) else DETAILS.SHEETS[key]
	var texture := AtlasTexture.new()
	texture.atlas = PALETTE.texture_for(source, "sk_thunder_salt" if salt else skill_id)
	var cell := texture.atlas.get_size() / Vector2(6, 4)
	texture.region = Rect2(cell * Vector2(3, 1), cell)
	texture.filter_clip = true
	_parcels[skill_id] = texture
	return texture


# Several sources share freeze_left. Only ice casts own a shell, and a
# second cast on the same target extends the existing shell in place.
static func _bind_seal(state: Dictionary, effect: Node) -> bool:
	var body = state.get("freeze_target", {}).get("body")
	if not is_instance_valid(body):
		return false
	if body.has_meta(&"ice_seal_fx"):
		var active = body.get_meta(&"ice_seal_fx").get_ref()
		if is_instance_valid(active) and not active.is_queued_for_deletion():
			return false
	body.set_meta(&"ice_seal_fx", weakref(effect))
	return true


static func start_fallback(parent: Node2D, info: Dictionary) -> void:
	var style := _profile(info)
	if style.is_empty():
		return
	var effect := FallbackEffect.new()
	effect.set_meta("skill_expansion_fx", true)
	var kind: String = style.kind
	var state: Dictionary = info.get("state", {})
	if kind == "freeze" and not _bind_seal(state, effect):
		effect.free()
		return
	var skill_id := String(info.skill_id)
	var texture := _event_texture(skill_id, kind)
	effect.style = style
	effect.info = info
	effect.state = state
	var side := int(info.get("split_side", state.get("split_side", 0)))
	if side != 0:
		effect.set_meta("split_side", side)
	effect.card_tint = Color.WHITE if side == 0 else Color.WHITE.lerp(SPLIT_FX.branch_color(side), 0.34)
	effect.time = _duration(info, state, style)
	effect.radius = Motion.radius(info, state)
	effect.heading = _heading(info, state)
	effect.motion.bind(effect, info, kind, effect.heading, effect.radius, effect.card_tint)
	effect.card = Sprite2D.new()
	effect.card.texture = texture
	effect.card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	effect.card.visible = not _ground_only(style)
	effect.card.offset = style.get("offset", Vector2.ZERO)
	if kind not in ["arc", "spark"]:
		effect.card.hframes = Motion.columns(kind)
		effect.card.vframes = FRAMES / effect.card.hframes
	effect.card_scale = float(style.get("size", 0.8)) / (SCALE * _width(texture, kind))
	if style.has("ground"):
		effect.ground_ink = _area_material(AREA_CANVAS, style.ground, info, state, side)
		if style.ground == Ground.RENEWAL:
			effect.motion.bind_renewal(effect.ground_ink)
		effect.ground = ColorRect.new()
		effect.ground.name = "AreaFootprint"
		effect.ground.size = Vector2.ONE * (2.0 * effect.radius)
		effect.ground.pivot_offset = effect.ground.size * 0.5
		effect.ground.position = -effect.ground.pivot_offset
		effect.ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		effect.ground.material = effect.ground_ink
		effect.add_child(effect.ground)
	if kind == "dash":
		effect.card.rotation = effect.heading.angle()
		effect.trail = effect.card.duplicate() as Sprite2D
		effect.add_child(effect.trail)
	effect.add_child(effect.card)
	parent.add_child(effect)
	effect._process(0.0)


class Motion:
	const RING_SETTLE := 0.14

	# The leading edge is the actual collision front. Its broken wake lives
	# inside the area already crossed and stays a fixed width at any tick rate.
	static func wake_width(current: float, fade: float) -> float:
		return minf(0.78, (12.0 + 17.0 * fade) / maxf(1.0,current))

	static func columns(kind: String) -> int:
		return 6 if kind in ["charge", "spill", "recovery", "return_ready"] else COLUMNS

	static func thawing(kind: String, state: Dictionary) -> bool:
		if kind != "freeze" or not state.has("freeze_target"):
			return false
		var enemy: Dictionary = state.freeze_target
		return is_instance_valid(enemy.get("body")) and float(enemy.get("hp", 0.0)) > 0.0 and float(enemy.get("freeze_left", 0.0)) <= 0.0

	static func dash_offset(info: Dictionary, state: Dictionary, age: float) -> Vector2:
		var origin: Vector2 = info.get("from", Vector2.ZERO)
		var target: Vector2 = info.get("target", origin)
		if state.get("closed", false):
			return Vector2(state.tip) - origin
		var actor: Variant = info.get("follow")
		if is_instance_valid(actor) and actor is Node2D:
			return actor.position - origin
		return (target - origin) * clampf(age / 0.18, 0.0, 1.0)

	static func dash_head(age: float, landed_at: float) -> Vector3:
		if landed_at < 0.0:
			var launch := smoothstep(0.0, 0.13, age)
			return Vector3(lerpf(0.80, 1.28, launch), lerpf(1.24, 0.85, launch), 1.0 + floorf(launch * 6.0))
		var stop := clampf((age - landed_at) / 0.13, 0.0, 1.0)
		return Vector3(lerpf(0.82, 1.28, stop), lerpf(1.33, 0.66, stop), 2.0 + floorf(stop * 10.0))

	static func dew_pose(kind: String, phase: float, state: Dictionary) -> Vector3:
		if kind == "charge":
			var charged := clampf(float(state.get("progress", phase)), 0.0, 1.0)
			return Vector3(14.0, lerpf(12.0, 38.0, charged), lerpf(0.45, 1.06, charged))
		if kind == "spill":
			var lost := clampf(float(state.get("progress", 0.7)), 0.0, 1.0)
			var height := lerpf(12.0, 38.0, lost)
			var size_scale := lerpf(0.45, 1.06, lost)
			return Vector3(14.0 + phase * 12.0, lerpf(height, 1.0, phase * phase), size_scale * (1.0 - phase * 0.63))
		return Vector3(sin(phase * PI) * 6.0, 6.0 + 30.0 * sin(phase * PI * 0.59), 0.78 + sin(phase * PI) * 0.32)

	static func frame(kind: String, phase: float, age: float) -> int:
		if kind == "freeze":
			# The lower eight frames freeze upward. Only show fractures on release.
			return mini(floori(age * 80.0), 12)
		if kind == "charge":
			return 6 + floori(phase * 6)
		if kind == "return_ready":
			return 1 + floori(phase * 5)
		if kind in ["spill", "recovery", "oil_flare"]:
			return 5 + floori(phase * 13)
		return mini(floori(phase * FRAMES), FRAMES - 1)

	static func expired(age: float, time: float, kind: String, state: Dictionary) -> bool:
		if kind in ["ring", "zone", "spark"] and state.has("finished"):
			return state.finished
		return finished(state, kind) or (age >= time and not (kind == "freeze" and state.has("freeze_target")))

	static func reached_ring_edge(kind: String, state: Dictionary) -> bool:
		return kind == "ring" and state.get("finished", false) and state.has("radius") \
			and float(state.get("current_radius", 0.0)) >= float(state.radius)

	static func finished(state: Dictionary, kind: String) -> bool:
		if kind == "freeze" and state.has("freeze_target"):
			var enemy: Dictionary = state.freeze_target
			return not is_instance_valid(enemy.get("body")) or float(enemy.get("hp", 0.0)) <= 0.0 \
				or float(enemy.get("freeze_left", 0.0)) <= 0.0
		return kind in ["arc", "zone", "ring", "charge", "return_ready", "dash"] and state.get("finished", false)

	static func anchor(info: Dictionary, state: Dictionary, kind: String, phase: float) -> Vector2:
		var origin: Vector2 = info.get("from", Vector2.ZERO)
		var target: Vector2 = info.get("target", origin)
		if kind in ["arc", "spark"]:
			return state.get("pos", origin.lerp(target, phase))
		if kind in ["ring", "zone"]:
			return state.get("pos", target)
		if kind in ["cone", "dash"]:
			return origin
		if kind == "recovery":
			return origin.lerp(target, smoothstep(0.0, 0.72, phase))
		if kind == "freeze":
			var enemy: Dictionary = state.get("freeze_target", {})
			var body: Variant = enemy.get("body")
			return body.global_position if is_instance_valid(body) else target
		var follow: Variant = info.get("follow")
		if is_instance_valid(follow) and follow is Node2D:
			return follow.global_position
		return target

	static func radius(info: Dictionary, state: Dictionary) -> float:
		return maxf(float(state.get("radius", info.get("radius", 28.0))), 8.0)

	static func ring_radius(state: Dictionary, info: Dictionary, age: float) -> float:
		return clampf(float(state.get("current_radius", age * float(state.get("speed", 448.0)))),
			0.0, radius(info, state))

	static func ring_inner(state: Dictionary, current: float) -> float:
		var step := float(state.get("speed", 448.0)) / Engine.physics_ticks_per_second
		return clampf(float(state.get("previous_radius", current - step)) / maxf(current, 0.0001), 0.0, 0.9999)

	static func arc_height(state: Dictionary, phase: float) -> float:
		return float(state.get("flight_height", (1.0 - phase) * 34.0 + sin(phase * PI) * 32.0)) * SCALE

	static func fade(age: float, duration: float, kind: String, ring_tail := 0.0) -> float:
		var tail := minf(duration * 0.55, 0.27)
		if kind == "ring":
			return 1.0 - smoothstep(0.03, RING_SETTLE, ring_tail)
		if kind in ["arc", "freeze", "spark", "charge"]:
			return 1.0
		return 1.0 - smoothstep(duration - tail, duration, age)


class FallbackEffect extends Node2D:
	var motion := DETAILS.new()
	var info: Dictionary
	var state: Dictionary
	var style: Dictionary
	var card: Sprite2D
	var card_tint: Color
	var heading: Vector2
	var time: float
	var radius: float
	var card_scale: float
	var age := 0.0
	var ground: ColorRect
	var ground_ink: ShaderMaterial
	var ring_tail := 0.0
	var trail: Sprite2D
	var thaw := -1.0
	var landed_at := -1.0

	func _process(delta: float) -> void:
		age += delta
		if not motion.oil.is_empty():
			if not motion.paint_oil(age,ground,ground_ink):
				queue_free()
			return
		var kind: String = style.kind
		if Motion.thawing(kind, state):
			thaw = maxf(thaw, 0.0) + delta
			if thaw < 0.14:
				card.frame = mini(23, 13 + floori(thaw * 76))
				card.modulate.a = 1.0 - thaw / 0.14
				return
		elif thaw >= 0.0:
			thaw = -1.0
		if Motion.expired(age, time, kind, state):
			if not Motion.reached_ring_edge(kind, state) or ring_tail >= Motion.RING_SETTLE:
				queue_free()
				return
			ring_tail += delta
		var phase := clampf(age / time, 0.0, 1.0)
		global_position = Motion.anchor(info, state, kind, phase)
		card.scale = Vector2.ONE * card_scale
		card.position.y = -float(style.get("height", FLOOR)) / SCALE
		if kind == "spark":
			card.rotation = (state.get("direction", heading) as Vector2).angle()
		elif kind == "arc":
			card.position.y = -Motion.arc_height(state, phase) / SCALE
		else:
			card.frame = Motion.frame(kind, phase, age)
		if kind in ["charge", "spill", "recovery"]:
			var pose := Motion.dew_pose(kind, phase, state)
			card.position = Vector2(pose.x, -pose.y)
			card.scale *= pose.z
		var fade := Motion.fade(age, time, kind, ring_tail)
		motion.play(age, phase, fade, -card.position.y,
			Motion.dash_offset(info, state, age) if kind == "dash" else Vector2.ZERO,
			Motion.ring_radius(state, info, age) if kind == "ring" else 0.0, global_position)
		card.modulate = Color(card_tint, fade * float(style.get("opacity", 0.88)))
		if ground:
			ground_ink.set_shader_parameter("atlas_frame", card.frame)
			ground_ink.set_shader_parameter("opacity", 1.0 if kind == "zone" else fade)
			if kind == "oil_flare":
				ground_ink.set_shader_parameter("oil_flash", phase)
		if kind == "ring":
			var current := Motion.ring_radius(state, info, age)
			ground.visible = current > 0.0
			ground.scale = Vector2.ONE * maxf(current / radius, 0.0001)
			ground_ink.set_shader_parameter("ring_inner", Motion.ring_inner(state, current))
			ground_ink.set_shader_parameter("wake_width", Motion.wake_width(current,fade))
		elif kind == "dash":
			var traced := Motion.dash_offset(info, state, age)
			card.position = traced + Vector2.UP * 12.0
			if state.get("closed", false) and landed_at < 0.0:
				landed_at = age
				card.texture = PALETTE.texture_for(WIND_EDGE, info.skill_id)
				card_scale = 0.70 * COLUMNS / (SCALE * card.texture.get_width())
			var foot := Motion.dash_head(age, landed_at)
			card.scale = Vector2(foot.x, foot.y) * card_scale
			card.frame = int(foot.z)
			trail.visible = traced.length() > 2.0
			if trail.visible:
				var cell := trail.texture.get_size() / Vector2(COLUMNS, ROWS)
				trail.position = traced * 0.5 + Vector2.UP * 8.0
				trail.rotation = traced.angle()
				trail.scale = Vector2(traced.length() / cell.x, 19.0 / cell.y)
				trail.frame = mini(16, 4 + floori(phase * 14))
				trail.modulate = Color(card_tint, fade * 0.85)
		elif kind == "heal":
			card.position.y -= phase * 25.0
