extends Control

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
var caption := Label.new()
var progress := ColorRect.new()
var meter_fill := ColorRect.new()
var frames: Array[Panel] = []
var styles: Array[StyleBoxFlat] = []
var last_beat := -1
var last_group := ""
var pulse := 0.0

func setup(hud: Control) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(-135, 74)
	size = Vector2(475, 28)
	add_child(caption)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.size = Vector2(size.x, 20)
	caption.add_theme_font_size_override("font_size", 14)
	caption.add_theme_color_override("font_color", Color("#fae5b5"))
	caption.add_theme_constant_override("outline_size", 4)
	caption.add_theme_color_override("font_outline_color", Color("#27271e"))
	add_child(progress)
	progress.position = Vector2(150, 22)
	progress.size = Vector2(175, 4)
	progress.color = Color("#373931")
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter_fill.color = Color("#cca962")
	meter_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_child(meter_fill)
	var legend := hud.get_node("Right/ControlsLegend")
	legend.get_node("Key2").show()
	legend.get_node("KeyText2").text = "Q"
	legend.get_node("Action2").text = "符文"
	for i in 6:
		var slot: TextureRect = hud.get_node("Bottom/Slot%d" % i)
		var rank: Label = hud.get_node("Bottom/Level%d" % i)
		var icon: TextureRect = hud.get_node("Bottom/Icon%d" % i)
		if i == 5:
			slot.hide()
			rank.hide()
			icon.hide()
			continue
		slot.position.x += 27.0
		icon.position.x += 27.0
		rank.position.x += 27.0
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		var border := Panel.new()
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(border)
		border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var style := StyleBoxFlat.new()
		style.draw_center = false
		style.set_corner_radius_all(4)
		border.add_theme_stylebox_override("panel", style)
		frames.append(border)
		styles.append(style)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rank.mouse_filter = Control.MOUSE_FILTER_IGNORE

func refresh(hud: Control, battle, delta: float) -> void:
	var selected: Array = battle.last.get("members", [])
	if last_beat != battle.beat:
		last_beat = battle.beat
		var word := ",".join(selected)
		pulse = 0.85 if word != last_group else 0.32
		last_group = word
	pulse = maxf(0, pulse - delta)
	var names := PackedStringArray()
	for id in selected:
		names.append(CATALOG.title(id))
	caption.text = "首次反应　%.1f 秒" % (6.0 - battle.elapsed) if names.is_empty() else "%s　·　%s" % [battle.last.label, "、".join(names)]
	progress.visible = not battle.active.is_empty()
	if battle.planned.is_empty():
		var slots: Array = battle.runes.slots.get("magic_bolt", [])
		caption.text = "魔法弹　十纹 %d/10" % (slots.size() - slots.count("")) if slots.size() == 10 else "魔法弹"
	if hud.field.talent_run.ranks.get("c5", 0):
		caption.text += "　◇ 回生 %d/1" % (0 if hud.field.talent_run.revived else 1)
	meter_fill.size = Vector2(progress.size.x * clampf(battle.elapsed / 6.0, 0.0, 1.0), progress.size.y)
	for i in frames.size():
		var slot: Control = hud.get_node("Bottom/Slot%d" % i)
		var id := String(battle.planned[i]) if i < battle.planned.size() else ""
		frames[i].visible = not id.is_empty()
		if id.is_empty():
			continue
		var mark: Dictionary = QUALITY.MARKS[StringName(CATALOG.quality(id))]
		var active: bool = i < battle.active.size()
		styles[i].border_color = (mark.edge as Color).lightened(0.45 * pulse if selected.has(id) else 0.0)
		styles[i].set_border_width_all(3 if selected.has(id) else 1)
		slot.modulate.a = 1.0 if active else 0.55
		var rank_label: Label = hud.get_node("Bottom/Level%d" % i)
		rank_label.text = "" if active else "Lv.%d 启用" % i
		slot.tooltip_text = "%s　%s · %s%s" % [CATALOG.title(id), CATALOG.FAMILY_NAMES[CATALOG.family(id)], mark.label,
			"　参与本轮强化" if selected.has(id) else ("" if active else "　角色%d级启用" % i)]
		if active:
			var detail: String = hud.field.alchemy_system.skills.quality_status(id)
			if not detail.is_empty():
				slot.tooltip_text += "\n" + detail
