extends RefCounted
## The same recipe mark is used in the workshop, loadout and combat HUD.
## The caller still owns discovery, sealed slots and the independent magic bolt.

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const GLYPHS := preload("res://art/ui/combat/apothecary/glyphs.svg")
const FLASKS := preload("res://art/ui/workshop/flasks.png")
const FAMILIES := ["star", "tide", "crystal", "aether"]
const COLUMNS := 5
const FORMS := 10
const CELL := 48
const ORIGINS := {"":"基础", "shape":"形体", "mechanism":"机制", "trigger":"触发"}
const IVORY := Color("fff3d5")
const INK := Color("321f19")
static var _badges: Dictionary[String,Texture2D] = {}
const VIAL := 160
static var _sheet: Texture2D
static var _cache: Dictionary[StringName, Texture2D] = {}
static var _flasks: Dictionary[StringName, Texture2D] = {}
static var _seals: Dictionary[StringName, Texture2D] = {}
static var _glass: Image
static var _reflection: Texture2D
static var _bottles: Image


# Buttons and native drop-downs require a Texture2D. Render the live rack
# painter once into one shared sheet, never a new viewport per slot or frame.
const TILE := 128
const GRID := 16
const CROP := 104
static var _rack_sheet: SubViewport


static func texture(id: StringName, fallback: Texture2D = null) -> Texture2D:
	if not CATALOG.SKILLS.has(id):
		return fallback
	if not is_instance_valid(_rack_sheet):
		var tree := Engine.get_main_loop() as SceneTree
		if not tree:
			return fallback
		_seals.clear()
		_rack_sheet = SubViewport.new()
		_rack_sheet.name = "SkillRackSheet"
		_rack_sheet.disable_3d = true
		_rack_sheet.transparent_bg = true
		_rack_sheet.gui_disable_input = true
		_rack_sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
		_rack_sheet.size = Vector2i(GRID,ceili(CATALOG.ids().size()/float(GRID))) * TILE
		var brush := Node2D.new()
		brush.scale = Vector2.ONE * 2
		brush.draw.connect(_paint_sheet.bind(brush))
		_rack_sheet.add_child(brush)
		tree.root.add_child.call_deferred(_rack_sheet)
	if not _seals.has(id):
		var tile := AtlasTexture.new()
		tile.atlas = _rack_sheet.get_texture()
		tile.region = Rect2(_tile_center(id)-Vector2.ONE*(CROP*0.5),Vector2.ONE*CROP)
		tile.filter_clip = true
		_seals[id] = tile
	return _seals[id]


static func _tile_center(id: StringName) -> Vector2:
	var index := CATALOG.number(id)-1
	return Vector2(index%GRID,floori(index/float(GRID)))*TILE + Vector2.ONE*(TILE*0.5)


static func _paint_sheet(brush: Node2D) -> void:
	var painter = load("res://ui/combat/apothecary_vial.gd")
	for key: String in CATALOG.ids():
		var point := _tile_center(key)*0.5
		var family := FAMILIES.find(CATALOG.family(key))
		painter.mini_rim(brush,point,family,true,false)
		painter.mini_liquid(brush,point,family,1.0)
		painter.mini_glass(brush,point,glyph(key),true,false,0.0)


static func _cell(id: StringName) -> Vector2i:
	return Vector2i(CATALOG.recipe_index(id) - 1, FAMILIES.find(CATALOG.family(id)))


static func glyph(id: StringName, fallback: Texture2D = null) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var cell := _cell(id)
	if cell.y < 0 or cell.x < 0 or cell.x >= COLUMNS:
		return fallback
	if not _sheet:
		_sheet = _stamp_sheet()
	var variant := (CATALOG.number(id) - 1) % FORMS
	var tile := Vector2i(variant, cell.x + cell.y * COLUMNS)
	var icon := AtlasTexture.new()
	icon.atlas = _sheet
	icon.region = Rect2i(tile * CELL, Vector2i.ONE * CELL)
	icon.filter_clip = true
	_cache[id] = icon
	return icon


# Keep category marks legible at menu size, independently of the family colour.
# The three notches on a variant distinguish the rolls within the same potion.
static func badge(kind: String) -> Texture2D:
	if not ORIGINS.has(kind):
		return null
	if not _badges.has(kind):
		_badges[kind] = ImageTexture.create_from_image(_seal(kind))
	return _badges[kind]

static func origin(id: String) -> String:
	if not CATALOG.SKILLS.has(id):
		return ""
	var kind := CATALOG.potion(id)
	var family: String = CATALOG.FAMILY_NAMES[CATALOG.family(id)]
	if kind.is_empty():
		return family + "　基础技能"
	return "%s　%s药剂　源自%s" % [family,ORIGINS[kind],CATALOG.title(CATALOG.base_id(id))]

