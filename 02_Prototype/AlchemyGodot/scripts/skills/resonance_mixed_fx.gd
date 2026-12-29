extends RefCounted
## All strokes deform a frame of an existing PixelFX atlas onto a combat path.
## Never use timers or secondary casts here. The caller owns contacts and the
## two orbiting doses use the domain's combat time, including suspension.

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const OPTIC_HEIGHT := 17.0
const THREAD := {
	"star":"star_trace", "tide":"water_jet", "crystal":"crystal_ray", "aether":"aether_filament"
}
const BEAD := {
	"star":"star_wick", "tide":"mercury_bead", "crystal":"crystal_prism", "aether":"mana_wisp"
}
const INK := {
	"star":Color("#ffbd83"), "tide":Color("#a0ffee"),
	"crystal":Color("#c9e9ff"), "aether":Color("#f2c1ff")
}
const RIND := {
	"star":Color("#df481b"), "tide":Color("#159d98"),
	"crystal":Color("#427dd0"), "aether":Color("#884bc2")
}


static func render(p, delta: float) -> bool:
	p.time = float(p.state.get("age", p.time + delta))
	if p.state.get("finished", false) or p.time >= p.lifetime:
		return false
	var t := clampf(float(p.time)/maxf(p.lifetime,0.001),0.0,1.0)
	var event := String(p.event_name).trim_prefix("reaction_")
	var main := String(p.state.get("family", ""))
	if not BEAD.has(main):
		return false
	var accent := String(p.state.get("accent", ""))
	if not BEAD.has(accent):
		accent = main
	var caster: Vector2 = p.source
	if is_instance_valid(p.state.get("source_body")):
		caster = p.state.source_body.position
	var points: Array = p.state.get("points", [])
	var strong := bool(p.state.get("strong", false))
	var alpha := 0.63 if p.low_flash else 1.0
	var weight := 1.23 if strong else 1.0
	match event:
		"relay_set", "relay_hit":
			_relay(p, main, accent, points, caster, event == "relay_set", t, alpha, weight)
		"domain_open":
			_orbit(p, main, caster, alpha, weight)
		"domain_hit":
			_pulse(p, main, points, caster, t, alpha, weight)
		"joint_set", "joint_hit":
			_joint(p, main, accent, points, caster, event == "joint_set", t, alpha, weight)
		"blend":
			_blend(p, main, accent, caster, points, t, alpha, weight)
			var extra := String(p.state.get("extra", ""))
			if strong and BEAD.has(extra) and extra != main and extra != accent and t >= 0.27:
				_blend(p, main, extra, caster, points, (t-0.27)/0.73, 0.60*alpha, 0.78)
		"arrival":
			_arrival(p, main, accent, caster, t, alpha)
		"boost":
			_boost(p, main, accent, caster, t, alpha, weight)
		_:
			return false
	p.reaction_family = main
	return true


static func _bead(p, family: String, at: Vector2, lift: float, size: float, t: float, alpha: float, roll := 0.0) -> void:
	p.reaction_family = family
	var tint: Color = INK[family]
	if family == "tide":
		size *= 0.74
	p.billboard(BEAD[family], 0.12+0.68*t, at, lift, size, size*1.08, Color(tint.lightened(0.34),alpha), roll)


