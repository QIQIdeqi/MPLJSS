extends Control
## Painting primitives in the 1280 x 720 design space of the combat HUD.
const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const FLASK := preload("res://ui/combat/resonance_flask.gd")
const VIAL := preload("res://ui/combat/apothecary_vial.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const STONES := preload("res://art/ui/combat/rune_draft/stones.png")
const LIT := preload("res://art/ui/combat/rune_draft/lit.png")
const GOLD := Color("#edbf78")
const BONE := Color("fff7e6")
const AQUA := Color("92f5e6")
const FRAME := preload("res://scripts/hd2d/regions/entry_folio.gd")
const DULL := Color("d6cac3")
const HONEY := Color("#ffdb99")
const DARK := Color("17131c")
const GHOST := Color("a79a96")
const ROMAN := ["","Ⅰ","Ⅱ","Ⅲ"]
# PixelFX transparent sheets, at 30 fps. Texture, dimensions, pivot, frames, columns.
const FX := {
	"rise":[preload("res://art/ui/combat/rune_draft/level-up.png"),Vector2(176,138),Vector2(88,114),97,9],
	"hit":[preload("res://art/ui/combat/rune_draft/parry.png"),Vector2(200,112),Vector2(100,96),31,5],
	"collect":[preload("res://art/ui/combat/rune_draft/collect-burst.png"),Vector2(112,108),Vector2(56,94),42,7],
	"bless":[preload("res://art/ui/combat/rune_draft/blessing.png"),Vector2(80,128),Vector2(40,108),90,12],
}

var panel
var _font: Font
var _titles: FontVariation
const RUNE_TEXT := preload("res://ui/combat/rune_text.gd")

func _ready() -> void:
	_font = get_theme_default_font()
	_titles = FontVariation.new()
	_titles.base_font = _font
	_titles.variation_embolden = 0.38

func value_text(key: String, level: int, host := "") -> String:
	return RUNE_TEXT.effect(key,level,host)

func effect_line(key: String, level: int, host: String, note: String, center: Vector2) -> void:
	var parts := RUNE_TEXT.breakdown(key,level,host)
	var simple: bool = parts[1].begins_with("−") or parts[1].begins_with("+")
	var sizes := [18 if simple else 16,21 if simple else 17,14]
	var colors := [BONE,AQUA,HONEY]
	if not note.is_empty():
		parts.append(note.trim_prefix(" · "))
	var widths := PackedFloat32Array()
	var total := 0.0
	for i in parts.size():
		var face: Font = _titles if i==1 else _font
		var width := face.get_string_size(parts[i],HORIZONTAL_ALIGNMENT_LEFT,-1,sizes[i]).x+12
		widths.append(width)
		total += width
	var scale_factor := minf(1.0,563.0/total)
	var x := center.x-total*scale_factor*.5
	for i in parts.size():
		var span := widths[i]*scale_factor
		words(parts[i],Vector2(x+span*.5,center.y),sizes[i],colors[i],i==1,span-4)
		x += span

func words(value: String, p: Vector2, font_size: int, color := BONE, bold := false, width := 260.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var face: Font = _titles if bold else _font
	var font_px := font_size
	while font_px > 12 and face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_px).x > width:
		font_px -= 1
	var base := p + Vector2(-width/2.0 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0,(face.get_ascent(font_px)-face.get_descent(font_px))*.5)
	draw_string(face,base+Vector2(1,1.6),value,align,width,font_px,Color("#190c08da"))
	draw_string(face,base,value,align,width,font_px,color)

func gradient(rect: Rect2, a: Color, b: Color, lateral := false) -> void:
	var corners := PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])
	var colors := PackedColorArray([a,b,b,a] if lateral else [a,a,b,b])
	draw_polygon(corners,colors)

func rule(p: Vector2, width: float, tint: Color) -> void:
	gradient(Rect2(p-Vector2(width*.5,0),Vector2(width*.5,1)),Color(tint,0),tint,true)
	gradient(Rect2(p,Vector2(width*.5,1)),tint,Color(tint,0),true)

func cut(rect: Rect2, margin: float, fill: Color, stroke: Color) -> void:
	var p := rect.position
	var q := rect.end
	var x := Vector2(margin,0)
	var y := Vector2(0,margin)
	var a := Vector2(q.x,p.y)
	var b := Vector2(p.x,q.y)
	var shape := PackedVector2Array([p+x,a-x,a+y,q-y,q-x,b+x,b-y,p+y,p+x])
	draw_colored_polygon(shape,fill)
	draw_polyline(shape,stroke,1.0,true)

func fx(key: String, center: Vector2, elapsed: float, zoom: float, alpha := 1.0) -> void:
	var info: Array = FX[key]
	var frame := floori(elapsed*30.0)
	if frame < 0 or frame>=int(info[3]) or alpha<=0:
		return
	var tile: Vector2 = info[1]
	var pivot: Vector2 = info[2]
	var cols: int = info[4]
	var src := Rect2(Vector2(frame%cols,floori(float(frame)/cols))*tile,tile)
	draw_texture_rect_region(info[0],Rect2(center-pivot*zoom,tile*zoom),src,Color(Color.WHITE,alpha))

