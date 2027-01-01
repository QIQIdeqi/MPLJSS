extends VBoxContainer
## Rebind physical keys only. Keep UI navigation, developer previews and non-key devices intact.
const NAMES := {
	"move_up":"向上移动", "move_left":"向左移动", "move_down":"向下移动", "move_right":"向右移动",
	"dodge":"闪避", "interact":"交互 / 继续对话", "alchemy":"工房 / 野外调和",
	"talent_tree":"炼金天赋", "world_map":"无垠边野通行图", "view_angle":"切换视角",
	"herb_return":"近郊撤离", "herb_boss":"近郊追踪首领",
	"rune_1":"符文候选一", "rune_2":"符文候选二", "rune_3":"符文候选三", "journal":"滴试图鉴",
}
const EXTRA := {"journal":KEY_J, "herb_return":KEY_R, "herb_boss":KEY_B, "world_map":KEY_M, "view_angle":KEY_V, "rune_1":KEY_1, "rune_2":KEY_2, "rune_3":KEY_3}
const STORY_KEY_GAP := "\u00a0"
const DIRECTIONS := ["move_up","move_left","move_down","move_right"]
const ABBREV := {KEY_SPACE:"空", KEY_UP:"↑", KEY_DOWN:"↓", KEY_LEFT:"←", KEY_RIGHT:"→", KEY_SHIFT:"⇧", KEY_CTRL:"⌃"}
static var _capture_owner: WeakRef
static var _labels := {}
var _settings: Node
var _listening := ""
var _pending_modifier := 0
var _buttons := {}
var _status := Label.new()

static func _defaults() -> Dictionary:
	var result := EXTRA.duplicate()
	for action in NAMES:
		if not EXTRA.has(action):
			var project: Dictionary = ProjectSettings.get_setting("input/" + action, {})
			result[action] = _first_key(project.get("events", []))
	return result

static func _first_key(events: Array) -> int:
	for event in events:
		if event is InputEventKey:
			return event.physical_keycode if event.physical_keycode else event.keycode
	return 0

static func _allowed(code: int) -> bool:
	return (code >= KEY_A and code <= KEY_Z and code not in [KEY_T, KEY_Y, KEY_P]) \
		or (code >= KEY_0 and code <= KEY_9) or ABBREV.has(code)

static func _bindings(settings: Node) -> Dictionary:
	var defaults := _defaults()
	var saved: Variant = settings.read_value("controls", "bindings", {})
	if not saved is Dictionary:
		return defaults
	var result := {}
	for action in NAMES:
		var code: Variant = saved.get(action, defaults[action])
		if action=="journal" and not saved.has(action) and result.values().has(code):
			for fallback in range(KEY_A,KEY_Z+1):
				if _allowed(fallback) and fallback!=KEY_H and not result.values().has(fallback):
					code=fallback
					break
		if not code is int or not _allowed(code) or result.values().has(code):
			return defaults
		result[action] = code
	return result

static func apply(settings: Node) -> void:
	var bindings := _bindings(settings)
	_labels.clear()
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var events := InputMap.action_get_events(action)
		if _first_key(events) == bindings[action]:
			continue
		Input.action_release(action)
		for old in events:
			if old is InputEventKey:
				InputMap.action_erase_event(action, old)
		var event := InputEventKey.new()
		event.physical_keycode = bindings[action]
		InputMap.action_add_event(action, event)
	for node in settings.get_tree().get_nodes_in_group(&"binding_views"):
		node._refresh_bindings()

static func watch(node: Node) -> void:
	node.add_to_group(&"binding_views")
	node._refresh_bindings()

static func label(action: String, compact := false) -> String:
	var id := action + ("!" if compact else "")
	if not _labels.has(id):
		var code := _first_key(InputMap.action_get_events(action)) if InputMap.has_action(action) else int(EXTRA.get(action, 0))
		_labels[id] = key_name(code, compact)
	return _labels[id]

static func key_name(code: int, compact := false) -> String:
	if not code:
		return "—" if compact else "未绑定"
	if (compact and ABBREV.has(code)) or code in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		return ABBREV[code]
	return OS.get_keycode_string(code)

