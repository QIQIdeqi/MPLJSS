extends RefCounted
## Starfire effects position upstream PixelFX frames on the combat geometry.

const COMBAT := preload("res://scripts/skills/expanded_skill_combat.gd")

# Preserve the flapping poses without holding an edge-on silhouette for a
# third of a dive. Indices reference the baked butterfly, no axis stretching.
const WING_BEAT := [4, 3, 5, 8, 9, 10, 17, 19, 21, 22]
const MOTH_ORBIT_SCALE := [1.15, 0.80, 0.68]

static func draw(p) -> void:
	match p.id:
		"sk_magnesium_ribbon": _ribbon(p)
		"sk_cinder_moths": _moths(p)
		"sk_copper_stamp": _stamp(p)
		"sk_ember_flail": _flail(p)


static func _ribbon(p) -> void:
	# The hot end and the band are one moving object. Never paint unburnt ground
	# ahead of the cast, including during the short throw to the first bend.
	var state: Dictionary = p.state
	var t: float = p.time
	var path: PackedVector2Array = state.points
	var length: float = state.length
	var back := bool(state.get("reversal", false)) and t >= 0.78
	var leg := clampf((t - (0.78 if back else 0.18)) / 0.60, 0.0, 1.0)
	var end_time := 1.38 if back else 0.78
	var cool := smoothstep(end_time, float(state.duration), t)
	var heat := 1.0 - cool
	var width := float(state.get("area_scale", 1.0))
	var launch: Vector2 = state.origin
	var start := path[0]
	var toss := clampf(t / 0.18, 0.0, 1.0)
	var airborne := 0.0
	var lead := 0.0
	var toss_path := PackedVector2Array()
	var tip: Vector2 = state.pos
	var altitude := 10.0
	var heading: Vector2 = state.dir
	if not back and launch.distance_squared_to(start) > 1.0:
		launch = launch.move_toward(start,minf(14,launch.distance_to(start)*0.40))
		if t < 0.18:
			tip = launch
		var bend := start - start.direction_to(path[1])*minf(launch.distance_to(start)*0.37,24)
		toss_path.append(launch)
		for i in range(1,9):
			var at := launch.bezier_interpolate(launch.lerp(start,0.32),bend,start,i/8.0)
			var prev := toss_path[i-1]
			var segment := prev.distance_to(at)
			var part := clampf(toss*8.0-(i-1),0,1)
			airborne += segment
			lead += part*segment
			if t < 0.18 and part > 0.0:
				tip = prev.lerp(at,part)
				heading = prev.direction_to(at)
			toss_path.append(at)
		if t < 0.18:
			altitude = _toss_height(lead,airborne)
	if t >= 0.18:
		var walked := 0.0
		for i in range(1,path.size()):
			var a := path[-i] if back else path[i-1]
			var b := path[-i-1] if back else path[i]
			walked += a.distance_to(b)
			if walked >= leg * length:
				heading = a.direction_to(b)
				break
	var trail := minf(104.0,length*0.66) * (1.0 - 0.80*cool)
	if not back and airborne > 0.1:
		toss_path.append_array(path.slice(1))
		_ribbon_span(p,toss_path,lead+leg*length,trail,airborne,heat)
	elif t >= 0.18:
		if back:
			# Let the old wake catch up instead of flipping the full trail on one frame.
			if leg*length < trail:
				_ribbon_span(p,path,length*(1.0+leg),trail,0.0,heat*(1.0-leg*length/trail))
			path = path.duplicate()
			path.reverse()
		_ribbon_span(p,path,leg*length,trail,0.0,heat)
	var scale := lerpf(0.42,1.0,smoothstep(0.0,0.18,t)) * (1.0 - cool*0.42)
	var radius := minf(width,1.75)
	var phase := fposmod(1.95*t,1.0)
	var center: Vector3 = p._point(tip,altitude)
	var axis: Vector3 = p._ground(heading)
	var cross_axis: Vector3 = p._ground(heading.orthogonal())
	p.quad("star_coal",phase,center-axis*6.0*scale,axis*46.0*scale,cross_axis*29.0*scale*width,
			Color(1,1,0.88,heat))
	p.billboard("star_spark",0.02+0.05*phase,tip,altitude,40.0*scale*radius,33.0*scale*radius,
			Color(1,0.85,0.58,heat*0.80),heading.angle())
	if t > end_time:
		p.billboard("star_spark",0.20+0.58*cool,tip,altitude+15*cool,67,45,Color(1,0.9,0.66,heat),-1.2)
	p.ember(tip,altitude+10.0,0.42*scale*heat,0.83*radius)


