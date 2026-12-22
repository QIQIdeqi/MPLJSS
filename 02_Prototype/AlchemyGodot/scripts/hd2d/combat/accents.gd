extends MultiMeshInstance3D
## One draw for all secondary contacts and opponent markers in a battle.
## The source event remains the only owner of a projectile, impact or cast.
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const INK := preload("res://shaders/hd2d/combat_accents.gdshader")
const MAX_QUADS := 152
const MAX_BURSTS := 16
const MAX_LIGHTS := 9
const CONTACT_LIFE := 0.189
const LIGHT_LIFE := 0.175
const CHIP := 0
const REFLECTION := 1
const INSIGNIA := 2
const BOLT := 3
const OCHRE := Color("#ffb860")
const IVORY := Color("#fff2bf")

class Burst:
	var at: Vector3
	var age: float
	var n: int
	var colour: Color
	var directions := PackedVector2Array()

	func _init() -> void:
		directions.resize(6)

class FloorLight:
	var at: Vector3
	var age: float
	var basis: Basis
	var colour: Color

var _bursts: Array[Burst] = []
var _lights: Array[FloorLight] = []
var _idle_bursts: Array[Burst] = []
var _idle_lights: Array[FloorLight] = []
var _drawn := 0
var _eye := Basis.IDENTITY


func _init() -> void:
	for i in MAX_BURSTS:
		_idle_bursts.append(Burst.new())
	for i in MAX_LIGHTS:
		_idle_lights.append(FloorLight.new())
	name = "BattleAccents"
	var plane := QuadMesh.new()
	plane.size = Vector2.ONE
	var ink := ShaderMaterial.new()
	ink.shader = INK
	ink.render_priority = 0
	plane.material = ink
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.use_colors = true
	instances.mesh = plane
	instances.instance_count = MAX_QUADS
	instances.visible_instance_count = 0
	multimesh = instances
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func _exit_tree() -> void:
	ATLAS.clear()


func clear() -> void:
	_idle_bursts.append_array(_bursts)
	_idle_lights.append_array(_lights)
	_bursts.clear()
	_lights.clear()
	_drawn = 0
	multimesh.visible_instance_count = 0
	hide()


func burst(at: Vector3, count: int) -> void:
	# Local saturation guard: multiple ticks at one position share a spray.
	if _idle_bursts.is_empty() or _bursts.size() >= roundi(MAX_BURSTS * float(QUALITY.current().decorative_density)):
		return
	var centre := at + Vector3.UP*0.24
	for prior in _bursts:
		if prior.age < 0.055 and centre.distance_squared_to(prior.at) < 0.0081:
			return
	var seed_value := hash(Vector3i((at * 100.0).round()))
	var hit: Burst = _idle_bursts.pop_back()
	hit.at = centre
	hit.age = 0.0
	hit.n = clampi(count, 2, 6)
	hit.colour = OCHRE
	# The spread is fixed on contact. Only the camera basis changes later.
	var spin := (seed_value & 255) * (TAU / 256.0)
	for i in hit.n:
		hit.directions[i] = Vector2.from_angle(spin + TAU * i / hit.n + 0.16 * sin(i * 14.5))
	_bursts.append(hit)


func cast(world, info: Dictionary) -> void:
	var density := float(QUALITY.current().decorative_density)
	var id := String(info.get("skill_id", ""))
	var event := String(info.get("event", ""))
	var at: Vector2
	var colour: Color
	if id == "quality_contact_fx":
		if event in ["bolt_flight","displace","mist_catch"]:
			return
		at = info.get("target", info.get("from",Vector2.ZERO))
		var state: Dictionary = info.get("state",info)
		var family := String(state.get("attribute","以太"))
		colour = PALETTE.main_color(family, Color("#b494d4"))
	elif event in ["cast","impact","zone_tick"] and (CAT.SKILLS.has(id) or id.begins_with("combo_")):
		if event == "cast":
			if not info.has("from"):
				return
			at = info.from
		else:
			if not info.has("target"):
				return
			at = info.target
		colour = CAT.COLORS.get(CAT.family(id), PALETTE.light_color(id))
	else:
		return
	var spot: Vector3 = world.surface_at(at)
	# Damage creates the chips first. Tint only this frame's corresponding
	# burst, even on the lowest preset where floor reflections are disabled.
	if id == "quality_contact_fx" and event in ["touch", "cluster", "finish", "bolt_hit", "copy_impact"]:
		var contact := spot + Vector3.UP*0.24
		for hit in _bursts:
			if hit.age == 0.0 and contact.distance_squared_to(hit.at) < 0.0081:
				hit.colour = colour
				break
	if density < 0.50 or _idle_lights.is_empty() or _lights.size() >= roundi(MAX_LIGHTS*density):
		return
	for prior in _lights:
		if spot.distance_squared_to(prior.at) < 0.075:
			return
	var width := 0.62 if event in ["cast","release"] else (0.92 if event in ["finish","cluster"] else 0.73)
	var light: FloorLight = _idle_lights.pop_back()
	light.at = spot + Vector3.UP * 0.013
	light.basis = _floor(world, at, width)
	light.age = 0.0
	light.colour = colour
	_lights.append(light)


