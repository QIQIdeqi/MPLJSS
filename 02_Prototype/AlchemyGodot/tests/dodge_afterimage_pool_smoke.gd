extends SceneTree

const WORLD := preload("res://scripts/hd_battle_world.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, cue: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("AFTERIMAGE_POOL_FAIL ", cue)

func visible_count(items: Array) -> int:
	var count := 0
	for item in items:
		if item.visible:
			count += 1
	return count

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.field_seed = 77
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	await physics_frame
	var world := WORLD.new()
	world.landscape = WORLD.LANDSCAPE.new()
	world.add_child(world.landscape)
	world.add_child(world.attack_effects)
	world.add_child(world.combo_effects)
	world.field = field
	root.add_child(world)
	world._dodge_projection.setup(world, world.surface_at)
	world.update_actor_cards()
	check_dodge(field.player, world)
	check_enemies(field, world)
	check_projectiles(field.player.position, world)
	check_accents(field.player.position, world)
	world.queue_free()
	field.queue_free()
	await process_frame
	await process_frame
	print("AFTERIMAGE_POOL checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

func check_dodge(hero, world: WORLD) -> void:
	var trail = hero.dodge_trail
	var hd = world._dodge_projection
	var origin: Vector2 = hero.position
	var first: Sprite2D = trail.frames[0]
	check(visible_count(trail.frames) == 0 and visible_count(hd.cards) == 0, "empty when idle")
	hero.locked = false
	hero.direction = Vector2.RIGHT
	hero.facing = hero.Facing.RIGHT
	hero.dodge = hero.DODGE_DURATION
	hero._phase_endpoint = origin + hero.direction * hero.DODGE_DURATION * hero.DODGE_SPEED
	hero._phase_start = origin
	hero._phase_last_clear = origin
	hero.track_dodge_motion = Callable()
	for tick in 10:
		hero._physics_process(1.0 / 60.0)
	world.update_actor_cards()
	check(visible_count(trail.frames) == 5 and visible_count(hd.cards) == 5, "full stride across five prebuilt poses")
	check(first.region_rect != hero.art.region_rect and first.modulate.a < trail.frames[4].modulate.a, "first pose is frozen and fading")
	for i in 5:
		var flat: Sprite2D = trail.frames[i]
		var card: Sprite3D = hd.cards[i]
		var at := origin + Vector2.RIGHT * (i * 18.0)
		check(flat.global_position.is_equal_approx(hero.art.global_position + at - hero.position), "actual feet in flat view")
		check(card.position.is_equal_approx(world.surface_at(at)) and card.texture == flat.texture and card.region_rect == flat.region_rect, "same pose on HD ground")
	var alpha := first.modulate.a
	hero.locked = true
	hero._physics_process(.2)
	check(is_equal_approx(first.modulate.a, alpha), "locked player freezes trail")
	trail.advance(.25, hero.art, hero.position)
	world.update_actor_cards()
	check(visible_count(trail.frames) == 0 and visible_count(hd.cards) == 0, "expires together")
	hero.facing = hero.Facing.LEFT
	hero.update_pose(hero.Pose.DODGE, .05)
	trail.segment(hero.art, hero.position + Vector2(240, 40), hero.position, true, true)
	world.update_actor_cards()
	check(first == trail.frames[0] and first.region_rect == hero.art.region_rect and visible_count(hd.cards) == 1, "gate jumps only show departure and reuse a new facing")
	trail.advance(.01, hero.art, hero.position + Vector2(500, 0))
	world.update_actor_cards()
	check(visible_count(hd.cards) == 0 and visible_count(trail.frames) == 0, "room change clears both views")

func check_enemies(field, world: WORLD) -> void:
	var origin: Vector2 = field.player.position
	var first: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(ENEMY.Kind.SKELETON), origin + Vector2(65, 0))
	first.body.show_hurt()
	world.update_actor_cards()
	var card: Sprite3D = world.actor_cards[first.body.art.get_instance_id()]
	check(card.visible and card.material_override != null, "first enemy flashed")
	field.enemies.erase(first)
	world.update_actor_cards()
	check(not card.visible and card.material_override == null, "card retired without carrying the flash")
	var next: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(ENEMY.Kind.SLIME), origin + Vector2(45, 0))
	world.update_actor_cards()
	check(card == world.actor_cards[next.body.art.get_instance_id()] and card.texture == next.body.art.texture and card.material_override == null, "reuse card for a different enemy")
	field.enemies.append(first)

func check_projectiles(origin: Vector2, world: WORLD) -> void:
	var state := {"pos": origin, "finished": false, "_pool_generation": 1}
	world._track_projectile(state, Color.WHITE)
	var core: Sprite3D = world.tracked_projectiles[0].core
	state.finished = true
	world._update_tracked_fx(.01)
	world._update_tracked_fx(0)
	check(not core.visible and world._bolt_tails.size() == 1, "only dust remains after impact, pause preserves it")
	world._update_tracked_fx(.2)
	state.finished = false
	state._pool_generation = 2
	world._track_projectile(state, Color.CYAN)
	check(core.visible and core == world.tracked_projectiles[0].core and core.modulate == Color.CYAN, "reuse bolt with fresh tint")
	state._pool_generation = 3
	world._update_tracked_fx(.01)
	check(world.tracked_projectiles.is_empty() and not core.visible, "generation mismatch cannot follow a new shot")
	world._skill_burst(origin, Color.DARK_RED, 8, 0.5)
	var burst: CPUParticles3D = world._short_bursts[0].particles
	world._update_tracked_fx(.6)
	world._skill_burst(origin, Color.CYAN, 12, 1.0)
	check(burst == world._short_bursts[0].particles and burst.amount == 12 and burst.visible, "reuse particle burst without dropping density")
	world.clear_skill_fx()
	check(not burst.visible and world._short_bursts.is_empty() and world._bolt_tails.is_empty(), "room change flushes only active effects")

func check_accents(origin: Vector2, world: WORLD) -> void:
	var accents := WORLD.ACCENTS.new()
	world.add_child(accents)
	var point := world.surface_at(origin)
	accents.burst(point, 6)
	var hit = accents._bursts[0]
	accents.cast(world, {"skill_id":"quality_contact_fx", "event":"touch", "target":origin, "state":{"attribute":"潮汐"}})
	accents.begin_view(Basis.IDENTITY, 0.0)
	accents.end_view()
	check(hit.age == 0.0 and hit.colour == accents.PALETTE.main_color("潮汐") and accents.multimesh.visible_instance_count >= 6, "paused contact keeps family tint and fragments")
	accents.begin_view(Basis.IDENTITY, .20)
	accents.end_view()
	check(not accents.visible and accents._idle_bursts.size() == accents.MAX_BURSTS and accents._idle_lights.size() == accents.MAX_LIGHTS, "expired HD contacts return every slot")
	accents.burst(point, 2)
	accents.begin_view(Basis.IDENTITY, .05)
	accents.end_view()
	check(accents._bursts[0] == hit and hit.colour == accents.OCHRE and accents.multimesh.visible_instance_count == 2, "new contact refreshes tint and fragment count")
	accents.clear()
	check(accents._idle_bursts.size() == accents.MAX_BURSTS and not accents.visible, "clearing a stage returns active contacts")