static func _toss_height(distance: float, flight: float) -> float:
	var u := minf(distance/flight,1.0)
	return lerpf(18.0,10.0,smoothstep(0,1,u)) + minf(18.0,flight*0.12)*pow(sin(PI*u),2)


static func _ribbon_span(p, path: PackedVector2Array, lead: float, trail: float,
		flight: float, alpha: float) -> void:
	if lead <= 0.01 or alpha <= 0.005:
		return
	var centers := PackedVector2Array()
	var progress := PackedFloat32Array()
	var heights := PackedFloat32Array()
	var walked := 0.0
	for i in range(1,path.size()):
		var a := path[i-1]
		var b := path[i]
		var length := a.distance_to(b)
		var start := maxf(walked,lead-trail)
		var end := minf(walked+length,lead)
		if end-start > 0.01:
			for distance: float in [start,end] if centers.is_empty() else [end]:
				centers.append(a.lerp(b,(distance-walked)/length))
				var u := 1.0 - (lead-distance)/trail
				progress.append(u)
				var altitude := _toss_height(distance,flight) if flight > 0.0 else 10.0
				heights.append(altitude + 7.0*sin(PI*u) - 4.0*(1.0-u))
		walked += length
		if walked >= lead:
			break
	var count := centers.size()
	if count < 2:
		return
	var triangles := PackedInt32Array()
	for i in range(count-1):
		var j := 2*count-1-i
		triangles.append_array(PackedInt32Array([i,i+1,j,i+1,j-1,j]))
	# One continuous PixelFX frame per curved band. The cooling end narrows and twists.
	var polygon := PackedVector2Array()
	var uv := PackedVector2Array()
	polygon.resize(2*count)
	uv.resize(2*count)
	heights.resize(2*count)
	for layer in 2:
		var tex: Texture2D = p.SHEETS["star_trace" if layer == 0 else "star_ribbon"]
		var region: Rect2 = p._region(tex,fposmod(float(p.time)*1.25,1.0))
		var width := (13.5 if layer == 0 else 4.8) * float(p.state.get("area_scale",1.0))
		for i in count:
			var tangent := centers[maxi(0,i-1)].direction_to(centers[mini(count-1,i+1)])
			var u := progress[i]
			var other := 2*count-1-i
			var twist := sin(u*TAU+float(p.time)*6.0)
			var span := width * smoothstep(0.0,0.76,u) * (0.97-0.23*absf(twist))
			var edge := tangent.orthogonal()*span
			polygon[i] = centers[i]+edge
			polygon[other] = centers[i]-edge
			var altitude := heights[i] if layer == 0 else (heights[i]+heights[other])*0.5+0.3
			heights[i] = altitude + twist*span*0.38
			heights[other] = altitude - twist*span*0.38
			var x := region.position.x+0.5+u*(region.size.x-1.0)
			uv[i] = Vector2(x,region.position.y+0.5)
			uv[other] = Vector2(x,region.end.y-0.5)
		var ink := Color(1,0.55,0.32,0.62*alpha) if layer == 0 else Color(1,0.92,0.77,alpha)
		p._draw_clipped(tex,polygon,uv,triangles,heights,ink)


