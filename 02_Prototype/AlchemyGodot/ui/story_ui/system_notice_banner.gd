extends Control
## A single non-modal system notice. The caller owns triggering and suppression;
## this view owns text sizing, deduplication, and motion.

const QUEST_STYLE := preload("res://ui/story_ui/quest_hud.gd")
const INLINE := preload("res://scripts/hd2d/input_line.gd")
const F := preload("res://scripts/hd2d/folio.gd")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const MATERIAL := preload("res://data/materials/material_data.gd")
const GOLD := Color("#ffe097")
const PAPER := Color("#fffae6")
const IN_SECONDS := 0.22
const OUT_SECONDS := 0.26
const TRAVEL := 18.0
const FONT_SIZE := 20
const PAD_X := 34.0
const PAD_Y := 10.0

var line: Label
var scrim: TextureRect
var content: Control
var remaining := 0.0

var _motion := 0.0
var _releasing := false
var _exit_progress := 0.0
var _message := ""
var _queue: Array[Dictionary] = []
var _gains := {}
var _current := {}
var _batch_left := 0.0
var _rich := Control.new()
var _subject := INLINE.new()
var _detail := INLINE.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	content = Control.new()
	content.name = "Banner"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	scrim = TextureRect.new()
	scrim.name = "SoftScrim"
	scrim.texture = QUEST_STYLE._get_scrim(true)
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(scrim)
	line = Label.new()
	line.name = "Text"
	line.draw.connect(F.INPUT.draw_story_keys.bind(line))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	line.add_theme_font_override("font", QUEST_STYLE._serif_font())
	line.add_theme_font_size_override("font_size", FONT_SIZE)
	line.add_theme_color_override("font_color", QUEST_STYLE.BIRCH)
	line.add_theme_color_override("font_shadow_color", Color(0.04, 0.05, 0.04, 0.85))
	line.add_theme_constant_override("shadow_offset_x", 1)
	line.add_theme_constant_override("shadow_offset_y", 2)
	content.add_child(line)
	_rich.name = "Outcome"
	_rich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rich.draw.connect(_draw_outcome)
	content.add_child(_rich)
	for copy in [_subject,_detail]:
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_theme_font_size_override("font_size",22 if copy == _subject else 16)
		copy.add_theme_color_override("font_color",PAPER if copy == _subject else Color("#eee5ce"))
		copy.add_theme_color_override("font_outline_color",Color("#19141c"))
		copy.add_theme_constant_override("outline_size",3 if copy == _subject else 1)
		_rich.add_child(copy)
	_subject.add_theme_font_override("font",QUEST_STYLE._serif_font())
	var regular := F.display_font().duplicate() as SystemFont
	if regular:
		regular.font_weight = 400
		_detail.add_theme_font_override("font",regular)
	resized.connect(_layout)
	dismiss()


func present(message: String, hold_seconds := 2.2) -> void:
	var text := QUEST_STYLE._single_line(message)
	if text.is_empty():
		return
	# A result already on screen owns its complete title, facts and gains.
	# Ordinary scene feedback joins the same queue rather than mixing them.
	if not _current.is_empty():
		var item := {"plain":text,"hold":maxf(0.0,hold_seconds)}
		if not _queue.has(item):
			_queue.append(item)
		return
	_present(text,hold_seconds)


func _present(text: String, hold_seconds: float) -> void:
	if not visible:
		_motion = 0.0
	elif _releasing:
		# Map the outgoing cubic curve to the incoming one. A repeated F
		# during exit keeps the current alpha and position.
		_motion = 1.0 - pow(_exit_progress * _exit_progress, 1.0 / 3.0)
	var remeasure := not visible or _message != text
	_message = text
	remaining = maxf(0.0, hold_seconds)
	_releasing = false
	show()
	if remeasure:
		_layout()
	else:
		_place()


