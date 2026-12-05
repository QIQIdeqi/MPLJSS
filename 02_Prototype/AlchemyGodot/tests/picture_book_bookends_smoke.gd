extends SceneTree

const PLAYER := preload("res://scripts/picture_book/player.gd")
const BOOK := preload("res://scripts/picture_book/book.gd")
const PAGE := preload("res://scripts/picture_book/page.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, title: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(title)

func run() -> void:
	var book := BOOK.new()
	for copy in ["第一页", "最后一页"]:
		var p := PAGE.new()
		p.text = copy
		p.auto_advance = false
		p.exit_duration = 0.30
		book.pages.append(p)
	var player := PLAYER.new()
	player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	player.use_bookend_fades = true
	root.add_child(player)
	player.set_process(false)
	var completed := [0]
	player.finished.connect(func(): completed[0] += 1)
	player.play(book)
	check(player.book_black.visible and player.book_black.modulate.a == 1.0, "starts black before any draw")
	check(player.book_black.get_rect().size == player.size and player.book_black.mouse_filter == Control.MOUSE_FILTER_IGNORE, "cover fills the playback area and doesn't eat input")
	player._process(PLAYER.BOOK_FADE_IN * 0.5)
	check(is_equal_approx(player.book_black.modulate.a, 0.5), "opening has an actual graded fade")
	player._process(PLAYER.BOOK_FADE_IN * 0.5)
	check(not player.book_black.visible, "opening clears the full screen")
	if player.phase == "enter":
		player.advance()
	player.advance()
	player._process(0.15)
	check(player.index == 0 and not player.book_black.visible and player.text_current.modulate.a < 1.0, "interior page still fades onto paper, not black")
	player.advance()
	if player.phase == "enter":
		player.advance()
	player.advance()
	player._process(PLAYER.BOOK_FADE_OUT * 0.5)
	check(player.index == 1 and player.phase == "exit" and player.text_current.modulate.a == 1.0 and is_equal_approx(player.book_black.modulate.a, 0.5), "final page fades as a whole and never reveals blank paper")
	player.advance()
	check(completed[0] == 0, "a race of clicks cannot expose the next scene halfway through black")
	player._process(PLAYER.BOOK_FADE_OUT)
	check(player.book_black.visible and player.book_black.modulate.a == 1.0 and completed[0] == 1, "consumers finish exactly at black")
	player.show_static(book, 0)
	check(not player.book_black.visible and not player.is_playing, "static editing clears leftover black")
	player.replay(book, 0)
	check(not player.book_black.visible, "single-page replay has no book ends")
	player.seek(book, 0, 99)
	check(not player.book_black.visible and completed[0] == 1, "scrubbing neither shows black nor finishes playback")
	print("BOOKENDS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
