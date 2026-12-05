extends Control
## Short diegetic village speech. This overlay never takes input or advances story.
const FONT_SIZE := 17
const PAD := Vector2(15, 8)
const MAX_WIDTH := 352.0
const TAIL := 10.0
const DARK := Color("#3a3127")
const BORDER := Color("#ad9164")
const NPC_PAPER := Color("#fbefcf")
const PLAYER_PAPER := Color("#eef0d6")
var message := ""
var npc_id := ""
var from_player := false
var age := 0.0
var duration := 0.0
var label: Label
var body := Rect2()
var anchor := Vector2.INF
var tip := Vector2.ZERO
var skin: StyleBoxFlat

func _ready() -> void:
	name = "VillageSpeechBubble"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	label = Label.new()
	label.name = "Line"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", DARK)
	label.add_theme_constant_override("line_spacing", 3)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	skin = StyleBoxFlat.new()
	skin.set_corner_radius_all(7)
	skin.set_border_width_all(1)
	skin.border_color = BORDER
	skin.shadow_color = Color(0.09, 0.07, 0.04, 0.42)
	skin.shadow_size = 3
	skin.shadow_offset = Vector2(0, 2)
	hide()

func say(line: String, actor_id: String, is_player: bool, seconds: float) -> void:
	message = line.strip_edges()
	npc_id = actor_id
	from_player = is_player
	age = 0.0
	# Give longer authored lines time to read without keeping short replies up.
	duration = maxf(seconds, minf(6.5, 0.7 + float(message.length()) / 13.0))
	label.text = message
	skin.bg_color = PLAYER_PAPER if from_player else NPC_PAPER

func clear() -> void:
	message = ""
	npc_id = ""
	from_player = false
	hide()

func advance(delta: float) -> void:
	if message.is_empty():
		return
	age += maxf(0.0, delta)
	if age >= duration:
		clear()

func place(head: Vector2, clearance: float) -> void:
	anchor = head
	if message.is_empty() or not head.is_finite() or not Rect2(Vector2.ZERO, size).grow(3.0).has_point(head):
		hide()
		return
	var font := label.get_theme_font("font")
	var text_width := font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var width := clampf(ceilf(text_width), 18.0, maxf(18.0, minf(MAX_WIDTH, size.x - 58.0)))
	label.size.x = width
	var label_height := maxf(font.get_height(FONT_SIZE), label.get_minimum_size().y)
	var width_with_pad := width + PAD.x * 2.0
	var height_with_pad := label_height + PAD.y * 2.0
	tip = head - Vector2(0, clearance)
	var x := clampf(tip.x - width_with_pad * 0.5, 12.0, maxf(12.0, size.x - width_with_pad - 12.0))
	# Normally centered above the speaker. Near the top edge shift alongside
	# the head so text stays readable without resting on the sprite or HUD.
	var y := tip.y - TAIL - height_with_pad
	if y < 12.0:
		var right_x := head.x + 30.0
		var left_x := head.x - width_with_pad - 30.0
		x = right_x if right_x + width_with_pad + 12.0 < size.x else maxf(12.0, left_x)
		y = clampf(head.y - height_with_pad, 12.0, maxf(12.0, size.y - height_with_pad - 12.0))
		tip = Vector2(head.x + (4.0 if x > head.x else -4.0), head.y - 6.0)
	var lift := (1.0 - smoothstep(0.0, 0.16, age)) * 4.0
	body = Rect2(Vector2(x, y - lift).round(), Vector2(width_with_pad, height_with_pad))
	label.position = body.position + PAD
	label.size = Vector2(width, label_height)
	modulate.a = minf(smoothstep(0.0, 0.16, age + 0.025), smoothstep(0.0, 0.24, duration - age))
	show()
	queue_redraw()

func _draw() -> void:
	if skin == null or not body.has_area():
		return
	var a: Vector2
	var b: Vector2
	if tip.y >= body.end.y:
		var x := clampf(tip.x, body.position.x + 12.0, body.end.x - 12.0)
		a = Vector2(x - 5.0, body.end.y - 1.0)
		b = Vector2(x + 5.0, body.end.y - 1.0)
	else:
		var x := body.position.x + 1.0 if tip.x < body.get_center().x else body.end.x - 1.0
		var y := clampf(tip.y, body.position.y + 11.0, body.end.y - 11.0)
		a = Vector2(x, y - 4.0)
		b = Vector2(x, y + 4.0)
	draw_style_box(skin, body)
	draw_colored_polygon(PackedVector2Array([a, tip, b]), skin.bg_color)
	draw_polyline(PackedVector2Array([a, tip, b]), BORDER, 1.0, true)
