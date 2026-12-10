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


static func supports(id: String) -> bool:
	return id in IDS or id in Painter.QUALITY_IDS or id in [Painter.RUNE_ART.ID, Painter.CONTACT.ID, Painter.HAZARD.SPORE_FX]


func start(info: Dictionary) -> void:
	set_meta("skill_expansion_fx", true)
	set_meta("skill_id", info.skill_id)
	art.world = self
	art.setup(info)
	if not art.render(0.0):
		queue_free()


func _process(delta: float) -> void:
	if not art.render(delta):
		queue_free()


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
