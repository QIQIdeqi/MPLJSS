extends Control
## Five-slot battle HUD. The footer and the practice arena share the same rack.
const RACK := preload("res://ui/combat/apothecary_rack.gd")
const FOOTER := preload("res://ui/combat/apothecary_footer.tscn")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const GLINT := preload("res://ui/story_ui/q_level_glint.gd")

var rack := RACK.new()
var footer: Control
var pick: Button
var bag: Button
var bottle: Button
var context: Label
var xp: ProgressBar
var level_glint := GLINT.new()

static func place_rack(widget: Control) -> void:
	widget.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	widget.offset_left = -330.0
	widget.offset_right = 330.0
	widget.offset_top = -181.0
	widget.offset_bottom = -36.0

func setup(hud: Control) -> void:
	name = "ApothecaryHUD"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	rack.name = "ApothecaryRack"
	add_child(rack)
	place_rack(rack)
	footer = FOOTER.instantiate()
	add_child(footer)
	pick = footer.get_node("Runes")
	bag = footer.get_node("Bag")
	bottle = footer.get_node("Catalyst")
	context = footer.get_node("Context")
	xp = footer.get_node("Experience")
	pick.pressed.connect(hud.toggle_alchemy)
	bag.pressed.connect(hud.toggle_bag)
	bottle.pressed.connect(hud.open_catalyst)
	pick.add_child(level_glint)
	var legend := hud.get_node("Right/ControlsLegend")
	legend.get_node("Key2").show()
	legend.get_node("KeyText2").text = "Q"
	legend.get_node("Action2").text = "符文"

func refresh(hud: Control, battle, delta: float) -> void:
	var field = hud.field
	var available: bool = hud._skill_actions_available()
	rack.visible = hud.panel.is_empty() and not hud._another_modal_has_input()
	if rack.visible:
		rack.refresh(field, battle, delta)
	pick.disabled = not (available and field.can_open_skill_alchemy())
	bag.disabled = not available
	bag.text = "B  背包 · 素材 %d" % field._run_mat_total()
	bottle.visible = not battle.catalyst.is_empty()
	bottle.disabled = not available
	var pending: int = battle.runes.pending_count()
	pick.text = "Q  符文 ×%d" % pending if pending > 0 else "Q  符文"
	pick.tooltip_text = "有 %d 次符文选择" % pending if pending > 0 else "查看和调整已获符文"
	var spotlight: bool = not pick.disabled and pending > 0
	level_glint.update_glint(delta, spotlight, pending, 0.5 + 0.5 * sin(hud.skill_upgrade_pulse))
	var required: int = field.xp_needed()
	xp.max_value = required
	xp.value = field.xp
	footer.get_node("Level").text = "Lv.%d" % field.level
	footer.get_node("Experience/Value").text = "%d / %d" % [field.xp, required]
	var details := PackedStringArray()
	if battle.planned.is_empty():
		var sockets: Array = battle.runes.slots.get("magic_bolt", [])
		details.append("魔法弹%s　%d/%d" % [" · 十纹" if battle.runes.ten_bolt_slots else "",
				sockets.size() - sockets.count(""), sockets.size()])
	if field.talent_run.ranks.get("c5", 0):
		details.append("回生 %d/1" % (0 if field.talent_run.revived else 1))
	context.text = "　·　".join(details)
	context.visible = not details.is_empty()
