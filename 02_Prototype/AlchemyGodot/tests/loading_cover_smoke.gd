extends SceneTree
## godot --headless --path . -s res://tests/loading_cover_smoke.gd -- --loading-test
const LOADING := preload("res://scripts/loading/cover.gd")

class Sink extends Node:
	var seen := 0
	func _input(_event: InputEvent) -> void:
		seen += 1

class Surface extends LOADING.Curtain:
	# Drive the same pair of render callbacks without requiring a real GPU.
	var drawable := true
	var attempts := 0
	func _can_draw() -> bool:
		return drawable
	func _focused() -> bool:
		return true
	func _offer_recovery() -> void:
		attempts += 1
		_recovery = Recovery.NATIVE

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func push_keys() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_F
	key.pressed = true
	root.push_input(key, true)
	var click := InputEventMouseButton.new()
	click.position = Vector2(260, 120)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click, true)
	var wheel := click.duplicate() as InputEventMouseButton
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	root.push_input(wheel, true)

func verify_gate(sink: Sink) -> void:
	var visual := LOADING.Ticket.new()
	visual._draw = true
	var surface := Surface.new()
	visual.curtain = surface
	surface.source = sink
	var art := LOADING.ART.new()
	art.name = "Art"
	surface.add_child(art)
	root.add_child(surface)
	var next := Sink.new()
	root.add_child(next)
	check(not await visual.confirm_frame(next, 0), "frame timeout fails and leaves source covered")
	check(visual._active() and next.can_process(), "abandoned probe restores the previous process mode")
	surface._before_draw()
	visual.finish(next)
	surface._after_draw()
	check(visual._active(), "stale post from previous stage ignored")
	surface._before_draw()
	surface.drawable = false
	surface._after_draw()
	for i in 6:
		await process_frame
	push_keys()
	check(visual._active() and not next.can_process() and not next.seen, "no tick-based unlock while minimized")
	surface.drawable = true
	surface._redrawn = true
	surface._warned = true
	surface._waiting_since = Time.get_ticks_msec() - 31000
	surface._recover_surface()
	surface._recover_surface()
	check(surface.attempts == 1, "a persistent render fault opens only one recovery prompt")
	surface._recover_choice(-1)
	check(visual._active() and not next.can_process() and not surface._redrawn,
			"closing a recovery prompt retries without releasing")
	surface._offer_recovery()
	surface._before_draw()
	surface._after_draw()
	check(not visual._active() and next.can_process(), "only new, complete draw retires and unfreezes")
	var stamp := surface._waiting_since
	surface._recover_choice(0)
	check(surface._waiting_since == stamp and surface._recovery == surface.Recovery.NONE,
			"late recovery callback ignored")
	var probe := LOADING.begin(sink)
	next.process_mode = Node.PROCESS_MODE_DISABLED
	check(await probe.confirm_frame(next), "accepted ready target")
	check(next.process_mode == Node.PROCESS_MODE_DISABLED, "probe preserves a deliberately dormant stage")
	probe.release()
	next.free()
	var interrupted := LOADING.begin(sink)
	interrupted._draw = true
	var abandoned := Sink.new()
	root.add_child(abandoned)
	abandoned.call_deferred("free")
	check(not await interrupted.confirm_frame(abandoned), "target freed mid-draw never confirms")
	interrupted.release()

func run() -> void:
	var sink := Sink.new()
	sink.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(sink)
	push_keys()
	check(sink.seen == 3, "input route before transition")
	var first := LOADING.begin(sink)
	push_keys()
	check(sink.seen == 3, "block incoming F, pointer and wheel immediately")
	check(root.has_node("LoadingCover/Art"), "cover attached at root")
	var art := root.get_node("LoadingCover/Art")
	paused = true
	var before: float = art._elapsed
	await first.present()
	await process_frame
	await process_frame
	check(art._elapsed > before, "animation while paused")
	check(art.size == root.get_visible_rect().size, "covers complete viewport")
	var next := LOADING.begin(sink)
	first.release()
	check(next._active() and not first._active(), "replacement owns the only active cover")
	paused = false
	next.release()
	next.release()
	check(not root.has_node("LoadingCover"), "release is immediate and idempotent")
	push_keys()
	check(sink.seen == 6, "input resumes after failure or timeout")
	var delayed := LOADING.begin(sink)
	await delayed.present()
	root.remove_child(sink)
	var destination := Sink.new()
	root.add_child(destination)
	delayed.finish(destination)
	if OS.get_cmdline_user_args().has("--loading-test"):
		push_keys()
		check(destination.seen == 0, "uninterrupted lock on handoff")
		check(delayed._active(), "handoff covers first scene frame")
	delayed = null  # the scene owner can drop its ticket right away
	for i in 4:
		await process_frame
	push_keys()
	check(destination.seen == 3, "destination input unlocked")
	check(not root.has_node("LoadingCover"), "no layer after successful transfer")
	var cancelled := LOADING.begin(destination)
	cancelled.finish(sink)
	check(not cancelled._active(), "detached destination rejected")
	await verify_gate(destination)
	var orphan := LOADING.begin(destination)
	destination.free()
	await process_frame
	await process_frame
	check(not orphan._active(), "source disappears without leaving a layer")
	var invalid := LOADING.begin(sink)
	await invalid.present()
	invalid.release()
	check(not invalid._active(), "detached source safe")
	sink.free()
	print("loading_cover: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
