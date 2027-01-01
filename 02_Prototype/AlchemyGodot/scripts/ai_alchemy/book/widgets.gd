extends RefCounted
const F := preload("res://scripts/hd2d/folio.gd")
const INK := F.PAPER
const FADED := F.MUTED
const TEAL := F.MINT
const CHOSEN := Color("#543d2cd9")
const PAPER := Color("#221c25a0")
const STROKE := Color("#ba916a7f")

static func place(parent: Node, node: Control, id: String, rect: Rect2) -> void:
	node.name = id
	node.position = rect.position
	node.size = rect.size
	parent.add_child(node)

static func label(parent: Node, id: String, caption: String, rect: Rect2, font_size := 17, ink := INK, title := false) -> Label:
	var out := Label.new()
	out.text = caption
	out.clip_text = true
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if title:
		out.add_theme_font_override("font",F.display_font())
	out.add_theme_font_size_override("font_size",font_size)
	out.add_theme_color_override("font_color",ink)
	place(parent,out,id,rect)
	return out

static func skin(button: Button, fill: Color, text_color: Color, edge := STROKE, fs := 17) -> void:
	if fill == TEAL:
		F.action(button,true,fs)
		return
	var chosen:=fill == CHOSEN
	var base := F.plate(fill, F.HONEY if chosen else edge,8)
	button.add_theme_stylebox_override("normal",base)
	button.add_theme_stylebox_override("hover",F.plate(F.COPPER,F.BRASS))
	button.add_theme_stylebox_override("pressed",F.plate(Color("#604634"),F.GOLD))
	button.add_theme_stylebox_override("focus",F.box(Color.TRANSPARENT,F.HONEY,4))
	button.add_theme_stylebox_override("disabled",F.plate(Color("#1a151d88"),Color("#946c4f50")))
	for state: String in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		button.add_theme_color_override(state, F.GOLD if chosen or state != "font_color" else text_color)
	button.add_theme_color_override("font_disabled_color",F.MUTED)
	button.add_theme_font_size_override("font_size",fs)

static func button(parent: Node, id: String, text: String, rect: Rect2, callback: Callable, fill := PAPER, ink := INK, fs := 17) -> Button:
	var b := Button.new()
	b.text = text
	b.clip_text = true
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(callback)
	skin(b,fill,ink,STROKE,fs)
	if parent is Window:
		b.add_theme_color_override("font_disabled_color",F.MUTED)
	place(parent,b,id,rect)
	return b

static func option(parent: Node, id: String, caption: String, rect: Rect2, items: Dictionary, free := true) -> OptionButton:
	var out := OptionButton.new()
	out.fit_to_longest_item = false
	out.clip_text = true
	if free:
		out.add_item(caption + "    随咒语")
		out.set_item_metadata(0,"")
	for key in items:
		out.add_item(caption + "    " + items[key])
		out.set_item_metadata(out.item_count-1,key)
	out.get_popup().add_theme_font_size_override("font_size",17)
	skin(out,PAPER,INK,STROKE,17)
	out.add_theme_color_override("font_hover_color",INK)
	out.add_theme_color_override("font_hover_pressed_color",INK)
	out.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	place(parent,out,id,rect)
	return out

static func choose(option_button: OptionButton, value: Variant) -> void:
	for i in option_button.item_count:
		if is_same(option_button.get_item_metadata(i),value):
			option_button.select(i)
			return

static func pick(option_button: OptionButton) -> Variant:
	return option_button.get_item_metadata(option_button.selected)

static func modal(parent: Node, id: String, title: String, size: Vector2i) -> Window:
	var win := Window.new()
	win.name = id
	win.title = title
	win.exclusive = true
	win.transient = true
	win.visible = false
	win.unresizable = true
	win.size = size
	win.theme = F.theme()
	win.close_requested.connect(win.hide)
	win.go_back_requested.connect(win.hide)
	parent.add_child(win)
	var shade := ColorRect.new()
	shade.name = id+"Shade"
	F.veil(shade)
	shade.hide()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	win.visibility_changed.connect(func(): shade.visible=win.visible)
	win.window_input.connect(func(event: InputEvent):
		if event.is_action_pressed("ui_cancel"):
			win.set_input_as_handled()
			win.hide())
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel",F.box(F.DEEP,F.LINE,5))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return win
