@tool
extends Node3D

const PLAYABLE_VILLAGE := "res://scenes/levels/village_greyford.tscn"

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	# The field renders this layout inside its HD-2D viewport.
	hide()
	if get_parent() == get_tree().root:
		_play_village_if_current.call_deferred()

func _play_village_if_current() -> void:
	if get_tree().current_scene == self:
		var error := get_tree().change_scene_to_file(PLAYABLE_VILLAGE)
		if error != OK:
			push_error("无法打开格雷弗德村庄：%s" % error_string(error))
