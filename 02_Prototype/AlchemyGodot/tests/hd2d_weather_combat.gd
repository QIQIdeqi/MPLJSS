extends SceneTree
## Keep the same driver for editor captures and isolated Windows Release runs.

func _initialize() -> void:
	root.add_child(preload("support/weather_combat.gd").new())
