extends VBoxContainer
## Edits a private copy of one choice until the player uses it for this departure.
signal accepted(key: String, value: String)
signal dismissed

const TALENTS := preload("res://scripts/talents/talent_service.gd")
const SKILLS := preload("res://data/skills/skill_data.gd")
const ICONS := {
	"starfire": preload("res://ui/skill_alchemy/starfire.svg"),
	"tide": preload("res://ui/skill_alchemy/tide.svg"),
	"crystal_core": preload("res://ui/skill_alchemy/crystal_core.svg"),
	"aether": preload("res://ui/skill_alchemy/aether.svg"),
}
const EXAMPLES := {"starfire": "sk_blast_flask", "tide": "sk_corrosive_flask",
	"crystal_core": "sk_obsidian_blade", "aether": "sk_soul_needle"}

var choice_key := ""
var selection := ""
var filter_key := ""
var spec_rank := 0
var compact := false
var heading := Label.new()
var filters := HBoxContainer.new()
var options := GridContainer.new()
var description := Label.new()
var scroll := ScrollContainer.new()
var apply_button := Button.new()
var cancel_button := Button.new()

func _ready() -> void:
	add_theme_constant_override("separation", 7)
	heading.add_theme_font_size_override("font_size", 22)
	add_child(heading)
	add_child(filters)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.add_theme_constant_override("h_separation", 8)
	options.add_theme_constant_override("v_separation", 5)
	scroll.add_child(options)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.y = 48
	add_child(description)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	add_child(footer)
	cancel_button.text = "取消"
	cancel_button.pressed.connect(func(): dismissed.emit())
	footer.add_child(cancel_button)
	apply_button.text = "使用本次设置"
	apply_button.pressed.connect(func(): accepted.emit(choice_key, selection))
	footer.add_child(apply_button)
	for key: String in TALENTS.ATTRIBUTE_NAMES:
		var button := Button.new()
		button.text = "全部" if key.is_empty() else str(TALENTS.ATTRIBUTE_NAMES[key])
		button.toggle_mode = true
		button.set_meta("key", key)
		button.pressed.connect(_filter.bind(key))
		filters.add_child(button)

func open_choice(key: String, value: String, rank: int) -> void:
	choice_key = key
	selection = value
	spec_rank = rank
	filter_key = ""
	heading.text = "选择本局属性" if key == "attribute" else "选择起手技能 · 入场免费装备 1 级"
	filters.visible = key == "opening_skill"
	show()
	set_compact(compact)
	_filter("")
	var initial := options.get_child(0) as Button
	for button: Button in options.get_children():
		if button.get_meta("key") == selection:
			initial = button
			break
	initial.grab_focus()

func set_compact(value: bool) -> void:
	compact = value
	options.columns = 2 if compact else (5 if choice_key == "attribute" else 4)

func _filter(key: String) -> void:
	filter_key = key
	for button: Button in filters.get_children():
		button.set_pressed_no_signal(button.get_meta("key") == key)
	for old in options.get_children():
		options.remove_child(old)
		old.queue_free()
	if choice_key == "attribute":
		for attr: String in TALENTS.ATTRIBUTE_NAMES:
			_option(attr, str(TALENTS.ATTRIBUTE_NAMES[attr]), attr)
	else:
		_option("", "不预选", "")
		for skill: Dictionary in SKILLS.ROWS:
			if key.is_empty() or skill.attribute == TALENTS.ATTRIBUTE_NAMES[key]:
				var attr: String = TALENTS.ATTRIBUTE_NAMES.find_key(skill.attribute)
				_option(str(skill.id), str(skill.name), attr)
	scroll.scroll_vertical = 0
	_update_selection()

func _option(key: String, label: String, attr: String) -> void:
	var button := Button.new()
	button.name = "Choice_" + ("free" if key.is_empty() else key)
	button.tooltip_text = _choice_description(key)
	button.set_meta("key", key)
	button.set_meta("label", label)
	button.toggle_mode = true
	button.icon = ICONS.get(attr)
	button.add_theme_constant_override("icon_max_width", 20)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 35
	button.pressed.connect(_choose.bind(key))
	options.add_child(button)

func _choose(key: String) -> void:
	selection = key
	_update_selection()

func _update_selection() -> void:
	for button: Button in options.get_children():
		var chosen: bool = button.get_meta("key") == selection
		button.set_pressed_no_signal(chosen)
		button.text = ("%s　✓" if chosen else "%s") % button.get_meta("label")
	description.text = _choice_description(selection)

func _choice_description(key: String) -> String:
	if choice_key == "attribute":
		if key.is_empty():
			return "自由　　各系新技能按原权重抽取。"
		var example := SKILLS.by_id(StringName(EXAMPLES[key]))
		return "%s　　示例：%s\n炼制新技能时更容易出现本系技能，抽取权重 ×%.2f。" % [
			TALENTS.ATTRIBUTE_NAMES[key], example.name, TALENTS.specialization_weight(spec_rank)]
	if key.is_empty():
		return "不预选　　空出起手技能槽，照常以魔法弹出战。"
	var skill := SKILLS.by_id(StringName(key))
	return "%s · %s　　Lv.1 冷却 %.2f 秒\n%s" % [
		skill.name, skill.attribute, skill.cooldowns[0], UpgradeManager.new_skill_effect(skill)]
