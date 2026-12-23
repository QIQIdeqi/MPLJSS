extends SceneTree
## Rendered comparison board. AI_ART_PROOF may point to an absolute directory.
## No account or generated content needed. No files written when unset.
const ART := preload("res://scripts/ai_alchemy/art/spell_art.gd")
const PREVIEW := preload("res://scripts/ai_alchemy/art/spell_preview.gd")
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const CANVAS := Vector2i(1280, 720)
const INK := Color("#1b1014")
const GOLD := Color("#f0be74")
const PAPER := Color("#fff1d1")
const ROWS := [
	["bolt",  "star",    "star",     "spark",     "burn",   0.45, 0.66],
	["beam",  "tide",    "shard",    "ribbon",    "slow",   0.19, 0.30],
	["fan",   "crystal", "crescent", "helix",     "freeze", 0.17, 0.39],
	["ring",  "aether",  "petal",    "lightning", "none",   0.59, 0.89],
	["field", "star",    "feather",  "ribbon",    "burn",   0.58, 0.98],
	["chain", "tide",    "rune",     "lightning", "slow",   0.71, 1.32],
	["orbit", "crystal", "shard",    "spark",     "none",   0.83, 0.48],
	["sigil", "aether",  "crescent", "helix",     "root",   0.62, 1.12],
	["trail", "star",    "feather",  "ribbon",    "push",   1.18, 1.71],
	["ward",  "tide",    "petal",    "spark",     "none",   1.02, 1.78],
]
const MOTIFS := ["星芒", "晶片", "弦月", "花瓣", "羽翎", "符印"]
const TRAILS := ["碎光", "织带", "螺旋", "闪电"]
const NOTES := ["向同一木桩追击", "沿射线贯穿", "前方扇面扫击", "波前向外扩散", "药池持续生效",
	"由命中点接力", "三颗星绕身一周", "收印后爆发", "沿行走路径留痕", "在结界中回复"]
var _font := SystemFont.new()
var _board := Control.new()
var _previews: Array[PREVIEW] = []
var _failed := false
var _folder := ""


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("有画面环境才能采集图册。无界面检查请运行 spell_art_smoke.gd。")
		quit(1)
		return
	_folder = OS.get_environment("AI_ART_PROOF").replace("\\", "/")
	if not _folder.is_empty() and (not _folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(_folder) != OK):
		printerr("AI_ART_PROOF 应为可写的绝对目录。")
		quit(2)
		return
	root.size = CANVAS
	root.content_scale_size = CANVAS
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "Arial"])
	root.add_child(_board)
	_board.size = CANVAS
	_box(Vector2.ZERO, CANVAS, INK)
	_label(Vector2(18, 3), 21, "魔法书  ·  十种施法形态", GOLD)
	_label(Vector2(966, 9), 14, "固定参数图例    /    Godot 离屏演示", Color("#d6b79a"))
	for index in ROWS.size():
		_card(index)
	await process_frame
	# Compare each viewport with and without its FX list. The same character,
	# dummy layout and playhead must produce different actual screen pixels.
	for phase in 3:
		for index in ROWS.size():
			var preview := _previews[index]
			preview.restart()
			var time: float = 0.059 if phase == 0 else ROWS[index][phase + 4]
			preview._advance(time)
			if preview._fx.active_count() == 0:
				push_error("Missing effect phase %d on %s" % [phase, ROWS[index][0]])
				_failed = true
			preview._fx.hide()
		var baseline: Image = await _frame()
		for preview in _previews:
			preview._fx.show()
		var image: Image = await _frame()
		var changes := PackedInt32Array()
		for preview in _previews:
			var changed := _difference(image, baseline, preview.get_rect())
			if changed < 24:
				push_error("No visible rendering on " + preview._style.shape)
				_failed = true
			changes.append(changed)
		print("AI_ART_GALLERY phase=", phase, " changed_pixels=", changes)
		_save(image, ["ai_spell_cast.png", "ai_spell_motion.png", "ai_spell_contact.png"][phase])
	await _blind_pairs()
	if not _folder.is_empty():
		_badges()
	_board.free()
	_previews.clear()
	ART.clear_cache()
	if not _failed:
		print("AI_ART_GALLERY_PASS")
	quit(int(_failed))


func _save(image: Image, filename: String) -> void:
	if not _folder.is_empty() and image.save_png(_folder.path_join(filename)) != OK:
		push_error("Cannot save " + filename)
		_failed = true


