extends SceneTree
## godot --headless --path . --script res://tests/manor_hand_walk.gd -- --migration-test
## Sample the same Sprite3D cards used by the live HD view, even on headless CI.
const WORLD := preload("res://scripts/hd_battle_world.gd")
const ROOM := "res://scenes/levels/greyford_01_boss.tscn"
const DT := 1.0 / 60.0
var world := WORLD.new()
var live: Dictionary[int,bool] = {}
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors < 5:
			push_error(message)

func walking_frame(hand, frames: Dictionary) -> void:
	var a: Sprite2D = hand.art
	world.update_enemy_card(a,hand.global_position,live)
	var card: Sprite3D = world.actor_cards[a.get_instance_id()]
	check(card.texture.resource_path.ends_with("/" + hand.role + "_walk.png") \
			and card.frame == a.frame and card.flip_h == (not hand.left) \
			and card.hframes == 4 and card.vframes == 3, "HD walk: " + hand.role)
	frames[card.frame] = true

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = load(ROOM).instantiate()
	field.stage_active = false
	field.field_seed = 82
	root.add_child(field)
	current_scene = field
	field.activate_stage()
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	if not field.manor_intro:
		field._start_manor_intro(field.player.movement_bounds)
	root.add_child(world)
	var room = field.boss.manor
	field._physics_process(6.95)
	var files := [{},{},{},{},{},{}]
	for tick in 55:
		field._physics_process(DT)
		for member in room.members:
			walking_frame(member.body,files[member.body.manor_slot])
		if tick == 12:
			var before: int = room.members[0].body.art.frame
			paused = true
			field._physics_process(0.4)
			paused = false
			check(room.members[0].body.art.frame == before,"formation pauses")
	check(files.all(func(cels): return cels.size() == 12), "all six march")
	field._physics_process(8.0)
	for member in room.members:
		var mob = member.body
		check(mob.art.texture.resource_path.ends_with("/" + mob.role + ".png"), "idle on handover")
	# Use the real chase tick, keeping a distant target to exercise every role in both directions.
	for member in room.members.slice(0,3):
		var mob = member.body
		mob.cooldown = 5.0
		for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			mob.position = field.boss.travel_bounds.get_center()
			var seen := {}
			for step in 60:
				room._hand_tick(member,DT,mob.position + direction * 500.0)
				walking_frame(mob,seen)
			check(seen.size() == 12, "full cycle: " + mob.role + str(direction))
		var before: int = mob.art.frame
		mob.show_hurt(Vector2.LEFT)
		check(mob.art.frame == before, "hit flash preserves gait")
		var phase: float = mob.stride
		member.freeze_left = DT * 2
		room._hand_tick(member,DT,mob.position + Vector2.LEFT * 500.0)
		check(not mob.walking and mob.stride == phase and mob.art.frame == 0,"freeze stops legs")
		var at: Vector2 = mob.position
		room._hand_tick(member,DT,at)
		check(not mob.walking and mob.position == at and mob.art.frame == 0,"in reach rests")
		mob.position.x = mob.travel_bounds.position.x
		room._hand_tick(member,DT,mob.position + Vector2.LEFT * 500.0)
		check(not mob.walking and mob.stride == phase, "blocked at wall rests")
	var save: Dictionary = room.snapshot()
	room.restore(save)
	check(room.members[0].body.stride == save.hands[0].stride, "resume gait")
	for hand: Dictionary in save.hands:
		hand.erase("stride")
	room.restore(save)
	check(room.members.size() == 6 and room.members.all(func(m): return m.body.stride == 0.0), "legacy checkpoint")
	var first = room.members[0].body
	room._hand_tick(room.members[0],DT,first.position + Vector2.RIGHT * 500.0)
	check(first.walking,"legacy checkpoint resumes walking")
	var last_pose: Texture2D = first.art.texture
	first.play_death()
	first.update_art()
	check(first.dying and first.art.texture == last_pose and first.velocity.is_zero_approx(), "death keeps final pose")
	first.return_to_manor()
	check(first.parked and not first.visible, "recycled hand hidden")
	world.attack_effects.free()
	world.queue_free()
	field.queue_free()
	await process_frame
	await process_frame
	print("MANOR_HAND_WALK checks=",checks," errors=",errors)
	quit(int(errors > 0))
