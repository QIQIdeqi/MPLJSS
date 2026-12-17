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
const MINI := preload("res://art/ui/combat/rune_draft/mini.png")
const GOLD := Color("#edbf78")
const BONE := Color("#fff0d2")
const DULL := Color("#dfc7a5")
const HONEY := Color("#ffdb99")
const DARK := Color("#25150e")
const GHOST := Color("#b1987f")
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
var _tier_numbers := RegEx.new()

func _ready() -> void:
	_font = get_theme_default_font()
	_titles = FontVariation.new()
	_titles.base_font = _font
	_titles.variation_embolden = 0.52
	_tier_numbers.compile(r"([0-9.]+)／([0-9.]+)／([0-9.]+)")

func value_text(key: String, level: int) -> String:
	if key == "gild":
		return "本招击杀额外掉落 "+["1 金币与 1 经验","1 金币与 2 经验","2 金币与 2 经验"][level-1]
	var result: String = RUNES.DESCRIPTIONS[key]
	var group := _tier_numbers.search(result)
	if group:
		result = result.replace(group.get_string(),group.get_string(level))
	return result.trim_suffix("。")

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

func _stone_light(key: String, progress: float, side: int) -> Vector2:
	if key == "kill_chain":
		return Vector2.from_angle(PI+.22+progress*(PI-.67))*26.0*side
	if key == "pierce":
		return Vector2(-30,30).lerp(Vector2(30,-30),progress)
	if key == "split":
		if progress < .25:
			return Vector2(0,lerpf(39,16.6,progress/.25))
		if progress < .67:
			var angle := PI * (progress-.25)/.42
			return Vector2(side*15.6*sin(angle),1+15.6*cos(angle))
		var v := (progress-.67)/.33
		return Vector2(side*(38*v-13*v*v),-14.6-17*v*v)
	if key == "quick":
		if progress < .25:
			return Vector2(0,lerpf(38,12,progress/.25))
		if progress < .46:
			return Vector2(side*28*(progress-.25)/.21,12)
		var v := (progress-.46)/.54
		return Vector2(side*28*(1-v),lerpf(12,-34,v))
	return Vector2(0,0)

func stone(key: String, p: Vector2, width: float, light: float, opacity := 1.0, tilt := 0.0) -> void:
	var id := LIGHT.STONE_KEYS.find("gild" if key=="kill_chain" else key)
	if id < 0 or id >= 30 or width < 1:
		return
	var tile := Vector2(160,168)
	var source := Rect2(Vector2(id%6,floori(id/6.0))*tile,tile)
	var zoom := width/160.0
	draw_set_transform(p,tilt,Vector2.ONE*zoom)
	LIGHT.halo(self,Vector2(0,12),96,Color("#190a05",.84*opacity))
	if light>0:
		LIGHT.halo(self,Vector2.ZERO,115,Color("#ffad38",.36*light*opacity))
	draw_texture_rect_region(STONES,Rect2(-tile*.5,tile),source,Color(Color.WHITE,opacity))
	if light>0.0:
		draw_texture_rect_region(LIT,Rect2(-tile*.5,tile),source,Color(Color.WHITE,light*opacity))
	if key=="kill_chain":
		var hub := Vector2(0,-4)
		draw_circle(hub,32,Color("#17232a",minf(1.0,opacity*2.0)))
		LIGHT.halo(self,hub,34,Color("#ec7b17",light*.65*opacity))
		LIGHT.chain_cut(self,hub+Vector2(0,2),75,Color("#160f0a",opacity),3)
		LIGHT.chain_cut(self,hub,75,Color("#a86b29",opacity),1)
		LIGHT.chain_cut(self,hub,75,Color(HONEY.lerp(Color.WHITE,light),opacity),-2)
		LIGHT.chain_cut(self,hub-Vector2(0,1),75,Color("#fffaed",opacity*.88),-5)
	if light>0.0:
		if width > 92.0:
			var phase := fposmod(panel.focus_age,2.24)/.87
			var glow := smoothstep(0,.14,phase)*(1.0-smoothstep(.78,1.0,phase))*light*opacity
			if phase < 1 and key in ["split","pierce","quick","kill_chain"]:
				for side in [-1,1]:
					if side<0 and key!="kill_chain" and (phase<.25 or key=="pierce"):
						continue
					var spot := _stone_light(key,phase,side)-Vector2(0,4)
					LIGHT.halo(self,spot,19,Color("#ffb947",glow))
					LIGHT.star(self,spot,7,Color("#fffbdc",glow))
			elif phase<1:
				# Re-light only the raised cuts on the face of each individual seal.
				var scan := roundf(phase*104)-10
				var origin := Vector2(id%6,floori(id/6.0))*90
				for k in range(-2,3):
					var offset := scan+4*k
					if offset<0 or offset>86:
						continue
					var region := Rect2(origin+Vector2(0,offset),Vector2(90,4))
					var rect := Rect2(Vector2(-45,offset-49)/1.04,region.size/1.04)
					draw_texture_rect_region(MINI,rect,region,Color("#fffce9",glow*(1-.37*absf(k))))
			for k in 13:
				var t := fposmod(panel.clock*.36+.618*k,1.0)
				var point := Vector2(81*sin(k*4.28+.2*panel.clock),62-128*t)
				LIGHT.star(self,point,1.5+(k%3),Color(BONE,sin(t*PI)*opacity*light*.8))
	draw_set_transform(Vector2.ZERO)

