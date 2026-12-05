extends SceneTree

const Catalog := preload("res://scripts/story_workbench/action_catalog.gd")
const Executor := preload("res://scripts/story_workbench/action_executor.gd")
const BookPresentation := preload("res://scripts/story_workbench/book_presentation.gd")
var checked := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func ensure(ok: bool, message: String) -> void:
	checked += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var seen: Array = []
	var same_handler := func(action: Dictionary, context: Dictionary) -> Dictionary:
		seen.append([action.kind, context.source, str(action.get("id", ""))])
		return Executor.result(Executor.DONE)
	var ports := {"workshop":same_handler, "enqueue_book":same_handler, "grant_materials":same_handler}
	ensure(Catalog.options("avg").has("workshop") and Catalog.options("button").has("workshop"), "editor exposes the same widget/definition to AVG and button")
	ensure(Catalog.fields("enqueue_book")[1].options.keys() == ["pre", "post"], "one authored action specifies both boundaries")
	for source in ["button", "avg", "system"]:
		ensure(Executor.execute({"kind":"workshop"}, {"source":source}, ports).status == Executor.DONE, "same port works from " + source)
	ensure(seen == [["workshop","button",""],["workshop","avg",""],["workshop","system",""]], "one handler receives all three routes")
	var before := seen.size()
	ensure(Executor.execute({"kind":"grant_materials", "materials":{"dew":2}}, {"source":"button"}, ports).status == Executor.FAILED, "repeatable button cannot grant")
	ensure(Executor.execute({"kind":"grant_materials", "materials":{"dew":-1}}, {"source":"task"}, ports).status == Executor.FAILED, "negative rewards rejected")
	ensure(Executor.execute({"kind":"grant_materials", "materials":{"dew":"2"}}, {"source":"avg"}, ports).status == Executor.FAILED, "noninteger rewards rejected")
	ensure(Executor.execute({"kind":"enqueue_book","id":"P00","boundary":"during"}, {"source":"task"}, ports).status == Executor.FAILED, "invalid queue boundary rejected")
	ensure(Executor.execute({"kind":"enqueue_book","id":101,"boundary":"pre"}, {"source":"task"}, ports).status == Executor.FAILED, "IDs cannot be numbers")
	ensure(seen.size() == before, "bad requests never hit ports")
	var row := {"uid":"stable","kind":"post_book","id":"P00"}
	ensure(Executor.execute(row, {"source":"task"}, ports).status == Executor.DONE and seen.back() == ["enqueue_book","task","P00"], "V2 book config routes into canonical action")
	ensure(row.kind == "post_book" and Catalog.normalize(row).uid == "stable", "normalization keeps receipt identity and does not mutate authored config")
	ensure(Catalog.button_action({"id":"press","kind":"complete_task","target_id":"task_1"}) == {"kind":"submit_task","id":"task_1"}, "button ID is not confused with task ID")
	ensure(Executor.execute({"kind":"workshop"},{"source":"avg_before"},ports).status == Executor.FAILED, "no presentation from AVG before hooks")
	ensure(Executor.execute({"kind":"shop","id":"books"},{"source":"button"},ports).status == Executor.BLOCKED, "absent host handler never succeeds")
	ensure(Executor.execute({"kind":"workshop"},{"source":"button"},{"workshop": func(_a,_ctx): return {"status":"unexpected"}}).status == Executor.FAILED, "handler contract enforced")
	ensure(Executor.execute({"kind":"play_book","id":"P00"},{"source":"system"},{"play_book":func(_a,_ctx): return Executor.result(Executor.WAITING)}).status == Executor.WAITING, "presentation waits rather than receipting immediately")
	ensure(Executor.execute({"kind":"workshop"}, {"source":"avg", "phase":"before"}, ports).status == Executor.FAILED,
		"legacy source plus before phase is rejected centrally")
	ensure(Executor.execute({"kind":"workshop"}, {"source":"avg_after", "phase":"before"}, ports).status == Executor.FAILED,
		"inconsistent source and phase are rejected")
	ensure(not Catalog.validate_shape({"kind":"set_fact","id":"test","value":"false"}, "task").is_empty(),
		"string false cannot silently become true")
	ensure(not Catalog.validate_shape({"kind":"notice","text":"提示","hints":[{"text":"提示","short":123}]}, "button").is_empty(),
		"notice variants reject malformed short text")
	ensure(Catalog.button_action({"id":"press","kind":"notice","text":"原提示","brief":"短句"}).get("short") == "短句",
		"legacy abbreviated button hint retains its authored text")
	var book := load("res://picture_books/prologue/prologue.tres")
	var children := root.get_child_count()
	var state := {"overlay":null}
	var ctx := {"source":"system", "host":root, "book":book}
	var action := {"kind":"play_book","id":"P00"}
	ensure(Executor.execute(action, ctx, {"play_book":BookPresentation.present}).status == Executor.BLOCKED
		and root.get_child_count() == children, "book cannot block the flow without completion callbacks")
	ctx["on_completed"] = func(overlay: Node): state.overlay = overlay
	ctx["on_back"] = func(_overlay: Node): pass
	var started := Executor.execute(action, ctx, {"play_book":BookPresentation.present})
	ensure(started.status == Executor.WAITING and started.has("overlay"), "real book mounts with valid owners")
	if started.has("overlay"):
		started.overlay.finish_prologue()
		ensure(state.overlay == started.overlay, "the actual overlay returns to its completion owner")
		started.overlay.free()
	print("STORY_ACTION_EXECUTOR: %d checks, %d failed" % [checked, failures])
	quit(1 if failures else 0)