# Use a single strip per gesture. PixelFX's animated filament runs along it
# without seams or screen-space skew when the camera pitches.
static func _stroke(p, family: String, path: PackedVector2Array, width: float, t: float, alpha: float,
		lift := 9.0, sheet := "") -> void:
	if width < 0.4 or alpha <= 0.006 or path.size() < 2:
		return
	p.reaction_family = family
	var tex: Texture2D = p._sheet(THREAD[family] if sheet.is_empty() else sheet)
	var region: Rect2 = p._region(tex, 0.07+0.74*t)
	var uv := PackedVector2Array()
	var heights := PackedFloat32Array()
	var vertices := PackedVector2Array()
	var filament := PackedVector2Array()
	var faces := PackedInt32Array()
	var last := path.size()-1
	for i in path.size():
		var u := float(i)/last
		var along := path[maxi(i-1,0)].direction_to(path[mini(i+1,last)])
		var taper := 0.008+0.49*pow(maxf(0.0,sin(PI*u)),0.79)
		var normal := along.orthogonal() * width * taper
		vertices.append(path[i]-normal)
		vertices.append(path[i]+normal)
		var split := 0.32*sin(PI*(u*3.4-2.0*t))
		filament.append(path[i]+normal*(split-0.27))
		filament.append(path[i]+normal*(split+0.27))
		var height := lift+width*0.12*sin(PI*u)
		heights.append(height)
		heights.append(height)
		var corner := region.position + Vector2(0.5+(region.size.x-1.0)*u,0.5)
		uv.append(corner)
		uv.append(corner+Vector2.DOWN*(region.size.y-1.0))
		if i > 0:
			var j := 2*i
			faces.append_array(PackedInt32Array([j-2,j-1,j,j,j-1,j+1]))
	var tint: Color = INK[family]
	if not sheet.is_empty():
		p._draw_clipped(tex,vertices,uv,faces,heights,Color(tint,alpha))
		return
	p._draw_clipped(tex,vertices,uv,faces,heights,Color(RIND[family],alpha*0.87))
	if width > 3.0:
		p._draw_clipped(tex,filament,uv,faces,heights,Color(tint.lightened(0.61),alpha))


static func _arc(at: Vector2, r: float, start: float, sweep: float) -> PackedVector2Array:
	var path := PackedVector2Array()
	var steps := maxi(6,ceili(absf(sweep)*6.0))
	for i in range(steps+1):
		path.append(at+Vector2.from_angle(start+sweep*i/steps)*r)
	return path


static func _path(a: Vector2, b: Vector2, bend := 0.0) -> PackedVector2Array:
	var path := PackedVector2Array()
	var side := (b-a).orthogonal()*bend
	for i in 9:
		var k := i/8.0
		path.append(a.lerp(b,k)+side*sin(k*PI))
	return path


static func _flow(p, family: String, start: Vector2, end: Vector2, bend: float, t: float, alpha: float, width: float) -> void:
	if t >= 1.0 or t < 0.0 or start.distance_squared_to(end) < 4.0:
		return
	var tip := smoothstep(0.0,0.81,t)
	var tail := smoothstep(0.17,1.0,t)
	var side := (end-start).orthogonal()*bend
	var path := PackedVector2Array()
	for i in 9:
		var u := lerpf(tail,tip,i/8.0)
		path.append(start.lerp(end,u)+side*sin(u*PI))
	var a := alpha*(1.0-smoothstep(0.77,1.0,t))
	if tip-tail > 0.02:
		_stroke(p,family,path,minf(width,0.68*path[-1].distance_to(path[0])),t,a,13.0)
	_bead(p,family,path[-1],14.0,width*1.73,t,a,0.37*signf(side.x))


# Atlas pivots are not the centre of the cropped explosion / crest. Keep
# the base planted while the flame or wave rises above the contact.
static func _impact(p, family: String, at: Vector2, size: float, t: float, alpha: float) -> void:
	if t < 0.0 or t >= 1.0:
		return
	p.reaction_family = family
	var fade := alpha*(1.0-smoothstep(0.36,1.0,t))
	var scale := size*(0.74+0.26*(1.0-pow(1.0-t,7.0)))
	var tint: Color = INK[family]
	var color := Color(tint.lightened(0.64),fade)
	match family:
		"star":
			var right: Vector3 = p._axis()*scale
			var down: Vector3 = p._down()*scale*0.79
			var pivot: Vector3 = p._point(at,2.0)+right*(0.5-156.0/305.0)+down*(0.5-216.0/243.0)
			p.quad("ultimate_ignition",0.087+0.34*t,pivot,right,down,color)
		"tide":
			p.ground("ultimate_pool",t,at,1.0,Vector2.RIGHT*scale,Vector2.DOWN*scale,Color(tint,fade*0.65))
			p.billboard("water_crown",0.08+t*0.88,at,scale*0.145,scale,scale*0.51,color)
		"crystal":
			p.billboard("ultimate_spires",0.10+0.81*t,at,scale*0.124,scale,scale*0.38,color)
		"aether":
			p.ground("mana_release",0.08+0.84*t,at,1.0,Vector2.RIGHT*scale,Vector2.DOWN*scale,Color(tint,fade*0.66))
			_bead(p, family, at, 12.0+11.0*t, minf(66.0,scale*0.57), t, fade*0.72)


