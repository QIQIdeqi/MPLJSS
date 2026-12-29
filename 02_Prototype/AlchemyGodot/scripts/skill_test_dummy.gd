extends Node2D

const CHARACTER_ART := preload("res://scripts/hd2d/character_art.gd")

const CONTACT := preload("res://scripts/run/combat_contact_feedback.gd")
const ANCHOR := Vector2(0,-20)
const REACTION := 0.15
var _impulse := Vector2.ZERO
var art := Sprite2D.new()
var _flash_left := 0.0


func _ready() -> void:
	art.name = "Art"
	art.texture = load(CHARACTER_ART.ROOT + "dummy.png")
	art.scale = Vector2.ONE * (40.0 / 52.0)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.position = ANCHOR
	add_child(art)
	set_process(false)


func show_hurt(impulse := Vector2.ZERO) -> void:
	_impulse = impulse
	art.position = ANCHOR + CONTACT.recoil(_impulse, 0.0)
	_flash_left = REACTION
	art.modulate = Color(1.65, 1.12, 0.87)
	set_process(true)


func _process(delta: float) -> void:
	_flash_left -= delta
	art.position = ANCHOR + CONTACT.recoil(_impulse, REACTION - _flash_left)
	if _flash_left < REACTION - 0.08:
		art.modulate = Color.WHITE
	if _flash_left <= 0.0:
		set_process(false)
