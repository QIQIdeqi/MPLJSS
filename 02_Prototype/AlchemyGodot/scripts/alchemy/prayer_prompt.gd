extends ColorRect
## In memory only. The skill forge reads confirmed_wish once at accepted pour.
const F := preload("res://scripts/hd2d/folio.gd")
@onready var _trigger: Button = %Prayer
@onready var _field: LineEdit = $Frame/Wish
var _confirmed := ""
var _pulse: Tween
var _normal := F.plate(F.INK, F.LINE)


func _ready() -> void:
	$Frame.draw.connect(F.draw_frame.bind($Frame))
	$Frame/Title.add_theme_font_override("font", F.display_font())
	$Frame/Title.add_theme_color_override("font_color", F.GOLD)
	_field.accessibility_name = $Frame/Title.text
	_field.add_theme_stylebox_override("normal", F.plate(F.DEEP, F.LINE, 16))
	_field.add_theme_stylebox_override("focus", F.box(Color.TRANSPARENT, F.GOLD))
	_field.add_theme_color_override("font_color", F.PAPER)
	F.action($Frame/Cancel, false, 18)
	F.action($Frame/Confirm, true, 18)
	$Frame/Cancel.pressed.connect(_dismiss)
	$Frame/Confirm.pressed.connect(_confirm)
	_field.text_submitted.connect(func(_value: String): _confirm())
	F.action(_trigger, false, 19)
	_trigger.add_theme_stylebox_override("normal", _normal)
	_trigger.add_theme_constant_override("icon_max_width", 27)
	var hover := F.plate(F.COPPER, F.HONEY)
	hover.shadow_size = 12
	hover.shadow_color = Color("#ffbf5299")
	_trigger.add_theme_stylebox_override("hover", hover)
	_trigger.draw.connect(_draw_mark)
	_trigger.pressed.connect(_open)
	_trigger.visibility_changed.connect(refresh)


func has_prayer() -> bool:
	return not _confirmed.is_empty()


func confirmed_wish() -> String:
	return _confirmed


func reset() -> void:
	_confirmed = ""
	_field.clear()
	hide()
	refresh()


func _open() -> void:
	if visible:
		return
	_field.text = _confirmed
	show()
	_field.grab_focus()
	_field.caret_column = _field.text.length()
	refresh()


func _confirm() -> void:
	_confirmed = _field.text.strip_edges()
	_dismiss()


func _dismiss() -> void:
	_field.clear()
	hide()
	_trigger.grab_focus()
	refresh()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _field.has_ime_text():
			_field.cancel_ime()
		else:
			_dismiss()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_field.grab_focus()


func refresh() -> void:
	if _pulse:
		_pulse.kill()
		_pulse = null
	var active := has_prayer()
	_normal.bg_color = Color("#66401e") if active else F.INK
	_normal.border_color = F.GOLD if active else F.LINE
	_normal.shadow_size = 9
	_normal.shadow_color = Color("#ffca4f91") if active else Color("#f9aa3e40")
	_trigger.accessibility_description = tr("本次已祈祷") if active else ""
	_trigger.queue_redraw()
	if active or visible or not _trigger.is_visible_in_tree() or %Pot.reduced:
		return
	_pulse = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(_normal, "shadow_color", Color("#ffb546a0"), 0.925)
	_pulse.tween_property(_normal, "shadow_color", Color("#f9aa3e40"), 0.925)


func _draw_mark() -> void:
	if not _confirmed.is_empty():
		var p := Vector2(_trigger.size.x - 12, _trigger.size.y * .5)
		_trigger.draw_polyline(PackedVector2Array([p + Vector2(-5, 0), p + Vector2(-2, 3), p + Vector2(4, -4)]), F.MINT, 2, true)
