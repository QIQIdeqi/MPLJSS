extends Control
## 主菜单上的独立工房。按“原始模式”回到先前的菜单，书页退出后不保留凭据。
signal closed
const UI := preload("res://scripts/ai_alchemy/book/widgets.gd")
const F := UI.F
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const C := preload("res://scripts/ai_alchemy/compiler.gd")
const ARCHIVE := preload("res://scripts/ai_alchemy/archive.gd")
const PRACTICE := preload("res://scripts/ai_alchemy/practice.gd")
const ART := preload("res://scripts/ai_alchemy/art/spell_art.gd")
const PREVIEW := preload("res://scripts/ai_alchemy/art/spell_preview.gd")
const LINK := preload("res://scripts/ai_alchemy/book/connection.gd")
const LIB := preload("res://scripts/ai_alchemy/book/library.gd")
const MODIFIERS := preload("res://scripts/ai_alchemy/book/modifiers.gd")
const TEXT := preload("res://scripts/ai_alchemy/book/describe.gd")
const NAV := preload("res://scripts/ai_alchemy/combat/route.gd")
const EXAMPLES := preload("res://scripts/ai_alchemy/book/samples.gd").PAGES
const HISTORY := 5
var archive := ARCHIVE.new()
var link: LINK
var modifiers: MODIFIERS
var _preferences: Button
var extra := {}
var library: LIB
var wish: TextEdit
var shape: OptionButton
var trigger: OptionButton
var effect: OptionButton
var ink_cost: OptionButton
var family := "star"
var _choices: Array[Button] = []
var _busy := false
var _disabled: Array[BaseButton] = []
var _initial := {}
var _save_path := ""
var _example := 0
var _variation := 0
var _selected := -1
var candidates: Array = []
var current := {}
var _pending_leave := false
var _preview: PREVIEW
var _icon: TextureRect
var _status: Label
var _service_label: Label
var _counter: Label
var _model_button: Button
var _generate: Button
var _shelf: Button
var _confirm: Button
var _equip: Button
var _info: Button
var _previous: Button
var _next: Button
var _source: Label
var _title: Label
var _motion: Label
var _stats: Label
var _rating: Label
var _meter: ProgressBar
var _ink: Label
var _slot_buttons: Array[Button] = []
var _guide: Window
var _leave: ConfirmationDialog
var _details: Window
var _detail_text: Label
var _scroll: ScrollContainer
var _elapsed := 0.0
var _launching := false
@onready var header: Control = $Pages/Header
@onready var left_page: Control = $Pages/Intent
@onready var right_page: Control = $Pages/Candidate
@onready var rack: Control = $Pages/Rack

func setup(state: Dictionary, menu_save_path: String) -> void:
	_initial = state
	_save_path = menu_save_path

# The offline fixture supplies its transport before entering the tree.
func _init() -> void:
	if not preload("res://scripts/ai_alchemy/access.gd").allowed(Engine.get_main_loop() as SceneTree):
		return
	link = LINK.new()
	modifiers = MODIFIERS.new()
	library = LIB.new()
	wish = TextEdit.new()
	_preview = PREVIEW.new()
	_icon = TextureRect.new()

func _ready() -> void:
	if preload("res://scripts/ai_alchemy/access.gd").block_scene(self):
		return
	archive.open()
	theme = F.theme()
	add_child(link)
	add_child(library)
	add_child(modifiers)
	modifiers.applied.connect(_set_extra)
	library.setup(archive)
	link.notice.connect(notify_user)
	link.pending.connect(_set_pending)
	link.changed.connect(_provider_label)
	link.transcript_ready.connect(_fill_transcript)
	link.result_ready.connect(_accept_generated)
	library.chosen.connect(_inspect)
	library.update.connect(func(message: String):
		_refresh()
		notify_user(message))
	_layout_header()
	_layout_input()
	_layout_candidate()
	_layout_rack()
	resized.connect(_fit)
	_fit()
	set_process(false)
	_restore()
	_provider_label()
	_refresh()
	if not archive.notice.is_empty():
		notify_user(archive.notice)
	_initial = {}

func _fit() -> void:
	var zoom := minf(size.x/1280.0,size.y/720.0)
	$Pages.scale = Vector2.ONE*zoom
	$Pages.position = ((size-Vector2(1280,720)*zoom)*0.5).round()

