extends Button
## The same keyboard action and drag gesture both route to the workbench inventory checks.
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
var material_id := ""
var tray := -1
var drop_material: Callable
var marked := false:
	set(value):
		if marked != value:
			marked = value
			queue_redraw()

func _draw() -> void:
	if not ART.enabled():
		return
	if has_focus() or marked:
		ART.diamond(self, Vector2(9.0, roundf(size.y * 0.5)), 4, ART.FOLIO.GOLD if has_focus() else ART.FOLIO.MINT)
	if marked:
		draw_line(Vector2(4, size.y - 2), size - Vector2(4, 2), ART.FOLIO.MINT, 2.0)

func _get_drag_data(_at_position: Vector2) -> Variant:
	if disabled or material_id.is_empty() or tray >= 0:
		return null
	var card := Button.new()
	card.text = tooltip_text.get_slice(" · ",0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ART.enabled():
		card.icon = ART.ingredient(material_id)
		card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		card.add_theme_stylebox_override("normal", ART.FOLIO.plate(ART.FOLIO.INK, ART.FOLIO.GOLD))
		card.add_theme_color_override("font_color", ART.FOLIO.PAPER)
	set_drag_preview(card)
	return {"workbench_material":material_id}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return not disabled and tray >= 0 and data is Dictionary and data.has("workbench_material")

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if drop_material.is_valid() and _can_drop_data(_at_position,data):
		drop_material.call(tray,String(data.workbench_material))