# Fire-ring's original perspective puts the contact ellipse at row 76 of
# a 111px frame. Unproject that zone onto the ground and lift its back crest.
# A vertical billboard cuts the near edge off below the HD terrain.
static func _fire_front(p, at: Vector2, radius: float, t: float, alpha: float) -> void:
	if alpha <= 0.005:
		return
	var tex: Texture2D = p._sheet("ultimate_firefront")
	var frame: Rect2 = p._region(tex, 0.16+0.72*t)
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	var lifts := PackedFloat32Array()
	var faces := PackedInt32Array()
	for row in [Vector3(0.5,-1.24,44),Vector3(53,-0.86,13),Vector3(76,0,3),Vector3(96,1,2),Vector3(110.5,1.14,2)]:
		var k := points.size()
		for side in [-1.0,1.0]:
			points.append(at+Vector2(side,row.y)*radius)
			uv.append(frame.position+Vector2(0.5 if side < 0.0 else frame.size.x-0.5,row.x))
			lifts.append(row.z)
		if k > 0:
			faces.append_array(PackedInt32Array([k-2,k-1,k,k,k-1,k+1]))
	p._draw_clipped(tex,points,uv,faces,lifts,Color(1,0.87,0.68,alpha))


static func _relay(p, family: String, accent: String, points: Array, caster: Vector2,
		prepare: bool, t: float, alpha: float, weight: float) -> void:
	var count := clampi(points.size(),1,3)
	var finish := 1.0-smoothstep(0.54,1.0,t)
	for i in count:
		var at: Vector2 = points[i] if not points.is_empty() else p.aim
		var forward: Vector2 = caster.direction_to(at)
		if forward.is_zero_approx():
			forward = Vector2.RIGHT
		if prepare:
			p.reaction_family = family
			var pulse := smoothstep(0.55,1.0,t)
			var height := 19.0+14.0*sin(PI*t)
			match family:
				"star": _bead(p,family,at,height,(49.0+32.0*pulse)*weight,t,alpha)
				"tide":
					_flow(p,family,caster,at,0.11,t*1.49,alpha,42.0)
					p.ground("ultimate_pool",t,at,2.0,Vector2.RIGHT*115,Vector2.DOWN*115,Color(1,1,1,0.66*alpha))
				"crystal":
					lens_face(p,at,optic_angle(p,forward),t,43.0*weight,0.19+0.49*pulse,alpha)
				"aether": _bead(p,family,at,height+12.0,67.0*weight,t,alpha)
			var corner := forward.orthogonal() * (58.0 if i%2 == 0 else -58.0)
			_flow(p,accent,at+corner,at,-0.32,(t-0.43)/0.60,alpha,19.0)
			continue
		match family:
			"star":
				_fire_front(p,at,p.radius,t,alpha*finish*0.78)
				_impact(p,family,at,146.0*weight,t,alpha)
			"tide": _flow(p,family,at,p.aim,-0.25,t,alpha,40.0*weight)
			"crystal":
				var end := at-forward*192.0
				_stroke(p,family,_path(at,end),45.0*(1.0-t)*weight,t,alpha*finish,17.0)
				_flow(p,family,at,end,0.0,t,alpha,30.0)
			"aether": _flow(p,family,at,caster,0.17,t,alpha,23.0*weight)
	if not prepare and family == "tide":
		_impact(p,family,p.aim,236.0*weight,t,alpha)
	if not prepare and family == "aether":
		_impact(p,family,caster,88.0*weight,t,alpha*0.82)