static func _seal(kind: String, cuts := 0) -> Image:
	var stamp := Image.create_empty(20,20,false,Image.FORMAT_RGBA8)
	for y in 20:
		for x in 20:
			var pt := Vector2(x-9.5,y-9.5)
			var edge := pt.length()-8.0
			match kind:
				"": # The original drop of liquid.
					edge = Vector2(pt.x,pt.y-2).length()-6.4 if pt.y >= -1.0 else (absf(pt.x)-.72*(pt.y+9.0))*.81
				"mechanism":
					edge = (absf(pt.x)+absf(pt.y)-9.1)*.71
				"trigger":
					edge = maxf(pt.y-7,absf(pt.x)-.55*pt.y-5.2)
			if edge <= 1.0:
				stamp.set_pixel(x,y,IVORY if edge <= 0.0 and edge > -2.1 else INK)
	if kind == "":
		stamp.fill_rect(Rect2i(7,11,2,3),IVORY)
	else:
		for i in cuts:
			var left := 9+(i*2-cuts+1)*2
			stamp.fill_rect(Rect2i(left,11 if kind=="trigger" else 8,2,3 if kind=="trigger" else 4),IVORY)
	return stamp

static func _stamp_sheet() -> Texture2D:
	var src := GLYPHS.get_image()
	var size := src.get_width() / COLUMNS
	var sheet := Image.create_empty(CELL * FORMS, CELL * COLUMNS * FAMILIES.size(),false,Image.FORMAT_RGBA8)
	var seals := []
	for n in FORMS:
		var skill_id := CATALOG.from_number(n+1)
		seals.append(_seal(CATALOG.potion(skill_id), 0 if n==0 else 1+(n-1)%3))
	for index in COLUMNS * FAMILIES.size():
		var cell := Vector2i(index % COLUMNS,index / COLUMNS)
		var mark := src.get_region(Rect2i(cell * size, Vector2i.ONE * size))
		mark.resize(38,38,Image.INTERPOLATE_CUBIC)
		for n in FORMS:
			var pos := Vector2i(n*CELL,index*CELL)
			sheet.blit_rect(mark,Rect2i(Vector2i.ZERO,mark.get_size()),pos+Vector2i(2,2))
			sheet.blend_rect(seals[n],Rect2i(0,0,20,20),pos+Vector2i(27,27))
	sheet.fix_alpha_edges()
	return ImageTexture.create_from_image(sheet)


static func flask(id: StringName) -> Texture2D:
	if _flasks.has(id):
		return _flasks[id]
	var cell := _cell(id)
	if cell.y < 0 or cell.x < 0 or cell.x >= COLUMNS:
		return null
	if not _bottles:
		_bottles = FLASKS.get_image()
	if not _bottles or _bottles.get_width() < COLUMNS * VIAL:
		return glyph(id)
	var piece := _bottles.get_region(Rect2i(cell * VIAL, Vector2i.ONE * VIAL))
	if piece.get_format() != Image.FORMAT_RGBA8:
		piece.convert(Image.FORMAT_RGBA8)
	# Sample the clean edge of each row, preserving the liquid's vertical lighting.
	for y in range(86,130):
		piece.fill_rect(Rect2i(57,y,46,1),piece.get_pixel(103,y))
	var mark := glyph(id).get_image()
	mark.resize(64,64,Image.INTERPOLATE_CUBIC)
	piece.blend_rect(mark,Rect2i(0,0,64,64),Vector2i(48,74))
	piece.blend_rect(_glass_light(), Rect2i(0, 0, VIAL, VIAL), Vector2i.ZERO)
	piece.generate_mipmaps()
	var result := ImageTexture.create_from_image(piece)
	_flasks[id] = result
	return result


static func reflection() -> Texture2D:
	if not _reflection:
		_reflection = ImageTexture.create_from_image(_glass_light())
	return _reflection


static func _glass_light() -> Image:
	const GLINT := Color("fff8d7")
	const SHADE := Color("1f1235")
	if _glass:
		return _glass
	# One transparent glass pass for both the printed bottles and the live,
	# animated liquid. Keep the centre clear so the mark is readable at 32 px.
	_glass = Image.create_empty(VIAL, VIAL, false, Image.FORMAT_RGBA8)
	for y in range(53, 144):
		var radius := minf(58.0, 10.0 + .61 * (y - 52))
		for x in range(20, 137):
			var u := (x - 78.0) / radius
			if absf(u) >= 1.0:
				continue
			var hit := 1.0 - smoothstep(.035, .14, absf(u + .77))
			var key := hit * (1.0 - smoothstep(76.0, 118.0, y)) * .49
			var rim := .25 * smoothstep(.86, .99, u) * smoothstep(84.0, 124.0, y)
			var foot := .20 * smoothstep(131.0, 141.0, y) * (1.0 - u * u)
			var shade := .28 * smoothstep(.30, .80, u) * (1.0 - smoothstep(.80, .96, u))
			var power := key + rim + foot - shade
			_glass.set_pixel(x, y, Color(GLINT if power > 0.0 else SHADE, absf(power)))
	return _glass


# Contrast on the dark folio. The original glyph and its potion mark stay intact.
static func family_ink(id: String) -> Color:
	const INKS := {
		"star": Color("#ffae73"), "tide": Color("#91e3c8"),
		"crystal": Color("#a2d8ff"), "aether": Color("#dfb6ff"),
	}
	return INKS.get(CATALOG.family(id), IVORY)


static func draw_seal(control: Control, id: String, center: Vector2, diameter: float) -> void:
	var seal := texture(id)
	if seal:
		var extent := Vector2.ONE * diameter
		control.draw_texture_rect(seal,Rect2(center-extent*0.5,extent),false)
