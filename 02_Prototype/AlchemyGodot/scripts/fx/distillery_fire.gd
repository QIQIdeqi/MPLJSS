extends RefCounted
## Match each part to the simulation clock. Only the actual contact gets
## an independent hit sprite. Ground residues never apply extra damage.

# Cork, neck and body of the same 64px vial that just landed.
const PIECES := [
	Rect2(22, 4, 20, 11), Rect2(19, 15, 26, 13),
	Rect2(12, 28, 17, 18), Rect2(29, 28, 22, 18),
	Rect2(12, 46, 19, 14), Rect2(31, 46, 20, 14),
]
static var _glass: Array[AtlasTexture] = []


static func break_flask(p, landing := Vector2.INF) -> void:
	var age: float = p.age
	if age >= 0.34: return
	var pos: Vector2 = landing if landing.is_finite() else p.position
	var side := -1.0 if p.direction.x < 0.0 else 1.0
	var angle := side * 0.38
	# Hold the contact pose for one frame, even on a short throw.
	if age < 0.034:
		p.vial(pos, 8.0, angle)
		return
	if _glass.is_empty():
		for region: Rect2 in PIECES:
			var piece := AtlasTexture.new()
			piece.atlas = p.VIAL
			piece.region = region
			piece.filter_clip = true
			_glass.append(piece)

	var t := (age - 0.034) / 0.306
	var reach := minf(76.0*p.body_scale, float(p.radius) * 0.8)
	var spread := reach * (0.3 + 0.9 * smoothstep(0.0, 0.46, t))
	p.quad(4, p.at(pos, -3.0), Vector3.RIGHT * spread, Vector3.BACK * spread,
			1.0 - smoothstep(0.30, 1.0, t), 0, Color.WHITE, p.EMBER)
	if t < 0.66:
		p.stamp(4, pos, 8.0, 80.0*p.body_scale, -0.34, 0.85, 1.0, floori(t * 18.0) - int(p.frame))

	var right: Vector3 = p.right
	var down: Vector3 = p.down
	var near := Vector3(-right.z, 0, right.x)
	for i in PIECES.size():
		var life := minf(1.0, t * (1.0 + 0.06 * i))
		if life >= 1.0: continue
		var offset: Vector2 = (PIECES[i].get_center() - Vector2(32, 32)).rotated(angle) * 0.5
		var drift := Vector2.from_angle(0.25 + i * 2.4) * reach * life
		var shift := right * drift.x * side + near * drift.y
		var lift := (8.0 + (55.0 - i * 6.0) * 4.0 * life) * (1.0 - life)
		var spot: Vector3 = p.at(pos + Vector2(shift.x, shift.z), lift)
		spot += (right * offset.x + down * offset.y) * (1.0 - life)*p.body_scale
		var roll := angle + (4.0 + i * 0.7) * life * (1.0 if i % 2 == 0 else -1.0)
		var x := right * cos(roll) + down * sin(roll)
		var y := down * cos(roll) - right * sin(roll)
		p.quad(0, spot, x * 32.0*p.body_scale, y * 32.0*p.body_scale, 1.0 - smoothstep(0.64, 1.0, life), 0, Color.WHITE, _glass[i])


