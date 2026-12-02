extends Control

@onready var speaker: Label = $Lines/Speaker
@onready var line: Label = $Lines/Line

func _ready() -> void:
	hide()

func show_page(who: String, words: String) -> void:
	speaker.text = who
	line.text = words
	show()
