extends SceneTree

const Guide = preload("res://scripts/story_workbench/village_quest_guide.gd")
var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var guide := Guide.new()
	var frame := _fixture()
	frame.suppressed = true
	_expect(not guide.update(8.0, frame).visible, "new task in modal/transition never flashes")
	frame.suppressed = false
	var result := guide.update(0.1, frame)
	_expect(result.visible and is_equal_approx(result.remaining, 5.0), "first settled valid frame keeps the full cue window")
	_expect(result.alpha == 1.0 and result.point == frame.entry_anchor and result.direction == Vector2.RIGHT,
		"outside-to-interior points at the entrance, not the NPC through a wall")
	result = guide.update(4.7, frame)
	_expect(result.visible and is_equal_approx(result.alpha, 0.75), "only the final 0.4s fade gradually")
	_expect(not guide.update(0.31, frame).visible, "same identity timeout")
	_expect(not guide.update(6.0, frame).visible, "idle task does not retrigger periodically")

	frame.hero_area = ""
	frame.suppressed = true
	_expect(not guide.update(0.8, frame).visible, "room blend never draws the arrow")
	frame.hero_area = "interior"
	frame.suppressed = false
	frame.hero_position = Vector2(90, 150)
	frame.waypoint = Vector2(90, 30)
	result = guide.update(0.1, frame)
	_expect(result.visible and result.point == frame.waypoint and result.direction == Vector2.UP
		and is_equal_approx(result.remaining, 5.0), "settling in the next room arms the safe same-area waypoint once")
	_expect(not guide.update(5.01, frame).visible, "interior leg expires")
	frame.hero_area = "exterior"
	_expect(not guide.update(0.1, frame).visible, "walking in and out cannot farm a reminder for the same task/room")
	frame.hero_area = "interior"
	_expect(not guide.update(0.1, frame).visible, "walking back inside does not repeat either leg")
	frame.hero_position = Vector2.ZERO
	frame.target_position = Vector2(40, 0)
	frame.erase("waypoint")
	frame.avg_step_id = "V06_b"
	result = guide.update(0.0, frame)
	_expect(result.visible and result.direction == Vector2.RIGHT and is_equal_approx(result.remaining, 5.0),
		"new AVG step under the same task/NPC triggers anew")
	frame.target_position = Vector2(0, 40)
	result = guide.update(1.0, frame)
	_expect(result.visible and result.direction == Vector2.DOWN and is_equal_approx(result.remaining, 4.0),
		"live target movement updates orientation without restarting the visible window")

	frame.in_range = true
	_expect(not guide.update(0.01, frame).visible, "real interaction range wins over the reminder")
	frame.in_range = false
	_expect(not guide.update(0.01, frame).visible, "leaving that range cannot restart a completed cue")
	frame.target_id = "guide_guard"
	_expect(guide.update(0.01, frame).visible, "meaningful tracked destination changes arm again")
	frame.suppressed = true
	_expect(not guide.update(6.0, frame).visible, "modal always suppresses a visible cue")
	frame.suppressed = false
	_expect(guide.update(0.01, frame).visible, "brief modal does not erase a useful cue")

	guide.reset()
	frame = _fixture()
	frame.entry_anchor = Vector2.INF
	var blocked := guide.update(6.0, frame)
	_expect(not blocked.visible and blocked.point == Vector2.INF,
		"missing doorway geometry cannot fall back to a route through the wall")
	frame.entry_anchor = Vector2(80, 0)
	_expect(guide.update(0.1, frame).visible, "late valid geometry still receives the initial cue")
	guide.reset()
	frame.hero_area = "interior"
	frame.target_area = "exterior"
	frame.in_range = true
	result = guide.update(0.1, frame)
	_expect(result.visible and result.point == frame.exit_anchor and result.direction == Vector2.DOWN,
		"interior-to-outside uses the exit even if stale near-range state is set")
	frame.target_id = ""
	_expect(not guide.update(1.0, frame).visible, "unavailable target hides transiently")
	frame.target_id = "npc_raziel"
	result = guide.update(1.0, frame)
	_expect(result.visible and is_equal_approx(result.remaining, 4.0), "same target reappearing does not restart its timer")

	guide.reset()
	frame = _fixture()
	frame.hero_area = "interior"
	frame.in_range = true
	_expect(not guide.update(0.0, frame).visible, "player already in interaction range at task activation sees no arrow")
	frame.in_range = false
	_expect(not guide.update(0.0, frame).visible, "already-at-target state consumes that leg only once")
	frame.task_id = ""
	_expect(not guide.update(0.0, frame).visible, "past final task clears the guide")
	frame.task_id = "next_task"
	_expect(guide.update(0.0, frame).visible, "new task arms even if it shares a target with the last")
	print("VILLAGE_QUEST_GUIDE %d/%d checks passed" % [_checks - _failed, _checks])
	quit(0 if _failed == 0 else 1)


func _fixture() -> Dictionary:
	return {
		"task_id": "P01_house", "avg_step_id": "V06_a", "target_id": "npc_raziel",
		"hero_area": "exterior", "target_area": "interior", "hero_position": Vector2.ZERO,
		"target_position": Vector2(-120, -50), "entry_anchor": Vector2(115, 0),
		"exit_anchor": Vector2(0, 66), "suppressed": false, "in_range": false,
	}


func _expect(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error("VILLAGE_QUEST_GUIDE: " + description)