static func _moths(p) -> void:
	var state: Dictionary = p.state
	if state.get("circling", false):
		return # The orbit renderer owns all three moths until release.
	var t: float = p.time
	var c: Vector2 = state.center
	var fade := smoothstep(0.0,0.10,t) * (1.0 - smoothstep(0.79,float(state.duration),t))
	var dive_time := float(state.get("dive_time",0.20))
	var hit: Dictionary = state.get("moth_contact",{})
	var pulse := 0.0 if hit.is_empty() else 1.0-smoothstep(0.0,0.16,t-float(hit.age))
	# Keep a small candle on the marked enemy. The wings are always brighter
	# than the candle until the precise frame on which their dive connects.
	p.billboard("star_wick",fposmod(t*1.35,1.0),c,28.0,43.0+20.0*pulse,
			46.0+22.0*pulse,Color(1,0.95,0.83,fade))
	var wing_cell: Vector2 = p.SHEETS["star_moth"].get_size()/p.GRID
	for i in 3:
		if not (int(state.moth_mask) & (1<<i)):
			continue
		var launch := COMBAT.MOTH_FIRST_DIVE+float(i)*0.22
		var at: Vector2 = state.moths[i]
		var dive := clampf((t-launch)/dive_time,0.0,1.0)
		var wing := fposmod(t*1.9+i*0.31,1.0)
		var ignite := smoothstep(launch-0.09,launch,t)
		var appear := smoothstep(-0.02,0.10,t-i*0.025)
		var height := 25.0+4.0*sin(wing*TAU)*(1.0-dive)+13.0*sin(dive*PI)
		var toward := at.direction_to(c)
		var bank := toward.x*lerpf(0.15,0.72,dive)
		var scale := (0.72+0.48*appear)*(1.0+0.16*sin(PI*dive))
		if state.has("moth_dirs") and t < COMBAT.MOTH_FIRST_DIVE:
			var incoming: Vector2 = state.moth_dirs[i]
			var settle := smoothstep(0.0, COMBAT.MOTH_FIRST_DIVE, t)
			appear = 1.0
			height = lerpf(24.0, height, settle)
			bank = lerpf(incoming.x*0.32, bank, settle)
			scale = lerpf(float(MOTH_ORBIT_SCALE[i]), 1.2, settle)
		if dive > 0.0:
			var behind := at.direction_to(state.moth_starts[i])
			var streak := behind*minf(at.distance_to(state.moth_starts[i]),32.0)
			p.ground("star_burn",dive,at+streak*0.44,height,-streak*1.5,
					behind.orthogonal()*22.0,Color(1,0.78,0.38,0.87))
			wing = lerpf(wing,0.80,smoothstep(0.12,0.60,dive))
		var flame := 0.24+0.13*sin(wing*TAU)+0.62*ignite
		p.billboard("star_spark",0.025,at,height,61*scale,51*scale,Color(1,0.63,0.23,flame*appear),bank)
		var frame := int(WING_BEAT[int(wing*WING_BEAT.size())%WING_BEAT.size()])
		p.billboard("star_moth",(frame+0.5)/24.0,at,height,wing_cell.x*scale,wing_cell.y*scale,
				Color(1,1,1,appear),bank)
	if not moth_impact(p):
		p.ember(c,31.0,(0.18+0.055*sin(22*t))*fade,1.12)


static func moth_impact(p) -> bool:
	var hit: Dictionary = p.state.get("moth_contact",{})
	if hit.is_empty():
		return false
	var age := float(p.time)-float(hit.age)
	var last := int(hit.index) == 2
	var u := age / (0.20 if last else 0.16)
	if u < 0.0 or u >= 1.0:
		return false
	var c: Vector2 = hit.at
	var direction: Vector2 = hit.dir
	var size: float = [58.0,66.0,85.0][int(hit.index)]
	var flash := 1.0-smoothstep(0.0,0.60,u)
	var opacity := 1.0-smoothstep(0.56,1.0,u)
	p.ember(c,29.0,0.17*opacity+(0.87 if last else 0.68)*flash,1.38 if last else 1.13)
	p.billboard("star_spark",u*0.78,c,25.0,size,size*0.80,Color(1,1,0.90,opacity),direction.angle())
	# Stagger the crossed highlights; only the last strike opens both sides.
	p.billboard("star_spark",0.025,c,25.0,size*1.14,size*0.68,Color(1,0.62,0.31,flash),
			direction.angle()+PI*0.5)
	if last:
		p.billboard("recipe_rivet_thud",0.08+0.24*u,c,23.0,size,size*0.78,Color(1,0.85,0.58,opacity*0.64))
	return true


