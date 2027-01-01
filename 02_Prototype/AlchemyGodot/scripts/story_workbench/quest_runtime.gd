extends RefCounted
## Ordered, ConfigFile-backed story progression. The owning game session decides
## which ConfigFile transaction to persist; this class never writes to disk.
##
## Capture queue_snapshot() before dispatching its corresponding boundary event.
## This guarantees that books enqueued by a boundary run at the next boundary.

const Plan = preload("res://scripts/story_workbench/plan.gd")
const ActionCatalog = preload("res://scripts/story_workbench/action_catalog.gd")
const ActionExecutor = preload("res://scripts/story_workbench/action_executor.gd")
const SAVE_SECTION := "story_workbench"
const STATE_KEY := "progress"
const SAVE_VERSION := 1
const MAP_KEYS := ["facts", "tasks_condition_met", "completed_task_ids",
	"completed_avg_step_ids", "completed_avg_ids", "action_receipts"]

var _plan: Plan
var _data: ConfigFile
var _state: Dictionary = {}
var _ports: Dictionary = {}
var _context: Dictionary = {}
var last_action_result: Dictionary = {}


func setup(plan: Resource, data: ConfigFile, ports: Dictionary = {}, context: Dictionary = {}) -> void:
	_plan = plan as Plan
	_data = data
	# A new setup owns a new binding. Reusing earlier host callables could
	# credit the previous profile rather than this one.
	configure_actions(ports, context)
	_read_state()


func _read_state() -> void:
	last_action_result = {}
	var stored: Variant = _data.get_value(SAVE_SECTION, STATE_KEY, {}) if _data != null else {}
	# Old or unsupported narrative data is not imported. No files or unrelated
	# ProfileStore sections are erased; the new narrative begins fresh.
	var supported: bool = stored is Dictionary and stored.get("version") == SAVE_VERSION
	_state = stored.duplicate(true) if supported else {}
	_state["version"] = SAVE_VERSION
	_state["opening_completed"] = bool(_state.get("opening_completed", false))
	for key: String in MAP_KEYS:
		if not _state.get(key) is Dictionary:
			_state[key] = {}
	var queues: Variant = _state.get("battle_queues", {})
	_state["battle_queues"] = _clean_queues(queues if queues is Dictionary else {})


func _clean_queues(queues: Dictionary) -> Dictionary:
	var out := {"before": [], "after": []}
	var seen := {}
	for side: String in out:
		var stored: Variant = queues.get(side, [])
		if not stored is Array:
			continue
		for row: Variant in stored:
			if not row is Dictionary:
				continue
			var token: Variant = row.get("token")
			var book_id: Variant = row.get("book_id")
			# A copied post-demo checkpoint may still queue the patrol books.
			if book_id in ["N02", "N03"]:
				continue
			if (not token is String or token.strip_edges().is_empty()
					or not (book_id is String or book_id is StringName) or str(book_id).strip_edges().is_empty()
					or seen.has(token)):
				continue
			seen[token] = true
			out[side].append(row)
	return out


## Host ports stage rewards on the supplied profile and prepare (not play)
## presentation until the caller has committed its transaction.
func configure_actions(ports: Dictionary, context: Dictionary = {}) -> void:
	_ports = ports.duplicate()
	_context = context.duplicate()


func has_failed_action() -> bool:
	return str(last_action_result.get("status", "")) in ["failed", "blocked"]


## ProfileStore.restore() rewrites the same ConfigFile object, so a caller
## can restore the gameplay transaction and reload this runtime in place.
func reload_from_save() -> void:
	_read_state()


## Evaluate non-event predicates and advance ready tasks.
## Return whether the supplied ConfigFile was modified.
func refresh() -> bool:
	return _advance_and_sync("", "")


func opening_completed() -> bool:
	return bool(_state.get("opening_completed", false))


func set_opening_completed(value := true) -> bool:
	if _data == null:
		return false
	var saved: Variant = _data.get_value(SAVE_SECTION, STATE_KEY, {})
	if opening_completed() == value and saved is Dictionary and saved.get("version") == SAVE_VERSION:
		return false
	_state["opening_completed"] = value
	_sync()
	return true


