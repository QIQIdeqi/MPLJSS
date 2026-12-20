extends SceneTree
## Seeded gameplay contract: real generated sockets, field F input and spawns.
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
const C := preload("res://scripts/world_events/catalog.gd")
const LEGACY_PRESSURE := preload("res://scripts/world_events/pressure.gd")
const LEGACY_EVENTS := preload("res://scripts/world_events/runtime.gd")
const SLOTS := [
	Vector2i.ZERO, Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1),
	Vector2i(1,1), Vector2i(-1,2), Vector2i(2,-2), Vector2i(3,2), Vector2i(-4,-2),
	Vector2i(8,0), Vector2i(-8,1), Vector2i(-9,4), Vector2i(12,-3),
	Vector2i(18,9), Vector2i(-12,-7),
]
# Baseline means from these same seed-26 sockets. The fixed altar elite is excluded.
const BASELINE := {
	C.Kind.WAVES:223.0, C.Kind.SECTORS:906.0, C.Kind.ALTARS:271.0,
	C.Kind.RECOVER:340.0, C.Kind.DEFEND:340.0, C.Kind.EMPOWERED:612.0,
}

var field
var events
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	field = (load(SCENE) as PackedScene).instantiate()
	field.stage_active = false
	field.field_seed = 26
	field.save_path = "user://qa_wilds_event_perimeter_%d.cfg" % OS.get_process_id()
	root.add_child(field)
	current_scene = field
	check(field.startup_complete and field.profile_path().is_empty(), "canonical selectable scene uses an isolated test profile")
	if not field.startup_complete:
		quit(1)
		return
	field.set_physics_process(false)
	field.stage_active = true
	events = field.world_events
	var campaign:=LEGACY_EVENTS.new()
	campaign.field=field
	check(is_equal_approx(campaign._defense_damage_scale(), LEGACY_PRESSURE.RAIDER_STRIKE_SCALE),
		"old campaign scenes still use original guardian durability")
	var seen := {}
	for key: Vector2i in SLOTS:
		var chunk: Dictionary = field._load_chunk(key)
		for site: Dictionary in chunk.sites:
			field.player.position = site.position
			events.tick(4.0 if events.state != events.State.NONE else 0.0)
			events.tick(0.0)
			if events.state != events.State.OFFERED or events.center != site.position or seen.has(events.kind):
				continue
			var kind: int = events.kind
			# Compare a roomy guardian site with the previous roomy reference;
			# narrow sites intentionally still fall back to their usable ring.
			if kind==C.Kind.DEFEND and float(site.radius)<400.0:
				continue
			press_f()
			check(events.state == events.State.ACTIVE and events.interaction.is_empty(), "F starts " + C.TITLES[kind] + " without charging")
			if events.state != events.State.ACTIVE:
				continue
			seen[kind] = true
			if kind == C.Kind.SECTORS:
				field.player.position = events.targets[0]
				events.tick(0.20)
			elif kind == C.Kind.ALTARS:
				check(events.mobs("sentry").size() == events.pressure_budget.altar_sentries and not events.elite_live, "altar begins with distinct sentries before its central elite")
				for target: Vector2 in events.targets:
					field.player.position = target
					press_f()
					events.tick(3.01)
				var fixed: Array[Dictionary] = events.mobs("elite")
				check(fixed.size() == 1 and fixed[0].body.position.is_equal_approx(site.position), "altar still summons its scripted central elite only after both channels")

			var members: Array[Dictionary] = events.mobs()
			check(not members.is_empty(), "actual pressure pack exists in " + C.TITLES[kind])
			sample_pack(kind, members, site.position)
			match kind:
				C.Kind.INTERACT: verify_puzzle(site.position)
				C.Kind.DEFEND: verify_guardian(site.position)
				C.Kind.RECOVER: verify_far_carrier(site.position)
			events.finish(false, "测试结束")
			check(events.mobs().is_empty(), "attempt cleanup removes all normal and optional event monsters")
		if key != Vector2i.ZERO:
			field._retire_chunk(key)
	check(seen.size() == C.TITLES.size(), "all seven playable event types exercised on real streamed terrain")
	print("WILDS PERIMETER %d/%d" % [checks-errors,checks])
	quit(0 if errors == 0 else 1)