static func _stamp(p) -> void:
	var state: Dictionary = p.state
	var contact := float(state.get("impact_at",COMBAT.STAMP_IMPACT))
	var t: float = p.time
	var elapsed := t-contact
	var c: Vector2 = state.center
	var d: Vector2 = state.dir
	var n := d.orthogonal()
	var outline: PackedVector2Array = state.outline
	var diameter := 2.0*float(state.get("stamp_half",57.6))
	var rise := smoothstep(0.0,COMBAT.STAMP_DROP_START,t)
	var drop := clampf((t-COMBAT.STAMP_DROP_START)/(contact-COMBAT.STAMP_DROP_START),0,1)
	var speed := drop*drop
	var energy := smoothstep(0.0,0.12,t)
	var recoil := 5.0*sin(PI*clampf(elapsed/0.12,0.0,1.0))
	var height := lerpf(43.0,105.0,rise)*(1.0-speed*drop)+recoil
	var dissolve := smoothstep(0.034,0.17,elapsed)
	var solid := smoothstep(-0.015,0.115,t)*(1.0-dissolve)
	var strike := clampf(elapsed/(float(state.duration)-contact),0.0,1.0)
	var flash := 1.0-smoothstep(0.0,0.36,strike) if elapsed >= 0.0 else 0.0
	var face := d*diameter
	var side := n*diameter
	if elapsed < 0.0:
		p.ground_clipped("star_spark",0.01,c+face*0.12,0.8,face*1.32,side*1.08,
				outline,Color(1,0.53,0.21,energy*(0.08+0.50*speed)))
		# The descending metal trails short vertical streaks; the hit remains on the floor.
		if speed > 0:
			for direction: Vector2 in [d,n,-d,-n]:
				var edge := c + direction*diameter*0.36
				if Geometry2D.is_point_in_polygon(edge,outline):
					p.quad("star_coal",0.2+drop*0.56,p._point(edge,height+18+speed*22),
							Vector3.DOWN*(speed*72.0),p._axis()*20,Color(1,0.68,0.39,0.74*speed))
	else:
		# The embers scatter within the footprint; no solid square after the die lifts.
		var remain := 1.0-smoothstep(0.44,1.0,strike)
		p.ground_clipped("recipe_rivet_thud",0.12+0.73*strike,c,1.0,face*1.13,side*1.13,
				outline,Color(1,0.82,0.59,remain))
	if solid > 0.01:
		# A dark bevel, a hot sole and a narrow copper grip read as a seal even at small scale.
		var scale := diameter * (0.76+0.24*energy)*(1.0-0.12*dissolve)
		var squeeze := 1.0-0.18*sin(PI*clampf(elapsed/0.085,0,1))
		var base := scale*0.16*squeeze
		_die_block(p,c,d,n,height,base*0.31,scale*0.92,Color(1,0.88,0.61,solid),true)
		_die_block(p,c,d,n,height+base*0.31,base*0.69,scale*0.91,Color(0.66,0.50,0.38,solid))
		_die_block(p,c,d,n,height+base,scale*0.047,scale*0.79,Color(0.76,0.56,0.44,solid))
		var deck := height+base+scale*0.047
		_die_block(p,c,d,n,deck,scale*0.155*squeeze,scale*0.235,Color(0.55,0.32,0.23,solid))
		var grip := deck+scale*0.155*squeeze
		_die_block(p,c,d,n,grip,scale*0.090,scale*0.405,Color(0.96,0.72,0.53,solid))
		p.ground_clipped("roller_garnet",0.14+0.42*rise,c,grip+scale*0.096,
				d*scale*0.26,n*scale*0.27,outline,Color(1.0,0.92,0.72,solid))
	if elapsed >= 0.0:
		var dust := 1.0-smoothstep(0.38,0.86,strike)
		var spread := 0.27+0.21*(1.0-pow(1.0-strike,3))
		var front := d if absf(d.y) > absf(n.y) else n
		if front.y < 0:
			front = -front
		for sign_x: float in [-1.0,1.0]:
			var foot := c+diameter*(front*0.36+front.orthogonal()*spread*sign_x)
			if Geometry2D.is_point_in_polygon(foot,outline):
				p.billboard("star_impact",0.04+strike*0.89,foot,14+7*strike,
						diameter*0.60*sign_x,41*minf(1.35,diameter/106.0),Color(1,0.86,0.68,dust),sign_x*0.23)
		p.billboard("star_spark",0.005+strike*0.43,c,13,diameter*1.2,47,Color(1,0.87,0.57,flash))
	p.ember(c,height+22.0,solid*0.26+flash*0.62,clampf(diameter*0.012,0.76,1.73))