func reset_progress() -> void:
	if _data == null:
		return
	if _data.has_section_key(SAVE_SECTION, STATE_KEY):
		_data.erase_section_key(SAVE_SECTION, STATE_KEY)
	_read_state()
	_sync()


func active_step() -> Dictionary:
	if _plan == null:
		return {}
	for chapter in _plan.chapters:
		# Keep the original c01 settlement (including the once-only grant).
		# Stop before V03 even when an older save already advanced past it.
		if chapter.get("id") == "p01_greyford":
			if quest_done("town_c01_gate") or (fact("c01_cleared") and not quest_done("V02")):
				return {}
		for candidate: Variant in _steps(chapter):
			if candidate is Dictionary:
				var id := str(candidate.get("id", ""))
				if not id.is_empty() and not quest_done(id):
					return candidate.duplicate(true)
	return {}


func active_avg_step() -> Dictionary:
	var avg := _active_avg_action()
	if avg.is_empty():
		return {}
	var step := _next_avg_step(str(avg.get("id", "")))
	if step.has("before_actions") and not step["before_actions"] is Array:
		return {}
	var before := _avg_actions(step, "before")
	for index in before.size():
		var action: Variant = before[index]
		if not action is Dictionary or not _state["action_receipts"].has(_avg_action_token(step, "before", index, action)):
			return {}
	return step.duplicate(true)


func _next_avg_step(avg_id: String) -> Dictionary:
	for step: Variant in _steps(_plan.find_avg(avg_id)):
		if step is Dictionary:
			var id := str(step.get("id", ""))
			if not id.is_empty() and not avg_step_done(id):
				return step
	return {}


func active_avg_id() -> String:
	return str(_active_avg_action().get("id", ""))


func active_avg_step_id() -> String:
	return str(active_avg_step().get("id", ""))


## The caller owns interaction gating and save rollback. Only the current step
## may complete; cutscenes, repeat interactions and stale UI cannot skip ahead.
func complete_avg_step(id: String, completion: String = "natural") -> bool:
	last_action_result = {}
	var step := active_avg_step()
	if _data == null or id.is_empty() or str(step.get("id", "")) != id or completion not in ["natural", "skip"]:
		return false
	var details := {"source": "avg", "phase": "after", "step_id": id, "completion": completion,
		"avg_id": active_avg_id(), "task_id": str(active_step().get("id", ""))}
	_run_avg_actions(step, details)
	if _discard_failed_story_state():
		return false
	_state["completed_avg_step_ids"][id] = true
	_advance("", "")
	if _discard_failed_story_state():
		return false
	_sync()
	return true


## Events only fulfill the task that was already active at the boundary.
## Repeated events do not enqueue duplicate books for an already processed action.
func emit_event(kind: String, id: String = "") -> bool:
	if kind not in ["level_clear", "departure", "return"]:
		return false
	return _advance_and_sync(kind, id)


## Only the currently pending, explicitly linked task may accept this action.
## Normal world events and selecting a different button cannot advance it.
func can_use_interaction_button(button_id: String) -> bool:
	if _plan == null or _data == null or button_id.is_empty():
		return false
	var button := ActionCatalog.button_action(_plan.find_interaction_button(button_id))
	var task := active_step()
	var task_id := str(task.get("id", ""))
	var condition: Variant = task.get("when", {})
	return (str(button.get("kind", "")) == "submit_task" and not task_id.is_empty()
		and str(button.get("id", "")) == task_id and not _state["tasks_condition_met"].has(task_id)
		and condition is Dictionary and str(condition.get("kind", "")) == "interaction"
		and str(condition.get("id", "")) == button_id)


func use_interaction_button(button_id: String) -> bool:
	return can_use_interaction_button(button_id) and _advance_and_sync("interaction", button_id)


