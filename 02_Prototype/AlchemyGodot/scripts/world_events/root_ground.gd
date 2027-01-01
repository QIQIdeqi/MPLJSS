extends RefCounted
## A root grows in the same direction as the player's first hand-picked sample.
## All geometry uses ground coordinates, never the HUD projection.
const TRAITS := preload("res://scripts/family_hit_traits.gd")
const ICE_RADIUS := 108.0
const FIRE_HALF := 31.0
const ICE := Color("80f3ef")
const FIRE := Color("ff9b42")

static func direction(axis: Vector2) -> String:
	if axis.is_zero_approx(): return ""
	return ["东","东南","南","西南","西","西北","北","东北"][posmod(roundi(axis.angle() / (PI / 4.0)),8)]

static func touches(cold: bool, center: Vector2, tip: Vector2, foot: Vector2) -> bool:
	if cold: return tip.distance_squared_to(foot) <= ICE_RADIUS * ICE_RADIUS
	if center.is_equal_approx(tip): return false
	return Geometry2D.get_closest_point_to_segment(foot,center,tip).distance_squared_to(foot) <= FIRE_HALF * FIRE_HALF

# Control and damage stay separate. An ember is consumed by the next real hit.
static func touch(foe: Dictionary, cold: bool, paired: bool) -> bool:
	if foe.get("boss",false) or foe.get("elite",false) or foe.has("root_touched") or foe.has("spawn_grace_left") or foe.hp <= 0.0:
		return false
	if cold:
		if foe.get("freeze_left",0.0)>0.0: return false
		TRAITS.apply_duration(foe,"freeze",3.0 if paired else 2.0,true)
		foe.windup = {}
	else:
		foe.root_ember = 18.0 if paired else 12.0
	foe.root_touched = true
	return true

static func granary_tip(bounds: Rect2, axis: Vector2, cold: bool) -> Vector2:
	var offset := axis.normalized() * (158.0 if cold else 315.0)
	var inset := bounds.grow(-ICE_RADIUS if cold else -FIRE_HALF)
	return (bounds.get_center()+offset).clamp(inset.position,inset.end)

static func draw_granary(canvas: CanvasItem, hub: Vector2, tip: Vector2, cold: bool, clock: float) -> void:
	var pulse := 0.5 + 0.5*sin(2.2*clock)
	if cold:
		canvas.draw_circle(tip,ICE_RADIUS,Color(ICE,0.13))
		canvas.draw_circle(tip,ICE_RADIUS,Color("184849bd"),false,5.5,true)
		canvas.draw_circle(tip,ICE_RADIUS,Color(ICE,0.85),false,2.7,true)
		for i in 6:
			var d := Vector2.from_angle(TAU*i/6.0)
			var a := tip + d * (80.0 + pulse*4)
			canvas.draw_line(tip+d*18,a,Color(ICE,0.68),3)
			for side in [-1,1]:
				canvas.draw_line(a-d*32,a-d*14+d.orthogonal()*side*14,Color(ICE,0.82),3)
			canvas.draw_circle(a,3.5,Color("defff4"))
	else:
		var dir := hub.direction_to(tip)
		var side := dir.orthogonal()
		canvas.draw_line(hub,tip,Color("f485193e"),2.0*FIRE_HALF)
		for s in [-1,1]:
			var offset: Vector2 = side * FIRE_HALF * s
			canvas.draw_line(hub+offset,tip+offset,Color("773515ca"),4.0)
			canvas.draw_line(hub+offset,tip+offset,Color("ffdb74e5"),1.9)
		for end in [hub,tip]:
			canvas.draw_circle(end,FIRE_HALF,Color("ff921e3a"))
			canvas.draw_circle(end,14,Color("712807c7"),false,5)
			canvas.draw_circle(end,14,Color("ffe27d"),false,2.7)
		for i in 18:
			var u := fposmod(float(i)/18.0+clock*0.19,1.0)
			var at := hub.lerp(tip,u)+side*sin(i*7.0+clock*2.0)*12
			canvas.draw_line(at-dir*11,at,Color("9c421dc4"),8)
			canvas.draw_line(at-dir*8,at,Color("ffdf76"),3)
			canvas.draw_circle(at+side*7,1.8,Color("ffbe4a"))
