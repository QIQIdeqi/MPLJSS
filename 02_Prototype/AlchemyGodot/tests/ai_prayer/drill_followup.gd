extends "res://tests/drill_followup.gd"
## Run the original stage, inputs, path and sprite assertions on prayer projections.
const F := preload("res://tests/ai_prayer/fixture.gd")

func _setup(number: int, runes: Array, offsets: Array) -> void:
	var host := F.route_setup(stage,number,runes,offsets)
	_check(host.begins_with("pr1_") and TABLE.number(host)==number,"projected route "+str(number))
	q = stage.quality_battle.runes
	_check(q.hosts==[host] and q.tracking_enabled()==("tracking" in runes),"bindings belong to the actual host")
