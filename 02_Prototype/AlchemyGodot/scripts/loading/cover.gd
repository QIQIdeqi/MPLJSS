extends RefCounted
## One root-owned cover per transition. Readers can roll back on failure until
## finish(). A processing tick (or a timeout) is never proof of a drawn frame.
const ART := preload("res://scripts/loading/art.gd")

class Curtain extends CanvasLayer:
	var source: Node
	var drawn := false
	var finishing := false
	var target: Node
	var _previous_mode: Node.ProcessMode
	var _drawing := false
	var _test_frame := -1
	var _owner_id := 0
	var _waiting_since := 0
	var _redrawn := false
	var _warned := false
	enum Recovery { NONE, NATIVE, KEYS }
	var _recovery := Recovery.NONE

	func _owns_scene() -> bool:
		var scene := get_tree().current_scene
		return not _owner_id or (is_instance_valid(scene) and scene.get_instance_id() == _owner_id)

	func _minimized() -> bool:
		return DisplayServer.get_name() != "headless" and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED

	func _can_draw() -> bool:
		return not _minimized() and DisplayServer.window_can_draw() and get_viewport().get_visible_rect().has_area()

	func _before_draw() -> void:
		_drawing = not is_queued_for_deletion() and is_inside_tree() and _can_draw()

	func _after_draw() -> void:
		# Ignore a late signal from the old scene, a resize to zero or a
		# minimized window. Only an entire pass AFTER protect() can count.
		if not _drawing or is_queued_for_deletion() or not is_inside_tree() \
				or not _can_draw() or not _owns_scene():
			_drawing = false
			return
		_drawing = false
		drawn = true
		if finishing:
			retire()

	func protect(destination: Node, simulate: bool) -> void:
		get_parent().move_child(self, -1)
		target = destination
		_previous_mode = target.process_mode
		target.process_mode = Node.PROCESS_MODE_DISABLED
		_drawing = false
		drawn = false
		var scene := get_tree().current_scene
		_owner_id = scene.get_instance_id() if is_instance_valid(scene) else 0
		_waiting_since = Time.get_ticks_msec()
		_redrawn = false
		_warned = false
		if simulate:
			_test_frame = Engine.get_process_frames() + 1
		$Art.queue_redraw()

	func unfreeze() -> void:
		if is_instance_valid(target) and target.process_mode == Node.PROCESS_MODE_DISABLED:
			target.process_mode = _previous_mode
		target = null
		_owner_id = 0

	func _input(event: InputEvent) -> void:
		get_viewport().set_input_as_handled()
		if _recovery == Recovery.KEYS and event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_R:
				_recover_choice(0)
			elif event.keycode == KEY_ESCAPE:
				_recover_choice(1)

	func _process(_delta: float) -> void:
		if not is_instance_valid(source) or not source.is_inside_tree() \
				or source.is_queued_for_deletion() or not _owns_scene():
			retire()
		elif _test_frame >= 0:
			# Only explicit headless integration tests simulate presentation.
			if Engine.get_process_frames() >= _test_frame:
				_test_frame = -1
				drawn = true
				if finishing:
					retire()
		elif is_instance_valid(target) and not drawn:
			_recover_surface()

	func _focused() -> bool:
		return DisplayServer.window_is_focused()

	func _recover_surface() -> void:
		var now := Time.get_ticks_msec()
		if _minimized():
			_waiting_since = now
			_redrawn = false
			return
		# A restored surface may have missed a redraw. Request one real swap
		# from the main thread. Never unlock on a deadline or on this call.
		if not _redrawn and now - _waiting_since >= 3000 and _can_draw():
			_redrawn = true
			RenderingServer.force_draw(true)
		elif not _warned and now - _waiting_since >= 15000:
			_warned = true
			push_error("Loading: no first frame. Waiting for renderer recovery.")
		elif finishing and _recovery == Recovery.NONE and now - _waiting_since >= 30000 \
				and _focused():
			_offer_recovery()

	func _offer_recovery() -> void:
		# After commit we cannot roll back a consumed item or a settlement.
		# A native dialog can still be displayed if the game viewport is lost.
		if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--loading-test") \
				and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG):
			_recovery = Recovery.NATIVE
			if DisplayServer.dialog_show("画面暂未就绪", "游戏画面未能刷新，请尝试重新绘制。",
					PackedStringArray(["重试", "退出游戏"]), _recover_choice) == OK:
				return
		_recovery = Recovery.KEYS
		push_warning("Loading: no native dialog. R retries drawing; Esc exits.")

	func _recover_choice(index: int) -> void:
		if _recovery == Recovery.NONE or is_queued_for_deletion() or not is_inside_tree() \
				or drawn or not finishing or not _owns_scene():
			return
		_recovery = Recovery.NONE
		if index == 1:
			get_tree().quit()
		else:
			# Close/cancel is always the non-destructive choice.
			_waiting_since = Time.get_ticks_msec()
			_redrawn = false
			_warned = false
			$Art.queue_redraw()

	func retire() -> void:
		if is_queued_for_deletion():
			return
		_recovery = Recovery.NONE
		unfreeze()
		hide()
		process_mode = Node.PROCESS_MODE_DISABLED
		# A retry within this same frame must not reuse the outgoing ticket.
		name = "RetiredLoadingCover%d" % get_instance_id()
		queue_free()

	func _exit_tree() -> void:
		unfreeze()


