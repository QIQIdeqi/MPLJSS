extends "res://scripts/expedition_rebuild/field_v5.gd"
## Main campaign adapter. The free Wilds, patrol, town and five finite Boss
## arenas are unchanged. Chunks own terrain; the campaign owns progression.

func is_campaign_stream() -> bool:
	return true

func campaign_region() -> StringName:
	return level_id

func _ready() -> void:
	super._ready()
	if not startup_complete:
		return
	if level_id == &"greyford_01":
		field_events = FIELD_EVENTS.new()
		field_events.setup(self)
		if incoming_run.has("quick_alchemy_position"):
			player.position = incoming_run.quick_alchemy_position
	boss_gate_progress = GATE_PROGRESS.new()
	boss_gate_progress.setup(terrain_seed, level_id)
	boss_gate_progress.restore(incoming_run.get("event_gate", {}))
	if boss_gate_progress.gate_position.is_finite():
		_open_event_gate(boss_gate_progress.gate_position, false)
	if boss_gate_hud:
		boss_gate_hud.attach(self)
	_update_hint()

func generate_field(boss_stage: bool, seed_value: int) -> bool:
	if not super.generate_field(boss_stage, seed_value):
		return false
	layout.id = String(level_id)
	layout.variant = "区域无缝地形"
	return true

func max_health() -> float:
	# Streaming changes terrain, not the life cap shared with the linked Boss.
	return campaign_health_cap()

func capture_run() -> Dictionary:
	var state := super.capture_run()
	state.campaign_generator = 5
	return state

func on_world_event_completed(coord: Vector2i, at: Vector2) -> bool:
	return campaign_event_completed(coord, at, chunks.has(coord))

func _pick_gate(_key: Vector2i, _chunk: Dictionary) -> Dictionary:
	# Region bosses have an existing narrative/event gate with a real handoff.
	# Do not also install the free expedition's arbitrary Boss arena.
	return {}

func _open_event_gate(at: Vector2, celebrate := true) -> void:
	if is_guided_departure():
		# Older first-outing checkpoints may already contain an open portal.
		boss_gate_progress.gate_position = Vector2.INF
		boss_gate_progress.herb_gate = false
		return
	super._open_event_gate(at, celebrate)
	# V5 atlas remembers positions. Use the normal campaign HUD/interact/portal;
	# do not create a second floating prompt or surface effect.
	var id := "%s/event_gate" % level_id
	seen_bosses[id] = {"id":id, "kind":"boss","key":chunk_at(at),"position":at,"label":"首领门"}

func _update_hint() -> void:
	if is_instance_valid(hint):
		var has_route := is_instance_valid(quality_gathering) and quality_gathering.route.visible
		hint.text = "" if is_guided_departure() or portal_ready or has_route or (route_flow_enabled and route_sites_enabled) else "探索区域，完成事件开启首领门"

func finish(victory: bool) -> void:
	# Region Bosses finish in their original finite arenas; field defeat and
	# retreat must retain the original campaign persistence and retry rules.
	if not ended:
		_finish_combat_run(victory)
