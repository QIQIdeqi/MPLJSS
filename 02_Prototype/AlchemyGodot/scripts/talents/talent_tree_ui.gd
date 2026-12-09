extends CanvasLayer

signal closed

const TALENTS := preload("res://scripts/talents/talent_service.gd")
const MAP_SIZE := Vector2(900, 620)
const MAP_CENTER := Vector2(450, 320)
const NODE_DISTANCES: Array[float] = [58.0, 94.0, 134.0, 172.0, 210.0, 250.0, 288.0, 326.0, 366.0, 402.0, 439.0, 477.0]
const SEALED_DISTANCES: Array[float] = [0.0, 62.0, 106.0, 150.0, 200.0]
const RANK_LABELS: Array[String] = ["0", "Ⅰ", "Ⅱ", "Ⅲ"]
const UNLIT := Color(0.075, 0.075, 0.075)
const MUTED := Color(0.43, 0.43, 0.43)
const INACTIVE_LINE := Color(0.25, 0.25, 0.25)
const LIT := Color(0.91, 0.91, 0.91)

@onready var _gold: Label = $Overlay/Layout/Header/Gold
@onready var _back: Button = $Overlay/Layout/Header/Back
@onready var _map: Panel = $Overlay/Layout/Body/Map
@onready var _graph: Control = $Overlay/Layout/Body/Map/Graph
@onready var _tag: Label = $Overlay/Layout/Body/Details/Scroll/Content/Tag
@onready var _title: Label = $Overlay/Layout/Body/Details/Scroll/Content/Name
@onready var _summary: Label = $Overlay/Layout/Body/Details/Scroll/Content/Summary
@onready var _description: Label = $Overlay/Layout/Body/Details/Scroll/Content/Description
@onready var _requirement: Label = $Overlay/Layout/Body/Details/Scroll/Content/Requirement
@onready var _status: Label = $Overlay/Layout/Body/Details/Scroll/Content/Status
@onready var _purchase: Button = $Overlay/Layout/Body/Details/Scroll/Content/Purchase
@onready var _feedback: Label = $Overlay/Layout/Body/Details/Scroll/Content/Feedback

var _service: TALENTS
var _routes: Array[Array] = []
var _route_labels: Array[Label] = []
var _node_buttons: Dictionary[StringName, Button] = {}
var _node_positions: Dictionary[StringName, Vector2] = {}
var _node_info: Dictionary[StringName, Dictionary] = {}
var _selected := TALENTS.ROOT_ID
var _displayed_rank := 0


func _ready() -> void:
	hide()
	_back.pressed.connect(close)
	_purchase.pressed.connect(_on_purchase)
	_map.resized.connect(_fit_graph)
	_graph.draw.connect(_draw_graph)
	_fit_graph()


