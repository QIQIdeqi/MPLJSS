extends "res://scripts/skill_test_stage.gd"

var trace: Array = []
var hops: Array[Dictionary] = []
var rune_fx: Array[Dictionary] = []

func play_skill_fx(info: Dictionary) -> void:
	if info.skill_id == "quality_rune_fx":
		rune_fx.append(info)
	if info.event == "flight" and info.get("state", {}).get("rune_flight", "") == "bounce":
		trace.append([info.skill_id, "bounce_flight"])
	if info.event == "hop":
		hops.append({"from": info.from, "target": info.target})
	trace.append([info.skill_id, info.event, int(info.get("split_side", 0)), info.get("radius", 0.0)])
	super.play_skill_fx(info)

func damage_enemy(entry: Dictionary, damage: float, critical := false) -> float:
	trace.append(["damage", enemies.find(entry), snappedf(damage, 0.001)])
	return super.damage_enemy(entry, damage, critical)
