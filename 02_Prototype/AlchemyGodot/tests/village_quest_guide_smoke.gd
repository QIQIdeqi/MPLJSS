extends SceneTree

const Guide = preload("res://scripts/story_workbench/village_quest_guide.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var guide := Guide.new()
	var frame := {"task_id":"P01", "target_id":"captain", "hero_area":"exterior", "target_area":"interior",
		"hero_position":Vector2.ZERO, "target_position":Vector2(-40, -50), "entry_anchor":Vector2(80, 0),
		"exit_anchor":Vector2(0, 66), "suppressed":false}
	expect(guide.update(0.1, frame).point == frame.entry_anchor, "outdoors aims at doorway, not the hidden NPC")
	expect(guide.update(60.0, frame).visible, "a valid route never expires on a timer")
	frame.entry_anchor = Vector2.INF
	expect(not guide.update(0.1, frame).visible, "unknown doorway never points through walls")
	frame.hero_area = "interior"
	expect(guide.update(0.0, frame).point == frame.target_position, "indoors points to the target")
	frame.hero_position = frame.target_position
	expect(not guide.update(0.0, frame).visible, "no invalid zero-length arrow")
	frame.hero_position = Vector2.ZERO
	expect(guide.update(0.0, frame).visible, "walking away from a settled target revives guidance")
	frame.suppressed = true
	expect(not guide.update(0.1, frame).visible, "dialogue and transitions still suppress")
	frame.suppressed = false
	expect(guide.update(0.1, frame).visible, "leaving a modal restores a valid route")
	frame.target_area = "exterior"
	expect(guide.update(0.1, frame).point == frame.exit_anchor, "returning outside uses the exit")
	frame.task_id = ""
	expect(not guide.update(0.1, frame).visible, "no objective means no guide")
	for viewport: Rect2 in [Rect2(0, 0, 1280, 720), Rect2(32, 64, 1680, 720)]:
		var middle := viewport.get_center()
		var central := viewport.size * 0.25
		expect(Guide.hides_projected_target(viewport, middle), "target at center hides the arrow")
		expect(Guide.hides_projected_target(viewport, middle + Vector2(central.x - 1, central.y - 1)), "inner edge is in the central rectangle")
		expect(not Guide.hides_projected_target(viewport, middle + Vector2(central.x + 1, 0)), "outside horizontal middle half is visible")
		expect(not Guide.hides_projected_target(viewport, middle - Vector2(0, central.y + 1)), "outside vertical middle half is visible")
		expect(not Guide.hides_projected_target(viewport, middle, false), "a behind-camera target never counts as visible center")
	print("VILLAGE_QUEST_GUIDE %d/%d checks passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