func _layout_header() -> void:
	var mark:=UI.label(header,"Mode","落笔成咒",Rect2(370,6,154,60),20,F.GOLD,true)
	mark.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	mark.draw.connect(func():
		mark.draw_rect(Rect2(Vector2.ZERO,mark.size),Color("#ffcf8420"))
		mark.draw_rect(Rect2(0,58,154,2),F.HONEY))
	_shelf = UI.button(header,"Library","藏书架",Rect2(526,6,166,60),library.open,Color.TRANSPARENT,F.PAPER)
	_model_button = UI.button(header,"Model","模型设置",Rect2(694,6,145,60),link.settings,Color.TRANSPARENT,F.PAPER)
	_disabled.append(UI.button(header,"Guide","指引",Rect2(841,6,103,60),_show_guide,Color.TRANSPARENT,F.PAPER))
	UI.button(header,"Original","原始模式  ›",Rect2(1095,15,148,40),_back,F.INK,F.PAPER)
	for button in [header.get_node("Guide"),_shelf,_model_button]:
		button.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	_disabled.append_array([_model_button,_shelf])
	_status = UI.label($Pages,"Status","",Rect2(48,589,1184,39),17,F.HONEY)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _layout_input() -> void:
	UI.label(left_page,"Heading","咒语",Rect2(0,1,214,39),27,UI.INK,true)
	_preferences = UI.button(left_page,"Preferences","更多偏好",Rect2(155,3,115,34),func(): modifiers.open(choices()),UI.PAPER,UI.FADED,16)
	_disabled.append(_preferences)
	_disabled.append(UI.button(left_page,"Example","换个示例",Rect2(280,3,107,34),_choose_example,UI.PAPER,UI.FADED,16))
	_disabled.append(UI.button(left_page,"Voice","语音输入",Rect2(397,3,103,34),link.speech,UI.PAPER,F.PAPER,16))
	wish.placeholder_text = "描述想要的技能，最多 240 字。"
	wish.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	wish.add_theme_font_size_override("font_size",19)
	for state: String in ["normal","focus","read_only"]:
		var style := F.plate(Color("#15111bb0"),UI.STROKE if state!="focus" else F.GOLD,15)
		style.content_margin_top=10
		style.content_margin_bottom=10
		wish.add_theme_stylebox_override(state,style)
	wish.add_theme_color_override("caret_color",UI.TEAL)
	wish.add_theme_color_override("font_color",UI.INK)
	wish.add_theme_color_override("font_readonly_color",UI.FADED)
	wish.add_theme_color_override("font_placeholder_color",UI.FADED)
	wish.add_theme_color_override("selection_color",Color("#58b2a45c"))
	UI.place(left_page,wish,"Wish",Rect2(0,50,500,99))
	wish.text_changed.connect(_count)
	_counter = UI.label(left_page,"Counter","",Rect2(383,149,117,28),14,UI.FADED)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.label(left_page,"Select","属性与配方",Rect2(1,151,281,32),19,UI.INK,true)
	for i in P.FAMILIES.size():
		var id: String = P.FAMILIES.keys()[i]
		var b := UI.button(left_page,id,P.FAMILIES[id],Rect2(127*i,190,119,50),_select_family.bind(id))
		b.icon = ART.icon({"family":id,"shape":["fan","chain","sigil","ward"][i],"motif":["star","crescent","shard","feather"][i]})
		b.texture_filter = TEXTURE_FILTER_NEAREST
		b.add_theme_constant_override("icon_max_width",33)
		b.add_theme_constant_override("h_separation",9)
		_choices.append(b)
		_disabled.append(b)
	shape = UI.option(left_page,"Shape","形态",Rect2(0,255,243,40),P.SHAPES)
	trigger = UI.option(left_page,"Trigger","发动",Rect2(257,255,243,40),P.TRIGGERS)
	effect = UI.option(left_page,"Effect","附效",Rect2(0,305,243,40),P.EFFECTS)
	ink_cost = UI.option(left_page,"Cost","墨量",Rect2(257,305,243,40),{1:"1 点 · 轻盈",2:"2 点 · 均衡",3:"3 点 · 浓缩"},false)
	ink_cost.tooltip_text = "编成共 10 墨。档位越高，单招可分配的强度越高。"
	_disabled.append_array([shape,trigger,effect,ink_cost])
	_service_label = UI.label(left_page,"Service","",Rect2(0,351,498,29),15,UI.FADED)
	_generate = UI.button(left_page,"Generate","请魔法书炼制",Rect2(0,387,281,47),_generate_or_cancel,UI.TEAL,F.PAPER,20)
	_generate.add_theme_font_override("font",F.display_font())
	var offline := UI.button(left_page,"Practice","离线试配 · 无模型",Rect2(295,387,205,47),_offline,UI.PAPER,UI.FADED,17)
	offline.tooltip_text = "只用本机固定规则，便于无模型时体验。"
	_disabled.append(offline)