## Queue records are copied so completion handlers can own a stable snapshot.
func queue_snapshot(side: String) -> Array[Dictionary]:
	var key := _queue_key(side)
	var result: Array[Dictionary] = []
	if not key.is_empty():
		for item: Dictionary in _state.get("battle_queues", {}).get(key, []):
			var record: Dictionary = item.duplicate(true)
			if _plan != null:
				var current_path := _plan.book_path(str(record.get("book_id", "")))
				if not current_path.is_empty():
					record["book_path"] = current_path
			result.append(record)
	return result


## Acknowledge only the current FIFO head. A stale completion is a no-op.
func finish_queued(side: String, token: String) -> bool:
	var key := _queue_key(side)
	var queue := queue_snapshot(side)
	if _data == null or queue.is_empty() or token.is_empty() or str(queue[0].get("token", "")) != token:
		return false
	_state["battle_queues"][key].pop_front()
	_sync()
	return true


func quest_done(id: String) -> bool:
	return bool(_state.get("completed_task_ids", {}).get(id, false))


func avg_step_done(id: String) -> bool:
	return bool(_state.get("completed_avg_step_ids", {}).get(id, false))


func avg_done(id: String) -> bool:
	if bool(_state.get("completed_avg_ids", {}).get(id, false)):
		return true
	if _plan == null:
		return false
	var steps := _steps(_plan.find_avg(id))
	if steps.is_empty():
		return false
	for step: Variant in steps:
		if not step is Dictionary or not avg_step_done(str(step.get("id", ""))):
			return false
	return true


## Returns baseline village presence. A host may temporarily take over this
## same NPC by ID for a spawned AVG guest; it must not add a second NPC.
func npc_available(id: String) -> bool:
	if _plan == null:
		return false
	var npc := _plan.find_npc(id)
	if npc.is_empty():
		return false
	match str(npc.get("availability", "resident")):
		"resident": return true
		"later": return fact(str(npc.get("fact", "")))
	return false


func fact(id: String) -> bool:
	return _data != null and not id.is_empty() and bool(_state.get("facts", {}).get(id, false))


## Use this only within the host's save transaction, then call refresh().
func set_fact(id: String, value: bool = true) -> bool:
	if _data == null or id.is_empty() or fact(id) == value:
		return false
	return str(execute_system_action({"kind": "set_fact", "id": id, "value": value}).get("status", "")) == ActionExecutor.DONE


## A system enqueue must include a stable action UID (or details.action_token).
## Replayed system requests stay deduplicated after playback acknowledges them.
func execute_system_action(action: Dictionary, details: Dictionary = {}) -> Dictionary:
	if _plan == null or _data == null:
		return ActionExecutor.result(ActionExecutor.BLOCKED, "剧情进度尚未载入。")
	var context := details.duplicate()
	context["source"] = "system"
	last_action_result = _execute(action, context)
	if last_action_result.get("status", "") == ActionExecutor.DONE:
		_sync()
	return last_action_result


func _advance_and_sync(kind: String, id: String) -> bool:
	last_action_result = {}
	if _plan == null or _data == null:
		return false
	var changed := _advance(kind, id)
	if _discard_failed_story_state():
		return false
	if changed:
		_sync()
	return changed


## The caller still rolls back the enclosing ProfileStore transaction,
## including inventory and presentation. Do not leave a half-applied
## narrative receipt in either the cache or ConfigFile when a port rejects.
func _discard_failed_story_state() -> bool:
	if not has_failed_action():
		return false
	var failure := last_action_result
	_read_state()
	last_action_result = failure
	return true


func _advance(event_kind: String, event_id: String) -> bool:
	var changed := false
	# Snapshot the target task before evaluating ready tasks. A single boundary
	# cannot clear a newly activated second task with the same predicate.
	var event_task_id := str(active_step().get("id", ""))
	while true:
		var step := active_step()
		if step.is_empty():
			return changed
		var id := str(step.get("id", ""))
		if not _state["tasks_condition_met"].has(id):
			if not _matches(step, event_kind if id == event_task_id else "", event_id):
				return changed
			_state["tasks_condition_met"][id] = true
			changed = true
		if step.has("actions") and not step["actions"] is Array:
			last_action_result = ActionExecutor.result(ActionExecutor.FAILED, "任务动作必须配置成列表。")
			return changed
		var actions := _actions(step)
		for index in actions.size():
			var action: Variant = actions[index]
			if not action is Dictionary:
				last_action_result = ActionExecutor.result("failed", "任务操作不是有效配置。")
				return changed
			var token := _action_token(id, index, action)
			if _state["action_receipts"].has(token):
				continue
			last_action_result = _execute(action, {"source": "task", "task_id": id, "action_token": token})
			changed = bool(last_action_result.get("changed", false)) or changed
			if str(last_action_result.get("status", "")) != ActionExecutor.DONE:
				return changed
			_state["action_receipts"][token] = true
			changed = true
		_state["completed_task_ids"][id] = true
		changed = true
	return changed


