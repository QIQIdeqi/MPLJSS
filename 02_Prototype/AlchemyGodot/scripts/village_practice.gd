extends "res://scripts/skill_test_stage.gd"
## Only the practice dummies and the existing starter bolt run here. A disabled
## private World2D isolates the test actor from the real player's movement and save.
## No test menu, field generation, inventory, quest, stats or loot hooks.

const PLAN := preload("res://scripts/hd2d/village/riverside_layout.gd")
const FEEDBACK := preload("res://scripts/hd2d/village/straw_feedback.gd")
var straw_fx: FEEDBACK
var yard_map: VILLAGE_LAYOUT
var trainee: CharacterBody2D


func _ready() -> void:
	$Interface.hide()
	player.position = TEST_SPAWN
	setup_combat_skills(ABILITIES.ABILITY_INITIAL)



func connect_yard(mapping: VILLAGE_LAYOUT, rig: Node3D) -> void:
	yard_map = mapping
	trainee = rig.walker
	set_test_dummy_count(mapping.practice_targets.size())
	for i in mapping.practice_targets.size():
		enemies[i].body.position = mapping.to_pixel(mapping.practice_targets[i])
	straw_fx = FEEDBACK.new()
	straw_fx.name = "StrawFeedback"
	rig.add_child(straw_fx)
	straw_fx.setup(rig.scenery.riverside.targets, rig.camera)


func tick_yard(delta: float, feet: Vector2) -> void:
	player.position = feet
	advance_basic_projectiles(delta)
	advance_combat_skills(delta, true)
	straw_fx.advance(delta, basic_projectiles, yard_map)


func stop_yard() -> void:
	if is_instance_valid(straw_fx):
		straw_fx.reset()
		straw_fx.queue_free()


func play_skill_fx(info: Dictionary) -> void:
	# Idle sprites face the firing line. Do not change the player's movement
	# direction or interfere with a walk, dash or a direction held by the user.
	if info.get("event") == "cast" and trainee.pose == trainee.Pose.IDLE:
		trainee.facing = trainee.Facing.UP


func show_enemy_hit_feedback(entry: Dictionary, damage: float, critical := false) -> void:
	straw_fx.hit(enemies.find(entry), damage, basic_bolt_damage(), critical)
