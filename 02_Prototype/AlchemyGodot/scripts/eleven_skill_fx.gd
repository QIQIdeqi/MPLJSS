extends Node3D

const Painter := preload("res://scripts/eleven_skill_painter.gd")
const IDS := [
	"combo_moth_lamp", "combo_hot_rivet", "combo_polarizer", "combo_crystal_rollers",
	"combo_copy_film", "combo_distilling_scales",
	"sk_magnesium_ribbon", "sk_cinder_moths", "sk_copper_stamp", "sk_ember_flail",
	"sk_iceland_prism", "sk_geode_jaws", "sk_mica_armor", "sk_sandcrystal_die",
	"sk_shadow_shuttle", "sk_wraith_whale", "sk_vital_scales",
]

var art := Painter.new()

static func supports(id: String) -> bool:
	return id in IDS

func start(info: Dictionary) -> void:
	art.world = self
	art.setup(info)
	if not art.render(0.0): queue_free()

func _process(delta: float) -> void:
	if not art.render(delta): queue_free()

static func start_canvas(parent: Node2D, info: Dictionary) -> void:
	if not is_instance_valid(parent): return
	var playback := CanvasPlayback.new()
	playback.set_meta("skill_expansion_fx", true)
	playback.set_meta("skill_id", info.skill_id)
	parent.add_child(playback)
	var worn_armor: bool = info.skill_id == "sk_mica_armor" and info.event in ["cast", "peel"]
	playback.z_index = 0 if worn_armor else 3
	playback.art.canvas = playback
	playback.art.setup(info)
	if not playback.art.render(0.0): playback.queue_free()

class CanvasPlayback extends Node2D:
	var art := Painter.new()

	func _process(delta: float) -> void:
		if not art.render(delta): queue_free()