func _blind_pairs() -> void:
	# Compare the closest forms with no label, number, icon, status or colour cue.
	for i in _previews.size():
		var preview := _previews[i]
		var spec := {"shape":ROWS[i][0], "family":"tide", "motif":"crescent", "trail":"ribbon",
			"palette":"pure", "seed":917, "status":"none", "ticks":3, "targets":3, "radius":1.8,
			"duration":preview._length}
		preview.set_spell(spec)
		preview.set_process(false)
		preview._advance(ROWS[i][5])
		preview._fx.hide()
	var baseline: Image = await _frame()
	for preview in _previews:
		preview._fx.show()
	var rendered: Image = await _frame()
	var page := Image.create_empty(664, 708, false, rendered.get_format())
	page.fill(INK)
	var order := [0, 5, 1, 2, 3, 6, 4, 7, 8, 9]
	var scale := Vector2(rendered.get_size()) / Vector2(CANVAS)
	var distinct := {}
	for i in order.size():
		var preview := _previews[order[i]]
		if _difference(rendered, baseline, preview.get_rect()) < 24:
			push_error("Missing blind example " + preview._style.shape)
			_failed = true
		var rect := Rect2i((preview.position * scale).round(), (preview.size * scale).round())
		var panel := rendered.get_region(rect)
		panel.resize(320, 132, Image.INTERPOLATE_NEAREST)
		distinct[hash(panel.get_data())] = true
		page.blit_rect(panel, Rect2i(0, 0, 320, 132), Vector2i(8 + (i % 2) * 328, 8 + (i / 2) * 140))
	print("AI_ART_BLIND distinct=", distinct.size())
	if distinct.size() != ROWS.size():
		push_error("Duplicate silhouettes")
		_failed = true
	_save(page, "ai_spell_blind.png")


func _badges() -> void:
	var grid := Image.create_empty(520, 312, false, Image.FORMAT_RGBA8)
	grid.fill(Color("#281710"))
	for j in ART.MOTIFS.size():
		for i in ART.SHAPES.size():
			var spec := {"family":ART.FAMILIES[j % 4], "shape":ART.SHAPES[i], "seed":i + j * 103,
				"motif":ART.MOTIFS[j], "palette":ART.PALETTES[(i + j) % 3], "trail":ART.TRAILS[(i + j) % 4]}
			var badge := ART.raster(ART.Style.new(spec))
			grid.blend_rect(badge, Rect2i(0, 0, 48, 48), Vector2i(2 + i * 52, 2 + j * 52))
	_save(grid, "icons_native.png")
	grid.resize(1560, 936, Image.INTERPOLATE_NEAREST)
	_save(grid, "icons.png")


func _card(index: int) -> void:
	var row: Array = ROWS[index]
	var p := Vector2(10 + (index % 2) * 634, 40 + (index / 2) * 135)
	var spec := {"shape":row[0], "family":row[1], "motif":row[2], "trail":row[3], "status":row[4],
			"seed": index * 791, "duration": [1.5, 1.5, 1.5, 0.85, 2.2, 1.5, 1.6, 0.90, 1.50, 2.2][index],
			"ticks":3, "targets":3, "radius":1.8, "palette":ART.PALETTES[index % 3]}
	_box(p, Vector2(622, 132), Color("#2c1918"))
	_box(p + Vector2(0, 8), Vector2(2, 116), Color(ART.color_of(spec), 0.72))
	var badge := TextureRect.new()
	badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	badge.texture = ART.icon(spec)
	badge.position = p + Vector2(15, 18)
	badge.size = Vector2(96, 96)
	_board.add_child(badge)
	_label(p + Vector2(129, 16), 22, P.SHAPES[spec.shape], PAPER)
	_label(p + Vector2(129, 56), 15, P.FAMILIES[spec.family] + " · " +
			MOTIFS[ART.MOTIFS.find(spec.motif)] + " · " + TRAILS[ART.TRAILS.find(spec.trail)], ART.color_of(spec))
	_label(p + Vector2(129, 86), 15, NOTES[index], Color("#e8c69e"))
	var preview := PREVIEW.new()
	_board.add_child(preview)
	preview.position = p + Vector2(302, 0)
	preview.size = Vector2(320, 132)
	preview.set_spell(spec)
	preview.set_process(false)
	_previews.append(preview)


func _label(at: Vector2, points: int, words: String, color: Color) -> void:
	var label := Label.new()
	label.text = words
	label.position = at
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	_board.add_child(label)


func _box(at: Vector2, extent: Vector2, ink: Color) -> void:
	var block := ColorRect.new()
	block.color = ink
	block.position = at
	block.size = extent
	_board.add_child(block)


func _frame() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _difference(a: Image, b: Image, rect: Rect2i) -> int:
	var scale := Vector2(a.get_size()) / Vector2(CANVAS)
	var total := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var pixel := Vector2i(Vector2(x, y) * scale)
			if a.get_pixelv(pixel) != b.get_pixelv(pixel):
				total += 1
	return total
