extends Button
## The same keyboard action and drag gesture both route to the workbench inventory checks.
var material_id := ""
var drag_icon: Texture2D
var modifier := false
var tray := -1
var drop_material: Callable

func _get_drag_data(_at_position: Vector2) -> Variant:
	if disabled or material_id.is_empty() or tray >= 0:
		return null
	var card := TextureRect.new()
	card.texture = drag_icon
	card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card.size = Vector2(55,55)
	card.position = -card.size * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var preview := Control.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(card)
	set_drag_preview(preview)
	if modifier:
		return {"workbench_modifier":material_id}
	return {"workbench_material":material_id}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return not disabled and tray >= 0 and data is Dictionary and data.has("workbench_modifier" if modifier else "workbench_material")

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if drop_material.is_valid() and _can_drop_data(_at_position,data):
		if modifier:
			drop_material.call(String(data.workbench_modifier))
			return
		drop_material.call(tray,String(data.workbench_material),data.get("release_at",Vector2.INF))