## Results, prompts and actual ledger gains share one slot and one animation.
## Short pickup bursts coalesce by material. Never infer a grant from a drop.
func announce(title: String, subject := "", detail := "", urgent := false, hold_seconds := 0.0) -> void:
	var headline := title.strip_edges()
	if headline.is_empty():
		return
	var item := {"title":headline,"subject":subject.strip_edges(),"detail":detail.strip_edges()}
	if hold_seconds > 0:
		item.hold = hold_seconds
	if item == _current or _queue.has(item):
		return
	if urgent:
		_queue.push_front(item)
		_next()
	else:
		_queue.append(item)


func collect(id: String, amount: int) -> void:
	if amount <= 0 or id.is_empty():
		return
	if _gains.is_empty():
		_batch_left = .16
	_gains[id] = _gains.get(id,0) + amount


func _next() -> void:
	if visible:
		return
	if not _queue.is_empty():
		var item: Dictionary = _queue.pop_front()
		if item.has("plain"):
			_present(item.plain,item.hold)
			return
		_current = item
	elif not _gains.is_empty() and _batch_left <= 0:
		var batch := {}
		var budget := _outcome_width()-32
		for id in _gains.keys():
			var width: int = _good(id,_gains[id]).width
			if not batch.is_empty() and width > budget:
				break
			batch[id] = _gains[id]
			budget -= width+22
			_gains.erase(id)
			if batch.size() == 3:
				break
		_current = {"title":"获得材料","subject":"","detail":"","goods":batch}
	else:
		return
	_subject.set_copy(_current.subject)
	_detail.set_copy(_current.detail)
	_present(QUEST_STYLE._single_line(_current.title),_current.get("hold",1.4 if _current.detail.is_empty() else 1.9))


func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_batch_left = maxf(0.0,_batch_left-delta)
	_next()
	if not visible:
		return
	if not _releasing and _motion < 1.0:
		var enter_step := minf(delta, (1.0 - _motion) * IN_SECONDS)
		_motion = minf(1.0, _motion + enter_step / IN_SECONDS)
		delta -= enter_step
	if not _releasing:
		var hold_step := minf(remaining, delta)
		remaining -= hold_step
		delta -= hold_step
		if is_zero_approx(remaining) and is_equal_approx(_motion, 1.0):
			_releasing = true
			_exit_progress = 0.0
	if _releasing:
		_exit_progress = minf(1.0, _exit_progress + delta / OUT_SECONDS)
		if _exit_progress >= 1.0:
			_clear()
			_next()
			return
	_place()


func dismiss() -> void:
	_queue.clear()
	_gains.clear()
	_clear()


func _clear() -> void:
	_current.clear()
	remaining = 0.0
	_motion = 0.0
	_exit_progress = 0.0
	_releasing = false
	_message = ""
	if line != null:
		line.text = ""
	hide()


