extends CanvasLayer

const F := preload("res://scripts/hd2d/folio.gd")
const TOWN := preload("res://scripts/hd2d/town_style.gd")
const UI := preload("res://scripts/hd2d/regions/entry_folio.gd")
const TEXT := F.PAPER
const SUBTLE := F.MUTED
const TABS := {"graphics": "画面", "controls": "操作", "audio": "声音"}
const GRAPHICS_DETAILS := {
	"显示模式": "用窗口游玩，或铺满整个屏幕。",
	"窗口分辨率": "调整游戏窗口大小。全屏时使用桌面分辨率。",
	"帧率上限": "限制每秒绘制的画面数量，降低设备负载。",
	"垂直同步": "与屏幕刷新同步，减少画面撕裂。",
	"画面预设": "同时调整场景画质和装饰特效。工房闪光保留当前设置。",
	"场景渲染比例": "降低室外场景的清晰度可以减轻负载。文字和按钮仍保持清晰。",
	"日光阴影": "调整阳光下绘制阴影的距离。",
	"景深": "调整远近景物的虚化程度。",
	"环境雾": "让远处的景物淡入薄雾。",
	"雨雪粒子": "调整下雨和下雪时画面中的雨雪数量。",
	"雨后积水倒影": "调整水洼中倒影的清晰度。",
	"草丛密度": "调整室外场景的草丛数量。",
	"村庄氛围灯": "调整村庄里的装饰灯光数量。",
	"奖励喷射尾迹": "调整奖励掉落时的光迹。",
	"环境与战斗装饰特效": "调整装饰特效的多少，保留战斗判定与伤害。",
}
const DESCRIPTIONS := {
	"graphics": "显示方式与已有画面效果",
	"controls": "重新绑定操作键位",
	"audio": "调整音乐与音效在游戏中的音量",
}

var _settings: Node
var _root: ColorRect
var _frame: Control
var _detail: Label
var _highlighted: Control
var _content: ScrollContainer
var _section := "graphics"
var _tab_button: Dictionary = {}
var _status: Label
var _caption: Label
var _previous_focus: Control
var _owns_pause := false

func _ready() -> void:
	name = "SettingsPanel"
	layer = 220
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()

func open(settings: Node, pause_scene: bool) -> void:
	_settings = settings
	_previous_focus = get_viewport().gui_get_focus_owner()
	_owns_pause = pause_scene and not get_tree().paused
	if pause_scene:
		get_tree().paused = true
	if _root == null:
		_build()
		settings.save_status.connect(_on_save_status)
		get_viewport().size_changed.connect(_fit)
	_status.text = "更改自动保存"
	show()
	_select(_section)
	_fit()

