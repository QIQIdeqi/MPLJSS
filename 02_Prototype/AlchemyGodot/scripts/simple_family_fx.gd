extends Node3D
## The arena and the HD field project the same PixelFX animation onto combat coordinates.

const Painter := preload("res://scripts/simple_family_painter.gd")
const IDS := [
	"sk_carbon_paper", "sk_furnace_lens", "combo_louver_lamp",
	"sk_condensing_tube", "sk_wash_bottle", "sk_flow_baffle", "combo_rain_rack", "combo_sluice_gate",
	"sk_crystal_spring", "sk_rift_wedge", "combo_tilting_slab",
	"sk_tuning_fork", "combo_soul_record",
]

var art := Painter.new()
var resonance_light: OmniLight3D


static func supports(id: String) -> bool:
	return id in IDS or id in Painter.QUALITY_IDS or id in [Painter.RUNE_ART.ID, Painter.CONTACT.ID, Painter.HAZARD.SPORE_FX, "resonance_ultimate_fx", "resonance_mixed_fx"]


func start(info: Dictionary) -> void:
	set_meta("skill_expansion_fx", true)
	set_meta("skill_id", info.skill_id)
	set_meta("event", info.event)
	art.world = self
	art.setup(info)
	if art.id == "resonance_ultimate_fx":
		var family := art.event_name.trim_prefix("ultimate_").trim_suffix("_windup")
		resonance_light = OmniLight3D.new()
		resonance_light.light_color = {"star":Color("#ff832f"), "tide":Color("#66e5d3"),
			"crystal":Color("#d9eee8"), "aether":Color("#ce93ff")}[family]
		resonance_light.light_specular = 0.28
		add_child(resonance_light)
	if not art.render(0.0):
		queue_free()
	elif resonance_light:
		_update_resonance_light()


func _process(delta: float) -> void:
	if not art.render(delta):
		queue_free()
	elif resonance_light:
		_update_resonance_light()

func _update_resonance_light() -> void:
	var phase := clampf(art.time / art.lifetime, 0.0, 1.0)
	var winding := art.event_name.ends_with("_windup")
	var family := art.event_name.trim_suffix("_windup")
	var at: Vector2 = art.source
	var lift := 1.0
	var reach := clampf(float(art.state.get("reach", 400.0)), 180.0, 820.0)
	var amplitude := smoothstep(0.0, 1.0, phase) * 0.42 if winding else pow(1.0 - phase, 2.0) * 1.48
	if (winding or family == "ultimate_aether") and is_instance_valid(art.state.get("source_body")):
		at = art.state.source_body.position
	if family == "ultimate_tide":
		# Stay under the curling front as it crosses the caster at beat zero.
		var axis := art._axis()
		var sweep := lerpf(-1.40, -0.10, phase * phase) if winding else lerpf(-0.10, 1.55, 1.0 - pow(1.0 - minf(1.0, phase * 1.55), 3.0))
		at += Vector2(axis.x, axis.z) * reach * sweep
	elif family == "ultimate_aether":
		lift = 0.81 if winding else lerpf(1.47, 0.67, smoothstep(0.28, 0.70, phase))
		if not winding:
			amplitude += 0.70 * smoothstep(0.37, 0.56, phase) * (1.0 - smoothstep(0.56, 0.85, phase))
	elif family == "ultimate_crystal" and not winding:
		amplitude += 0.55 * smoothstep(0.31, 0.39, phase) * (1.0 - smoothstep(0.39, 0.49, phase))
	resonance_light.position = Vector3(at.x * 0.01, lift + art.floor_elevation(at) * 0.01, at.y * 0.01)
	resonance_light.light_energy = amplitude * (0.40 if art.low_flash else 1.0)
	resonance_light.omni_range = 2.1 if winding else 4.8


static func start_canvas(parent: Node2D, info: Dictionary) -> void:
	if not is_instance_valid(parent):
		return
	var playback := CanvasPlayback.new()
	playback.set_meta("skill_expansion_fx", true)
	playback.set_meta("skill_id", info.skill_id)
	playback.set_meta("event", info.event)
	playback.z_index = 3
	parent.add_child(playback)
	playback.art.canvas = playback
	playback.art.setup(info)
	if not playback.art.render(0.0):
		playback.queue_free()


class CanvasPlayback extends Node2D:
	var art := Painter.new()

	func _process(delta: float) -> void:
		if not art.render(delta):
			queue_free()