static func compose(p, form: String, points: Array) -> bool:
	var pos: Vector2 = p.position
	var u: float = p.phase
	var radius: float = p.radius
	match form:
		"fuse":
			if points.size()>=2:
				p.strip(20,points[0],points[1],24,9,.46)
				p.strip(20,points[0],pos,24,15*p.body_scale,.88)
				p.stamp(46,points[1],24,16,.0,1,.68)
				p.stamp(46,pos,24,46*p.body_scale)
				p.stamp(27,pos,24,22*p.body_scale)
				if p.state.has("turned_at"):
					for i in range(1,4):
						var delta := Vector2(pos).direction_to(points[0])*minf(i*9,pos.distance_to(points[0]))
						p.stamp(27,pos+delta,24,20-i*3,0,1,.86-i*.16)
		"cracker":
			_cracker(p,pos,u)
		"grit":
			_grit(p,pos,radius)
		"rain":
			_rain(p,pos,u,radius)
		"spill":
			var scale_px := radius*2.34*(.55+.45*smoothstep(0,.17,u))
			var fade := 1.0-smoothstep(.56,1,u)
			p.quad(4,p.at(pos,0),Vector3.RIGHT*scale_px,Vector3.BACK*scale_px,fade,0,Color.WHITE,p.EMBER)
			for i in 5:
				var spot := pos+Vector2.from_angle(i*2.4)*radius*(.23+i*.14)
				p.stamp(25,spot,10.0,33.0,0,1,fade*.84,i*3)
		"ink":
			var fade := 1.0-smoothstep(.54,1,u)
			if p.number==37:
				p.quad(5,p.at(pos,1),Vector3.RIGHT*radius*2.34,Vector3.BACK*radius*2.34,fade,0,Color.WHITE,p.EMBER)
			else:
				for i in range(1,points.size(),2):
					var end: Vector2 = points[i]
					var axis := pos.direction_to(end)
					p.strip(20,pos,end,3,40*p.body_scale,fade)
					p.stamp(0,end,7,38.0*p.body_scale,axis.angle(),.68,fade)
					p.stamp(46,end,8,34*p.body_scale,0,1,fade,i)
		_:
			return false
	return true


static func _cracker(p,pos: Vector2,u: float) -> void:
	var start: Vector2 = p.state.launch
	var end: Vector2 = p.state.goal
	var arc := float(p.state.arc_height)*4.0
	var axis: Vector3 = p.at(end,arc*(1.0-2.0*u))-p.at(start,0)
	var tangent := Vector2(axis.dot(p.right),axis.dot(p.down)) if p.world else Vector2(axis.x,axis.z-axis.y)
	for j in range(1,4):
		var k := u-j*.075
		if k<=0: break
		p.stamp(46,start.lerp(end,k),10.0+arc*k*(1.0-k),24-j*4,0,1,.86-j*.14,j*3)
	p.stamp(0,pos,10.0+p.height,54*p.body_scale,tangent.angle(),.76)


static func _grit(p,pos: Vector2,radius: float) -> void:
	var landing: Vector2 = p.state.goal
	# Fragments stay at the contact point as the flame travels back.
	break_flask(p,landing)
	if p.phase<=0.0: return
	var back := pos.direction_to(landing)
	if back.is_zero_approx(): back = p.direction
	var side := back.orthogonal()
	var fade := 1.0-smoothstep(.41,.51,p.age)
	var span := pos.distance_to(landing)
	if p.age<.12:
		p.stamp(27,landing,9,44,0,.78,1.0-p.age/.12,floori(p.age*90)-int(p.frame))
	# All flames trail the contact edge, toward the broken bottle.
	for i in range(5,0,-1):
		var offset := i*16.0
		if offset>span: continue
		var here := pos+back*offset+side*sin(i*4.3)*radius*.22
		var size := radius*(1.65-.19*i)
		p.stamp(31,here,size*.34,size,0,1,fade*(1.0-.14*i),i*3)
	for signum in [-1,1]:
		var spot: Vector2 = pos+side*radius*.66*signum+back*minf(span,7.0)
		p.stamp(31,spot,radius*.45,radius*1.36,0,1,fade*.92,signum*3)
	p.stamp(31,pos,radius*.68,radius*2.06,0,1,fade)


static func _rain(p,pos: Vector2,u: float,radius: float) -> void:
	if u<.6:
		p.stamp(8,pos,74,102*p.body_scale,0,.81,1,floori(u*19)-int(p.frame))
	for j in 15:
		var t := (u-.028*(j%8))/.64
		if t<0 or t>1.2: continue
		var arm := Vector2.from_angle(j*2.4)*sqrt((j+.5)/15.0)*radius*.94
		var end := pos+arm
		if t<1:
			var spot := pos.lerp(end,1.0-(1.0-t)*(1.0-t))
			var lift := 74.0*(1.0-t*t)+24.0*sin(PI*t)
			var axis := Vector2(arm.x*2.0*(1.0-t),arm.y*2.0*(1.0-t)+148*t-24*PI*cos(PI*t))
			p.stamp(0,spot,lift,34.0*p.body_scale,axis.angle(),.57,.98,j*3)
		else:
			p.stamp(46,end,4,32,0,1,(1.2-t)*5,j)
