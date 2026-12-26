extends CanvasLayer

const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const SKIN := preload("res://scripts/hd2d/skill_folio.gd")
const F := SKIN.F
const BOTTLE_NAMES := {"star":"星火", "tide":"潮汐", "crystal":"晶核", "aether":"以太", "wild":"全属性"}

var field
var message := Label.new()
var confirm := Button.new()
var discard := Button.new()
var asking_discard := false

static func present(owner: Node, source) -> bool:
	if owner.get_tree().paused or source.quality_battle == null or source.quality_battle.catalyst_preview().is_empty():
		return false
	var modal := new()
	modal.name = "CatalystPreview"
	modal.field = source
	modal.process_mode = Node.PROCESS_MODE_ALWAYS
	owner.add_child(modal)
	owner.get_tree().paused = true
	return true

func _ready() -> void:
	layer = 105
	var shade := ColorRect.new()
	F.veil(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	SKIN.install(shade)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pane := PanelContainer.new()
	SKIN.panel(pane, 24)
	pane.draw.connect(F.draw_frame.bind(pane))
	center.add_child(pane)
	var content := VBoxContainer.new()
	pane.add_child(content)
	content.custom_minimum_size.x = minf(480, maxf(230, get_viewport().get_visible_rect().size.x-94))
	content.add_theme_constant_override("separation",10)
	var data: Dictionary = field.quality_battle.catalyst_preview()
	var title := _line(content, BOTTLE_NAMES[data.type]+"催化液", 21)
	title.add_theme_color_override("font_color", Color("#f3d39a"))
	SKIN.heading(title, 24, "pot" if data.type == "wild" else data.type, 36)
	SKIN.rule(content)
	var target := String(data.target)
	if not target.is_empty():
		var grade: Dictionary = QUALITY.MARKS[SKILLS.quality(target)]
		var changes := HBoxContainer.new()
		content.add_child(changes)
		changes.add_child(SKIN.badge(SKIN.SPELLS.texture(data.source), 48))
		var change := _line(changes,"第五槽　%s → %s　%s" % [SKILLS.title(data.source),SKILLS.title(target),grade.label],19)
		change.add_theme_color_override("font_color",(grade.edge as Color).lightened(0.32))
		change.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		changes.add_child(SKIN.badge(SKIN.SPELLS.texture(target), 48))
		_line(content, SKILLS.TUNING[target].description)
		var resonance := _line(content, comparison(data.before,data.after))
		resonance.add_theme_color_override("font_color", F.HONEY)
		if REACTIONS.role(data.before)!=REACTIONS.role(data.after):
			_line(content, "原配方　"+REACTIONS.role(data.before).replace("\n","　"),15)
			_line(content, "换技后　"+REACTIONS.role(data.after).replace("\n","　"),15)
		else:
			_line(content, REACTIONS.role(data.after).replace("\n","　"),15)
		var result := str(data.after.description)
		if data.after.get("strong",false):
			result += "\n本轮强效 · "+REACTIONS.boost_text(data.after)
		_line(content, result)
		_line(content, "借用符文　%s\n暂时休眠　%s" % [_names(data.borrowed),_names(data.dormant)])
	content.add_child(message)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.text = "到下一轮共鸣结束时还原。" if data.usable else String(data.reason)
	var bar := HBoxContainer.new()
	content.add_child(bar)
	bar.add_child(confirm)
	confirm.name = "UseCatalyst"
	confirm.text = "使用"
	confirm.disabled = not data.usable
	confirm.pressed.connect(_use)
	var keep := Button.new()
	bar.add_child(keep)
	keep.text = "保留 [Esc]"
	keep.pressed.connect(dismiss)
	bar.add_child(discard)
	discard.text = "弃瓶"
	discard.pressed.connect(_discard)
	message.add_theme_color_override("font_color", F.GOLD)
	message.add_theme_font_size_override("font_size", 16)
	for action: Button in [confirm, keep, discard]:
		F.action(action, action == confirm)
		action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action.custom_minimum_size.y = 39
	keep.grab_focus()

func _line(parent: Control, value: String, points := 16) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", points)
	parent.add_child(label)
	return label

func _names(names: Array) -> String:
	return "无" if names.is_empty() else "、".join(names)

func _use() -> void:
	if field.use_resonance_catalyst():
		dismiss()
	else:
		message.text = String(field.quality_battle.catalyst_preview().get("reason","当前无法使用。"))
		confirm.disabled = true

func _discard() -> void:
	if asking_discard:
		field.discard_resonance_catalyst()
		dismiss()
		return
	asking_discard = true
	discard.text = "确认弃瓶"
	message.text = "弃瓶后本瓶消失。"

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()

static func comparison(before:Dictionary,after:Dictionary) -> String:
	if before.label==after.label and before.shape==after.shape:
		if before.shape=="221" and REACTIONS.role(before)!=REACTIONS.role(after):
			return "带队变化　%s → %s"%[REACTIONS.role(before).get_slice("带队",0),REACTIONS.role(after).get_slice("带队",0)]
		var note:="共鸣不变"
		if REACTIONS.role(before)!=REACTIONS.role(after):
			note="配方不变，换人收招" if after.shape=="32" else "配方不变，分工改变"
		return "%s　%s %s"%[note,after.label,REACTIONS.ratio(after)]
	return "共鸣　%s %s → %s %s"%[before.label,REACTIONS.ratio(before),after.label,REACTIONS.ratio(after)]

func dismiss() -> void:
	hide()
	get_tree().paused = false
	queue_free()