static func _orbit(p, main: String, caster: Vector2, alpha: float, weight: float) -> void:
	var t := float(p.time)
	var r := float(p.radius)
	var accents: Array = p.state.get("accents",[])
	var fade := alpha*(1.0-smoothstep(7.57,8.0,t))
	# Centres match the endpoints used for actual specular hits.
	for i in 2:
		var phi := 0.48+0.86*t+PI*i
		var axis := Vector2.from_angle(phi)
		var centre := caster+axis*r
		var family := main
		if i < accents.size() and BEAD.has(accents[i]):
			family = accents[i]
		var turn := fposmod(t-2.0*i,4.0)
		var active := 1.0-smoothstep(0.04,0.57,turn)
		var f := fposmod(t*0.65,1.0)
		var width := (16.0+12.0*active)*weight
		var tail := _arc(caster,r,phi-1.34,1.34)
		_stroke(p,main,tail,width,f,fade*(0.42+active*0.32),5.0)
		if main == "crystal":
			lens_face(p,centre,optic_angle(p,axis),f,width+21.0,0.58,fade)
		_bead(p,family,centre,16.0,42.0+width*0.7,f,fade,axis.x*0.27)


static func _pulse(p, main: String, points: Array, caster: Vector2, t: float, alpha: float, weight: float) -> void:
	if p.state.get("form") == "line" or main == "crystal":
		_stroke(p, main, _path(p.source,p.aim), 48.0*weight*(1.0-t), t, alpha*(1.0-t),16.0)
		_flow(p, main, p.source, p.aim, 0.0, t, alpha, 25.0)
		if main != "crystal":
			_impact(p,main,p.aim,100.0,t,alpha)
		return
	match main:
		"star":
			for i in clampi(points.size(),1,3):
				var at: Vector2 = p.aim if points.is_empty() else points[i]
				_fire_front(p,at,1.35*64.0,t,(1.0-t)*alpha)
				_bead(p,main,at,17.0+22.0*t,100.0*weight,t,alpha*(1.0-t))
		"tide":
			_impact(p,main,p.aim,158.0,t,alpha)
			for i in 2:
				var phi := 0.48+0.86*float(p.state.get("stage",0))*2.0+PI*i
				_flow(p,main,caster+Vector2.from_angle(phi)*p.radius,p.aim,0.33,t,alpha,48.0*weight)
		"aether":
			for i in clampi(points.size(),1,4):
				var at: Vector2 = p.aim if points.is_empty() else points[i]
				_flow(p,main,at,caster,0.24,t,alpha,24.0*weight)
			_impact(p,main,caster,86.0,t,alpha*0.75)