func _layout() -> void:
	if not visible or _message.is_empty():
		return
	line.visible = _current.is_empty()
	_rich.visible = not line.visible
	if _rich.visible:
		_layout_outcome()
		return
	var font := line.get_theme_font("font")
	var max_width := maxf(56.0, minf(584.0, size.x - 120.0))
	var natural_width := ceilf(font.get_string_size(_message, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x) + 6.0
	var text_width := minf(max_width, natural_width)
	var wrapped := _message
	if natural_width > max_width:
		# Lay out the text once. A Label with built-in autowrap can keep
		# the tall minimum from the original zero-width layout.
		var paragraph := TextParagraph.new()
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		paragraph.width = text_width - 4.0
		paragraph.add_string(_message, font, FONT_SIZE)
		var lines := PackedStringArray()
		for i in paragraph.get_line_count():
			var span := paragraph.get_line_range(i)
			lines.append(_message.substr(span.x, span.y - span.x).strip_edges())
		wrapped = "\n".join(lines)
	line.text = wrapped
	var text_height := maxf(26.0, line.get_minimum_size().y)
	scrim.size = Vector2(text_width + PAD_X * 2.0, text_height + PAD_Y * 2.0)
	line.position = Vector2(PAD_X, PAD_Y)
	line.size = Vector2(text_width, text_height)
	_place()


func _place() -> void:
	var visibility := 1.0 - pow(_exit_progress, 2.0) if _releasing else 1.0 - pow(1.0 - _motion, 3.0)
	var y := clampf(size.y * .165,70,148) if _current.is_empty() else 33.0
	content.position = Vector2(roundf((size.x-scrim.size.x)*.5),roundf(y-TRAVEL*(1.0-visibility)))
	content.modulate.a = visibility

func _outcome_width() -> float:
	return minf(512.0,maxf(size.x-24.0,96.0))


func _good(id: String, amount: int) -> Dictionary:
	var caption := MATERIAL.name_of(id)
	var number := "×%d"%amount
	var text_width := ceili(F.display_font().get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x)
	var qty_width := ceili(F.display_font().get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x)
	return {"id":id,"caption":caption,"number":number,"quantity_x":43+text_width,"width":43+text_width+qty_width}


func _layout_outcome() -> void:
	var width := _outcome_width()
	var y := 74.0
	for label in [_subject,_detail]:
		label.visible = not label.source.is_empty()
		if not label.visible:
			continue
		label.position = Vector2(18,y)
		label.size = Vector2(width-36,1)
		label.size.y = maxf(label.get_minimum_size().y,32.0 if "{key:" in label.source else 23.0)
		y += label.size.y + 4
	var height := 121.0 if y == 74 and not _current.has("goods") else maxf(156,y+20)
	scrim.size = Vector2(width,height)
	_rich.size = scrim.size
	_rich.queue_redraw()
	_place()


func _draw_outcome() -> void:
	if _current.is_empty():
		return
	var size_px := _rich.size
	var x := roundf(size_px.x * .5)
	var y := 61 if size_px.y <= 121 else 47
	var font := QUEST_STYLE._serif_font()
	var px := 36
	var width := font.get_string_size(_message,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	while px > 18 and width > size_px.x-120:
		px -= 2
		width = font.get_string_size(_message,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	_rich.draw_texture_rect(scrim.texture,Rect2(Vector2.ZERO,size_px).grow(-4),false,Color(1,1,1,.43))
	for side in [-1,1]:
		var end := Vector2(roundf(x+side*(width*.5+32)),y+1)
		F.diamond(_rich,end,9,Color("#18141c"))
		F.diamond(_rich,end,7.5,GOLD)
		F.diamond(_rich,end,6,Color("#31252b"))
		F.diamond(_rich,end,3,GOLD)
		var length := minf(65.0,x-width*.5-46)
		if length > 0:
			var start := end + Vector2(side*12,0)
			_rich.draw_polyline_colors(PackedVector2Array([start,start+Vector2(side*length,0)]),
					PackedColorArray([GOLD,Color(GOLD,0)]),2)
	var pos := Vector2(0,roundf(y+(font.get_ascent(px)-font.get_descent(px))*.5))
	_rich.draw_string_outline(font,pos,_message,HORIZONTAL_ALIGNMENT_CENTER,size_px.x,px,5,Color("#18141c"))
	_rich.draw_string(font,pos,_message,HORIZONTAL_ALIGNMENT_CENTER,size_px.x,px,GOLD)
	if not _current.has("goods"):
		return
	var groups: Array[Dictionary] = []
	var total := -22
	for id in _current.goods:
		var group := _good(id,_current.goods[id])
		groups.append(group)
		total += group.width+22
	var left := roundi(x-total*.5)
	for item in groups:
		_rich.draw_texture_rect(ART.ingredient(item.id),Rect2(left,77,32,32),false)
		_rich.draw_string(F.display_font(),Vector2(left+36,100),item.caption,HORIZONTAL_ALIGNMENT_LEFT,-1,19,PAPER)
		_rich.draw_string(F.display_font(),Vector2(left+item.quantity_x,99),item.number,HORIZONTAL_ALIGNMENT_LEFT,-1,17,GOLD)
		left += item.width+22