func setup(service: TALENTS) -> void:
	_service = service
	_routes = [_service.ordered_ids(TALENTS.COMBAT), _service.ordered_ids(TALENTS.WORKSHOP)]
	_add_node(TALENTS.ROOT_ID, MAP_CENTER, 48.0, "阵心")
	_add_caption("阵心", Rect2(296, 329, 120, 24), 18, HORIZONTAL_ALIGNMENT_RIGHT)
	for route_index in _routes.size():
		var sign_x := -1.0 if route_index == 0 else 1.0
		var direction := Vector2(0.83 * sign_x, -0.55).normalized()
		var route := _routes[route_index]
		var label_x := 34.0 if route_index == 0 else 606.0
		_route_labels.append(_add_caption("", Rect2(label_x, 7, 260, 28), 21))
		for i in route.size():
			var id: StringName = route[i]
			var data := _service.node_info(id)
			var point := MAP_CENTER + direction * NODE_DISTANCES[i]
			var is_large: bool = data.large
			_add_node(id, point, 38.0 if is_large else 24.0, data.title)
			if is_large:
				# The two innermost captions face away from the shared center.
				var near_center := i == 2
				var caption_on_right := (route_index == 0) != near_center
				var caption_x := point.x + 27.0 if caption_on_right else point.x - 167.0
				var caption_y := point.y + 4.0 if near_center else point.y - 14.0
				var alignment := HORIZONTAL_ALIGNMENT_LEFT if caption_on_right else HORIZONTAL_ALIGNMENT_RIGHT
				_add_caption(data.title, Rect2(caption_x, caption_y, 140, 28), 17, alignment)
		_link_route_focus(route, route_index == 0)
	_add_node(TALENTS.SEALED_ID, MAP_CENTER + Vector2.DOWN * SEALED_DISTANCES[-1], 40.0, "未开放路线")
	_add_caption("未开放路线", Rect2(330, 545, 240, 26), 18, HORIZONTAL_ALIGNMENT_CENTER)
	_add_caption("实心 已学习     白边 可学习     灰边 前置锁定", Rect2(20, 584, 860, 25), 16, HORIZONTAL_ALIGNMENT_CENTER, Color(0.76, 0.76, 0.76))
	var root_button := _node_buttons[TALENTS.ROOT_ID]
	var sealed_button := _node_buttons[TALENTS.SEALED_ID]
	root_button.focus_neighbor_left = root_button.get_path_to(_node_buttons[_routes[0][0]])
	root_button.focus_neighbor_right = root_button.get_path_to(_node_buttons[_routes[1][0]])
	root_button.focus_neighbor_bottom = root_button.get_path_to(sealed_button)
	sealed_button.focus_neighbor_top = sealed_button.get_path_to(root_button)
	_refresh()


func open() -> void:
	if not is_instance_valid(_service):
		return
	_selected = TALENTS.ROOT_ID
	_feedback.text = ""
	show()
	_refresh()
	_node_buttons[_selected].grab_focus()


func close() -> void:
	if visible:
		hide()
		closed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not _purchase.is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
		var local_event := _purchase.make_input_local(event) as InputEventMouseButton
		if Rect2(Vector2.ZERO, _purchase.size).has_point(local_event.position):
			get_viewport().set_input_as_handled()
	elif _purchase.has_focus() and event.is_echo() and event.is_action_pressed("ui_accept", true):
		get_viewport().set_input_as_handled()


func _fit_graph() -> void:
	var style := _map.get_theme_stylebox("panel")
	var available := _map.size - style.get_minimum_size()
	var zoom := maxf(0.01, minf(available.x / MAP_SIZE.x, available.y / MAP_SIZE.y))
	_graph.scale = Vector2.ONE * zoom
	_graph.position = style.get_offset() + (available - MAP_SIZE * zoom) * 0.5


func _add_node(id: StringName, point: Vector2, size_px: float, title: String) -> void:
	var button := Button.new()
	button.name = id
	button.theme_type_variation = &"TalentMapButton"
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = title
	_graph.add_child(button)
	var extent := Vector2.ONE * (size_px + 8.0)
	button.size = extent
	button.position = point - extent / 2.0
	button.focus_entered.connect(_select_node.bind(id))
	button.pressed.connect(_select_node.bind(id))
	button.mouse_entered.connect(_graph.queue_redraw)
	button.mouse_exited.connect(_graph.queue_redraw)
	_node_buttons[id] = button
	_node_positions[id] = point


func _add_caption(value: String, rect: Rect2, font_size: int, alignment := HORIZONTAL_ALIGNMENT_LEFT, color := LIT) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_graph.add_child(label)
	label.position = rect.position
	label.size = rect.size
	return label


