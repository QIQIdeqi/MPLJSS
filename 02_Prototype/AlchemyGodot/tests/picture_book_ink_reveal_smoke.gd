extends SceneTree

const Book = preload("res://scripts/picture_book/book.gd")
const Player = preload("res://scripts/picture_book/player.gd")
const Page = preload("res://scripts/picture_book/page.gd")
const P00 := "res://picture_books/prologue/prologue.tres"
const ART := "res://picture_books/prologue/art/p00-01.webp"
const PAPER := "res://picture_books/prologue/paper/blank-paper.png"

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func progress(player: Control) -> float:
	var mat := player.image_current.material as ShaderMaterial
	return float(mat.get_shader_parameter("progress")) if mat != null else -1.0

func run() -> void:
	var original: Resource = load(P00)
	var require_p00 := "--require-production-ink" in OS.get_cmdline_user_args()
	if require_p00:
		expect(original.image_entrance_style == Book.ImageEntrance.INK, "production prologue chooses ink reveal")
	var b: Resource = Book.new()
	b.background_texture = load(PAPER)
	var page: Resource = Page.new()
	page.image = load(ART)
	page.image_delay = 0.25
	page.image_duration = 1.0
	page.text_delay = 1.0
	page.text_duration = 0.5
	page.hold_seconds = 1.0
	page.exit_duration = 1.0
	page.text = "Caption"
	b.pages.append(page)
	b.pages.append(page.duplicate())
	var player: Control = Player.new()
	player.set_process(false)
	root.add_child(player)
	player.size = Vector2(1280, 720)
	await process_frame
	expect(b.image_entrance_style == Book.ImageEntrance.FADE, "legacy books default to fade")
	player.seek(b, 0, 0.75)
	expect(player.image_current.material == null and is_equal_approx(player.image_current.modulate.a, 0.5), "legacy uses uniform opacity")
	b.image_entrance_style = Book.ImageEntrance.INK
	expect(b.validate().is_empty(), "ink mode passes book validation")
	player.play(b)
	expect(player.image_current.material == null and player.image_current.modulate.a == 0.0, "zero frame has no image")
	player._process(0.24)
	expect(player.image_current.material == null and player.image_current.modulate.a == 0.0, "delay holds blank")
	player._process(0.36)
	expect(is_equal_approx(progress(player), 0.35) and player.image_current.modulate.a == 1.0, "ink draws independently of uniform node alpha")
	expect(player.background_image.material == null and player.background_image.modulate.a == 1.0, "paper remains untouched")
	expect(player.text_current.material == null and player.text_current.modulate.a == 0.0, "caption keeps own delay")
	var other: Control = Player.new()
	other.set_process(false)
	root.add_child(other)
	other.seek(b, 1, 0.90)
	expect(is_equal_approx(progress(other), 0.65), "second player's timeline draws independently")
	expect(is_equal_approx(progress(player), 0.35) and player.image_current.material != other.image_current.material, "materials are instance-local")
	player.advance()
	expect(player.phase == "hold" and player.image_current.material == null and player.image_current.modulate.a == 1.0, "first click completes original image")
	player.advance()
	player._process(0.5)
	expect(player.phase == "exit" and player.image_current.material == null and is_equal_approx(player.image_current.modulate.a, 0.5), "exit remains original fade")
	player.advance()
	expect(player.index == 1 and player.phase == "enter" and player.image_current.modulate.a == 0.0, "next page restarts drawing from paper")
	player.seek(b, 0, 0.90)
	expect(is_equal_approx(progress(player), 0.65), "forward scrub is deterministic")
	player.seek(b, 0, 0.60)
	expect(is_equal_approx(progress(player), 0.35), "backward scrub reconstructs earlier ink")
	player.seek(b, 0, 1.25)
	expect(player.image_current.material == null and player.image_current.modulate.a == 1.0 and player.phase == "enter", "original texture returns before independent caption completes")
	expect(is_equal_approx(player.text_current.modulate.a, 0.5), "caption continues normally after illustration finishes")
	player.show_static(b, 0)
	expect(player.image_current.material == null and player.image_current.modulate.a == 1.0, "static editor thumbnail stays original")
	player.replay(b, 0)
	player._process(0.60)
	expect(is_equal_approx(progress(player), 0.35), "replay uses the same deterministic ink phase")
	page.image_duration = 0.0
	player.seek(b, 0, 0.30)
	expect(player.image_current.material == null and player.image_current.modulate.a == 1.0, "zero-duration cue shows immediately")
	page.image_action = Page.Action.CLEAR
	player.play(b)
	player._process(0.70)
	expect(player.image_current.material == null and player.image_current.texture == null and not player.image_current.visible, "missing art does not acquire an ink material")
	b.image_entrance_style = 3
	expect(not b.validate().is_empty(), "invalid transition modes are rejected")
	player.queue_free()
	other.queue_free()
	await process_frame
	if failures == 0:
		print("PICTURE_BOOK_INK_REVEAL_PASS checks=%d zero delay ink caption select seek restart click exit legacy" % checks)
	quit(failures)