static func _joint(p, main: String, accent: String, points: Array, caster: Vector2,
		prepare: bool, t: float, alpha: float, weight: float) -> void:
	var form := String(p.state.get("form","point"))
	var following := form == "self" and prepare
	var origin: Vector2 = caster if following else p.source
	var end: Vector2 = caster if following else p.aim
	var ribbon: PackedVector2Array = p.state.get("path", PackedVector2Array()) if form == "sweep" else PackedVector2Array()
	var radial := form in ["point","area","self"]
	var fan: bool = form == "sweep" and p.arc > 0.01
	var r := maxf(16.0,p.radius)
	var centre := end if radial else origin.lerp(end,0.5)
	var along: Vector2 = p.forward
	var side := along.orthogonal()
	var squeeze := 1.0-smoothstep(0.16,1.0,t) if prepare else 0.0
	var fade := alpha*(smoothstep(0.0,0.46,t)*0.71 if prepare else 1.0-smoothstep(0.24,0.96,t))
	var width := minf(67.0,0.44*r+24.0)*weight*(0.70 if prepare else 1.0-t*0.73)
	var offset := (r+30.0)*squeeze
	if prepare:
		for i in 2:
			var from: Vector2 = points[i] if points.size() >= 2 else centre+side*(r+56.0)*(1.0 if i == 0 else -1.0)
			if following:
				from += caster-Vector2(p.source)
			_flow(p,accent,from,centre,0.1,t*0.86,alpha,22.0*weight)
	if radial:
		# Two distinct pressures close around the perimeter. Square seals
		# keep their straight sides and all four corners.
		var rim := r*(0.92+0.54*squeeze if prepare else 0.92-0.91*smoothstep(0.0,0.77,t))
		if main == "star" and not prepare:
			rim = r+38.4*smoothstep(0.0,0.39,t)
		for i in 2:
			var path := PackedVector2Array()
			if p.state.get("square",false):
				var k := rim*(1.0 if i == 0 else -1.0)
				for corner in [Vector2(0,-1),Vector2(1,-1),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
					path.append(centre+corner*k)
			else:
				var opening := 0.33+squeeze*0.53
				path = _arc(centre,rim,along.angle()+PI*i+opening,PI-2.0*opening)
			_stroke(p,main,path,width,t,fade)
			var contact := path[path.size() >> 1]
			if main == "crystal":
				lens_face(p,contact,optic_angle(p,contact-centre),t,62.0*weight,0.50,fade)
			elif main == "tide":
				p.billboard("ultimate_breaker",0.14+t*0.53,contact,17.0,(1.0 if i == 0 else -1.0)*94.0,59.0,Color(1,1,1,fade))
			else:
				_bead(p,main,contact,16.0,64.0,t,fade)
	elif fan:
		var length := origin.distance_to(end)
		var arc := float(p.arc)
		for i in 2:
			var reach := length*(0.81+(squeeze*0.34 if i==0 else -0.34*squeeze))
			var edge := _arc(origin,reach,along.angle()-arc*0.5,arc)
			_stroke(p,main,edge,width*(0.91 if prepare else 1.6),t,fade)
			if not prepare:
				break
		centre = origin.lerp(end,0.81)
	elif ribbon.size() > 1:
		centre = ribbon[ribbon.size() >> 1]
		for i in (2 if prepare else 1):
			var d := side*offset*(1.0 if i == 0 else -1.0)
			var path := PackedVector2Array()
			for point in ribbon:
				path.append(point+d)
			_stroke(p,main,path,width,t,fade)
	else:
		for i in 2:
			var d := side*offset*(1.0 if i == 0 else -1.0)
			_stroke(p,main,_path(origin+d,end+d),width*(1.0 if prepare else 1.65),t,fade)
			if not prepare:
				break
	if prepare:
		return
	_impact(p,main,centre,(minf(r*1.85,203.0) if radial else 113.0)*weight,t,alpha)
	if main == "aether":
		_flow(p,main,centre,caster,0.16,t,alpha,31.0)
	elif not radial and ribbon.is_empty():
		# The collision wave follows the same cut, never a row of explosions.
		_flow(p,main,origin,end,0.0,t*1.3,alpha,35.0)


static func _boost(p, main: String, accent: String, caster: Vector2, t: float, alpha: float, weight: float) -> void:
	var fade := alpha*(1.0-smoothstep(0.47,1.0,t))
	if p.state.get("stage",0) == 1 or not p.source.is_equal_approx(p.aim):
		var size := float(p.radius)*weight
		match main:
			"star":
				_stroke(p,main,_arc(p.aim,size*(0.42+0.42*t),0.51+1.4*t,4.11),size*0.53,t,fade)
			"tide":
				_flow(p,main,p.aim,caster,0.22,t,fade,0.42*size)
				_bead(p,main,caster,22.0,size,t,fade)
			"crystal":
				for i in 2:
					var sign_x := (1.0 if i == 0 else -1.0)
					_bead(p,main,p.aim+Vector2.RIGHT*size*0.46*sign_x,14.0+10.0*t,size*0.79,t,fade,-0.35*sign_x)
			"aether":
				_flow(p,main,p.aim,caster,-0.19,t,alpha,size*0.51)
				_bead(p,main,caster,18.0,size,t,fade)
		return
	var axis := Vector2.from_angle(PI*0.22+TAU*t)
	_stroke(p,main,_arc(caster,41.0,axis.angle()-PI,PI),22.0*weight,t,fade)
	_bead(p,accent,caster+axis*41.0,27.0,51.0*weight,t,fade)


static func _blend(p, main: String, accent: String, caster: Vector2, points: Array,
		t: float, alpha: float, weight: float) -> void:
	var at: Vector2 = p.aim
	var axis: Vector2 = p.forward
	var fade := alpha*(1.0-smoothstep(0.45,1.0,t))
	var size := 99.0*weight
	match main:
		"star":
			_impact(p,main,at,size,t,alpha)
			match accent:
				"tide":
					# Steam runs outwards. The reversed pair draws water in.
					var spread := 25.0+87.0*(1.0-pow(1.0-t,4.0))
					for i in 3:
						var arc := _arc(at,spread,TAU*i/3.0+t*0.35,1.91)
						_stroke(p,accent,arc,52.0*(1.0-0.70*t),t,fade*0.83,9.0+14.0*t,"wind_foam")
				"crystal":
					for i in 3:
						var ray := axis.rotated((i-1)*0.55)
						_flow(p,accent,at,at+ray*192.0,0.0,t,alpha,21.0*weight)
				"aether":
					_flow(p,main,at,caster,-0.13,t,alpha,26.0)
					_bead(p,accent,caster,15.0,53.0,t,fade*smoothstep(0.36,0.70,t))
		"tide":
			match accent:
				"star":
					var reach := lerpf(241.0,54.0,smoothstep(0.0,0.32,t))
					p.ground("ultimate_pool",t,at,3,Vector2.RIGHT*reach,Vector2.DOWN*reach,Color(1,1,1,fade))
				"crystal":
					_stroke(p,main,_path(at-axis*96.0,at+axis*96.0),67.0,t,fade)
				"aether":
					_flow(p,main,at,caster,0.09,t,alpha,53.0)
					_impact(p,accent,caster,76.0,(t-0.47)/0.53,alpha)
		"crystal":
			match accent:
				"star":
					_flow(p,main,caster,at,0.06,t*2.4,alpha,28.0)
					_impact(p,accent,at,size,(t-0.18)/0.82,alpha)
				"tide":
					var rear := at+axis*51.2
					lens_face(p,rear,optic_angle(p,axis),t,42.0,0.69,fade)
					_stroke(p,accent,_path(rear,rear-axis*192.0),37.0,t,fade)
				"aether":
					_bead(p,accent,caster,18,59.0,t,fade)
					_bead(p,main,caster+Vector2(19,-4),23,41.0,t,fade,0.31)
		"aether":
			if accent == "tide":
				for i in clampi(points.size(),1,3):
					var start: Vector2 = points[i] if not points.is_empty() else at
					_flow(p,main,start,caster,0.15,t,alpha,24.0)
				_impact(p,accent,caster,79.0,(t-0.42)/0.58,alpha)
			else:
				_flow(p,main,at,caster,0.12,1.68*t,alpha,28.0)
				if accent == "star":
					_flow(p,accent,caster,at,0.12,(t-0.49)/0.51,alpha,24.0)
				else:
					_bead(p,accent,caster+Vector2(-23,4),20.0,47.0,t,fade*smoothstep(0.21,0.59,t),-0.32)


# Changes of target, a broken shell and re-entry into a room may all alter
# the impact frame. Only the gameplay receipt may start the delayed hit.
static func _arrival(p, main: String, accent: String, caster: Vector2, t: float, alpha: float) -> void:
	var at: Vector2 = p.aim
	var axis: Vector2 = p.forward
	if main == "tide" and accent == "star":
		_impact(p,accent,at,154.0,t,alpha)
	elif main == "tide" and accent == "crystal":
		_stroke(p,accent,_path(at-axis*96.0,at+axis*96.0),57.0*(1.0-t),t,alpha)
		_flow(p,accent,at+axis*96.0,at-axis*96.0,0.0,t,alpha,36.0)
	else:
		_stroke(p,"crystal",_path(caster,at),29.0*(1.0-t),t,alpha)
		_impact(p,"crystal",at,90.0,t,alpha)

## Resonance mirrors retain the glass from PixelFX's
## arcane-orb. Keep the narrow axis aligned with the projected light path.
static func optic_angle(p, direction: Vector2) -> float:
	if p.world == null:
		return direction.angle()
	var axis: Vector3 = p._ground(direction)
	return Vector2(axis.dot(p._axis()), axis.dot(p._down())).angle()

static func lens_face(p, at: Vector2, angle: float, phase: float, diameter: float,
		aperture: float, alpha: float) -> void:
	# Glass occupies the middle half of this crop. Its outer pixels carry the glints.
	var w := diameter * aperture * 2.0
	var h := diameter * 1.94
	p.billboard("roller_glass", phase, at, OPTIC_HEIGHT, w + 4.0, h + 5.0,
			Color(0.24, 0.21, 0.29, alpha), angle)
	p.billboard("roller_glass", phase, at, OPTIC_HEIGHT, w, h, Color(Color.WHITE, alpha), angle)