func _link_route_focus(route: Array, left_route: bool) -> void:
	for i in route.size():
		var button := _node_buttons[route[i]]
		var inward := _node_buttons[TALENTS.ROOT_ID if i == 0 else route[i - 1]]
		var outward := _node_buttons[route[i + 1]] if i + 1 < route.size() else button
		button.focus_neighbor_top = button.get_path_to(outward)
		button.focus_neighbor_bottom = button.get_path_to(inward)
		button.focus_neighbor_left = button.get_path_to(outward if left_route else inward)
		button.focus_neighbor_right = button.get_path_to(inward if left_route else outward)


func _select_node(id: StringName) -> void:
	if id == _selected:
		return
	_selected = id
	_feedback.text = ""
	_refresh_details()
	_graph.queue_redraw()


func _refresh() -> void:
	_gold.text = "金币 %d" % _service.gold()
	_node_info[TALENTS.ROOT_ID] = _service.node_info(TALENTS.ROOT_ID)
	_node_info[TALENTS.SEALED_ID] = _service.node_info(TALENTS.SEALED_ID)
	for i in _routes.size():
		var learned := 0
		for id: StringName in _routes[i]:
			var data := _service.node_info(id)
			_node_info[id] = data
			if data.rank > 0:
				learned += 1
		var route_name := "出战" if i == 0 else "工房"
		_route_labels[i].text = "%s   ·   已学习 %d / %d" % [route_name, learned, _routes[i].size()]
	_refresh_details()
	_graph.queue_redraw()


func _refresh_details() -> void:
	var data := _node_info[_selected]
	var status: StringName = data.status
	_displayed_rank = data.rank
	_title.text = data.title
	_purchase.visible = _selected != TALENTS.ROOT_ID and _selected != TALENTS.SEALED_ID and status != TALENTS.STATUS_MAXED
	_purchase.disabled = status != TALENTS.STATUS_READY
	_requirement.hide()
	if _selected == TALENTS.ROOT_ID:
		_tag.text = "共享阵心"
		_summary.text = "默认点亮"
		_description.text = "沿出战或工房路线花费金币学习。每两个属性节点之后有一个功能节点。"
		_status.text = "工房路线可解锁风箱加工手势。"
	elif _selected == TALENTS.SEALED_ID:
		_tag.text = "封印"
		_summary.text = "暂未开放"
		_description.text = "这条路线保留在炼金阵上。"
		_status.text = ""
	else:
		var route_name := "出战" if data.route == TALENTS.COMBAT else "工房"
		_tag.text = "%s   /   %s" % [route_name, "功能节点" if data.large else "属性节点"]
		_summary.text = "等级 %s / %s" % [_rank_label(_displayed_rank), _rank_label(data.max_rank)]
		_description.text = "%s\n\n当前版本仅记录等级。" % data.description
		if _selected in [&"workshop_success_rate", &"workshop_input_capacity"]:
			_description.text = "旧工艺等级保留。当前炉台按技能配方结算，这项天赋暂不影响炼成。"
		if _selected in [&"combat_specialization", &"combat_opening_pick", &"combat_reroll", &"combat_skill_form"]:
			_description.text = "%s\n\n五槽出战暂未接入此效果，已购等级保留。" % data.description
		var parent: Dictionary = _node_info[data.parent]
		_requirement.text = "前置：%s · %s" % [parent.title, "已点亮" if data.parent == TALENTS.ROOT_ID else "Ⅰ级"]
		_requirement.show()
		match status:
			TALENTS.STATUS_LOCKED: _status.text = "前置锁定"
			TALENTS.STATUS_MAXED: _status.text = "已满级"
			TALENTS.STATUS_NO_GOLD: _status.text = "还差 %d 金币" % (int(data.price) - _service.gold())
			_: _status.text = "可学习" if _displayed_rank == 0 else "可升级"
		var action := "学习" if _displayed_rank == 0 else "升级至%s级" % _rank_label(_displayed_rank + 1)
		_purchase.text = "%s · %d 金币" % [action, data.price]
	_update_tab_order()