func stone(key: String, p: Vector2, width: float, light: float, opacity := 1.0, tilt := 0.0) -> void:
	var mark := LIGHT.STONE_ART.texture(key)
	if not mark or width < 1:
		return
	# This stone has its entire previous carving inside the central inset.
	var tile := Vector2(160,168)
	var source := Rect2(Vector2(3,3)*tile,tile)
	var zoom := width/160.0
	draw_set_transform(p,tilt,Vector2.ONE*zoom)
	LIGHT.halo(self,Vector2(0,12),96,Color("#190a05",.84*opacity))
	if light>0:
		LIGHT.halo(self,Vector2.ZERO,115,Color("#ffad38",.36*light*opacity))
	draw_texture_rect_region(STONES,Rect2(-tile*.5,tile),source,Color(Color.WHITE,opacity))
	if light>0.0:
		draw_texture_rect_region(LIT,Rect2(-tile*.5,tile),source,Color(Color.WHITE,light*opacity))
	var hub := Vector2(0,-4)
	draw_circle(hub,40,Color("#16232b",minf(1.0,opacity*2.0)))
	LIGHT.halo(self,hub,43,Color("#de7b26",(.08+light*.48)*opacity))
	var face := Rect2(hub-Vector2.ONE*37,Vector2.ONE*74)
	draw_texture_rect(mark,face,false,Color(Color.WHITE,opacity))
	if light>0.0:
		if width > 92.0:
			var phase := fposmod(panel.focus_age,2.24)/.87
			if phase < 1:
				var glow := smoothstep(0,.14,phase)*(1.0-smoothstep(.78,1.0,phase))*light*opacity
				LIGHT.halo(self,Vector2(0,-38+68*phase),29,Color("#ffd278",glow*.55))
			for k in 13:
				var t := fposmod(panel.clock*.36+.618*k,1.0)
				var point := Vector2(81*sin(k*4.28+.2*panel.clock),62-128*t)
				LIGHT.star(self,point,1.5+(k%3),Color(BONE,sin(t*PI)*opacity*light*.8))
	draw_set_transform(Vector2.ZERO)

func badge(uid: String, p: Vector2, active: bool, muted: bool, radius := 13.5, focused := false) -> void:
	var item: Dictionary = panel.runes.instances.get(uid,{})
	var alpha := .34 if muted else 1.0
	if active and not focused:
		LIGHT.halo(self,p,26,Color(AQUA,.38))
	draw_circle(p,radius,DARK,true,-1,true)
	if focused:
		LIGHT.focus_ring(self,p,radius+1.3)
	else:
		var rim := AQUA if active else GHOST if item.is_empty() else GOLD
		draw_arc(p,radius,0,TAU,36,Color(rim,alpha),1.6 if active else 1.0,true)
	if item.is_empty():
		if active:
			draw_line(p-Vector2(5,0),p+Vector2(5,0),AQUA,1.3,true)
			draw_line(p-Vector2(0,5),p+Vector2(0,5),AQUA,1.3,true)
		else:
			LIGHT.diamond(self,p,2.4,Color(GHOST,alpha*.58))
		return
	LIGHT.rune_mark(self,item.rune,p,radius*1.42,Color(1.25,1.18,1.05,alpha) if focused else Color(Color.WHITE,alpha))
	if item.level>1:
		var offset := Vector2.ONE * radius * 0.65
		cut(Rect2(p+offset-Vector2(9,7),Vector2(18,14)),3,DARK,GOLD)
		words(ROMAN[item.level],p+offset,11,BONE,true,17)

func family(host: String) -> int:
	return 4 if host=="magic_bolt" else FLASK.ROWS.find(SKILLS.family(host))

func flask_icon(host:String,pos:Vector2,width:float,alpha:=1.0) -> void:
	var texture := preload("res://art/hd2d/runes/bolt.png") if host=="magic_bolt" else SPELLS.flask(host)
	if texture:
		draw_texture_rect(texture,Rect2(pos-Vector2.ONE*width*.5,Vector2.ONE*width),false,Color(Color.WHITE,alpha))


func bottle(host: String, pos: Vector2, large: bool, bright: bool, muted: bool, active: bool, pulse: float) -> void:
	var i := family(host)
	var tint: Color = FLASK.RIM[i] if i >= 0 and i < 4 else GOLD
	var width := (116.0 if large else 83.0) + 9.0 * sin(pulse * PI)
	if (bright or active) and not muted:
		LIGHT.halo(self,pos,110 if large else 73,Color(tint,.43 if active else .23))
	if active and not large:
		draw_arc(pos,46,-1.31,4.45,54,AQUA,1.65,true)
	flask_icon(host,pos,width,0.28 if muted else 1.0)


func ornament(p: Vector2, r: float, focused := false) -> void:
	var tint := Color(GOLD,.85 if focused else .45)
	draw_arc(p,r,0,TAU,96,tint,.95,true)
	draw_arc(p,r-5,0,TAU,96,Color(tint,.26),.85,true)
	# Discrete scale marks and eight rivets. Keep the actual glyph untouched.
	for i in 48:
		var axis := Vector2.UP.rotated(TAU*i/48.0)
		if i%6==0:
			LIGHT.diamond(self,p+axis*r,4.8 if i%12==0 else 3.2,tint)
			LIGHT.diamond(self,p+axis*r,3.3 if i%12==0 else 2.1,DARK)
		else:
			draw_line(p+axis*(r-5),p+axis*(r-2),tint,1.0,true)
