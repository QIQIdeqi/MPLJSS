extends Control
## Logical 1440 × 810 canvas. All moving parts stay separate from the village backdrop.
const MAT := preload("res://data/materials/material_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const SKILLS := FORGE.SKILLS
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const ART := {
	"book":preload("res://art/ui/workshop/book.png"),
	"button":preload("res://art/ui/workshop/button.png"),
	"chant":preload("res://art/ui/workshop/chant.png"),
	"copper":preload("res://art/ui/workshop/copper.png"),
	"foam":preload("res://art/ui/workshop/foam.png"),
	"glow":preload("res://art/ui/workshop/glow.png"),
	"hearth":preload("res://art/ui/workshop/hearth.png"),
	"kiln":preload("res://art/ui/workshop/kiln.png"),
	"liquid":preload("res://art/ui/workshop/liquid.png"),
	"materials":preload("res://art/ui/workshop/materials.png"),
	"plinth":preload("res://art/ui/workshop/plinth.png"),
	"spoon":preload("res://art/ui/workshop/spoon.png"),
	"tiles":preload("res://art/ui/workshop/tiles.png"),
	"twin":preload("res://art/ui/workshop/twin.png"),
	"unknown":preload("res://art/ui/workshop/unknown.png"),
	"whirlpool":preload("res://art/ui/workshop/whirlpool.png"),
	"splash":preload("res://art/ui/workshop/splash.png"),
	"sunburst":preload("res://art/ui/workshop/sunburst.png"),
	"smoke-bomb":preload("res://art/ui/workshop/smoke-bomb.png"),
	"key-glint":preload("res://art/ui/workshop/key-glint.png"),
	"collect-burst":preload("res://art/ui/combat/rune_draft/collect-burst.png"),
}
# Frame size, pivot, columns, frame count from the corresponding PixelFX sheet.
const SHEETS := {
	"whirlpool":[Vector2(128,84), Vector2(64,42), 8,90],
	"splash":[Vector2(176,100), Vector2(88,78), 7,76],
	"sunburst":[Vector2(128,128), Vector2(64,64), 11,120],
	"smoke-bomb":[Vector2(260,176), Vector2(130,156), 11,151],
	"key-glint":[Vector2(72,60), Vector2(36,54), 8,60],
	"collect-burst":[Vector2(112,108), Vector2(56,94), 7,42],
}
const MATERIAL_ORDER := [
	"fire_powder","dew","magic_shard","wind_crystal","earth_core","poison_sac","ember_core","slag",
	"nitrate_frost","mist_moss","shale_flake","glow_mycelium","copper_filings","shell_lime","mica_flake","gel_bead",
]
const GOLD := Color("#eabd78")
const CREAM := Color("#fff1c5")
const SOFT := Color("#d8b993")
const MINT := Color("#9deacc")
const GRADES := [Color("#78c9ff"),Color("#e2a5ff"),Color("#ffda61")]
const CENTER := Vector2(720,300)
const SPLASH_TIME := 0.42

var ui
var reduced := false
var time := 0.0
var _flights: Array[Dictionary] = []
var _numbers := FontVariation.new()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_numbers.base_font = get_theme_default_font()
	_numbers.variation_embolden = 0.16

func sprite(id: String, center: Vector2, extent: Vector2, opacity := 1.0, rotation_radians := 0.0) -> void:
	if opacity <= 0.002:
		return
	draw_set_transform(center,rotation_radians)
	draw_texture_rect(ART[id],Rect2(-extent * 0.5,extent),false,Color(Color.WHITE,opacity))
	draw_set_transform(Vector2.ZERO)

func tile(id: String, index: int, columns: int, cell: Vector2, top: Vector2, extent: Vector2, opacity := 1.0) -> void:
	var source := Vector2(index % columns, floori(float(index) / columns)) * cell
	draw_texture_rect_region(ART[id],Rect2(top,extent),Rect2(source,cell),Color(Color.WHITE,opacity))

func fx(id: String, center: Vector2, phase: float, scale_value: float, opacity := 1.0, aspect := 1.0) -> void:
	if phase < 0.0 or phase >= 1.0:
		return
	var data: Array = SHEETS[id]
	var factor := Vector2(1.0,aspect) * scale_value
	if reduced and id in ["collect-burst","sunburst","key-glint"]:
		opacity *= 0.23
	tile(id,floori(phase * data[3]),data[2],data[0],(center - data[1] * factor).round(),data[0] * factor,opacity)

func light(center: Vector2, radius: float, col: Color, opacity: float, aspect := 1.0) -> void:
	if opacity <= 0.002:
		return
	var r := Vector2(radius,radius * aspect)
	draw_texture_rect(ART.glow,Rect2(center - r,2.0 * r),false,Color(col,opacity * (0.48 if reduced else 1.0)))

func star(center: Vector2, radius: float, col: Color) -> void:
	if radius < 0.3:
		return
	var points := PackedVector2Array()
	for i in 8:
		var arm := Vector2.from_angle(i * PI / 4.0) * radius * (0.25 if i % 2 else 1.0)
		points.append(center + Vector2(arm.x,arm.y * 1.2))
	draw_colored_polygon(points,col)

func diamond(center: Vector2, r: float, col: Color) -> void:
	if r < 0.25:
		return
	var x := Vector2(r,0)
	var y := Vector2(0,r * 1.3)
	draw_colored_polygon(PackedVector2Array([center-x,center-y,center+x,center+y]),col)

func label(value: String, pos: Vector2, font_size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, numeric := false) -> void:
	# Keep pixel art nearest-filtered. Rasterize glyphs at their final screen
	# size and snap their baseline after both the panel and window transforms.
	var screen := get_viewport().get_stretch_transform() * get_global_transform_with_canvas()
	var scale_px := screen.get_scale().x
	if scale_px <= 0.0:
		return
	var font: Font = _numbers if numeric else get_theme_default_font()
	var pixels := maxi(12,roundi(font_size * scale_px))
	var origin := screen * pos
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		var width := font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
		origin.x -= width * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
	origin.y += (font.get_ascent(pixels) - font.get_descent(pixels)) * 0.5
	draw_set_transform_matrix(screen.affine_inverse())
	draw_string(font,origin.round(),value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,col,
			TextServer.JUSTIFICATION_NONE,TextServer.DIRECTION_AUTO,TextServer.ORIENTATION_HORIZONTAL,1.0)
	draw_set_transform(Vector2.ZERO)

func material(id: String, pos: Vector2, diameter: float, opacity := 1.0) -> void:
	var i := MATERIAL_ORDER.find(id)
	if i >= 0:
		tile("materials",i,4,Vector2(144,144),pos - Vector2.ONE * diameter * 0.5,Vector2.ONE * diameter,opacity)

func flask(id: String, pos: Vector2, diameter: float, angle := 0.0) -> void:
	var bottle := SPELLS.flask(id)
	if not bottle or diameter < 1:
		return
	draw_set_transform(pos,angle)
	draw_texture_rect(bottle,Rect2(Vector2.ONE * -diameter * .5,Vector2.ONE * diameter),false)
	draw_set_transform(Vector2.ZERO)

func background(dim: float) -> void:
	for i in 29:
		var f := fposmod(time * 0.07 + i * 0.353,1.0)
		var pos := Vector2(483 + i * 403 % 474 + 17 * cos(i + f * 6),750 - f * 623)
		var a := 0.59 * sin(PI * f)
		light(pos,11,Color("#ffa448"),a * 0.6)
		draw_rect(Rect2(pos.round(),Vector2(2,2)),Color(CREAM,a))
	if dim > 0:
		draw_rect(Rect2(Vector2.ZERO,size),Color(Color("#170b08"),0.41 * dim))

func kettle(pos: Vector2, k: float, liquid: int, steam := true) -> void:
	var foot := pos + Vector2(0,84 * k)
	draw_set_transform(foot,0,Vector2(1,0.126))
	draw_circle(Vector2.ZERO,63 * k,Color("#020c0baa"))
	draw_circle(Vector2.ZERO,47 * k,Color("#010808ba"))
	draw_set_transform(Vector2.ZERO)
	light(foot,46*k,Color("#b85c28"),0.26 + 0.04*sin(time*8),0.22)
	light(pos,82*k,Color("#66c7ad"),0.06,0.6)
	draw_texture_rect(ART.kiln,Rect2((pos-Vector2(83.5,30.5)*k).round(),(Vector2(166,124)*k).round()),false)
	tile("liquid",liquid * 30 + int(time * 10) % 30,30,Vector2(106,42),(pos-Vector2(53.5,21.5)*k).round(),(Vector2(106,42)*k).round())
	var hearth := pos + Vector2(0,68*k)
	tile("hearth",int(time*16) % 30,10,Vector2(72,54),(hearth - Vector2(18,18.5)*k).round(),(Vector2(36,27)*k).round())
	light(hearth,30*k,Color("#fd8627"),0.19 + 0.03*sin(time*5),0.69)
	if not steam:
		return
	for i in 3:
		var op := fposmod(time*0.39 + i*0.38,1.0)
		for j in 6:
			var x := k*(i*19 - 19) + 11*sin(op*6+i) + sin(j*0.6+op*6)*k*2
			var y := -k*(8 + 40*op+j)
			draw_rect(Rect2((pos+Vector2(x,y)).round(),Vector2(k*(2 if j<3 else 1),k)),Color(Color("#bee6d8"),0.19*sin(PI*op)))

func clear_flights(slot := -1) -> void:
	for i in range(_flights.size() - 1, -1, -1):
		if slot < 0 or _flights[i].slot == slot:
			_flights.remove_at(i)

func fly_in(slot: int, origin := Vector2.INF) -> void:
	# A quick replacement cancels only the previous throw from this slot.
	clear_flights(slot)
	var id: String = ui.selected_materials[slot]
	if origin == Vector2.INF:
		origin = ui.material_rows[id].button.get_rect().get_center() - Vector2(0,9)
	var target := CENTER + Vector2(84 * slot - 42, 0)
	var distance := origin.distance_to(target)
	_flights.append({
		"slot":slot, "id":id, "stamp":ui.clock, "from":origin, "target":target,
		"duration":clampf(0.14 + distance * 0.00065, 0.16, 0.46),
		"height":clampf(distance * 0.16, 18.0, 86.0) + maxf(0.0, origin.y - target.y) * 0.36,
	})

func flights() -> void:
	for i in range(_flights.size() - 1, -1, -1):
		var f := _flights[i]
		var age: float = time - f.stamp
		if age >= f.duration + SPLASH_TIME:
			_flights.remove_at(i)
			continue
		var phase: float = age / f.duration
		var target: Vector2 = f.target
		if phase < 1.0:
			var start: Vector2 = f.from
			var pos := start.lerp(target,phase)
			pos.y -= 4.0 * phase * (1.0-phase) * f.height
			light(pos,47,MAT.QUALITY_COLORS[MAT.quality_of(f.id)],0.32)
			material(f.id,pos,lerpf(48,27,phase))
		var splash: float = (age - f.duration + 0.03) / SPLASH_TIME
		fx("splash",target + Vector2.DOWN * 15,splash,1.05,0.42 if reduced else 0.8)

func _material_slots() -> void:
	# These are readouts of the recipe. The moving sprites land only in the liquid.
	var active: int = ui.selected_tray if ui.selected_tray >= 0 else ui.selected_materials.find("")
	draw_line(Vector2(550,162),Vector2(890,162),Color("#e3a556a0"),1,true)
	for x in [550,670,770,890]:
		diamond(Vector2(x,162),3,GOLD)
	for i in 2:
		_material_slot(Vector2(620+100*i,162),ui.selected_materials[i],i == active)
	var pos := Vector2(820,162)
	var selected: bool = ui.brew_potion != ""
	var tint := MINT if selected else SOFT
	draw_circle(pos,35,Color("#241912"))
	draw_arc(pos,34,0,TAU,64,tint,1.6,true)
	for side in [-1,1]:
		diamond(pos + Vector2(0,side*34),3.5,tint)
	label(FORGE.POTIONS[ui.brew_potion].left(2) if selected else "可选",pos + Vector2(0,-9),16,tint)
	label("药剂",pos + Vector2(0,10),15,tint)

func _material_slot(pos: Vector2, id: String, active: bool) -> void:
	draw_circle(pos+Vector2.DOWN*2,40,Color("#0f0807ba"))
	draw_circle(pos,39,Color("#1d100a"))
	draw_arc(pos,37,0,TAU,64,Color("#996437"),3,true)
	draw_arc(pos,37,PI*1.07,PI*1.84,36,Color("#f7d187"),2,true)
	draw_arc(pos,37,0.12,PI*0.71,28,Color("#f2b569"),1.7,true)
	draw_circle(pos,33,Color("#291b15"))
	draw_arc(pos,33,0,TAU,64,Color("#64452b"),1,true)
	for side in [-1,1]:
		var anchor := pos + Vector2(0,37*side)
		diamond(anchor,5,Color("#31190f"))
		diamond(anchor,3.4,Color("#e1ad65"))
	if id.is_empty():
		var edge := Color("#f6c369") if active else Color("#b17b40")
		for n in 18:
			var angle := n * TAU / 18.0
			draw_arc(pos,28,angle,angle+0.20,5,Color(edge,0.85),1.6,true)
		for v in [Vector2.RIGHT,Vector2.DOWN]:
			draw_line(pos-v*9,pos+v*9,edge,2.5,true)
	else:
		var accent: Color = MAT.QUALITY_COLORS[MAT.quality_of(id)]
		light(pos,43,accent,0.41)
		draw_arc(pos,30,0,TAU,64,Color(accent,0.85),1.7,true)
		material(id,pos,56)
		star(pos+Vector2(21,-19),3.6,CREAM)
		if active:
			draw_arc(pos,40,0,TAU,64,CREAM,1.5,true)

func draw_button(button: Button, opacity := 1.0) -> void:
	var state := 2 if button.disabled else (1 if button.is_hovered() else 0)
	tile("button",state,1,Vector2(290,70),button.position-Vector2(6,4),Vector2(290,70),opacity)

func selection() -> void:
	if not ui or not ui.visible or not ui.profile:
		return
	time = ui.clock
	_material_slots()
	sprite("copper",Vector2(259,385),Vector2(406,544))
	sprite("copper",Vector2(1181,385),Vector2(406,544))
	sprite("book",Vector2(1244,169),Vector2(40,40))
	for x in [94,1016]:
		draw_line(Vector2(x,201),Vector2(x+330,201),Color("#e4b16e44"))
	draw_line(Vector2(1016,468),Vector2(1346,468),Color("#e4b16e44"))
	for sign_x in [-1,1]:
		diamond(Vector2(720 + sign_x*106,87),3.3,GOLD)
		draw_line(Vector2(720 + sign_x*118,87),Vector2(720 + sign_x*183,87),Color("#deb56e66"))
	var hover_id := ""
	for id in ui.material_rows:
		var row: Dictionary = ui.material_rows[id]
		var button: Button = row.button
		var pos := button.get_rect().get_center() - Vector2(0,3)
		var selected: bool = id in ui.selected_materials
		var hover := button.is_hovered()
		var tier: int = row.tier
		if hover:
			hover_id = id
		var state := 2 if selected else (1 if hover else 0)
		tile("tiles",tier+3*state,3,Vector2(80,86),pos-Vector2(40,40),Vector2(80,86))
		if button.has_focus() and not hover and not selected and not ui.get_viewport().gui_is_dragging():
			draw_rect(button.get_rect().grow(2),Color(GOLD,0.5),false,1.0)
		var count: int = ui.profile.material_count(id)
		material(id,pos - Vector2(0,6),49 if hover else 44,1.0 if count else 0.55)
		label(str(count),pos+Vector2(27,28),18 if count < 1000 else 15,CREAM if count else SOFT,HORIZONTAL_ALIGNMENT_RIGHT,true)
	if hover_id.is_empty():
		for i in 3:
			var x := 94 + i*114
			for j in i+1:
				draw_rect(Rect2(x+j*7,600,4,8),GRADES[i])
			label(["普通","精良","史诗"][i],Vector2(x+15+i*7,603),16,GRADES[i],HORIZONTAL_ALIGNMENT_LEFT)
	else:
		var grade := MAT.quality_of(hover_id)
		label(MAT.QUALITY_NAMES[grade],Vector2(424,604),16,MAT.QUALITY_COLORS[grade],HORIZONTAL_ALIGNMENT_RIGHT)
	var known: bool = ui.selected_skill != "" and ui.profile.has_crafted_skill(ui.selected_skill)
	if known:
		flask(ui.selected_skill,Vector2(1053,255),85,0.035*sin(time*2.7))
	else:
		sprite("unknown",Vector2(1054,252),Vector2(72,72))
	for i in 2:
		var tray: Button = ui.slot_buttons[i]
		var y := 375+54*i
		var id: String = ui.selected_materials[i]
		if tray.is_hovered() or ui.selected_tray == i:
			draw_rect(tray.get_rect(),Color("#ffe6b51a"))
		if ui.selected_tray == i:
			draw_rect(tray.get_rect(),GOLD,false,1.2)
		if id.is_empty():
			label("＋   选择素材",Vector2(1018,y),17,SOFT,HORIZONTAL_ALIGNMENT_LEFT)
			continue
		material(id,Vector2(1036,y),36)
		label(MAT.name_of(id),Vector2(1071,y),18,CREAM,HORIZONTAL_ALIGNMENT_LEFT)
		var have: int = ui.profile.material_count(id)
		var cost: int = ui._units(id) * ui.batch_count
		var value := "%s  /  %d" % [str(cost) if cost else "—",have]
		label(value,Vector2(1346,y),20 if value.length() <= 14 else 16,Color("#ffab82") if cost>have else CREAM,HORIZONTAL_ALIGNMENT_RIGHT,true)
	draw_button(ui.get_node("%Brew"))
