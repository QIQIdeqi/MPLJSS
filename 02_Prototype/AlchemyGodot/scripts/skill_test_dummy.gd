extends Node2D

const CHARACTER_ART := preload("res://scripts/hd2d/character_art.gd")

var art := Sprite2D.new()
var _flash_left := 0.0


func _ready() -> void:
	art.name = "Art"
	art.texture = load(CHARACTER_ART.ROOT + "dummy.png")
	art.scale = Vector2.ONE * (40.0 / 52.0)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.position.y = -20.0
	add_child(art)
	set_process(false)


func show_hurt() -> void:
	_flash_left = 0.11
	art.modulate = Color(1.65, 1.12, 0.87)
	set_process(true)


func _process(delta: float) -> void:
	_flash_left -= delta
	if _flash_left <= 0.0:
		art.modulate = Color.WHITE
		set_process(false)
