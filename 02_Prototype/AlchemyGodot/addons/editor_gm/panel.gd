extends CanvasLayer
## Editor play sessions only. This entire directory is excluded from all packs.
## Static values follow the player across scenes, never through profile data.

const CRITICAL_HITS := preload("res://scripts/run/critical_hits.gd")
const ROWS := {
	"speed":"移动速度", "damage":"主角伤害", "xp":"经验获取",
	"critical_chance":"暴击率", "critical_multiplier":"暴击伤害（总计）",
	"invincible":"无敌模式", "lethal":"一击必杀", "instant":"技能无冷却",
}
const DEFAULT_FACTORS := {
	"speed":2.0, "damage":2.0, "xp":2.0,
	"critical_chance":CRITICAL_HITS.BASE_CHANCE * 100.0,
	"critical_multiplier":CRITICAL_HITS.BASE_MULTIPLIER * 100.0,
}
const DRAG_THRESHOLD := 6.0
static var _enabled := {}
static var _factors := DEFAULT_FACTORS.duplicate()
static var _last_position := Vector2.INF
var _tab := PanelContainer.new()
var _shade := ColorRect.new()
var _tabs := HBoxContainer.new()
var _pages := VBoxContainer.new()
var _group := ButtonGroup.new()
var _reset_button := Button.new()
var _loadout := preload("res://addons/editor_gm/loadout.gd").new()
var _card := PanelContainer.new()
var _press := Vector2.INF
var _origin := Vector2.ZERO
var _dragging := false
var _owns_pause := false
var _switches := {}
var _inputs := {}

func walk_factor() -> float:
	return _factors.speed if _enabled.get("speed", false) else 1.0

func experience(amount: int) -> int:
	return amount * int(_factors.xp) if _enabled.get("xp", false) else amount

func protected_player() -> bool:
	return _enabled.get("invincible", false)

func critical_chance(base: float) -> float:
	return _factors.critical_chance / 100.0 if _enabled.get("critical_chance", false) else base

func critical_multiplier(base: float) -> float:
	return _factors.critical_multiplier / 100.0 if _enabled.get("critical_multiplier", false) else base

func outgoing(amount: float, hp: float) -> float:
	if _enabled.get("lethal", false) and amount > 0.0:
		return maxf(hp, amount)
	return amount * _factors.damage if _enabled.get("damage", false) else amount

func before_casts(skills: SkillManager) -> void:
	if not skills or not _enabled.get("instant", false):
		return
	# Retain cast scheduling, target checks, charge uses, combo rules and
	# animation lifetimes. Basic attacks and dodge are not equipped skills.
	for runtime in skills.runtimes:
		runtime.cooldown_left = 0.0

func _ready() -> void:
	name = "EditorGM"
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tab.name = "GM"
	_tab.custom_minimum_size = Vector2(58, 40)
	_tab.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_tab.tooltip_text = "单击调试 · 拖动移位"
	_tab.add_theme_stylebox_override("panel",_frame(0))
	var badge := Label.new()
	badge.text = "GM"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_color_override("font_color", Color("#ffdd88"))
	badge.add_theme_font_size_override("font_size",18)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab.add_child(badge)
	_tab.gui_input.connect(_tab_input)
	add_child(_tab)
	_shade.name = "Modal"
	preload("res://scripts/hd2d/folio.gd").veil(_shade)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.mouse_force_pass_scroll_events = false
	_shade.hide()
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.add_theme_stylebox_override("panel",_frame(20))
	_shade.add_child(_card)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = 356
	layout.add_theme_constant_override("separation",8)
	_card.add_child(layout)
	var title := Label.new()
	title.text = "GM    /    战斗调试"
	title.add_theme_color_override("font_color",Color("#ffdd88"))
	title.add_theme_font_size_override("font_size",21)
	layout.add_child(title)
	layout.add_child(_tabs)
	layout.add_child(_pages)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",12)
	_add_page("Runtime","运行调试",list)
	for key in ROWS:
		if key == "invincible":
			list.add_child(HSeparator.new())
		_add_row(list,key)
	_loadout.setup(get_parent())
	_add_page("Loadout","技能与符文",_loadout)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation",10)
	layout.add_child(actions)
	_reset_button.text = "重置开关"
	_reset_button.pressed.connect(_reset)
	var back := Button.new()
	back.text = "返回游戏"
	back.pressed.connect(_close)
	for button in [_reset_button,back]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 38
		actions.add_child(button)
	_show_page(0)
	get_viewport().size_changed.connect(_layout)
	get_window().focus_exited.connect(_cancel_drag)
	_layout()
	_process(0.0)