static func movement() -> String:
	return label("move_up", true) + label("move_left", true) + label("move_down", true) + label("move_right", true)

static func pressed(event: InputEvent, action: String) -> bool:
	if InputMap.has_action(action) and event.is_action_pressed(action):
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		var code := _first_key(InputMap.action_get_events(action)) if InputMap.has_action(action) else int(EXTRA.get(action, 0))
		return code != 0 and code == (event.physical_keycode if event.physical_keycode else event.keycode)
	return false

static func create_tab(settings: Node) -> Control:
	var panel := new()
	panel._settings = settings
	return panel

static func capturing() -> bool:
	return _capture_owner != null and is_instance_valid(_capture_owner.get_ref())

func _ready() -> void:
	add_theme_constant_override("separation", 9)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 40
	add_child(_status)
	var defaults := _defaults()
	for action in NAMES:
		if action == "talent_tree":
			continue
		var row := HBoxContainer.new()
		add_child(row)
		var title := Label.new()
		title.text = NAMES[action]
		title.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(title)
		var default_key := Label.new()
		default_key.text = "默认  " + key_name(defaults[action])
		default_key.custom_minimum_size.x = 128
		default_key.modulate = Color("#b1bdb7")
		row.add_child(default_key)
		var button := Button.new()
		button.name = "Bind_" + action
		button.custom_minimum_size = Vector2(164, 38)
		button.pressed.connect(_begin.bind(action))
		row.add_child(button)
		_buttons[action] = button
	visibility_changed.connect(_cancel_hidden)
	watch(self)

func _cancel_hidden() -> void:
	if not is_visible_in_tree():
		_refresh_bindings()

func _exit_tree() -> void:
	if capturing() and _capture_owner.get_ref() == self:
		_capture_owner = null

func _refresh_bindings() -> void:
	_pending_modifier = 0
	if not _listening.is_empty():
		_capture_owner = null
		_listening = ""
	_status.text = "点击按键后输入新键，重复按键将互换。仅支持单键，Esc 取消。"
	for action in _buttons:
		_buttons[action].text = label(action)

func _begin(action: String) -> void:
	_refresh_bindings()
	_listening = action
	_capture_owner = weakref(self)
	_buttons[action].text = "请按键 · Esc 取消"

func _input(event: InputEvent) -> void:
	if _listening.is_empty() or not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed:
		_refresh_bindings()
		return
	if not event is InputEventKey:
		return
	get_viewport().set_input_as_handled()
	if event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	# Commit lone modifiers on release only. A chord must not silently bind its first or last key.
	if not event.pressed:
		if code != _pending_modifier or not _pending_modifier:
			return
	elif code == KEY_ESCAPE:
		_refresh_bindings()
		return
	elif event.alt_pressed or event.meta_pressed or not _allowed(code) \
			or (event.shift_pressed and code != KEY_SHIFT) or (event.ctrl_pressed and code != KEY_CTRL):
		_pending_modifier = 0
		_buttons[_listening].text = "保留键 · 请重试"
		return
	elif code in [KEY_CTRL, KEY_SHIFT]:
		_pending_modifier = code
		return
	var action := _listening
	var values := _bindings(_settings)
	var previous: Variant = values.find_key(code)
	if previous != null:
		values[previous] = values[action]
	values[action] = code
	_settings.write_value("controls", "bindings", values)
	_refresh_bindings()
	if previous != null and previous != action and previous != "talent_tree":
		_status.text = "已交换「%s」与「%s」的按键。" % [NAMES[action], NAMES[previous]]

static func story_hint(text: String, reserve_cap := false) -> String:
	var gap := STORY_KEY_GAP if reserve_cap else ""
	# Resolve the two legacy authored command phrases in a single pass (F/Q may be swapped).
	return text.replace("按 F 或 Q ", "按 {interact} 或 {alchemy} ").replace("按 F ", "按 {interact} ").replace("按 Q ", "按 {alchemy} ").format({
		"interact":gap + label("interact") + gap, "alchemy":gap + label("alchemy") + gap
	})