static func _die_block(p, c: Vector2, d: Vector2, n: Vector2, bottom: float,
		thickness: float, width: float, ink: Color, molten := false) -> void:
	# Chamfer each tier before clipping against walls. Batch all side facets into
	# one mesh so four simultaneous split stamps do not create a node per edge.
	var half := width*0.5
	var shape := PackedVector2Array()
	for heading: Vector2 in [d,n,-d,-n]:
		var edge := heading.orthogonal()*half*0.73
		shape.append(c+heading*half-edge)
		shape.append(c+heading*half+edge)
	if Geometry2D.is_polygon_clockwise(shape):
		shape.reverse()
	var tex: Texture2D = p.SHEETS["star_copper"]
	var region: Rect2 = p._region(tex,0.03)
	var top := bottom+thickness
	for clipped in Geometry2D.intersect_polygons(shape,p.state.outline):
		if clipped.size() < 3:
			continue
		var vertices := PackedVector2Array()
		var heights := PackedFloat32Array()
		var uv := PackedVector2Array()
		var indices := PackedInt32Array()
		for i in clipped.size():
			var a: Vector2 = clipped[i]
			var b: Vector2 = clipped[(i+1)%clipped.size()]
			if a.distance_squared_to(b) < 0.01:
				continue
			var index := vertices.size()
			vertices.append_array(PackedVector2Array([a,b,b,a]))
			heights.append_array(PackedFloat32Array([bottom,bottom,top,top]))
			var rect := region.grow(-1)
			uv.append_array(PackedVector2Array([Vector2(rect.position.x,rect.end.y),rect.end,
					Vector2(rect.end.x,rect.position.y),rect.position]))
			indices.append_array(PackedInt32Array([index,index+1,index+2,index,index+2,index+3]))
		if not indices.is_empty():
			var shade := Color(1,0.92,0.72) if molten else Color(0.61,0.56,0.50)
			p._draw_clipped(tex,vertices,uv,indices,heights,ink*shade)
		p.ground_clipped("star_copper",0.07,c,top,d*width,n*width,clipped,ink)


static func _flail_chain(p, head: Vector2, tangent: Vector2, t: float, alpha: float) -> void:
	# Swing the grip ahead of the actual contact point. Momentum straightens
	# the loose links from the inside out, then lets them sag on release.
	var origin: Vector2 = p.state.origin
	var reach := origin.distance_to(head)
	if reach < 6.0 or alpha < 0.01:
		return
	var sweep := clampf(inverse_lerp(COMBAT.FLAIL_START, COMBAT.FLAIL_END, t), 0.0, 1.0)
	var release := smoothstep(COMBAT.FLAIL_END, float(p.state.duration), t)
	var lead := 0.82 + 0.32 * sin(sweep * TAU + 0.8) - 1.41 * release
	var grip := origin + origin.direction_to(head).rotated(lead) * minf(16.0, reach * 0.33)
	var start: Vector3 = p._point(grip, 21.0 - release * 6.0)
	var end: Vector3 = p._point(head, 13.0)
	var normal: Vector3 = p._axis().cross(p._down())
	var previous := start
	for i in range(1, 7):
		var u := float(i) / 6.0
		var tension := smoothstep(0.04, 0.22, t - u * 0.085)
		var bow := 0.23 - 0.15 * tension + 0.054 * sin(sweep * TAU * 1.5 - u * 2.4) - 0.21 * release
		var sag := 0.12 - 0.10 * tension + 0.09 * release
		var offset: Vector3 = p._ground(tangent * bow) - Vector3.UP * sag
		var joint := start.lerp(end, u) + offset * (reach * sin(PI * u))
		var axis := joint - previous
		var across := normal.cross(axis).normalized()
		if p.canvas != null:
			var perp: Vector2 = p._flat(axis).normalized().orthogonal()
			across = Vector3(perp.x, -perp.y, 0)
		p.quad("star_ribbon", 0.5, (previous + joint) * 0.5, axis * 1.08,
				across * 3.7, Color(0.66, 0.43, 0.30, alpha))
		if i < 6:
			p.quad("star_copper", 0.26, joint, axis.normalized() * 5.0, across * 4.5,
					Color(1, 0.89, 0.66, alpha))
		previous = joint

