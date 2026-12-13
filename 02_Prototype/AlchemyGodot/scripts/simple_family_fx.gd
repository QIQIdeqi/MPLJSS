extends Node3D
## The arena and the HD field project the same PixelFX animation onto combat coordinates.

const Painter := preload("res://scripts/simple_family_painter.gd")
const IDS := [
	"sk_carbon_paper", "sk_furnace_lens", "combo_louver_lamp",
	"sk_condensing_tube", "sk_wash_bottle", "sk_flow_baffle", "combo_rain_rack", "combo_sluice_gate",
	"sk_crystal_spring", "sk_rift_wedge", "combo_tilting_slab",
	"sk_effigy_wax", "sk_tuning_fork", "combo_soul_record",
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
	var at: Vector2 = art.source
	var lift := 1.0
	if winding and is_instance_valid(art.state.get("source_body")):
		at = art.state.source_body.position
	elif art.event_name == "ultimate_tide":
		var axis := art._axis()
		at += Vector2(axis.x, axis.z) * float(art.state.reach) * lerpf(-0.60, 0.80, smoothstep(0.0, 0.72, phase))
	elif art.event_name == "ultimate_aether":
		lift = 1.75
	resonance_light.position = Vector3(at.x * 0.01, lift+art.floor_elevation(at)*0.01, at.y * 0.01)
	var amplitude := smoothstep(0.0, 1.0, phase) * 0.7 if winding else pow(1.0 - phase, 2.0) * 2.4
	resonance_light.light_energy = amplitude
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
