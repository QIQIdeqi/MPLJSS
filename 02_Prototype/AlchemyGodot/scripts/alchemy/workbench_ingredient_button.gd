extends Button
## The same keyboard action and drag gesture both route to the workbench inventory checks.
var material_id := ""
var tray := -1
var drop_material: Callable

func _get_drag_data(_at_position: Vector2) -> Variant:
	if disabled or material_id.is_empty() or tray >= 0:
		return null
	var card := Button.new()
	card.text = tooltip_text.get_slice(" · ",0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_drag_preview(card)
	return {"workbench_material":material_id}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return not disabled and tray >= 0 and data is Dictionary and data.has("workbench_material")

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if drop_material.is_valid() and _can_drop_data(_at_position,data):
		drop_material.call(tray,String(data.workbench_material))
