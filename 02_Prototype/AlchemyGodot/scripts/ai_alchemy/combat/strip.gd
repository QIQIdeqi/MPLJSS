extends Control
const ICON := preload("res://scripts/ai_alchemy/art/spell_art.gd")
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const F := preload("res://scripts/hd2d/folio.gd")
var host
var _ink
var _trial := false
var _stats: Label
var _cooldowns: Array[Label] = []
var _time := 0.0

func setup(field, runtime, trial: bool) -> void:
	host = field
	_ink = runtime
	_trial = trial
	name = "InkStrip"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = F.theme()
	var y := 24 if trial else 14
	var w := 378 if trial else 254
	var panel := Panel.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", F.box(Color("#211819e6"),Color("#be9157"),7))
	add_child(panel)
	panel.position = Vector2(24,y) if trial else Vector2(24,539)
	panel.size = Vector2(w,115 if trial else 88)
	var heading := _label(panel, Vector2(13,5), Vector2(w - 26,24),17,F.HONEY)
	heading.text = "AI 炼金  ·  木桩试放" if trial else "AI 炼金   ·   %d / 5" % _ink.slots.size()
	var row := HBoxContainer.new()
	panel.add_child(row)
	row.position = Vector2(12,34)
	row.add_theme_constant_override("separation",6)
	for i in _ink.slots.size():
		var s: Dictionary = _ink.slots[i].spec
		var icon := TextureRect.new()
		icon.texture_filter = TEXTURE_FILTER_NEAREST
		icon.texture = ICON.icon(s)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(41,41)
		icon.mouse_filter = MOUSE_FILTER_STOP
		icon.tooltip_text = "%s · %s\n%s释放，冷却 %s 秒" % [s.name,P.SHAPES[s.shape],P.TRIGGERS[s.trigger],s.cooldown]
		row.add_child(icon)
		var cd := _label(icon,Vector2.ZERO,Vector2(41,41),16,F.PAPER)
		cd.add_theme_stylebox_override("normal",F.box(Color("#100d11b5"),Color.TRANSPARENT))
		cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cooldowns.append(cd)
	if trial:
		_stats = _label(panel,Vector2(13,81),Vector2(w-26,25),15,F.PAPER)
		if _ink.slots.size()==1:
			var title := _label(panel,Vector2(69,36),Vector2(w-76,40),19,F.MINT)
			title.text = _ink.slots[0].spec.name + "  ·  " + P.TRIGGERS[_ink.slots[0].spec.trigger]
		var help := _label(self,Vector2(200,590),Vector2(880,34),16,F.PAPER)
		help.text = "首发模拟触发条件，之后自动施放。试放关闭普攻与暴击，重置木桩会重新计数。"
		help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		help.add_theme_stylebox_override("normal",F.plate(Color("#1f1514da"),Color("#846849")))
		var buttons := HBoxContainer.new()
		buttons.name = "TrialActions"
		add_child(buttons)
		buttons.position = Vector2(263,635)
		buttons.add_theme_constant_override("separation",10)
		for count: int in [1,3,5]:
			_button(buttons,"Targets%d"%count,"%d 根木桩"%count,112,field.arrange.bind(count))
		_button(buttons,"Reset","再试一次  F5",165,func(): host.arrange(host.test_dummy_count))
		_button(buttons,"Back","返回魔法书  Esc",196,field.return_to_menu)
	elif _ink.slots.is_empty():
		_label(panel,Vector2(12,35),Vector2(225,33),16,F.PAPER).text = "空编成 · 魔法弹出战"
	if not trial:
		var back := _button(panel,"Back","返回书页",92,field.leave_run.bind(true))
		back.position = Vector2(152,3)
		back.custom_minimum_size.y = 26
		back.size = Vector2(92,26)
		back.add_theme_font_size_override("font_size",14)
		back.tooltip_text = "结束本次独立探索，返回魔法书。战役进度不受影响。"
	_refresh()

func _label(parent: Control, at: Vector2, area: Vector2, fs: int, ink: Color) -> Label:
	var text := Label.new()
	text.position = at
	text.size = area
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size",fs)
	text.add_theme_color_override("font_color",ink)
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.clip_text = true
	parent.add_child(text)
	return text

func _button(parent: Control, id: String, caption: String, w: int, action: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = caption
	b.custom_minimum_size = Vector2(w,42)
	b.focus_mode = FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _process(delta: float) -> void:
	_time += delta
	if _time < 0.06:
		return
	_time = 0
	if not _trial:
		visible = host.ended or (not host.world_controls_blocked() and host.is_inside_tree())
		if host.victory_return_gate or host.boss_death or is_instance_valid(host.boss_victory) or (is_instance_valid(host.topology_ui) and host.topology_ui.atlas):
			visible = false
	_refresh()

func _refresh() -> void:
	for i in _cooldowns.size():
		var left: float = _ink.slots[i].left
		_cooldowns[i].visible = left > 0
		_cooldowns[i].text = "%.1f" % left
	if _trial:
		var r: Dictionary = _ink.stats
		_stats.text = "施放 %d   命中 %d   伤害 %.1f   治疗 %.1f" % [r.casts,r.hits,r.damage,r.healing]
