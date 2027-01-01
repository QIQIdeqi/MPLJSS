extends "res://ui/story_ui/quest_hud.gd"
## Route owners can prepend or replace steps. Resolve the surviving bearings in
## display order. Only the journal consumes the flattened, accessible text.
const CARD := preload("res://ui/story_ui/quest_hud.gd")
const GUIDE := preload("res://ui/story_ui/combat_target_guide.gd")
const PIXELS_PER_METER := preload("res://scripts/village_v2_gameplay_runtime.gd").PIXELS_PER_METER
var text := ""
var marked_text := ""
var enabled := false
var _offsets: Array[Vector2] = []
var _targets: Array[Vector2] = []
var _cards: Array[Control] = []
var _field: Node2D
var _yielded := false


func _ready() -> void:
	super._ready()
	content_origin = Vector2(32,117)
	_cards.append(self)
	install_compass()
	visible = enabled
	process_priority = 20
	set_process(false)


func begin() -> void:
	_offsets.clear()
	text = ""


func bearing(offset: Vector2) -> String:
	if not offset.is_finite() or offset.is_zero_approx():
		return ""
	if not is_inside_tree():
		return COMPASS.format_distance(offset.length() / PIXELS_PER_METER)
	_offsets.append(offset)
	return "{compass%d}" % (_offsets.size()-1)


func finish(field: Node2D) -> void:
	_field = field
	_targets.clear()
	var body := text if enabled else ""
	var paragraphs := PackedStringArray([""])
	for row in body.split("\n",false):
		var begin := row.find("{compass")
		if begin >= 0:
			var end := row.find("}",begin)
			var token := row.substr(begin,end-begin+1)
			var offset := _offsets[int(token.substr(8))]
			text = text.replace(token,COMPASS.format_distance(offset.length()/PIXELS_PER_METER))
			row = row.replace(token,"")
			if not _targets.is_empty():
				paragraphs.append("")
			_targets.append(field.player.position+offset)
		paragraphs[-1] += row+"\n"
	marked_text = text
	text = INPUT_LINE.plain(marked_text)
	var event = field.get("world_events")
	_yielded = enabled and event != null and event.state in [event.State.ACTIVE,event.State.RESULT]
	visible = enabled and not _yielded
	set_process(visible and not _targets.is_empty())
	if not visible:
		# Do not animate a stale objective back in after the event owned this slot.
		for card in _cards:
			if not card._state.is_empty():
				card.present("","")
				card._stop_exit()
				card.hide()
			card._compass.dismiss()
		return
	var y := content_origin.y
	for i in paragraphs.size():
		if i == _cards.size():
			var extra := CARD.new()
			extra.name = "AdditionalTask%d" % (i+1)
			add_child(extra)
			extra.install_compass()
			_cards.append(extra)
		var card = _cards[i]
		if i > 0:
			card.content_origin = Vector2(content_origin.x,y)
			card.show()
		var lines := _lines(paragraphs[i])
		var heading := lines[0] if not lines.is_empty() else ("目标" if i < _targets.size() else "")
		var body_copy := "\n".join(lines.slice(1))
		card.present(heading,body_copy,"route:"+heading.get_slice("　",0),true)
		_project(card,i)
		y += card._foreground.scrim.size.y + 2
	for i in range(paragraphs.size(),_cards.size()):
		_cards[i].hide()


func occupied_rect() -> Rect2:
	var bounds := Rect2()
	for card in _cards:
		if card.is_visible_in_tree() and not card._state.is_empty():
			# The soft, fully transparent tail of the scrim is not a label.
			var ink: Rect2 = card._foreground.icon.get_global_rect()
			if card._compass.visible:
				ink = ink.merge(card._compass.get_global_rect())
			for label: Label in [card._foreground.title,card._foreground.description]:
				if not label.visible:
					continue
				var block := label.get_global_rect()
				if label.get_line_count() == 1:
					block.size.x = minf(block.size.x,_line_width(label))
				ink = ink.merge(block)
			bounds = ink if not bounds.has_area() else bounds.merge(ink)
	return bounds


func _line_width(label: Label) -> float:
	return label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x


func _lines(copy: String) -> PackedStringArray:
	var lines := PackedStringArray()
	for part in copy.replace(" · ","\n").split("\n",false):
		var line := part.strip_edges()
		if line.is_empty():
			continue
		if not lines.has(line):
			lines.append(line)
	return lines


func _project(card: Control, index: int) -> void:
	if index >= _targets.size():
		card.present_direction(Vector2.ZERO,0.0)
		return
	var here: Vector2 = _field.player.position
	var target := _targets[index]
	var direction := GUIDE._bearing(_field,here,target,GUIDE.project(_field,here),GUIDE.in_front(_field,target))
	card.present_direction(direction,here.distance_to(target)/PIXELS_PER_METER)


func guide_event(tracker: Control) -> void:
	if _yielded:
		_project(tracker,0)
	else:
		tracker.present_direction(Vector2.ZERO,0.0)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		for i in _targets.size():
			_project(_cards[i],i)
