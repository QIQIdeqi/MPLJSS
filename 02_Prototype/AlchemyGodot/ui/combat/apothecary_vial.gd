extends RefCounted
## Shared glass, liquid and bubbles for the combat rack and socket picker.
const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const FLASK := preload("res://ui/combat/resonance_flask.gd")
const SPELLS := preload("res://scripts/hd2d/spell_icons.gd")
const VIAL := preload("res://art/ui/combat/apothecary/focus_vial.png")
const FLUID := [Color("#ae3516"), Color("#028e80"), Color("#4478cb"), Color("#8b51cf"), Color("#b17928")]

static func paint(view: Control, family: int, fill: float, clock: float, wobble: float) -> void:
	var tint: Color = FLASK.RIM[family] if family < 4 else Color("#f0c977")
	var glass: Color = FLASK.GLASS[family] if family < 4 else Color("#fff2b0")
	var bottom := PackedVector2Array([Vector2(51,46),Vector2(49,52),Vector2(40,56),Vector2(-40,56),Vector2(-49,52),Vector2(-51,46)])
	var hollow := PackedVector2Array([Vector2(-11,-24),Vector2(-11,-43),Vector2(11,-43),Vector2(11,-24)])
	hollow.append_array(bottom)
	view.draw_colored_polygon(hollow,Color("#15222ceb"))
	if fill > 0.015:
		var level := 54.0 - 77.0 * fill
		var wave := PackedVector2Array()
		var ripple := 4.0 * fill * (1.0 - fill)
		var width := minf(50.0,11.0+(level+24.0)*.56)
		for k in 33:
			var x := width*(k/16.0-1.0)
			var offset := sin(x*.113+clock*2.75)*(1.0+absf(wobble)*3)+x*(.012*sin(clock*2.26)+wobble*.18)
			wave.append(Vector2(x,level+ripple*offset))
		var liquid := wave.duplicate()
		for pt in bottom:
			if pt.y > level+1.0:
				liquid.append(pt)
		var shades := PackedColorArray()
		for pt in liquid:
			var depth := smoothstep(level,56.0,pt.y)
			shades.append(FLUID[family].lerp(tint, .34*(1.0-depth)).darkened(.24*depth))
		view.draw_polygon(liquid,shades)
		view.draw_polyline(wave,glass,2.4,true)
		view.draw_polyline(wave,Color("#f8eaca"),.9,true)
		for j in 13:
			var t := fposmod(clock*(.24+.05*(j%4))+.377*j,1.0)
			var y := lerpf(50.0,level+2,t)
			var p := Vector2(sin(4.66*j+t*2)*(8.0+(y+24)*.45),y)
			view.draw_circle(p,1.05+.66*(j%3),Color(glass,.86*sin(t*PI)),false,.9,true)
		LIGHT.halo(view,Vector2(0,32),33,Color(tint,.36*fill))
	view.draw_texture_rect(SPELLS.reflection(),Rect2(-62.4,-64,128,128),false)
	view.draw_texture_rect(VIAL,Rect2(-57.6,-64,115.2,128),false)


# Layered separately on the live rack. Menus draw the same full, ready vial.
static func mini_rim(view: CanvasItem, p: Vector2, family: int, ready: bool, halo: bool) -> void:
	var tint: Color = FLASK.RIM[family]
	LIGHT.halo(view,p,36,Color("#241209d0"))
	if halo or ready:
		LIGHT.halo(view,p,35,Color(tint,0.56 if ready else 0.28))
	view.draw_circle(p,23,Color("#28160f"),true,-1,true)
	view.draw_circle(p,21.3,Color("#311e14"),true,-1,true)
	view.draw_arc(p,21.2,0,TAU,56,Color("#ba8b56"),1.8,true)
	view.draw_arc(p,21.2,-2.66,-0.56,24,Color("#ffdead"),1.45,true)
	view.draw_arc(p,18.9,0,TAU,52,Color("#795d3d"),1.0,true)

static func mini_liquid(view: CanvasItem, p: Vector2, family: int, fill: float) -> void:
	var tint: Color = FLASK.RIM[family]
	# Only the liquid level represents cooldown. The brass rim stays fixed.
	const R := 18.3
	if fill >= 0.998:
		view.draw_circle(p,R,FLUID[family],true,-1,true)
		LIGHT.halo(view,p+Vector2(0,4),R,Color(tint,0.67))
	elif fill>0.01:
		var a := asin(1.0-2.0*fill)
		var surface := PackedVector2Array()
		surface.resize(41)
		for k in 41:
			surface[k] = p+Vector2.from_angle(lerpf(a,PI-a,k/40.0))*R
		view.draw_colored_polygon(surface,FLUID[family])
		view.draw_line(surface[0],surface[-1],FLASK.GLASS[family],2.0,true)
		view.draw_line(surface[0],surface[-1],Color("#fff9ce"),0.8,true)

static func mini_glass(view: CanvasItem, p: Vector2, mark: Texture2D, ready: bool, hot: bool, phase: float) -> void:
	view.draw_arc(p,16.4,.35,1.9,17,Color("#28132251"),2.3,true)
	var half := Vector2.ONE * 15.0
	view.draw_texture_rect(mark,Rect2(p-half,half*2),false)
	view.draw_arc(p,16,-2.74,-2.12,10,Color("#fffde8bd"),1.4,true)
	if hot:
		LIGHT.focus_ring(view,p,23.4)
	if ready:
		LIGHT.halo(view,p+Vector2(14,-15),10,Color("#ffeb8eae"))
		LIGHT.star(view,p+Vector2(14,-15),4.7+0.8*sin(phase),Color("#fffbd4"))
