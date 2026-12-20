extends RefCounted
## Legacy streamed battle underlying unversioned campaign checkpoints.
## New campaign scene paths intentionally select V5; run its dedicated tests separately.

static func make_legacy(level_id: StringName = &"greyford_01") -> Node2D:
	var scene := load("res://scenes/battle.tscn") as PackedScene
	var stage := scene.instantiate() as Node2D
	stage.level_id = level_id
	return stage