func _add_page(id: String, caption: String, page: Control) -> void:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = 36
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.button_group = _group
	button.add_theme_color_override("font_pressed_color",Color("#ffdd88"))
	button.add_theme_color_override("font_hover_pressed_color",Color("#ffdd88"))
	button.pressed.connect(_show_page.bind(_tabs.get_child_count()))
	_tabs.add_child(button)
	_pages.add_child(page)

func _show_page(index: int) -> void:
	_tabs.get_child(index).button_pressed = true
	for page in _pages.get_children():
		page.visible = page.get_index() == index
	_reset_button.visible = index == 0
	_layout()
	_layout.call_deferred()

func _frame(padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#311e14")
	style.border_color = Color("#c28c51")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(padding)
	return style

func _add_row(list: VBoxContainer, key: String) -> void:
	var row := HBoxContainer.new()
	list.add_child(row)
	var toggle := CheckButton.new()
	toggle.name = key
	toggle.text = ROWS[key]
	toggle.custom_minimum_size = Vector2(190,36)
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.button_pressed = _enabled.get(key,false)
	toggle.toggled.connect(func(value: bool) -> void: _enabled[key] = value)
	row.add_child(toggle)
	_switches[key] = toggle
	if not _factors.has(key):
		return
	var number := SpinBox.new()
	if key in ["critical_chance","critical_multiplier"]:
		number.min_value = 0 if key == "critical_chance" else 100
		number.max_value = 100 if key == "critical_chance" else 1000
		number.step = 1
		number.suffix = "%"
	else:
		number.min_value = 1
		number.max_value = 10 if key == "speed" else 100
		number.step = 1 if key == "xp" else 0.1
		number.suffix = "×"
	number.value = _factors[key]
	number.custom_minimum_size.x = 120
	number.value_changed.connect(func(value: float) -> void: _factors[key] = value)
	row.add_child(number)
	_inputs[key] = number

func _reset() -> void:
	for key in _switches:
		_switches[key].button_pressed = false
	for key in _inputs:
		_inputs[key].value = DEFAULT_FACTORS[key]

func _layout() -> void:
	if not is_inside_tree() or not is_instance_valid(_card) or not is_instance_valid(_tab):
		return
	var bounds := get_viewport().get_visible_rect().size
	if not _last_position.is_finite():
		_last_position = Vector2(18, bounds.y * 0.55)
	_place(_last_position)
	_card.reset_size()
	var fit := minf(1.0,minf(bounds.x / _card.size.x,bounds.y / _card.size.y))
	_card.scale = Vector2.ONE * fit
	_card.position = (bounds - _card.size * fit) * 0.5

func _place(at: Vector2) -> void:
	var limit := get_viewport().get_visible_rect().size - _tab.size
	_last_position = at.clamp(Vector2.ZERO,limit.max(Vector2.ZERO))
	_tab.position = _last_position

func _cancel_drag() -> void:
	_press = Vector2.INF
	_dragging = false

func _tab_input(event: InputEvent) -> void:
	_tab.accept_event()
	var point: Vector2 = _tab.position + event.position if event is InputEventMouse else Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = point
			_origin = _tab.position
			_dragging = false
		elif _press.is_finite():
			if not _dragging and point.distance_to(_press) < DRAG_THRESHOLD:
				_open()
			_cancel_drag()
	elif event is InputEventMouseMotion and _press.is_finite():
		if _dragging or point.distance_to(_press) >= DRAG_THRESHOLD:
			_dragging = true
			_place(_origin + point - _press)

func _process(_dt: float) -> void:
	visible = get_parent().stage_active
	if not visible and _shade.visible:
		_close()

func _open() -> void:
	_owns_pause = not get_tree().paused
	get_tree().paused = true
	_loadout.refresh()
	_tabs.get_node("Loadout").disabled = not _loadout.visible
	_shade.show()
	_show_page(0)

func _input(event: InputEvent) -> void:
	if _shade.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	for number in _inputs.values():
		if number.get_line_edit().has_focus():
			number.apply()
	_shade.hide()
	if _owns_pause:
		get_tree().paused = false
		_owns_pause = false

func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false


func sanitize_loadout(state: Dictionary) -> void:
	_loadout.sanitize(state)
