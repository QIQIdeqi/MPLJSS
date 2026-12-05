extends RefCounted
## One presentation adapter shared by P00 and battle-queue playback. Each
## workflow still owns what its completion means and when to persist it.

const Executor := preload("res://scripts/story_workbench/action_executor.gd")
const OVERLAY := preload("res://scenes/story/prologue.tscn")
const BOOK := preload("res://scripts/picture_book/book.gd")

static func load_book(path: String, ignore_cache: bool = false) -> Resource:
	if not path.begins_with("res://") or not ResourceLoader.exists(path):
		return null
	var book := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE if ignore_cache else ResourceLoader.CACHE_MODE_REUSE)
	return book if book is BOOK and book.validate().is_empty() else null

static func make_overlay(book: Resource, completed: Callable, cancelled: Callable) -> Control:
	if not book is BOOK or not completed.is_valid() or not cancelled.is_valid():
		return null
	var overlay := OVERLAY.instantiate() as Control
	overlay.book = book
	overlay.completed.connect(completed)
	overlay.back_requested.connect(cancelled)
	return overlay

## Runtime play_book handler. Queue and opening provide their own completion
## callbacks instead of baking any save or progression rule into the renderer.
static func present(action: Dictionary, context: Dictionary) -> Dictionary:
	var host := context.get("host") as Node
	if not is_instance_valid(host) or not host.is_inside_tree():
		return Executor.result(Executor.BLOCKED, "绘本播放界面未就绪。")
	var on_completed: Variant = context.get("on_completed")
	var on_back: Variant = context.get("on_back")
	if not on_completed is Callable or not on_completed.is_valid() or not on_back is Callable or not on_back.is_valid():
		return Executor.result(Executor.BLOCKED, "未接入绘本的完成或返回处理。")
	var candidate := context.get("book") as Resource
	if candidate == null:
		candidate = load_book(str(context.get("book_path", "")))
	if not candidate is BOOK or not candidate.validate().is_empty():
		return Executor.result(Executor.FAILED, "绘本资源不存在或未通过检查：" + str(action.get("id", "")))
	var view := {}
	var overlay := make_overlay(candidate, func() -> void:
		if on_completed.is_valid():
			on_completed.call(view.overlay.get_ref()), func() -> void:
		if on_back.is_valid():
			on_back.call(view.overlay.get_ref()))
	if overlay == null:
		return Executor.result(Executor.BLOCKED, "绘本播放界面未就绪。")
	view.overlay = weakref(overlay)
	host.add_child(overlay)
	var receipt := Executor.result(Executor.WAITING)
	receipt["overlay"] = overlay
	return receipt
