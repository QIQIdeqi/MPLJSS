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
	banner.collect("magic_shard",1)
	banner.collect("magic_shard",2)
	banner.collect("wind_crystal",1)
	banner.collect("fire_powder",1)
	banner.collect("dew",4)
	banner.collect("dew",0)
	banner.announce("事件完成","草垛后的响动","白霜矿皮可采集",true)
	banner.advance(.33)
	check(banner._rich.visible and not banner.line.visible and banner._message=="事件完成", "one shared completion banner")
	check(banner._subject.source=="草垛后的响动" and banner._detail.source=="白霜矿皮可采集" and banner._subject.get_rect().end.y<=banner._detail.position.y,"result has a separate, smaller fact")
	var grants := {}
	for i in 5:
		banner.advance(3)
		if not banner.visible: break
		check(banner._message=="获得材料" and banner._current.has("goods"),"pending receipts follow completion")
		var width := -22
		for id in banner._current.goods:
			check(not grants.has(id),"one entry per pending item")
			grants[id] = banner._current.goods[id]
			width += int(banner._good(id,grants[id]).width) + 22
		check(width <= banner._rich.size.x - 32,"material row respects margins")
	check(not banner.visible and grants=={"magic_shard":3,"wind_crystal":1,"fire_powder":1,"dew":4},"real quantities drain without a repeated total")
	banner.announce("采集完成")
	banner.advance(.31)
	check(banner._message=="采集完成" and not banner._subject.visible and not banner._detail.visible,"simple result has no filler lines")
	banner.dismiss()
	banner.announce("事件完成","草垛后的响动","白霜矿皮可采集",true)
	banner.advance(.33)
	banner.present("药剂不足",0.4)
	banner.present("药剂不足",0.4)
	check(banner._message=="事件完成" and banner._subject.source=="草垛后的响动" and banner._detail.source=="白霜矿皮可采集","ordinary notice cannot mix with an active completion receipt")
	check(banner._queue.size()==1,"queued ordinary feedback is deduplicated")
	banner.advance(3.0)
	check(banner.visible and banner._current.is_empty() and banner.line.visible and not banner._rich.visible and banner._message=="药剂不足","ordinary feedback follows the completed result without stale facts")
	banner.advance(3.0)
	check(not banner.visible,"queued feedback retires normally")
	banner.collect("magic_shard",2)
	banner.advance(.2)
	banner.present("无法采集",0.4)
	check(banner._message=="获得材料" and banner._current.goods=={"magic_shard":2},"active material ledger is not relabelled by ordinary failure")
	banner.advance(3.0)
	check(banner.line.visible and not banner._rich.visible and banner._message=="无法采集","failure is not silently discarded")
	banner.dismiss()
	check(not banner.visible and banner._queue.is_empty() and banner._gains.is_empty(),"no stale notifications after teardown")
	print("SYSTEM NOTICE failures=",failures)
	quit(1 if failures else 0)
