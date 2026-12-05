extends RefCounted
## Village-facing NPC state. One row per NPC ID even when AVG steps borrow a
## resident. The save owns story facts; departures are presentation only.

const PLAN := preload("res://scripts/story_workbench/plan.gd")
const CATALOG := preload("res://scripts/story_workbench/action_catalog.gd")
const EXECUTOR := preload("res://scripts/story_workbench/action_executor.gd")
const DEPARTURE_SECONDS := 1.0
const DEPARTURE_SPEED := 45.0

var plan: Resource
var quest: RefCounted
var rows: Dictionary = {}
var ordered_steps: Array[Dictionary] = []
var deferred_exits: Dictionary = {}
var departures: Dictionary = {}
var applied_active_id := ""


func setup(p_plan: Resource, p_quest: RefCounted) -> void:
	plan = p_plan
	quest = p_quest
	rows.clear()
	ordered_steps.clear()
	deferred_exits.clear()
	departures.clear()
	applied_active_id = ""
	if plan == null:
		return
	for spec: Dictionary in plan.npcs:
		var id := str(spec.get("id", ""))
		if not id.is_empty() and not rows.has(id):
			rows[id] = _base_row(spec)
	var registered := {}
	for avg: Dictionary in plan.avgs:
		for step: Dictionary in avg.get("steps", []):
			var step_id := str(step.get("id", ""))
			if not step_id.is_empty() and not registered.has(step_id):
				registered[step_id] = true
				ordered_steps.append(step)
	# Base NPC spots can borrow dialogue/locked-hint interactivity before the AVG
	# activates, when the resident and the first authored beat share a station.
	for step: Dictionary in ordered_steps:
		var npc_id := str(step.get("npc_id", ""))
		var row: Dictionary = rows.get(npc_id, {})
		if not row.is_empty() and row.step_id.is_empty() and row.position == step.get("position", Vector2.INF) and row.area == str(step.get("area", "")):
			row.step_id = str(step.get("id", ""))
	_replay_completed()
	update(0.0, "")


func _replay_completed() -> void:
	# Saving/dragging an AVG tile in the asset library must not change which
	# finished story action had the final say about an NPC's persisted station.
	var handled := {}
	for chapter: Dictionary in plan.chapters:
		for task: Dictionary in chapter.get("steps", []):
			for authored: Dictionary in task.get("actions", []):
				var action := CATALOG.normalize(authored)
				if str(action.get("kind", "")) != "start_avg":
					continue
				var avg: Dictionary = plan.find_avg(str(action.get("id", "")))
				for step: Dictionary in avg.get("steps", []):
					var step_id := str(step.get("id", ""))
					if not handled.has(step_id) and quest.avg_step_done(step_id):
						apply_exit(step, false)
						handled[step_id] = true


func update(delta: float, settled_area: String) -> void:
	if plan == null or quest == null:
		return
	for id: String in departures.keys():
		var move: Dictionary = departures[id]
		var elapsed := minf(float(move.elapsed) + delta, DEPARTURE_SECONDS)
		move.elapsed = elapsed
		var row: Dictionary = rows[id]
		row.position = move.origin + move.direction * DEPARTURE_SPEED * elapsed
		row.alpha = 1.0 - elapsed / DEPARTURE_SECONDS
		if elapsed >= DEPARTURE_SECONDS:
			departures.erase(id)
			row.visible = false
			row.departing = false
			applied_active_id = ""
	for id: String in deferred_exits.keys():
		var config: Dictionary = deferred_exits[id]
		if str(config.get("after_area", "")) == settled_area:
			deferred_exits.erase(id)
			apply_exit(config, true)
	# Later NPCs do not spawn just because an early AVG mentions them.
	for id: String in rows:
		var row: Dictionary = rows[id]
		if row.availability == "later" and quest.fact(row.fact) and not row.base_unlocked:
			row.base_unlocked = true
			if not row.visible and not row.departing:
				rows[id] = _base_row(plan.find_npc(id))
	var step: Dictionary = quest.active_avg_step()
	var active_id := str(step.get("id", ""))
	var npc_id := str(step.get("npc_id", ""))
	if not active_id.is_empty() and active_id != applied_active_id and rows.has(npc_id) and not departures.has(npc_id) and not deferred_exits.has(npc_id):
		var row: Dictionary = rows[npc_id]
		var arrival := str(step.get("arrival_area", ""))
		if (arrival.is_empty() or arrival == settled_area) and _can_place(row, step):
			var command := "npc_spawn" if str(step.get("entry", "reuse")) == "spawn" else "npc_move"
			if (row.visible or command == "npc_spawn") and _lifecycle(command, npc_id, step).status == EXECUTOR.DONE:
				applied_active_id = active_id
	for id: String in rows:
		var row: Dictionary = rows[id]
		row.ready = not active_id.is_empty() and row.visible and not row.departing and row.step_id == active_id


func complete(step: Dictionary) -> void:
	var id := str(step.get("npc_id", ""))
	if not rows.has(id):
		return
	var after := str(step.get("after_area", ""))
	if after.is_empty():
		apply_exit(step, true)
	else:
		deferred_exits[id] = step