func badge(uid: String, p: Vector2, active: bool, muted: bool, radius := 13.5) -> void:
	var item: Dictionary = panel.runes.instances.get(uid,{})
	var alpha := .34 if muted else 1.0
	if active:
		LIGHT.halo(self,p,25,Color(GOLD,.72))
	draw_circle(p,radius,DARK,true,-1,true)
	var rim := BONE if active else GHOST if item.is_empty() else GOLD
	draw_arc(p,radius,0,TAU,36,Color(rim,alpha),1.6 if active else 1.0,true)
	if item.is_empty():
		LIGHT.diamond(self,p,3,Color(GOLD if active else GHOST,alpha*.72))
		return
	LIGHT.rune_mark(self,item.rune,p,radius*1.42,Color(Color.WHITE,alpha))
	if item.level>1:
		cut(Rect2(p+Vector2(1,4),Vector2(14,13)),3,Color("#2a2018"),GOLD)
		words(ROMAN[item.level],p+Vector2(8,10),10,BONE,true,14)

func family(host: String) -> int:
	return 4 if host=="magic_bolt" else FLASK.ROWS.find(SKILLS.family(host))

func skill_icon(host: String, center: Vector2, width: float, alpha := 1.0) -> void:
	if host=="magic_bolt":
		draw_arc(center,width*.31,0,TAU,24,Color(BONE,alpha),1.3,true)
		LIGHT.star(self,center,width*.5,Color(BONE,alpha))
		return
	var glyph := SPELLS.glyph(host)
	if glyph:
		draw_texture_rect(glyph,Rect2(center-Vector2.ONE*width*.5,Vector2.ONE*width),false,Color(Color.WHITE,alpha))

func disk(host: String, center: Vector2) -> void:
	draw_circle(center,12,DARK,true,-1,true)
	draw_circle(center,10,VIAL.FLUID[family(host)],true,-1,true)
	draw_arc(center,10.5,0,TAU,28,GOLD,1.1,true)
	skill_icon(host,center,16)

func bottle(host: String, pos: Vector2, large: bool, bright: bool, muted: bool, active: bool, pulse: float) -> void:
	var i := family(host)
	var tint: Color = FLASK.RIM[i] if i<4 else GOLD
	var wobble := sin(pulse*TAU)*(1.0-pulse)
	var zoom := (.98 if large else .64)+(.04 if active else 0.0)+.085*sin(pulse*PI)
	var center := pos-Vector2(0,3*float(active)+6*sin(pulse*PI))
	if (bright or active) and not muted:
		LIGHT.halo(self,center,110 if large else 75,Color(tint,.43 if active else .26))
	draw_set_transform(center,wobble*.15,Vector2.ONE*zoom)
	VIAL.paint(self,i,.77,panel.clock,wobble)
	skill_icon(host,Vector2(0,23),43)
	if muted:
		# A translucent wash dims the art without greying out adjacent targets.
		draw_colored_polygon(PackedVector2Array([Vector2(-16,-64),Vector2(16,-64),Vector2(15,-28),Vector2(63,45),Vector2(54,66),Vector2(-54,66),Vector2(-63,45),Vector2(-15,-28)]),Color("#23130eb4"))
	draw_set_transform(Vector2.ZERO)
