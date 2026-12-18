extends CanvasLayer

signal closed
const TALENTS := preload("res://scripts/talents/talent_service.gd")
const VIEW := preload("res://scripts/talents/star_chart_view.gd")
const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const FOLIO := preload("res://scripts/hd2d/talents/folio.gd")
const RANKS := ["0", "Ⅰ", "Ⅱ", "Ⅲ"]
@onready var _graph: VIEW = $Overlay/Layout/Body/Map/Graph
@onready var _gold: Label = $Overlay/Layout/Header/Gold
@onready var _back: Button = $Overlay/Layout/Header/Back
@onready var _tag: Label = $Overlay/Layout/Body/Details/Scroll/Content/Tag
@onready var _title: Label = $Overlay/Layout/Body/Details/Scroll/Content/Name
@onready var _summary: Label = $Overlay/Layout/Body/Details/Scroll/Content/Summary
@onready var _description: Label = $Overlay/Layout/Body/Details/Scroll/Content/Description
@onready var _requirement: Label = $Overlay/Layout/Body/Details/Scroll/Content/Requirement
@onready var _status: Label = $Overlay/Layout/Body/Details/Scroll/Content/Status
@onready var _purchase: Button = $Overlay/Layout/Body/Details/Scroll/Content/Purchase
@onready var _feedback: Label = $Overlay/Layout/Body/Details/Scroll/Content/Feedback
var _service: TALENTS
var _selected := "root"
var _states := {}
var _quote := {}
var _confirming := false
var _shown_rank := 0
var _can_edit := false
var _folio: FOLIO
var _paths:=VBoxContainer.new()
const PATHS:=[
	["生存","c3","c5","c7"],
	["招式","c2","c1","c4","c6","c8","c9","c10"],
	["炼金","w1","w2","w3","w4","w5","w6","w7","w8","w9","w10"]
]

func _ready() -> void:
	hide()
	_back.pressed.connect(_exit)
	_purchase.pressed.connect(_on_purchase)
	# Put the action before the long description so it remains reachable at 720p.
	var content := _purchase.get_parent()
	content.move_child(_purchase, _description.get_index())
	content.move_child(_feedback, _purchase.get_index()+1)
	_graph.selected.connect(_select_node)
	var fit := Button.new()
	fit.name = "Overview"
	fit.text = "全景"
	fit.custom_minimum_size.x = 78
	fit.pressed.connect(_graph.fit)
	var header := _back.get_parent()
	header.add_child(fit)
	header.move_child(fit,_back.get_index())
	_paths.name="StarPaths"
	content.add_child(_paths)
	content.move_child(_paths,_description.get_index())
	for row in PATHS:
		var action:=Button.new()
		_paths.add_child(action)
		action.name=row[0]
		action.custom_minimum_size.y=38
		FOLIO.F.action(action)
		action.add_theme_font_size_override("font_size",15)
		action.pressed.connect(_preview.bind(action))
	if DIRECTION.enabled():
		_folio = FOLIO.new()
		_folio.install(self, fit)
		return
	FOLIO.F.veil($Overlay)
	FOLIO.F.action(fit)
	FOLIO.F.action(_purchase, true)
	_back.get_node("Background").hide()
	FOLIO.F.action(_back)
	var panel := StyleBoxFlat.new()
	panel.bg_color = FOLIO.F.INK
	panel.set_border_width_all(1)
	panel.border_color = Color("#665b46")
	$Overlay/Layout/Body/Details/Background.hide()
	$Overlay/Layout/Body/Details.add_theme_stylebox_override("panel",panel)
	_feedback.add_theme_color_override("font_color",VIEW.GOLD)

func setup(service: TALENTS) -> void:
	_service = service
	_can_edit = _service.migrate_in_village()

func open() -> void:
	if not _service: return
	_can_edit = _service.migrate_in_village()
	_selected = "root"
	_confirming = false
	_tell(_service.migration_status)
	_graph.fit()
	show()
	_refresh()
	_graph.grab_focus()

func close() -> void:
	if not visible: return
	if _confirming:
		_confirming = false
		_tell("")
		_refresh()
	elif _selected != "root":
		_select_node("root")
	else:
		_exit()

func _exit() -> void:
	hide()
	closed.emit()

func _tell(message: String) -> void:
	_feedback.text = message if _can_edit else _service.migration_status
	_feedback.visible = not _feedback.text.is_empty()

func _select_node(id: String) -> void:
	_selected = id
	_confirming = false
	_tell("")
	_refresh()

func _preview(action:Button) -> void:
	if _selected=="root" and action.has_meta("target"):
		_select_node(action.get_meta("target"))

func _suggest() -> void:
	var any:=false
	for i in PATHS.size():
		var row:Array=PATHS[i]
		var action:=_paths.get_child(i) as Button
		action.hide()
		for id in row.slice(1):
			if _states[id].rank>0: continue
			var path:=_service.cheapest_route(id)
			if path.is_empty(): continue
			var difference:int=path.cost-_service.gold()
			var price:="差 %d 金"%difference if difference>0 else "%d 金可学"%path.cost
			action.text="%s · %s  /  %s"%[row[0],_states[id].title,price]
			action.tooltip_text=_states[id].description
			action.set_meta("target",id)
			action.show()
			any=true
			break
	_paths.visible=any

