extends CanvasLayer

const ART := preload("res://scripts/hd2d/art_direction.gd")
const F := preload("res://scripts/hd2d/folio.gd")
const INK := Color("#171c1c")
const PANEL_COLOR := Color("#232b29")
const RULE := Color("#4d5a50")
const TEXT := Color("#f3eddf")
const SUBTLE := Color("#aeb9ab")
const GOLD := Color("#e5bd78")
const TABS := {"graphics": "画面", "controls": "操作", "audio": "声音"}
const DESCRIPTIONS := {
	"graphics": "显示方式与已有画面效果",
	"controls": "重新绑定操作键位",
	"audio": "调整音乐与音效在游戏中的音量",
}

var _settings: Node
var _root: ColorRect
var _frame: PanelContainer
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
	_tab_button[_section].grab_focus()

func _build() -> void:
	_root = ColorRect.new()
	_root.color = Color(0.045, 0.058, 0.054, 0.78)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.mouse_force_pass_scroll_events = false
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", _style(PANEL_COLOR, RULE, 1, 10))
	if ART.enabled():
		_root.theme = get_tree().root.theme
		_root.color = Color("#071623a5")
		_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_frame.draw.connect(F.draw_frame.bind(_frame))
	_root.add_child(_frame)
	var inset := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 23 if side in ["left", "right"] else 17)
	_frame.add_child(inset)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 11)
	inset.add_child(rows)
	var head := HBoxContainer.new()
	rows.add_child(head)
	var title := _label("设置", 30, TEXT)
	if ART.enabled():
		title.add_theme_font_override("font", F.display_font())
		title.add_theme_color_override("font_color", F.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var exit := _button("关闭")
	exit.name = "Close"
	head.add_child(exit)
	exit.pressed.connect(close)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	rows.add_child(tabs)
	for key: String in TABS:
		var tab := _button(TABS[key])
		tab.name = key.capitalize()
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tab)
		tab.pressed.connect(_select.bind(key))
		_tab_button[key] = tab
	_caption = _label("", 15, SUBTLE)
	rows.add_child(_caption)
	rows.add_child(HSeparator.new())
	_content = ScrollContainer.new()
	_content.name = "SettingsContent"
	_content.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.follow_focus = true
	_content.mouse_force_pass_scroll_events = false
	rows.add_child(_content)
	rows.add_child(HSeparator.new())
	var footer := HBoxContainer.new()
	rows.add_child(footer)
	_status = _label("", 14, SUBTLE)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_status)
	var reset := _button("恢复本页默认")
	reset.name = "ResetSection"
	footer.add_child(reset)
	reset.pressed.connect(func():
		_settings.reset_section(_section)
		_select(_section))

func _fit() -> void:
	if not _frame:
		return
	var bounds := _root.size
	var w := minf(920.0, bounds.x - 40.0)
	var h := minf(650.0, bounds.y - 32.0)
	_frame.size = Vector2(maxf(320.0, w), maxf(360.0, h))
	_frame.position = (bounds - _frame.size) * 0.5

func _select(section: String) -> void:
	if not TABS.has(section):
		return
	_section = section
	for key in _tab_button:
		_tab_button[key].set_pressed_no_signal(key == section)
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	var page: Control = _settings.create_tab(section)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(page)
	_content.scroll_vertical = 0
	_caption.text = DESCRIPTIONS[section]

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

func _label(message: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = message
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	return label

func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 39
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_stylebox_override("normal", _style(INK, RULE, 1, 6))
	button.add_theme_stylebox_override("hover", _style(Color("#333e38"), RULE, 1, 6))
	button.add_theme_stylebox_override("pressed", _style(Color("#38352c"), GOLD, 1, 6))
	if ART.enabled():
		F.action(button, caption == "关闭")
		button.custom_minimum_size.x = 84
	return button

func _style(color: Color, edge: Color, weight: int, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	box.set_border_width_all(weight)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 12
	box.content_margin_right = 12
	return box
