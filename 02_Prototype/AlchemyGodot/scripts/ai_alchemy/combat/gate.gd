extends "res://scripts/boss_gate_hud.gd"
## 首领战后仍走原有的门、距离、指示器与交互。只替换独立探索的目的地。
func _process(delta: float) -> void:
	if not is_instance_valid(field) or not field.victory_return_gate:
		super._process(delta)
		return
	visible = field.stage_active and field.portal_ready
	if not visible or field.world_controls_blocked() or get_tree().paused or field.story_leave_busy or field.victory_summary_open() or field._story_queue_overlay_open():
		hide_guidance()
		return
	var label := "返回书页"
	var intent := {"id":"return_gate","label":label,"point":field.portal_position,"height":0.65,"y_offset":0.0} if field.can_interact_with_victory_gate() else {}
	guide.present(field,field.portal_position,label,intent,1.58,-18.0)
	door_marker = guide.edge_point
	focus = door_marker if door_marker.is_finite() else project_point(field.portal_position,0.80)
	arrival.hide()
	queue_redraw()