func _layout_candidate() -> void:
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.texture_filter = TEXTURE_FILTER_NEAREST
	UI.place(right_page,_icon,"Icon",Rect2(5,4,50,50))
	_title = UI.label(right_page,"Name","",Rect2(73,0,338,34),24,UI.INK,true)
	_source = UI.label(right_page,"Source","",Rect2(74,32,334,28),15,UI.FADED)
	_previous = UI.button(right_page,"Previous","‹",Rect2(414,8,38,40),_browse.bind(-1),UI.PAPER,UI.INK,21)
	_next = UI.button(right_page,"Next","›",Rect2(462,8,38,40),_browse.bind(1),UI.PAPER,UI.INK,21)
	UI.place(right_page,_preview,"Preview",Rect2(0,67,500,175))
	_stats = UI.label(right_page,"Stats","",Rect2(0,245,500,34),19,UI.TEAL,true)
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_motion = UI.label(right_page,"Motion","",Rect2(0,277,500,60),17,UI.INK)
	_motion.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rating = UI.label(right_page,"Rating","",Rect2(0,340,218,26),15,UI.FADED)
	_meter = ProgressBar.new()
	_meter.step = 0.01
	_meter.show_percentage = false
	_meter.add_theme_stylebox_override("background",F.box(F.EDGE,Color.TRANSPARENT,4))
	_meter.add_theme_stylebox_override("fill",F.box(UI.TEAL,Color.TRANSPARENT,4))
	UI.place(right_page,_meter,"Budget",Rect2(0,368,265,6))
	_info = UI.button(right_page,"Details","查阅配方",Rect2(285,339,215,36),_show_details,UI.PAPER,UI.FADED,16)
	_disabled.append(_info)
	_disabled.append(UI.button(right_page,"Trial","木桩试放",Rect2(0,387,152,47),_launch.bind(true),UI.PAPER,F.PAPER,18))
	_confirm = UI.button(right_page,"Archive","确认归档",Rect2(164,387,167,47),_archive,UI.TEAL,F.PAPER,18)
	_equip = UI.button(right_page,"Equip","装备",Rect2(343,387,157,47),_equip_toggle,UI.PAPER,F.PAPER,18)

func _layout_rack() -> void:
	UI.label(rack,"Title","出战编成",Rect2(13,9,145,33),22,F.HONEY,true)
	_ink = UI.label(rack,"Ink","",Rect2(13,39,150,25),15,F.PAPER)
	for i in P.SLOTS:
		var b := UI.button(rack,"Slot%d"%i,"",Rect2(155+109*i,14,100,53),_slot.bind(i),F.DEEP,F.MUTED,16)
		b.texture_filter = TEXTURE_FILTER_NEAREST
		b.add_theme_constant_override("icon_max_width",37)
		_slot_buttons.append(b)
	UI.label(rack,"Mode","独立探索  ·  掉落不带回\n原始战役进度保留",Rect2(727,11,210,59),15,F.MUTED)
	_disabled.append(UI.button(rack,"Embark","前往无垠边野  ›",Rect2(943,15,188,51),_launch.bind(false),UI.TEAL,F.PAPER,18))

func _restore() -> void:
	if _initial.is_empty():
		if archive.entries.is_empty():
			_show_example(0)
		else:
			# 收藏不保存原文。不要把其他示例的咒语和固定条件显示在已恢复的配方旁。
			var last: Dictionary = archive.entries.back()
			_example = -1
			_apply_choices({"family":last.spec.family,"shape":"","status":"","trigger":"","cost":last.spec.cost})
			_count()
			_inspect(last)
			notify_user("收藏与编成已恢复，可离线试放和出战。想炼制变体，可查阅配方并沿用选项。")
		return
	link.model = _initial.model
	link.service = _initial.service
	candidates = _initial.items
	_selected = _initial.selected
	_variation = _initial.variation
	_example = _initial.example
	wish.text = _initial.wish
	_apply_choices(_initial.choice)
	_count()
	_present(candidates[_selected])
	notify_user("已返回魔法书。可继续炼制、确认归档或调整编成。")