func _build() -> void:
	_root = ColorRect.new()
	F.veil(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.mouse_force_pass_scroll_events = false
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame = Panel.new()
	_frame.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_root.theme = get_tree().root.theme
	_root.add_child(_frame)
	_frame.draw.connect(_draw_panel)
	for i in TABS.size():
		var key: String = TABS.keys()[i]
		var tab := UI.button(_frame, Rect2(412 + i * 152, 3, 146, 62), TABS[key], 21)
		tab.name = key.capitalize()
		tab.toggle_mode = true
		var mark := F.box(Color("#be8e432a"), F.HONEY, 0, 0)
		mark.border_width_bottom = 2
		for style in ["pressed", "hover_pressed"]:
			tab.add_theme_stylebox_override(style, mark)
		tab.add_theme_color_override("font_pressed_color", F.HONEY)
		tab.pressed.connect(_select.bind(key))
		_tab_button[key] = tab
	_content = ScrollContainer.new()
	_content.name = "SettingsContent"
	_content.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.follow_focus = true
	_content.mouse_force_pass_scroll_events = false
	UI.put(_frame, _content, Rect2(106, 102, 680, 527))
	_detail = UI.label(_frame, Rect2(849, 362, 390, 48), "", 23, F.PAPER, true)
	_caption = UI.label(_frame, Rect2(902, 420, 284, 111), "", 16, TOWN.SOFT, true)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status = UI.label(_frame, Rect2(108, 648, 644, 40), "", 15, F.MUTED)
	var exit := UI.button(_frame, Rect2(1132, 16, 115, 38), "关闭", 16)
	exit.name = "Close"
	exit.pressed.connect(close)
	var reset := _button("恢复本页默认")
	reset.name = "ResetSection"
	UI.put(_frame, reset, Rect2(944, 570, 200, 48))
	reset.pressed.connect(func():
		_settings.reset_section(_section)
		_select(_section))


func _fit() -> void:
	if _frame:
		TOWN.fit(_frame, _root.size)


func _draw_panel() -> void:
	TOWN.heading(_frame, "设置")
	TOWN.rail(_frame, 839, 113, 614)
	var center := Vector2(1044, 251)
	TOWN.ring(_frame, center, 82, F.GOLD, false)
	for side in [-1.0, 1.0]:
		if _section == "graphics":
			for dy in [-1.0, 1.0]:
				var corner := center + Vector2(side, dy) * 27
				_frame.draw_line(corner, corner - Vector2(side * 17, 0), F.PAPER, 4, true)
				_frame.draw_line(corner, corner - Vector2(0, dy * 17), F.PAPER, 4, true)
				_frame.draw_line(corner, center + Vector2(side, dy) * 8, F.PAPER, 4, true)
		elif _section == "controls":
			var at := center + Vector2(side * 15, 0)
			_frame.draw_polyline(PackedVector2Array([at + Vector2(-11, -19), at + Vector2(8, 0), at + Vector2(-11, 19)]), F.PAPER, 4, true)
	if _section == "audio":
		for row in [-1, 0, 1]:
			var wave := PackedVector2Array()
			for i in range(-28, 29):
				wave.append(center + Vector2(i, row * 16 + sin(i * 0.103) * 5))
			_frame.draw_polyline(wave, F.PAPER, 3.5, true)
	F.keys(_frame, ["Tab|切换页签", "Esc|关闭设置"])


func _focus_row(row: Control, title: String, detail: String) -> void:
	var last := _highlighted
	_highlighted = row
	if is_instance_valid(last):
		last.queue_redraw()
	row.queue_redraw()
	_detail.text = title
	_caption.text = detail


func _row_draw(row: Control) -> void:
	if _highlighted != row:
		return
	TOWN.shade(row, Rect2(Vector2.ZERO, row.size), Color("#c695372f"), Color("#c6953707"))
	row.draw_rect(Rect2(0, 0, 3, row.size.y), F.GOLD)


func _connect_rows(page: Control) -> void:
	_highlighted = null
	_detail.text = TABS[_section]
	_caption.text = DESCRIPTIONS[_section]
	for group: Control in page.get_children():
		var row := group
		var desc: String = DESCRIPTIONS[_section]
		if _section == "audio":
			row = group.get_child(0)
			desc = group.get_child(1).text
			group.get_child(1).hide()
		if not row is HBoxContainer:
			continue
		var heading := row.get_child(0) as Label
		var input := row.get_child(1 if _section == "audio" else -1) as Control
		heading.text = "   " + heading.text
		var text := heading.text.strip_edges()
		if _section == "controls":
			desc = "选中按键后输入新键。\n重复按键会互换，Esc 取消。"
		elif _section == "graphics":
			desc = GRAPHICS_DETAILS.get(text,input.tooltip_text)
			input.custom_minimum_size.x = 260
			input.alignment = HORIZONTAL_ALIGNMENT_CENTER
			input.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
			input.add_theme_constant_override("arrow_margin",16)
		var activate := _focus_row.bind(row, text, desc)
		row.mouse_entered.connect(activate)
		input.focus_entered.connect(activate)
		input.mouse_entered.connect(activate)
		row.draw.connect(_row_draw.bind(row))
		if _section == "audio":
			row.custom_minimum_size.y = 76
			input.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			for style in ["grabber_area", "grabber_area_highlight", "slider"]:
				var fill := F.box(F.MINT if style != "slider" else Color("#604c51"), Color.TRANSPARENT, 2, 0)
				fill.content_margin_top = 2
				fill.content_margin_bottom = 2
				input.add_theme_stylebox_override(style, fill)
		if _highlighted == null:
			activate.call()

func _select(section: String) -> void:
	if not TABS.has(section):
		return
	_section = section
	_tab_button[_section].grab_focus()
	for key in _tab_button:
		_tab_button[key].set_pressed_no_signal(key == section)
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	var page: Control = _settings.create_tab(section)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(page)
	_content.scroll_vertical = 0
	_connect_rows(page)
	_frame.queue_redraw()

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and not _settings.is_capturing_key():
		var idx := TABS.keys().find(_section)
		_select(TABS.keys()[posmod(idx + (-1 if event.shift_pressed else 1), TABS.size())])
		get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or _settings.is_capturing_key():
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		close()

func close() -> void:
	if not visible:
		return
	# Removing a tab also releases temporary input capture or a pending graphics confirmation.
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	var err: Error = _settings.flush()
	if err != OK:
		_status.text = "未能写入设置。本次仍然有效。"
	hide()
	if _owns_pause:
		get_tree().paused = false
	_owns_pause = false
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()

func _on_save_status(message: String) -> void:
	_status.text = message

func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 39
	F.action(button, caption == "关闭")
	button.custom_minimum_size.x = 84
	return button