func _run_avg_actions(step: Dictionary, details: Dictionary) -> bool:
	var phase := str(details.get("phase", ""))
	var completion := str(details.get("completion", ""))
	var key := phase + "_actions"
	last_action_result = {}
	if step.has(key) and not step[key] is Array:
		last_action_result = ActionExecutor.result(ActionExecutor.FAILED, "AVG 动作必须配置成列表。")
		return false
	var actions := _avg_actions(step, phase)
	var changed := false
	for index in actions.size():
		var action: Variant = actions[index]
		if not action is Dictionary:
			last_action_result = ActionExecutor.result("failed", "AVG 操作不是有效配置。")
			return changed
		var issue := Plan.avg_action_issue(action, phase)
		var on := str(action.get("on", "always"))
		if not issue.is_empty():
			last_action_result = ActionExecutor.result(ActionExecutor.FAILED, issue)
			return changed
		if phase == "after" and on != "always" and on != completion:
			continue
		var token := _avg_action_token(step, phase, index, action)
		if _state["action_receipts"].has(token):
			continue
		var action_details := details.duplicate()
		action_details["action_token"] = token
		last_action_result = _execute(action, action_details)
		if str(last_action_result.get("status", "")) != "done":
			return changed
		_state["action_receipts"][token] = true
		changed = true
	return changed


func _execute(action: Dictionary, details: Dictionary) -> Dictionary:
	var context := _context.duplicate()
	context.merge(details, true)
	var ports := _ports.duplicate()
	ports["set_fact"] = _port_set_fact
	ports["enqueue_book"] = _port_enqueue_book
	ports["start_avg"] = _port_start_avg
	var receipt := ActionExecutor.execute(action, context, ports)
	var source := str(context.get("source", ""))
	if (str(receipt.get("status", "")) == ActionExecutor.WAITING and source in ["task", "avg"]
			and not (source == "task" and str(ActionCatalog.normalize(action).get("kind", "")) == "start_avg")):
		return ActionExecutor.result(ActionExecutor.FAILED, "此剧情动作未能在当前存档事务内完成。")
	return receipt


func _port_set_fact(action: Dictionary, _ctx: Dictionary) -> Dictionary:
	var id := str(action.get("id", ""))
	if bool(action.get("value", true)):
		_state["facts"][id] = true
	else:
		_state["facts"].erase(id)
	return ActionExecutor.result("done")


func _port_enqueue_book(action: Dictionary, ctx: Dictionary) -> Dictionary:
	var id := str(action.get("id", ""))
	var token := str(ctx.get("action_token", ""))
	var side := _queue_key(str(action.get("boundary", "")))
	if _plan.book_path(id).is_empty() or side.is_empty():
		return ActionExecutor.result(ActionExecutor.FAILED, "绘本或播放边界不存在：" + id)
	var is_system := str(ctx.get("source", "")) == "system"
	if is_system:
		token = token if not token.is_empty() else Plan.explicit_action_key(action)
	if token.is_empty():
		return ActionExecutor.result(ActionExecutor.FAILED, "播放队列动作需要稳定的保存 ID。")
	if is_system:
		token = "system|" + token
		var previous: Variant = _state["action_receipts"].get(token)
		if previous != null:
			if previous is Dictionary and str(previous.get("book_id", "")) == id and str(previous.get("side", "")) == side:
				return ActionExecutor.result(ActionExecutor.DONE)
			return ActionExecutor.result(ActionExecutor.FAILED, "此播放队列动作 ID 已被其他绘本或边界使用。")
		_state["action_receipts"][token] = {"book_id": id, "side": side}
	_state["battle_queues"][side].append({"token": token, "book_id": id})
	return ActionExecutor.result(ActionExecutor.DONE)


