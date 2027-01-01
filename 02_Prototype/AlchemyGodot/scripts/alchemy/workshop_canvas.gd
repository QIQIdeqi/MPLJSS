extends Control
## Logical 1440 × 810 canvas. All moving parts stay separate from the village backdrop.
const MAT := preload("res://data/materials/material_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const SKILLS := FORGE.SKILLS
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const ITEMS := preload("res://scripts/hd2d/alchemy_art.gd")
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
	else:
		var item := ITEMS.ingredient(id)
		if item:
			draw_texture_rect(item,Rect2(pos - Vector2.ONE * diameter * 0.5,Vector2.ONE * diameter),false,Color(Color.WHITE,opacity))

func potion_vial(kind: String, pos: Vector2, diameter: float, opacity := 1.0) -> void:
	var vial := ITEMS.modifier_vial(kind)
	if vial == null:
		return
	var target := Rect2(pos - Vector2.ONE * diameter * 0.5,Vector2.ONE * diameter)
	draw_texture_rect(vial,target,false,Color(Color.WHITE,opacity))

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
		origin = ui.material_rows[id].button.get_rect().get_center()
	var target := Vector2(541 + slot * 358,466)
	var distance := origin.distance_to(target)
	_flights.append({
		"slot":slot, "id":id, "stamp":ui.clock, "from":origin, "target":target,
		"duration":clampf(0.14 + distance * 0.00065, 0.16, 0.46),
		"height":clampf(distance * 0.16, 18.0, 86.0) + maxf(0.0, origin.y - target.y) * 0.36,
	})

func arriving(slot: int) -> bool:
	for flight in _flights:
		if flight.slot == slot and ui.clock-flight.stamp < flight.duration:
			return true
	return false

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
			material(f.id,pos,lerpf(43,64,phase))
		var splash: float = (age - f.duration + 0.03) / SPLASH_TIME
		fx("key-glint",target + Vector2.DOWN * 22,splash,1.25,0.4 if reduced else 0.7)

const WHEEL := preload("res://art/ui/workshop/workshop_wheel.png")

func draw_button(button: Button, opacity := 1.0) -> void:
	var state := 0 if button.disabled else (2 if button.is_hovered() else 1)
	var src := Rect2(state * 350,1168,350,92)
	var dst := Rect2(button.position - Vector2(25,13),Vector2(314,83))
	draw_texture_rect_region(WHEEL,dst,src,Color(Color.WHITE,opacity))
