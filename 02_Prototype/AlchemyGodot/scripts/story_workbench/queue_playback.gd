extends RefCounted
## Gate playback, only at an accepted gameplay boundary. The caller passes its
## frozen batch; queue items appended during this batch are never considered.

const EXECUTOR := preload("res://scripts/story_workbench/action_executor.gd")
const BOOK_PRESENTATION := preload("res://scripts/story_workbench/book_presentation.gd")

static func play(host: Node, runtime: Variant, store: Variant, side: String, entries: Array) -> bool:
	if entries.is_empty():
		return true
	if not is_instance_valid(host) or not host.is_inside_tree():
		return false
	var layer := CanvasLayer.new()
	layer.name = "StoryQueueOverlay"
	layer.layer = 70
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(layer)
	var ok := true
	for entry: Dictionary in entries:
		var token := str(entry.get("token", ""))
		var outstanding: Array = runtime.queue_snapshot(side)
		if outstanding.is_empty() or str(outstanding[0].get("token", "")) != token:
			ok = false
			break
		var path := str(entry.get("book_path", ""))
		var progress := {"saved": false, "aborted": false}
		var receipt := EXECUTOR.execute({"kind":"play_book", "id":str(entry.get("book_id", ""))}, {
			"source":"system", "host":layer, "book_path":path,
			"on_completed":func(overlay: Node) -> void:
				if _consume(runtime, store, side, token):
					progress.saved = true
				else:
					overlay.show_error("绘本已看完，但进度保存失败。请重试，不会重复播放本页。"),
			"on_back":func(_overlay: Node) -> void: progress.aborted = true,
		}, {"play_book":BOOK_PRESENTATION.present})
		if receipt.status != EXECUTOR.WAITING:
			if receipt.status == EXECUTOR.FAILED:
				# An asset removed after authoring must not obstruct returning to town.
				push_warning("剧情队列找不到有效绘本，已记录并跳过：" + path)
				ok = _consume(runtime, store, side, token)
				if ok:
					continue
			ok = false
			break
		var overlay: Node = receipt.overlay
		while not progress.saved and not progress.aborted and is_instance_valid(layer) and layer.is_inside_tree():
			await layer.get_tree().process_frame
		if is_instance_valid(overlay):
			if overlay.get_parent() == layer:
				layer.remove_child(overlay)
			overlay.queue_free()
		if not progress.saved:
			ok = false
			break
	if is_instance_valid(layer):
		if layer.get_parent() != null:
			layer.get_parent().remove_child(layer)
		layer.queue_free()
	return ok

static func _consume(runtime: Variant, store: Variant, side: String, token: String) -> bool:
	var snapshot: Dictionary = store.snapshot()
	if not runtime.finish_queued(side, token):
		return false
	if store.save_profile():
		return true
	store.restore(snapshot)
	runtime.reload_from_save()
	return false