func _port_start_avg(action: Dictionary, ctx: Dictionary) -> Dictionary:
	# The task receipt is the owner of an AVG's blocking lifecycle. A system
	# call with no task would leave its staged before effects unfinishable.
	if str(ctx.get("source", "")) != "task" or str(ctx.get("task_id", "")) != str(active_step().get("id", "")):
		return ActionExecutor.result(ActionExecutor.BLOCKED, "AVG 必须由当前任务发起。")
	var id := str(action.get("id", ""))
	if _plan.find_avg(id).is_empty():
		return ActionExecutor.result(ActionExecutor.FAILED, "AVG 不存在：" + id)
	if not avg_done(id):
		var step := _next_avg_step(id)
		if step.is_empty():
			return ActionExecutor.result(ActionExecutor.FAILED, "AVG 缺少可执行的步骤：" + id)
		var details := {"source": "avg", "phase": "before", "step_id": str(step.get("id", "")),
			"avg_id": id, "task_id": str(ctx.get("task_id", ""))}
		var did_change := _run_avg_actions(step, details)
		var outcome := last_action_result if has_failed_action() else ActionExecutor.result(ActionExecutor.WAITING)
		outcome["changed"] = did_change
		return outcome
	_state["completed_avg_ids"][id] = true
	return ActionExecutor.result(ActionExecutor.DONE)


func _avg_actions(step: Dictionary, phase: String) -> Array:
	return Plan.avg_actions(step, phase)


func _avg_action_token(step: Dictionary, phase: String, index: int, action: Dictionary) -> String:
	return "avg|" + _action_token("%s:%s" % [phase, str(step.get("id", ""))], index, action)


func _active_avg_action() -> Dictionary:
	var step := active_step()
	var id := str(step.get("id", ""))
	if id.is_empty() or not _state["tasks_condition_met"].has(id):
		return {}
	var actions := _actions(step)
	for index in actions.size():
		var action: Variant = actions[index]
		if not action is Dictionary:
			return {}
		if _state["action_receipts"].has(_action_token(id, index, action)):
			continue
		var normalized := ActionCatalog.normalize(action)
		return normalized if str(normalized.get("kind", "")) == "start_avg" and not avg_done(str(normalized.get("id", ""))) else {}
	return {}


func _matches(step: Dictionary, event_kind: String, event_id: String) -> bool:
	var condition: Variant = step.get("when", {})
	if not condition is Dictionary:
		return false
	var kind := str(condition.get("kind", "immediate"))
	var id := str(condition.get("id", ""))
	match kind:
		"immediate": return true
		"fact": return fact(id)
		"level_clear", "departure", "return":
			return kind == event_kind and (id.is_empty() or id == event_id)
		"interaction":
			return kind == event_kind and not id.is_empty() and id == event_id
	return false


func _actions(step: Dictionary) -> Array:
	var actions: Variant = step.get("actions", [])
	return actions if actions is Array else []


func _steps(container: Dictionary) -> Array:
	var steps: Variant = container.get("steps", [])
	return steps if steps is Array else []


func _action_token(task_id: String, index: int, action: Dictionary) -> String:
	var uid := Plan.explicit_action_key(action)
	# Length prefix makes composite keys injective even if an author uses colons.
	var suffix := "uid:%s" % uid if not uid.is_empty() else "index:%s" % index
	return "%d:%s:%s" % [task_id.length(), task_id, suffix]


func _queue_key(side: String) -> String:
	match side:
		"pre", "pre_book", "before": return "before"
		"post", "post_book", "after": return "after"
		_: return ""


func _sync() -> void:
	# Deep copy keeps unsaved edits from mutating the ProfileStore snapshot.
	_data.set_value(SAVE_SECTION, STATE_KEY, _state.duplicate(true))