func sample_pack(kind: int, group: Array[Dictionary], origin: Vector2) -> void:
	var distance_sum := 0.0
	var samples := 0
	var previous: Array[Vector2] = []
	var valid := true
	var dispersed := true
	for e: Dictionary in group:
		var at: Vector2 = e.body.position
		if kind == C.Kind.ALTARS and e.event_role == "elite":
			continue
		var anchor: Vector2 = e.event_anchor
		valid = valid and field.lab_can_walk(at, 14.0) and events._lane_clear(anchor, at, 12.0)
		valid = valid and e.has("spawn_grace_left") and e.world_event == events.next_instance
		for other: Vector2 in previous:
			dispersed = dispersed and at.distance_to(other) >= 22.99
		previous.append(at)
		distance_sum += at.distance_to(origin)
		samples += 1
	check(valid and dispersed, "all outer points have traversable lanes, grace/ownership, and no duplicate overlap: " + C.TITLES[kind])
	var average := distance_sum / maxi(1, samples)
	var old: float = BASELINE.get(kind, 150.0)
	if kind==C.Kind.SECTORS and events._is_major():
		# Districts were brought closer as deliberate pace design. Their own
		# expansive rally pads, traversable lanes and outer footprint remain.
		check(average>550.0 and group.all(func(e):return e.body.position.distance_to(e.event_anchor)<=355.0 and e.body.position.distance_to(e.event_anchor)>75.0),"major garrisons originate on a distinct outer pad near their actual objective")
	else:
		check(average >= old + 25.0, "initial mean extends beyond tested baseline: " + C.TITLES[kind])
	print("%s: %d monsters; average %.1f logical px from event center (old reference %.1f)" % [C.TITLES[kind], group.size(), average, old])


func verify_puzzle(at: Vector2) -> void:
	check(events.mobs("patrol").size() == 4 and events.targets.size() == 3, "optional patrol pressures three original mechanisms")
	field.player.position = at + Vector2(770,0)
	events.tick(0.1)
	check(events.state == events.State.ACTIVE and events.mobs("patrol").size()==4,
		"expanded ordinary perimeter does not cancel at the old boundary")
	field.player.position = at + Vector2(892,0)
	events.tick(0.1)
	check(events.state == events.State.RESULT and events.mobs().is_empty(), "leaving removes optional patrol")
	field.player.position = at
	events.tick(4.0)
	press_f()
	check(events.mobs("patrol").size() == 4, "retry renews patrol without duplicates")
	for target: Vector2 in events.targets.duplicate():
		field.player.position = target
		press_f()
		events.tick(2.9)
		check(events.state == events.State.ACTIVE and not events.interaction.is_empty(), "mechanism still requires full channel time")
		events.tick(0.11)
	check(events.state==events.State.ACTIVE and events._awaiting_deposit,"three findings need one hand-in, not a fourth switch")
	field.player.position=at
	events.tick(2.9)
	check(events.state==events.State.ACTIVE and events.interaction.get("action","")=="report","stationary return puts the visible report channel on the original marker")
	events.tick(.11)
	check(events.state == events.State.RESULT and events.mobs().is_empty(),
		"three activations and hand-in finish without killing a single optional patrol member")


func verify_guardian(at: Vector2) -> void:
	check(is_equal_approx(events._defense_damage_scale(), LEGACY_PRESSURE.RAIDER_STRIKE_SCALE / 3.0),
		"exactly three times the effective shield against identical raiders")
	events.hit_objective(180.0, Vector2.LEFT)
	check(is_equal_approx(events.objective_hp, 74.8) and events.mastery(),
		"HUD remains normalized to percent, above the unchanged seventy-percent mastery threshold")
	events.hit_objective(45.0, Vector2.LEFT)
	check(is_equal_approx(events.objective_hp, 68.5) and not events.mastery(),
		"crossing the original percentage threshold only removes mastery")
	events.tick(8.01)
	check(events.waves == 2, "second guardian wave still reaches its normal timed slot")
	events.tick(8.00)
	check(events.waves == 3, "third guardian wave can use a distinct legal outer pack")
	events.tick(9.0)
	check(events.state == events.State.RESULT and events.result == "事件完成" and is_equal_approx(events.elapsed, 25.0),
		"regular success still fires at exactly 25 seconds with a weakened shield")
	field.player.position = at


func verify_far_carrier(at: Vector2) -> void:
	var carriers: Array[Dictionary] = events.mobs("carrier")
	check(carriers.size() == 3, "outer pack still has exactly three collectible carriers")
	if carriers.is_empty():
		return
	var foe: Dictionary = carriers[0]
	var landed: Vector2 = foe.body.position
	field.damage_enemy(foe, 99999.0)
	check(landed.distance_to(at) > 250.0 and events.tokens.has(landed), "far reachable kill leaves token at the carrier")
	field.player.position = landed
	press_f()
	events.tick(3.01)
	check(events.tokens.is_empty() and events.state == events.State.ACTIVE, "outer token can be collected without ending remaining goals")


func press_f() -> void:
	field._refresh_location()
	var input := InputEventAction.new()
	input.action = &"interact"
	input.pressed = true
	field._unhandled_input(input)


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(detail)