func _update_tab_order() -> void:
	var selected_button := _node_buttons[_selected]
	var next := _back if _purchase.disabled or not _purchase.visible else _purchase
	for button in _node_buttons.values():
		button.focus_previous = button.get_path_to(_back)
		button.focus_next = button.get_path_to(next)
	_purchase.focus_previous = _purchase.get_path_to(selected_button)
	_purchase.focus_next = _purchase.get_path_to(_back)
	_back.focus_previous = _back.get_path_to(selected_button if next == _back else _purchase)
	_back.focus_next = _back.get_path_to(selected_button)


func _on_purchase() -> void:
	if _purchase.disabled or not visible or not _purchase.visible:
		return
	var keep_focus := _purchase.has_focus()
	_purchase.disabled = true
	var result := _service.purchase(_selected, _displayed_rank)
	_refresh()
	match result:
		TALENTS.STATUS_PURCHASED: _feedback.text = "已学习" if _displayed_rank == 1 else "已升级"
		TALENTS.STATUS_SAVE_FAILED: _feedback.text = "保存失败，未扣金币，请重试。"
		TALENTS.STATUS_STALE: _feedback.text = "等级已更新，请重新确认。"
		_: _feedback.text = "购买条件已更新，请查看当前状态。"
	if keep_focus:
		if _purchase.visible and not _purchase.disabled:
			_purchase.grab_focus()
		else:
			_node_buttons[_selected].grab_focus()


func _draw_graph() -> void:
	if _node_info.is_empty():
		return
	for route in _routes:
		var last := TALENTS.ROOT_ID
		for id: StringName in route:
			var line_color := INACTIVE_LINE
			if _node_info[last].rank > 0:
				line_color = LIT if _node_info[id].rank > 0 else MUTED
			_graph.draw_line(_node_positions[last], _node_positions[id], line_color, 2.0, true)
			last = id
	for i in SEALED_DISTANCES.size() - 1:
		var start := MAP_CENTER + Vector2.DOWN * SEALED_DISTANCES[i]
		var finish := MAP_CENTER + Vector2.DOWN * SEALED_DISTANCES[i + 1]
		_graph.draw_dashed_line(start, finish, MUTED, 2.0, 5.0)
		if i > 0:
			_graph.draw_rect(Rect2(start - Vector2.ONE * 9.0, Vector2.ONE * 18.0), UNLIT)
			_graph.draw_rect(Rect2(start - Vector2.ONE * 9.0, Vector2.ONE * 18.0), MUTED, false, 1.0)
	for id in _node_buttons:
		_draw_node(id)


func _draw_node(id: StringName) -> void:
	var data := _node_info[id]
	var center := _node_positions[id]
	var button := _node_buttons[id]
	var extent := button.size - Vector2.ONE * 8.0
	var rect := Rect2(center - extent / 2.0, extent)
	var learned: bool = data.rank > 0
	var face := LIT if learned else UNLIT
	var edge := MUTED if data.status in [TALENTS.STATUS_LOCKED, TALENTS.STATUS_INVALID] else LIT
	if not learned and button.is_hovered():
		face = Color(0.21, 0.21, 0.21)
	_graph.draw_rect(rect, face)
	_graph.draw_rect(rect, edge, false, 2.0)
	if _selected == id:
		_graph.draw_rect(rect.grow(4.0), Color.WHITE, false, 1.5)
	if id == TALENTS.SEALED_ID:
		_draw_marker(center, "×", MUTED)
	elif data.max_rank > 1:
		_draw_marker(center, _rank_label(data.rank), UNLIT if learned else edge)


func _draw_marker(center: Vector2, value: String, color: Color) -> void:
	var font := _graph.get_theme_default_font()
	const FONT_SIZE := 16
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var baseline := (font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5
	_graph.draw_string(font, center + Vector2(-width / 2.0, baseline), value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


func _rank_label(rank: int) -> String:
	return RANK_LABELS[rank] if rank >= 0 and rank < RANK_LABELS.size() else str(rank)
