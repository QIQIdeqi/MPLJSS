extends CanvasLayer

signal skip_requested
signal paused_input(event: InputEvent)

const NARRATION := preload("res://scripts/picture_book/narration.gd")
const HINT := preload("res://scripts/hd2d/input_hint.gd")
const MAX_ROWS := 3
const TALK_SPEED := 1.85

@onready var story: Control = $Story
@onready var cast := $Story/Cast
@onready var speaker: Label = $Story/Speaker
@onready var line: Label = $Story/Line
@onready var skip := $Story/Skip
@onready var next_mark: Control = $Story/Continue
var _text_clock := NARRATION.new()
var _elapsed := 0.0
var _rest := ""
var _fade: Tween


func _ready() -> void:
	set_process(false)
	set_process_input(process_mode == Node.PROCESS_MODE_WHEN_PAUSED)
	visibility_changed.connect(_on_visibility_changed)
	skip.pressed.connect(skip_requested.emit)
	skip.place_top_right()
	line.draw.connect(HINT.draw_story_keys.bind(line))
	line.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	$Story/Divider.draw.connect(_draw_divider)
	next_mark.draw.connect(_draw_arrow)


func _input(event: InputEvent) -> void:
	# Battles pause the field, so only the panel can receive these events.
	if visible:
		paused_input.emit(event)


func begin_story(speakers: PackedStringArray, step_id: String = "") -> void:
	_reset()
	cast.prepare(speakers, step_id)
	story.modulate.a = 0.0
	_fade = create_tween()
	_fade.tween_property(story, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE)
	set_process(true)
	show()


func is_skip_at(point: Vector2) -> bool:
	return visible and skip.get_global_rect().has_point(point)


func _on_visibility_changed() -> void:
	if not visible:
		_reset()


func _reset() -> void:
	if _fade:
		_fade.kill()
	cast.clear()
	_rest = ""
	set_process(false)


func show_page(who: String, words: String) -> void:
	var name_text := who.strip_edges()
	speaker.text = "" if name_text == "旁白" else name_text
	cast.focus_speaker(speaker.text)
	_play(words)


func _play(words: String) -> void:
	_elapsed = 0.0
	next_mark.hide()
	line.visible_characters = -1
	line.text = words
	_rest = ""
	# 用实际排版行数切分超长对白，补完一屏后再翻到下一屏。
	if line.get_line_count() > MAX_ROWS:
		var first := 1
		var last := words.length()
		while first < last:
			var mid := (first + last + 1) >> 1
			line.text = words.left(mid)
			if line.get_line_count() > MAX_ROWS:
				last = mid - 1
			else:
				first = mid
		line.text = words.left(first)
		_rest = words.substr(first)
	_text_clock.prepare(line.text, 0.0)
	_text_clock.reveal(line, 0.0)


func reveal_page() -> bool:
	if line.visible_characters != -1:
		line.visible_characters = -1
		next_mark.show()
		return true
	if not _rest.is_empty():
		_play(_rest)
		return true
	return false


func _process(delta: float) -> void:
	_elapsed += delta
	if line.visible_characters != -1:
		_text_clock.reveal(line, _elapsed * TALK_SPEED)
	if line.visible_characters == -1:
		next_mark.show()
		next_mark.position.y = 657 + 2.5 * sin(_elapsed * 4.0)


func _draw_divider() -> void:
	var rule: Control = $Story/Divider
	var a := Vector2(6, 6)
	var b := Vector2(rule.size.x - 6, 6)
	var ink := Color(1, 1, 1, 0.85)
	rule.draw_line(a, b, ink, 2.0, true)
	rule.draw_circle(a, 6, ink, true, -1, true)
	rule.draw_circle(b, 6, ink, true, -1, true)


func _draw_arrow() -> void:
	var ink := Color(1, 1, 1, 0.92)
	next_mark.draw_colored_polygon(PackedVector2Array([Vector2(0,0), Vector2(22,0),
		Vector2(16,10), Vector2(6,10)]), ink)
	next_mark.draw_line(Vector2(4,21), Vector2(18,21), ink, 2.0, true)
