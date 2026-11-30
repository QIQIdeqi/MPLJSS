extends PanelContainer

var speaker: Label
var line: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -400
	offset_right = 400
	offset_top = -180
	offset_bottom = -72
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#141920f5")
	style.border_color = Color("#a48863")
	style.set_border_width_all(1)
	style.set_content_margin_all(18)
	add_theme_stylebox_override("panel", style)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	speaker = Label.new()
	speaker.add_theme_color_override("font_color", Color("#ffb968"))
	stack.add_child(speaker)
	line = Label.new()
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(line)
	var controls := Label.new()
	controls.text = "F / 左键  继续     Esc  跳过"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	controls.add_theme_color_override("font_color", Color("#c4b9a9"))
	stack.add_child(controls)
	hide()

func show_page(who: String, words: String) -> void:
	speaker.text = who
	line.text = words
	show()