func _show_example(index: int) -> void:
	var row: Dictionary = EXAMPLES[index]
	_apply_choices({"family":row.raw.family,"shape":"","status":"","trigger":"","cost":row.raw.cost})
	wish.text = row.wish
	_count()
	var sample := C.compile(row.raw)
	_add_candidate(sample,"sample",true)
	notify_user("预录样本由 Qwen3 4B 生成，本次未联网。可试放或归档样本，也可改写咒语重新炼制。")

func _choose_example() -> void:
	_example = (_example+1)%EXAMPLES.size()
	_show_example(_example)

func _select_family(value: String) -> void:
	family = value
	for b: Button in _choices:
		var chosen := String(b.name)==family
		UI.skin(b,UI.CHOSEN if chosen else UI.PAPER,F.PAPER if chosen else UI.INK,UI.STROKE,17)

func _count() -> void:
	_counter.text = "%d / %d" % [wish.text.length(),P.MAX_TEXT]
	_counter.add_theme_color_override("font_color",UI.FADED if wish.text.length()<=P.MAX_TEXT else Color("#ff997f"))

func _apply_choices(opts: Dictionary) -> void:
	_select_family(opts.family)
	UI.choose(shape,opts.shape)
	UI.choose(ink_cost,opts.cost)
	UI.choose(trigger,opts.trigger)
	UI.choose(effect,opts.status)
	_set_extra(opts)

func _set_extra(opts: Dictionary) -> void:
	extra = {}
	var lines := PackedStringArray()
	for key: String in P.EXTRA:
		if opts.get(key,"")!="":
			extra[key] = opts[key]
			lines.append("%s  %s"%[P.EXTRA[key],P.names(key)[opts[key]]])
	_preferences.text = "偏好 · %d 项" % extra.size() if extra else "更多偏好"
	_preferences.tooltip_text = "\n".join(lines) if extra else "指定选敌、尾声与绘制细节"
	UI.skin(_preferences,UI.CHOSEN if extra else UI.PAPER,F.PAPER if extra else UI.FADED,UI.STROKE,16)

func choices() -> Dictionary:
	var result := {"family":family,"shape":UI.pick(shape),"trigger":UI.pick(trigger),"status":UI.pick(effect),"cost":UI.pick(ink_cost)}
	result.merge(extra)
	return result

func _provider_label() -> void:
	_service_label.text = "模型  %s  ·  %s" % [P.SOURCES[link.service],link.model]
	_service_label.tooltip_text = _service_label.text

func _generate_or_cancel() -> void:
	if _busy:
		link.cancel()
		return
	link.ask(wish.text,choices(),_variation+1)

func _offline() -> void:
	var intent := LINK.INTENT.resolve(wish.text,choices())
	if intent.has("error"):
		notify_user(intent.error)
		return
	var choice: Dictionary=intent.options
	_variation += 1
	var result := C.compile(PRACTICE.draft(wish.text,choice,_variation),choice)
	_add_candidate(result,"practice")

func _accept_generated(text: String, source: String, opts: Dictionary) -> void:
	_variation += 1
	_add_candidate(C.from_text(text,opts),source)

func _fill_transcript(text: String) -> void:
	wish.text = text
	_count()
	wish.grab_focus()
	notify_user("已转写，请核对文字和所选条件。确认炼制前不会再次发送。")

func _add_candidate(item: Dictionary, source: String, demo := false) -> void:
	if item.has("error"):
		notify_user(item.error)
		return
	for i in candidates.size():
		var earlier: Dictionary = candidates[i]
		if earlier.id==item.id and earlier.source==source:
			_selected=i
			_present(earlier)
			notify_user("这份配方与之前的候选相同，已翻回该页。可以改写咒语或调整偏好。")
			return
	item.source = source
	item.demo = demo
	candidates.append(item)
	if candidates.size()>HISTORY:
		candidates.pop_front()
	_selected = candidates.size()-1
	_present(item)
	if not demo and source!="sample":
		notify_user("已完成%s。可查看实际配方和修正，试放后确认归档。最近五页可用箭头翻阅。" % ("离线规则试配" if source=="practice" else "模型炼制"))

