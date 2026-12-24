extends SceneTree

const Player = preload("res://scripts/picture_book/player.gd")
const Book = preload("res://scripts/picture_book/book.gd")
const Page = preload("res://scripts/picture_book/page.gd")

var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(message)

func run() -> void:
	# Full-colour P00 no longer needs the legacy monochrome shader.
	# Exercise it on an independent book, including a return to unaccented art.
	var b := Book.new()
	b.background_texture = load("res://picture_books/prologue/paper/blank-paper.png")
	b.image_entrance_style = Book.ImageEntrance.INK
	b.use_parchment_palette = true
	var accent := Rect2(0.528, 0.465, 0.151, 0.157)
	for i in 3:
		var page := Page.new()
		page.image = load("res://picture_books/demo/morning.svg" if i != 1 else "res://picture_books/demo/evening.svg")
		page.text = "测试纸墨色调"
		page.palette_source_white = 0.84 + i * 0.04
		if i == 1:
			page.palette_accent_rect = accent
		b.pages.append(page)
	expect(b.validate().is_empty(), "ink-and-paper fixture validates")
	var player: Control = Player.new()
	player.size = Vector2(1280, 720)
	root.add_child(player)
	player.set_process(false)
	for i in b.pages.size():
		player.show_static(b, i)
		var material: ShaderMaterial = player.image_current.material as ShaderMaterial
		var paper: ShaderMaterial = player.background_image.material as ShaderMaterial
		expect(material != null and paper != null and material != paper, "paper and art use independent palette state")
		if material != null and paper != null:
			expect(material.get_shader_parameter("palette_enabled") == true and paper.get_shader_parameter("palette_enabled") == true, "both layers use common color curve")
			expect(is_equal_approx(material.get_shader_parameter("palette_source_white"), b.pages[i].palette_source_white), "input white follows each illustration")
			expect(is_equal_approx(paper.get_shader_parameter("palette_source_white"), b.palette_background_white), "paper input point stays fixed")
			var rg: Vector4 = material.get_shader_parameter("palette_accent_rect")
			var region := Vector4(accent.position.x, accent.position.y, accent.size.x, accent.size.y)
			expect(rg == (region if i == 1 else Vector4.ZERO), "only the selected region has a color exception")
		expect(player.text_current.material == null, "palette never touches subtitle ink")
	player.play(b, 2)
	expect(player.image_current.modulate.a == 0.0 and player.background_image.modulate.a == 1.0, "first frame is normalized paper only")
	player._process(b.pages[2].image_duration * 0.5)
	var mat: ShaderMaterial = player.image_current.material as ShaderMaterial
	expect(mat != null and mat.get_shader_parameter("palette_enabled") == true and is_equal_approx(mat.get_shader_parameter("progress"), 0.5), "same material combines ink and palette during entrance")
	player.advance()
	expect(player.phase == "hold" and player.image_current.material == mat and mat.get_shader_parameter("progress") == 1.0, "click stops mask without changing grade")
	player.advance()
	player._process(b.pages[2].exit_duration * 0.5)
	expect(player.phase == "exit" and player.image_current.material == mat and is_equal_approx(player.image_current.modulate.a, 0.5), "exit fades graded art onto same graded paper")
	var b2: Resource = b.duplicate(true)
	b2.use_parchment_palette = false
	player.show_static(b2, 2)
	expect(player.image_current.material == null and player.background_image.material == null, "original color mode leaves images and paper untouched")
	var keep: Resource = Page.new()
	keep.image_action = Page.Action.KEEP
	b2.pages.insert(2, keep)
	var resolved: Dictionary = b2.resolve(2)
	expect(is_equal_approx(resolved.palette_source_white, b2.pages[1].palette_source_white) and resolved.palette_accent_rect == accent, "inherited picture inherits calibration and accent")
	var swatch := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	swatch.fill(Color(0.83, 0.83, 0.83))
	swatch.set_pixel(0, 0, Color(1, 1, 1, 0))
	expect(absf(Book.estimate_palette_white(ImageTexture.create_from_image(swatch)) - 0.83) < 0.006, "source white estimation ignores transparent pixels")
	b2.pages[0].palette_source_white = NAN
	expect(not b2.validate().is_empty(), "invalid white is reported")
	player.queue_free()
	await process_frame
	if errors == 0:
		print("PICTURE_BOOK_PALETTE_PASS checks=%d shared curve, page white, selective olive, ink, exit, legacy" % checks)
	quit(0 if errors == 0 else 1)