func apply_exit(step: Dictionary, animate: bool) -> void:
	var id := str(step.get("npc_id", ""))
	if not rows.has(id):
		return
	match str(step.get("exit", "stay")):
		"stay":
			_lifecycle("npc_move", id, step, animate, not animate)
		"move":
			var next := _move_destination(step)
			if not next.is_empty():
				_lifecycle("npc_move", id, next, animate, not animate)
		"release":
			_lifecycle("npc_release", id, step, animate)
		"fade":
			_lifecycle("npc_fade", id, step, animate)


func action_ports() -> Dictionary:
	return {
		"npc_spawn": _place_npc_action,
		"npc_move": _place_npc_action,
		"npc_fade": _fade_npc_action,
		"npc_release": _release_npc_action,
	}


func _lifecycle(kind: String, id: String, step: Dictionary, animate := true, restoring := false) -> Dictionary:
	return EXECUTOR.execute({"kind":kind, "id":id}, {
		"source":"system", "step":step, "animate":animate, "restoring":restoring,
	}, action_ports())


func _place_npc_action(action: Dictionary, context: Dictionary) -> Dictionary:
	var id := str(action.id)
	var row: Dictionary = rows.get(id, {})
	var step: Dictionary = context.get("step", {})
	if row.is_empty() or step.is_empty() or str(step.get("npc_id", "")) != id:
		return EXECUTOR.result(EXECUTOR.FAILED, "NPC 或剧情站位不存在。")
	if not _can_place(row, step) or (action.kind == "npc_move" and not row.visible and not context.get("restoring", false)):
		return EXECUTOR.result(EXECUTOR.BLOCKED, "NPC 尚未到场。")
	_place(row, step)
	return EXECUTOR.result(EXECUTOR.DONE)


func _fade_npc_action(action: Dictionary, context: Dictionary) -> Dictionary:
	var id := str(action.id)
	var row: Dictionary = rows.get(id, {})
	if row.is_empty():
		return EXECUTOR.result(EXECUTOR.FAILED, "NPC 不存在。")
	var step: Dictionary = context.get("step", {})
	if context.get("animate", true) and row.visible:
		var direction: Vector2 = step.get("direction", Vector2.RIGHT)
		direction = direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
		departures[id] = {"origin": row.position, "direction": direction, "elapsed": 0.0}
		row.departing = true
		row.departure_direction = direction
	else:
		row.visible = false
		row.alpha = 0.0
	row.ready = false
	return EXECUTOR.result(EXECUTOR.DONE)


func _release_npc_action(action: Dictionary, _context: Dictionary) -> Dictionary:
	var id := str(action.id)
	var spec: Dictionary = plan.find_npc(id) if plan != null else {}
	if spec.is_empty() or not rows.has(id):
		return EXECUTOR.result(EXECUTOR.FAILED, "NPC 不存在。")
	departures.erase(id)
	rows[id] = _base_row(spec)
	return EXECUTOR.result(EXECUTOR.DONE)


func views() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in rows.values():
		result.append(row)
	return result


func _move_destination(step: Dictionary) -> Dictionary:
	return plan.resolve_move_target(str(step.get("id", "")))


func _base_row(spec: Dictionary) -> Dictionary:
	var availability := str(spec.get("availability", "resident"))
	var fact := str(spec.get("fact", ""))
	var base_unlocked: bool = availability == "resident" or (availability == "later" and quest.fact(fact))
	return {
		"id": str(spec.get("id", "")), "name": str(spec.get("name", "")),
		"appearance": str(spec.get("appearance", "")), "visit_fact": str(spec.get("visit_fact", "")), "position": spec.get("position", Vector2.ZERO),
		"area": str(spec.get("area", "exterior")), "availability": availability, "fact": fact,
		"step_id": "", "visible": base_unlocked,
		"base_unlocked": base_unlocked, "ready": false, "alpha": 1.0, "departing": false,
		"departure_direction": Vector2.ZERO, "interaction_button_ids": spec.get("interaction_button_ids", []),
	}


func _place(row: Dictionary, step: Dictionary) -> void:
	row.step_id = str(step.get("id", ""))
	var override := str(step.get("appearance_override", ""))
	row.appearance = override if not override.is_empty() else str(plan.find_npc(str(row.id)).get("appearance", ""))
	row.position = step.get("position", row.position)
	row.area = str(step.get("area", row.area))
	row.visible = _can_place(row, step)
	row.alpha = 1.0
	row.departing = false
	row.departure_direction = Vector2.ZERO


func _can_place(row: Dictionary, step: Dictionary) -> bool:
	if row.availability != "later" or quest.fact(row.fact):
		return true
	if str(step.get("entry", "")) != "spawn":
		return false
	# An explicit visit does not set the permanent fact; an introduction may.
	var visit := str(row.get("visit_fact", ""))
	if not visit.is_empty() and quest.fact(visit):
		return true
	return PLAN.avg_sets_fact(step, str(row.fact))
