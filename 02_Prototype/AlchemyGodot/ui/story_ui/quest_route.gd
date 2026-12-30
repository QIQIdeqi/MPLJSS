extends Panel
## Inline compass slots in the existing gathering plate. Route owners may prepend,
## replace or drop whole lines before layout. Resolve only the slots that survived.
const COMPASS := preload("res://ui/story_ui/quest_compass.gd")
const GUIDE := preload("res://ui/story_ui/combat_target_guide.gd")
# The campaign and village share a 100 px metre. Use the lightweight mapping
# rather than loading the full battle renderer for journal/hint formatting.
const PIXELS_PER_METER := preload("res://scripts/village_v2_gameplay_runtime.gd").PIXELS_PER_METER
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const INSET := 9.0
const TYPE_SIZE := 16
var text := ""
var _copy: Label
var _offsets: Array[Vector2] = []
var _controls: Array[COMPASS] = []
var _targets: Array[Vector2] = []
var _field: Node2D

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_copy = Label.new()
	_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_copy.position = Vector2(INSET,INSET)
	_copy.add_theme_font_size_override("font_size", TYPE_SIZE)
	_copy.add_theme_color_override("font_color", FOLIO.HONEY)
	add_child(_copy)
	var plate := FOLIO.box(Color(FOLIO.INK,0.93), FOLIO.GOLD,5,0)
	plate.border_width_left = 3
	add_theme_stylebox_override("panel",plate)
	_add_compass()
	process_priority = 20 # After the battle camera.
	set_process(false)

func _add_compass() -> void:
	var item := COMPASS.new()
	if not _controls.is_empty():
		item.name = "TaskCompass%d" % (_controls.size()+1)
	add_child(item)
	_controls.append(item)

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
	var body := text if visible else ""
	var font := _copy.get_theme_font("font")
	var space := maxf(1.0, font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT,-1,TYPE_SIZE).x)
	var stride := _copy.get_line_height() + _copy.get_theme_constant("line_spacing")
	var pattern := "{compass"
	var start := body.find(pattern)
	while start >= 0:
		var end := body.find("}",start)
		var index := int(body.substr(start + pattern.length(), end-start-pattern.length()))
		var offset := _offsets[index]
		var token := body.substr(start,end-start+1)
		var row := body.left(start)
		var x := font.get_string_size(row.substr(row.rfind("\n")+1), HORIZONTAL_ALIGNMENT_LEFT,-1,TYPE_SIZE).x
		var y := row.count("\n") * stride + _copy.get_line_height() * 0.5
		var i := _targets.size()
		if i == _controls.size():
			_add_compass()
		_targets.append(field.player.position + offset)
		var item := _controls[i]
		item.position = Vector2(INSET+x, INSET+y-COMPASS.HEIGHT*0.5).round()
		_project(i)
		# Keep readable meter values in the journal and reserve only the exact
		# visual width of the control in the native multiline label.
		text = text.replace(token, COMPASS.format_distance(offset.length() / PIXELS_PER_METER))
		body = body.replace(token, " ".repeat(ceili(item.size.x/space)))
		start = body.find(pattern)
	for i in range(_targets.size(),_controls.size()):
		_controls[i].dismiss()
	set_process(not _targets.is_empty())
	if _copy.text != body:
		_copy.text = body
		_copy.reset_size()
		size = _copy.size + Vector2.ONE * (2.0*INSET)

func _project(i: int) -> void:
	var here: Vector2 = _field.player.position
	var target := _targets[i]
	var bearing := GUIDE._bearing(_field, here, target, GUIDE.project(_field,here), GUIDE.in_front(_field,target))
	_controls[i].present(bearing, here.distance_to(target) / PIXELS_PER_METER)

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		for i in _targets.size():
			_project(i)