func _present(entry: Dictionary) -> void:
	current = entry
	var s: Dictionary = entry.spec
	_icon.texture = ART.icon(s)
	_preview.set_spell(s)
	_title.text = s.name
	var start: String = P.SOURCES[entry.source]
	_source.text = "%s  ·  %s  ·  %s" % [start,P.FAMILIES[s.family],P.SHAPES[s.shape]]
	_stats.text = "%s    /    冷却 %s 秒    /    %d 墨" % ["治疗 %s"%s.heal if s.shape=="ward" else "总威力 %s"%s.power,s.cooldown,s.cost]
	_motion.text = TEXT.summary(s)
	_rating.text = "强度预算  %.2f / %.1f" % [entry.used,entry.limit]
	_meter.max_value = entry.limit
	_meter.value = entry.used
	_info.text = "查阅配方  ·  %d 处调整" % entry.repairs.size() if not entry.repairs.is_empty() else "查阅详细配方"
	_info.tooltip_text = TEXT.details(entry)
	_refresh()

func _browse(dir: int) -> void:
	_selected = clampi(_selected+dir,0,candidates.size()-1)
	_present(candidates[_selected])

func _inspect(record: Dictionary) -> void:
	var item := C.compile(record.spec)
	if not item.has("error"):
		_add_candidate(item,record.source)
		notify_user("右页显示收藏。查阅配方可沿用选项，左页文字保持不变。")

func _refresh() -> void:
	_previous.disabled = _selected<=0 or _busy
	_next.disabled = _selected>=candidates.size()-1 or _busy
	_shelf.text = "藏书架  ·  %d" % archive.entries.size()
	_ink.text = "%d / 5 招   %d / 10 墨" % [archive.slots.size(),archive.ink()]
	var saved := archive.index_of(current.id)>=0
	_confirm.disabled = _busy or saved or archive.locked
	_confirm.text = "已归档" if saved else ("归档此样本" if current.source=="sample" else "确认归档")
	_equip.disabled = _busy or not saved or archive.locked
	_equip.text = "卸下" if current.id in archive.slots else "装备"
	_generate.text = "取消请求" if _busy else ("再次炼制" if _variation else "请魔法书炼制")
	for i in P.SLOTS:
		var b := _slot_buttons[i]
		b.disabled = _busy
		if i < archive.slots.size():
			var record: Dictionary = archive.entries[archive.index_of(archive.slots[i])]
			b.icon = ART.icon(record.spec)
			b.text = "%d 墨" % record.spec.cost
			b.tooltip_text = "%s · 点击查看或卸下" % record.spec.name
			UI.skin(b,F.INK,F.HONEY,F.BRASS,15)
		else:
			b.icon = null
			b.text = "＋"
			b.tooltip_text = "从藏书架装备"
			UI.skin(b,Color.TRANSPARENT,F.MUTED,Color.TRANSPARENT,18)

func _archive() -> void:
	if _busy or _confirm.disabled:
		return
	var error := archive.add(current.spec,current.source)
	_refresh()
	notify_user(error if not error.is_empty() else "已归档。点「装备」加入出战编成，随时可从藏书架取用。")

func _equip_toggle() -> void:
	var error := archive.toggle(current.id)
	_refresh()
	notify_user(error if not error.is_empty() else ("已装备。可前往无垠边野实战，原版战役存档不受影响。" if current.id in archive.slots else "已卸下，咒语仍保留在藏书架。"))

func _slot(i: int) -> void:
	if i < archive.slots.size():
		_inspect(archive.entries[archive.index_of(archive.slots[i])])
	else:
		library.open()

func _show_guide() -> void:
	if not _guide:
		_guide = UI.modal(self,"Guide","星砂魔法书 · 使用指引",Vector2i(694,538))
		var chapters := [
			["不装模型，也能试放","点「换个示例」翻看预录的真实模型样本。离线试配只按固定规则组合。它们都不会发出请求。"],
			["让模型替你炼制","在模型设置中选择已安装的本机 Ollama 模型或个人 OpenAI API。描述希望的打法，选好属性和墨量。语音要先转写并校对。"],
			["先看配方，再做决定","手选条件优先。书中支持有限的攻击、控制与治疗组合。数值按预算校准，在配方页可看调整或沿用选项。用箭头比较最近五页。"],
			["木桩试放与独立探索","木桩首发模拟条件，不消耗材料。确认归档并装备后，在边野满足条件即自动施放。五个槽共十墨，符文强化魔法弹，探索掉落不带回。"]
		]
		for i in chapters.size():
			var y := 14 + 109*i
			UI.label(_guide,"Heading%d"%i,"%02d    %s"%[i+1,chapters[i][0]],Rect2(29,y,630,34),20,F.HONEY,true)
			var body := UI.label(_guide,"Body%d"%i,chapters[i][1],Rect2(30,y+33,630,66),17,F.PAPER)
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		UI.button(_guide,"Settings","模型设置",Rect2(30,466,224,44),_guide_settings,F.INK,F.PAPER)
		UI.button(_guide,"Done","回到魔法书",Rect2(272,466,391,44),_guide.hide,UI.TEAL,F.PAPER)
	_guide.popup_centered()

