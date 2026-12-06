extends SceneTree

const BANNER = preload("res://ui/story_ui/system_notice_banner.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL " + description)
	else:
		print("PASS ", description)

func run() -> void:
	var banner := BANNER.new()
	root.add_child(banner)
	await process_frame
	check(not banner.visible, "starts hidden")
	banner.present("先找队长。")
	var short_width: float = banner.scrim.size.x
	var initial_y: float = banner.content.position.y
	check(is_zero_approx(banner.content.modulate.a), "entrance starts transparent")
	banner.advance(0.11)
	check(banner.content.position.y > initial_y and banner.content.modulate.a > 0.0
			and banner.content.modulate.a < 1.0, "slides down while fading in")
	banner.advance(0.12)
	check(banner.line.size.y < banner.scrim.size.y and banner.line.position.y == 10.0,
			"short text fits inside the scrim on first show")
	var center := banner.content.position.x + banner.scrim.size.x / 2.0
	check(is_equal_approx(banner.content.modulate.a, 1.0)
			and absf(center - banner.size.x / 2.0) <= 1.0, "lands fully opaque, centered")
	var stationary_y: float = banner.content.position.y
	banner.present("先找队长。")
	check(is_equal_approx(banner.remaining, 2.2) and banner.content.position.y == stationary_y,
			"repeat extends hold without replaying entrance")
	check(banner.get_child_count() == 1, "repeated notices never stack")
	banner.present("先去广场找到村民，打听药屋缺少哪些草药。")
	check(banner.scrim.size.x > short_width and banner.scrim.size.x - banner.line.size.x == 68.0,
			"scrim follows measured text and padding")
	banner.present("找队长。".repeat(55))
	check(banner.line.size.y > 26.0 and banner.scrim.size.x <= 652.0, "long system notice wraps within safe width")
	banner.present("先找队长。", 0.2)
	banner.advance(0.31)
	check(banner.content.position.y < stationary_y and banner.content.modulate.a < 1.0
			and banner.visible, "exit flies upward while fading")
	var exit_alpha: float = banner.content.modulate.a
	var exit_y: float = banner.content.position.y
	banner.present("先找队长。", 0.2)
	check(is_equal_approx(exit_alpha, banner.content.modulate.a) and banner.content.position.y == exit_y,
			"interrupting exit reverses smoothly")
	banner.advance(1.1)
	check(not banner.visible and banner.line.text.is_empty(), "fully dismisses and clears text")
	check(banner.mouse_filter == Control.MOUSE_FILTER_IGNORE and banner.line.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and banner.scrim.mouse_filter == Control.MOUSE_FILTER_IGNORE, "does not catch inputs or take focus")
	quit(1 if failures else 0)