class Ticket extends RefCounted:
	const FRAME_TIMEOUT_MS := 15000
	var curtain: Curtain
	var _draw := DisplayServer.get_name() != "headless"
	var _simulate_draw := OS.get_cmdline_user_args().has("--loading-test")

	func present() -> void:
		if not _active():
			return
		if _draw:
			# Background work may proceed without a surface. This does not
			# authorize releasing the cover or starting the destination.
			var tree := curtain.get_tree()
			for _i in 2:
				if not _active() or curtain.drawn:
					break
				await tree.process_frame
		elif _simulate_draw:
			await curtain.get_tree().process_frame

	# A target may be freed while the probe is suspended. A typed Node
	# argument would fail at the call boundary before is_instance_valid().
	func _live(destination: Variant) -> bool:
		return _active() and is_instance_valid(destination) and destination is Node and not destination.is_queued_for_deletion() \
			and destination.is_inside_tree() and destination.is_node_ready() \
			and destination.get_tree() == curtain.get_tree()

	func confirm_frame(destination: Node, timeout_ms := FRAME_TIMEOUT_MS) -> bool:
		# Reversible probe: old scene and save are still owned by the caller.
		if not _live(destination) or curtain.finishing or is_instance_valid(curtain.target):
			return false
		if not _draw and not _simulate_draw:
			return true
		curtain.protect(destination, not _draw)
		var tree := curtain.get_tree()
		var deadline := Time.get_ticks_msec() + timeout_ms
		while _live(destination) and not curtain.drawn:
			# A user may minimize for longer than a disk timeout. Give the
			# restored window its own opportunity to render before timing out.
			if _draw and curtain._minimized():
				deadline = Time.get_ticks_msec() + timeout_ms
			elif Time.get_ticks_msec() >= deadline:
				break
			await tree.process_frame
		if not _active():
			return false
		var confirmed := curtain.drawn and curtain._owns_scene() and _live(destination)
		curtain.unfreeze()
		return confirmed

	func finish(destination: Node) -> void:
		if not _active() or curtain.finishing:
			return
		if (not _draw and not _simulate_draw) or not _live(destination):
			release()
			return
		# Previous scene can now disappear. The live target may include a
		# just-activated 3D viewport that was absent from the earlier probe.
		curtain.source = destination
		curtain.finishing = true
		curtain.protect(destination, not _draw)

	func release() -> void:
		if _active():
			curtain.retire()

	func _active() -> bool:
		return is_instance_valid(curtain) and not curtain.is_queued_for_deletion() \
			and curtain.is_inside_tree()

static func begin(source: Node) -> Ticket:
	var ticket := Ticket.new()
	if not is_instance_valid(source) or not source.is_inside_tree():
		return ticket
	var root := source.get_tree().root
	var previous := root.get_node_or_null("LoadingCover") as Curtain
	if previous:
		previous.retire()
	var curtain := Curtain.new()
	ticket.curtain = curtain
	curtain.name = "LoadingCover"
	curtain.source = source
	curtain.layer = 120
	curtain.process_mode = Node.PROCESS_MODE_ALWAYS
	var art := ART.new()
	art.name = "Art"
	curtain.add_child(art)
	root.add_child(curtain)
	if ticket._draw:
		RenderingServer.frame_pre_draw.connect(curtain._before_draw)
		RenderingServer.frame_post_draw.connect(curtain._after_draw)
	return ticket
