extends Resource
## Runtime view assembled from the shared story plan; not an authoring asset.

@export var id: StringName
@export var npc_id: StringName
@export var location: Vector2
@export var target: String
@export var speakers: PackedStringArray
@export_multiline var lines: PackedStringArray
@export var repeat_hint: String