func _refresh() -> void:
	_states = _service.all_states()
	_quote = _service.cheapest_route(_selected)
	_graph.set_state(_states,_selected,_quote)
	var state: Dictionary = _states[_selected]
	_shown_rank = state.rank
	_gold.text = "金币 %d" % _service.gold()
	_title.text = state.title
	_description.text = state.description
	_tag.text = "共享阵心" if _selected == "root" else (("出战" if state.route == "combat" else "工房") + (" · 大节点" if state.large else " · 小节点"))
	_tag.add_theme_color_override("font_color",VIEW.GOLD if _selected == "root" else (VIEW.COPPER if state.route == "combat" else VIEW.JADE))
	if _folio:
		_folio.refresh(self, _selected, state)
	_paths.hide()
	if _selected == "root":
		_suggest()
		_summary.text = "已点亮 %d / 68" % _service.rank_snapshot().size()
		_description.text = "从相连的小星起步，沿明线点亮两系天赋。两色星路相接处可以换向。"
		_requirement.text = "灰星  未点亮\n银边  可购买\n铜色  出战已点亮\n青色  工房已点亮"
		_status.text = "选方向预览路线，不扣金币。" if _paths.visible else "拖动平移　滚轮缩放"
		if _paths.visible: _description.text="已算入沿途星点的花费。点星图也能自己选路。"
		_purchase.hide()
		return
	_summary.text = "等级 %s / %s" % [RANKS[state.rank],RANKS[state.max_rank]] if state.max_rank > 1 else ("已点亮" if state.rank else "未点亮")
	if state.max_rank > 1 and state.rank < state.max_rank:
		var values: Array = {"c1":["0 次","1 次","2 次","3 次"],"c7":["0 秒","0.5 秒","1 秒"],"w1":["0","5","10","15"]}[_selected]
		var unit := " 个百分点" if _selected == "w1" else ""
		_summary.text += "　%s → %s%s" % [values[state.rank],values[state.rank+1],unit]
	var place := "本次村庄可用" if _selected in ["w1","w2","w3","w5","w6","w9","w10"] else "下一次正式出战生效"
	_requirement.text = place
	_status.text = "已点满" if state.status == TALENTS.STATUS_MAXED else "本级花费　%d 金" % state.price
	if not _quote.is_empty() and _quote.path.size() > 1:
		var names := PackedStringArray()
		for id in _quote.path:
			names.append("%s %d" % [_states[id].title, _states[id].prices[0]])
		if _folio:
			_requirement.text += "\n最低投入　%d 金" % _quote.cost
			_folio.show_route(names, _quote.path, _states)
		else:
			_requirement.text += "\n\n最低投入　%d 金\n%s" % [_quote.cost," → ".join(names)]
	_purchase.visible = state.status != TALENTS.STATUS_MAXED
	_purchase.disabled = not _can_edit
	if not _can_edit:
		_purchase.text = "暂不能点亮"
		return
	if state.status == TALENTS.STATUS_LOCKED:
		_purchase.text = "确认整路点亮 · %d 金" % _quote.cost if _confirming else "预览整条路线"
		if _confirming:
			_purchase.disabled = not _can_edit or _quote.cost > _service.gold()
			_status.text = "还差 %d 金" % (_quote.cost - _service.gold()) if _quote.cost > _service.gold() else "同时点亮 %d 颗星" % _quote.path.size()
	elif state.status == TALENTS.STATUS_NO_GOLD:
		_purchase.text = "金币不足 · 还差 %d 金" % (state.price - _service.gold())
		_purchase.disabled = true
	else:
		_purchase.text = "%s · %d 金" % ["升级" if state.rank else "点亮",state.price]

func _input(event: InputEvent) -> void:
	if not visible: return
	# Rapid clicks or held Return must not buy the next rank or confirm a route.
	if _purchase.has_focus() and event.is_echo() and event.is_action_pressed("ui_accept", true):
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.double_click and _purchase.get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()
		_purchase.set_pressed_no_signal(false)

func _on_purchase() -> void:
	if not _can_edit: return
	var state: Dictionary = _states[_selected]
	if state.status == TALENTS.STATUS_LOCKED and not _confirming:
		_confirming = true
		_refresh()
		_tell("沿途已学星点免付。按 Esc 可取消。")
		return
	var result: StringName
	if _confirming:
		result = _service.purchase_route(_selected,_quote)
	else:
		result = _service.purchase(_selected, _shown_rank)
	_confirming = false
	_refresh()
	match result:
		TALENTS.STATUS_PURCHASED: _tell("%s已点亮。" % state.title if state.rank == 0 else "%s已升级。" % state.title)
		TALENTS.STATUS_STALE: _tell("路线或等级已变动，请重新核对。")
		TALENTS.STATUS_NO_GOLD: _tell("金币不足。")
		TALENTS.STATUS_SAVE_FAILED: _tell("存档未写入，金币和等级已还原。")
		_: _tell("当前无法购买。")
