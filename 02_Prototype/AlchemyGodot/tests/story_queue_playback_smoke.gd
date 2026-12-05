extends SceneTree

const Plan = preload("res://scripts/story_workbench/plan.gd")
const Runtime = preload("res://scripts/story_workbench/quest_runtime.gd")
const Playback = preload("res://scripts/story_workbench/queue_playback.gd")
const Store = preload("res://scripts/run/profile_store.gd")

var checks := 0
var failures := 0
var completed := false
var result := false

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("STORY_QUEUE: " + what)

func drive(host: Node, runtime: Variant, store: Variant, batch: Array) -> void:
	result = await Playback.play(host, runtime, store, "pre", batch)
	completed = true

func run() -> void:
	var plan := Plan.new()
	plan.books = {"first": "res://picture_books/demo/sample.tres", "second": "res://picture_books/demo/sample.tres", "next": "res://picture_books/demo/sample.tres"}
	plan.chapters.append({"id":"chapter","title":"测试","steps":[
		{"id":"setup","when":{"kind":"immediate"},"actions":[{"uid":"a","kind":"pre_book","id":"first"},{"uid":"b","kind":"pre_book","id":"second"}]},
		{"id":"departure","when":{"kind":"departure","id":"greyford_01"},"actions":[{"uid":"c","kind":"pre_book","id":"next"}]}]})
	expect(plan.validate().is_empty(), "fixture uses valid real book resources")
	var file := ConfigFile.new()
	var store := Store.new()
	var dir := "user://story_queue_smoke_%s" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var path := dir + "/profile.cfg"
	store.setup(file, path)
	var flow := Runtime.new()
	flow.setup(plan,file)
	flow.refresh()
	var frozen := flow.queue_snapshot("pre")
	expect(frozen.size() == 2, "frozen boundary contains two books")
	flow.emit_event("departure","greyford_01")
	expect(flow.queue_snapshot("pre").size() == 3 and store.save_profile(), "departure may enqueue a third book for next boundary")
	var host := Node.new()
	root.add_child(host)
	drive(host, flow, store, frozen)
	await process_frame
	var overlay = host.get_node("StoryQueueOverlay").get_child(0)
	expect(overlay.book != null and not completed, "actual playback overlay shows a book")
	var temp_dir := ProjectSettings.globalize_path(path + ".tmp")
	expect(DirAccess.make_dir_absolute(temp_dir) == OK, "inject isolated save failure")
	overlay.finish_prologue()
	expect(flow.queue_snapshot("pre").size() == 3 and overlay.get_node("Error").visible, "save failure retains head token and shows retry")
	DirAccess.remove_absolute(temp_dir)
	overlay.next_page()
	await process_frame
	await process_frame
	expect(flow.queue_snapshot("pre").size() == 2 and not completed, "second clip plays only after durable first acknowledgment")
	var next = host.get_node("StoryQueueOverlay").get_child(0)
	next.finish_prologue()
	await process_frame
	await process_frame
	expect(completed and result, "frozen batch completes")
	var left := flow.queue_snapshot("pre")
	expect(left.size() == 1 and left[0].book_id == "next", "freshly appended item survived the current boundary")
	var reloaded := ConfigFile.new()
	expect(Store.load_save(reloaded,path) == OK, "reload real isolated save")
	flow.setup(plan,reloaded)
	expect(flow.queue_snapshot("pre").size() == 1 and flow.queue_snapshot("pre")[0].book_id == "next", "reload does not replay acknowledged books")
	host.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".bak"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	if failures == 0:
		print("STORY_QUEUE_PLAYBACK_PASS checks=%d frozen_batch real_overlay retry durable_fifo" % checks)
	quit(0 if failures == 0 else 1)