func _guide_settings() -> void:
	_guide.hide()
	link.settings()

func _reuse_choices() -> void:
	if _busy or current.is_empty():
		return
	_apply_choices(current.spec)
	_details.hide()
	wish.grab_focus()
	notify_user("已沿用配方选项和绘制偏好。请编辑咒语，数值与段数将在下次炼制时重新计算。")

func _show_details() -> void:
	if not _details:
		_details = UI.modal(self,"Recipe","魔法书 · 配方核对",Vector2i(650,497))
		_scroll = ScrollContainer.new()
		_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		UI.place(_details,_scroll,"Scroll",Rect2(27,16,596,399))
		_detail_text = UI.label(_scroll,"Description","",Rect2(0,0,561,400),17,F.PAPER)
		_detail_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_detail_text.custom_minimum_size.x = 556
		_detail_text.clip_text = false
		_detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_detail_text.add_theme_constant_override("line_spacing",6)
		UI.button(_details,"Dismiss","返回书页",Rect2(28,432,175,43),_details.hide,F.COPPER,F.PAPER)
		var reuse := UI.button(_details,"Reuse","沿用选项，回左页改写",Rect2(218,432,404,43),_reuse_choices,UI.TEAL,F.PAPER)
		reuse.tooltip_text = "将属性、形态、发动、附效、墨量和偏好套用到左页。保留已写文字，不发送请求。"
	_detail_text.text = TEXT.details(current)
	_details.popup_centered()
	_scroll.scroll_vertical=0

func _set_pending(working: bool) -> void:
	_busy = working
	_elapsed = 0.0
	set_process(working)
	for b: BaseButton in _disabled:
		b.disabled = working
	wish.editable = not working
	_refresh()

func _process(delta: float) -> void:
	_elapsed += delta
	_generate.text = "取消请求   ·   %d 秒" % int(_elapsed)

func notify_user(message: String) -> void:
	_status.text = message
	_status.tooltip_text = message

func _launch(trial: bool) -> void:
	if _launching or _busy:
		return
	var specs: Array = [current.spec] if trial else archive.loadout()
	var state := {"items":candidates,"selected":_selected,"choice":choices(),"variation":_variation,
		"wish":wish.text.left(P.MAX_TEXT),"example":_example,"model":link.model,"service":link.service,"menu_save_path":_save_path}
	_launching = true
	if not NAV.start(get_tree(),specs,state,trial):
		_launching = false
		notify_user("进入场景失败，请核对编成后再试。")

func _back() -> void:
	if _pending_leave or _launching:
		return
	var drafts := 0
	for candidate: Dictionary in candidates:
		if candidate.source!="sample" and archive.index_of(candidate.id)<0:
			drafts += 1
	if drafts==0 and not _busy:
		_leave_now()
		return
	if not _leave:
		_leave = ConfirmationDialog.new()
		_leave.name = "Leave"
		_leave.title = "返回原始模式"
		_leave.exclusive = true
		_leave.cancel_button_text = "留在书页"
		_leave.ok_button_text = "放弃并离开"
		_leave.confirmed.connect(_leave_now)
		add_child(_leave)
		F.attach_dialog(_leave)
	_leave.dialog_text = "离开将清除当前咒语和未归档的候选。\n已归档的技能和编成会保留。"
	if _busy:
		_leave.dialog_text += "\n请求还在进行，已发出的云端请求仍可能计费。"
	F.prepare_dialog(_leave)
	_leave.popup_centered()
	_leave.get_cancel_button().grab_focus()

func _leave_now() -> void:
	if _pending_leave or _launching:
		return
	_pending_leave = true
	if _busy:
		link.cancel()
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _busy:
			link.cancel()
		elif wish.has_focus():
			wish.release_focus()
		else:
			_back()