static func _flail(p) -> void:
	var t: float = p.time
	var origin: Vector2 = p.state.origin
	var head: Vector2 = p.state.pos
	if t < COMBAT.FLAIL_START:
		var extend := smoothstep(0.0, COMBAT.FLAIL_START, t)
		head = origin + (head - origin).rotated(-0.95 * (1.0 - extend)) * extend
	var tangent := -origin.direction_to(head).orthogonal()
	if tangent.is_zero_approx():
		tangent = p.state.dir
	var alpha := 1.0 - smoothstep(COMBAT.FLAIL_END, float(p.state.duration), t)
	var heat := smoothstep(0.06, COMBAT.FLAIL_START, t)
	_flail_chain(p, head, tangent, t, alpha * alpha)
	var head_scale := float(p.state.get("area_scale", 1.0))
	var size := lerpf(31.0, 63.0, heat) * head_scale
	if t >= COMBAT.FLAIL_START:
		# Sample the actual clipped head rather than inventing a full circle
		# behind a wall. History belongs to this renderer, never to the cast.
		var wake: Array = p.get_meta("flail_wake", [])
		const WAKE_TIME := 0.146
		while not wake.is_empty() and t - float(wake[0].age) >= WAKE_TIME:
			wake.pop_front()
		for sample: Dictionary in wake:
			var age := (t - float(sample.age)) / WAKE_TIME
			var dir: Vector2 = sample.tangent
			p.ground("star_burn", 0.09 + age * 0.83, sample.at, 11.0, dir * size * (0.91 - age * 0.43),
					dir.orthogonal() * size * (0.54 - age * 0.45), Color(1.0, 0.82, 0.55, alpha * (1.0 - age)))
		if t <= COMBAT.FLAIL_END and (wake.is_empty() or t - float(wake.back().age) >= 0.025):
			wake.append({"age":t, "at":head, "tangent":tangent})
			p.set_meta("flail_wake", wake)
	p.ground("star_coal", fposmod(t * 1.8, 1.0), head - tangent * 0.24 * size, 11.0,
		tangent * size, tangent.orthogonal() * size * 0.74, Color(1, 1, 1, alpha * heat))
	p.billboard("star_hammerstone", fposmod(t * 2.6, 1.0), head, 13.0, 47.0 * head_scale, 39.0 * head_scale,
		Color(1, 0.81, 0.61, alpha), minf(COMBAT.FLAIL_END, t) * 3.8)
	p.billboard("star_wick", fposmod(t * 2.2, 1.0), head, 22.0, 45.0 * head_scale, 42.0 * head_scale,
			Color(1, 0.95, 0.79, alpha * heat), tangent.x * -0.58)
	if t > COMBAT.FLAIL_END:
		var shed := smoothstep(COMBAT.FLAIL_END, float(p.state.duration), t)
		p.billboard("star_spark", 0.19 + shed * 0.67, head, 14.0 + 22.0 * shed, 70.0, 50.0,
				Color(1.0, 0.91, 0.66, alpha), -1.08)