func _floor(world, at: Vector2, size: float) -> Basis:
	# Sample the original continuous height field in both directions. A glow
	# may disappear into a cliff, but must not sit on top of a character.
	var right := Vector3.RIGHT*size
	var away := Vector3.FORWARD*size
	if world.field and world.field.has_elevated_surface():
		var radius := size * 50.0
		right = world.surface_at(at + Vector2.RIGHT*radius) - world.surface_at(at - Vector2.RIGHT*radius)
		away = world.surface_at(at + Vector2.UP*radius) - world.surface_at(at - Vector2.UP*radius)
	return Basis(right,away,Vector3.UP)


func begin_view(camera_basis: Basis, delta: float) -> void:
	_drawn = 0
	_eye = camera_basis
	for i in range(_lights.size()-1,-1,-1):
		_lights[i].age += delta
		if _lights[i].age >= LIGHT_LIFE:
			_idle_lights.append(_lights[i])
			_lights.remove_at(i)
	for i in range(_bursts.size()-1,-1,-1):
		_bursts[i].age += delta
		if _bursts[i].age >= CONTACT_LIFE:
			_idle_bursts.append(_bursts[i])
			_bursts.remove_at(i)


func opponent(world, at: Vector2, boss: bool, alpha: float) -> void:
	if alpha <= 0.12:
		return
	var feet: Vector3 = world.surface_at(at)
	var size := 1.24 if boss else 0.86
	var dye := Color("#ff8554") if boss else Color("#ffca6d")
	_quad(Transform3D(_floor(world, at, size),feet + Vector3.UP * 0.026), Color(dye,alpha),
			INSIGNIA, float(boss))


func missile(at: Vector3, direction: Vector2, fade: float) -> void:
	var tangent := Vector3(direction.x, 0, direction.y)
	var across := _eye.z.cross(tangent).normalized()
	var point := at + Vector3.UP * 0.13 - tangent*0.042
	_quad(Transform3D(Basis(tangent*0.23, across*0.126, _eye.z),point),
			Color(Color("#65deff"),fade), BOLT, 0.0)


func end_view() -> void:
	# Hostile indicators reserve slots first, irrespective of effect quality.
	for light in _lights:
		var phase := float(light.age) / LIGHT_LIFE
		_quad(Transform3D(light.basis,light.at), light.colour, REFLECTION, phase)
	for hit in _bursts:
		var t := float(hit.age) / CONTACT_LIFE
		var ink: Color = hit.colour
		var glint := ink.lerp(IVORY, .72 * (1.0 - t))
		var travel := 1.0 - pow(1.0 - t, 2.5)
		var center := hit.at + Vector3.UP * (0.34*t - 0.49*t*t)
		var wide := 0.072 - 0.051*t
		var length := wide * (2.95 - 1.74*t)
		for i in hit.n:
			var heading := hit.directions[i]
			var dir := _eye.x * heading.x + _eye.y * heading.y
			var range_m := 0.24 + 0.051*(i%3)
			var point := center + dir * (0.068 + range_m * travel)
			var x := dir * length
			var y := _eye.z.cross(dir) * wide
			_quad(Transform3D(Basis(x,y,_eye.z),point),glint if i%2 else ink,CHIP,t)
	if _drawn != multimesh.visible_instance_count:
		multimesh.visible_instance_count = _drawn
		visible = _drawn > 0


func _quad(pose: Transform3D, dye: Color, kind: int, phase: float) -> void:
	if _drawn >= MAX_QUADS:
		return
	multimesh.set_instance_transform(_drawn, pose)
	multimesh.set_instance_color(_drawn,dye.srgb_to_linear())
	multimesh.set_instance_custom_data(_drawn,Color(float(kind),phase,0.0,1.0))
	_drawn += 1
