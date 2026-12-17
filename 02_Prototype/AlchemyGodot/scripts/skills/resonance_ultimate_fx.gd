extends RefCounted
## A negative beat is the last 0.48s of charge. Beat zero is the actual hit,
## even if the combat clock had to hold for an invulnerable target.
const FIELD := preload("res://scripts/skills/resonance_field_animation.gd")
const TINT := {
	"star": Color("#ffb65f"), "tide": Color("#9cffee"),
	"crystal": Color("#c8e5ff"), "aether": Color("#efbcff")
}

static func render(p, delta: float) -> bool:
	var winding := String(p.event_name).ends_with("_windup")
	var family := String(p.event_name).trim_prefix("ultimate_").trim_suffix("_windup")
	var duration := float(p.state.get("duration", 0.48 if winding else 1.32))
	p.time = float(p.state.get("age", p.time + delta)) if winding else p.time + delta
	if p.state.get("finished", false) or duration <= 0.0 or p.time >= duration or not TINT.has(family):
		if p.field_animation:
			p.field_animation.hide()
		return false

	var t := clampf(p.time / duration, 0.0, 1.0)
	var hero: Vector2 = p.source
	if is_instance_valid(p.state.get("source_body")):
		hero = p.state.source_body.position
	var origin: Vector2 = hero if winding or family == "aether" else p.source
	var owner_fx: Node = p.world if p.world != null else p.canvas
	if is_instance_valid(owner_fx) and owner_fx.is_inside_tree():
		if not p.field_animation:
			p.field_animation = FIELD.new()
			p.field_animation.attach(owner_fx, family, p.state.get("strong", false), p.low_flash)
		p.field_animation.sample(p, origin, t - 1.0 if winding else t)

	var reach := clampf(float(p.state.get("reach", 400)), 180.0, 820.0)
	if winding:
		_fuse(p, family, origin, reach, t)
	else:
		var points: Array = p.state.get("points", [])
		match family:
			"star": _ignition(p, origin, reach, t)
			"crystal": _reform(p, origin, hero, t)
			"aether": _reclaim(p, hero, t, points)
		_contacts(p, points, t, TINT[family])
	return true

# Just one small highlight per actual hit. The animation across the playfield
# supplies the explosion instead of a second overlapping copy at every enemy.
static func _contacts(p, points: Array, t: float, tint: Color) -> void:
	if t >= 0.125:
		return
	var alpha := 1.0 - smoothstep(0.025,0.125,t)
	if p.low_flash:
		alpha *= 0.5
	for i in points.size():
		var theta := (i % 3 - 1) * 0.27
		var x: Vector3 = (p._axis()*cos(theta) + p._down()*sin(theta)) * (67.0+267.0*t)
		var y: Vector3 = (p._down()*cos(theta) - p._axis()*sin(theta)) * 48.0*alpha
		var at: Vector3 = p._point(points[i], 14) + x*(0.5-27.0/75.0) + y*(0.5-27.0/56.0)
		p.quad("star_spark", t*0.79, at, x, y, Color(tint,alpha))

static func _fuse(p, family: String, origin: Vector2, reach: float, t: float) -> void:
	var k := smoothstep(0.0,1.0,t)
	match family:
		"star":
			var size := 22.0+54.0*k
			for i in 5:
				var phi := TAU*i/5.0+1.72*k
				var offset: Vector3 = p._axis()*cos(phi) + p._down()*sin(phi)
				var tangent: Vector3 = p._down()*cos(phi) - p._axis()*sin(phi)
				var x := (tangent*(1.0-k)-offset).normalized()
				var span := size*(1.0-0.66*k)
				var center: Vector3 = p._point(origin,17) + offset*reach*(0.41-0.405*k)
				p.quad("star_coal",0.08+0.67*t,center,x*span*1.62,
						(p._down()*x.dot(p._axis())-p._axis()*x.dot(p._down()))*span*0.74,
						Color(TINT.star,k))
		"tide":
			# A single wisp of spray is pulled left into the approaching breaker.
			var axis: Vector3 = p._axis()
			var pos: Vector3 = p._point(origin,12) - axis*(1.0-k)*reach*0.9
			p.quad("wind_foam", 0.03+0.79*t, pos, axis*reach*0.59,
					p._down()*reach*0.14, Color(TINT.tide,0.63*sin(t*PI)))
		"crystal":
			var size := 23.0+56.0*k
			p.billboard("crystal_prism",0.03+0.31*t,origin,73+64*k,size*0.77,size,Color(TINT.crystal,k),-0.45*(1.0-k))
		"aether":
			var size := 42.0+88.0*k
			p.billboard("ultimate_void",0.26*t,origin,2,size,size*0.56,Color(1,0.86,1,k*0.64))

static func _ignition(p, origin: Vector2, reach: float, t: float) -> void:
	# Keep the PixelFX ignition on the ground as the pressure front travels
	# past it. Cut the dark mushroom cloud before it hides the player.
	if t >= 0.32:
		return
	var width := reach*(0.18+0.84*(1.0-pow(1.0-t,14.0)))
	var x: Vector3 = p._axis()*width
	var y: Vector3 = p._down()*width*0.80
	var pos: Vector3 = p._point(origin, 7) + x*(0.5-156.0/305.0) + y*(0.5-216.0/243.0)
	p.quad("ultimate_ignition",0.06+t*1.21,pos,x,y,Color(1,0.93,0.78,0.64*(1.0-smoothstep(0.06,0.32,t))))

static func _reform(p, origin: Vector2, hero: Vector2, t: float) -> void:
	var scatter := smoothstep(0.0,0.32,t)
	if t < 0.32:
		var size := 98.0+89.0*scatter
		p.billboard("frost_petals",0.07+0.89*scatter,origin,127-68*scatter,size,size*0.93,Color(TINT.crystal,1.0-scatter))
	if t > 0.30:
		var back := smoothstep(0.30,0.90,t)
		var size := 50.0-31.0*back
		p.billboard("crystal_prism",0.27+0.65*back, hero, 22.0+76.0*(1.0-back),
				size*0.79,size,Color(TINT.crystal,sin(PI*(t-0.30)/0.70)),1.6*(1.0-back))

static func _reclaim(p, hero: Vector2, t: float, points: Array) -> void:
	var heart: Vector3 = p._point(hero,18.0)
	var absorb := smoothstep(0.17,0.70,t)
	var size := 130.0*(1.0-absorb)
	if size > 1.0:
		p.billboard("ultimate_void",0.26+0.73*t,hero,2,size,size*0.56,Color(1,0.86,1,0.64*(1.0-absorb)))
	for i in points.size():
		var flight := t*(1.05+0.055*(i%4))
		if flight >= 1.0:
			continue
		var delta: Vector3 = p._point(points[i],15.0)-heart
		var flat := Vector2(delta.dot(p._axis()),delta.dot(p._down())) if p.world != null else Vector2(delta.x,delta.z-delta.y)
		if flat.length_squared() < 25.0:
			continue
		var side := -flat.orthogonal().normalized()
		var y: Vector3 = (p._axis()*side.x+p._down()*side.y)*clampf(flat.length()/130.0,0.68,1.52)
		var x := (delta+4.0*y)/103.0
		p.quad("ultimate_soul",flight,heart+x*58.5-y*9.5,x*167.0,y*71.0,
				Color(1,0.90,1,sin(PI*flight)*0.8))
	if t > 0.52:
		var light := sin((t-0.52)*PI/0.48)
		p.billboard("dew_halo",(t-0.52)/0.48,hero,18,98*light,82*light,Color(TINT.aether,light))
