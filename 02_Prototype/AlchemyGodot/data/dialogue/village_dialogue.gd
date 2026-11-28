extends Resource

@export var id: StringName
@export var npc_id: StringName
@export var location: Vector2
@export var target: String
@export var speakers: PackedStringArray
@export_multiline var lines: PackedStringArray
@export var repeat_hint: String
@export var reveal_recipe: String
@export var first_clear_materials: Dictionary[String, int]
