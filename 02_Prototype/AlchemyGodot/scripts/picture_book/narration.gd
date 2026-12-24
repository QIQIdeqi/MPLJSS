@tool
extends RefCounted
## Reveal the already shaped caption. The playback clock also drives pause, seek and skip.

var _times := PackedFloat64Array()
var end_time := 0.0

func prepare(text: String, start: float) -> void:
	_times.resize(text.length())
	end_time = start
	var previous := ""
	for i in text.length():
		var c := text[i]
		if c != "\n":
			end_time += _delay(previous, c)
			previous = c
		_times[i] = end_time

func reveal(label: Label, time: float) -> void:
	var count := -1 if time >= end_time else _times.bsearch(time, false)
	if label.visible_characters != count:
		label.visible_characters = count

static func _delay(previous: String, next: String) -> float:
	if previous.is_empty():
		return 0.055
	if next in "」』":
		return 0.065
	if previous == "…":
		return 0.12 if next == "…" else 0.41
	if previous == "—":
		return 0.08 if next == "—" else 0.31
	if previous in "，、：":
		return 0.225
	if previous in "。？！":
		return 0.33
	return 0.09
