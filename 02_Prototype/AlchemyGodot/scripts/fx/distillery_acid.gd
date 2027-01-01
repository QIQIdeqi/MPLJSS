extends RefCounted
## Acid casts share their clocks and footprints with the hit tests. The bottle
## and all upright spray use the original tide sheets (art/vfx/family/NOTICE.md).
const VIAL := preload("res://art/vfx/family/tide/brew_result_vial.png")
const ACID := preload("res://art/vfx/family/tide/acid_zone.png")
const SPRAY := preload("res://art/vfx/family/tide/acid_impact.png")
const CROWN := preload("res://art/vfx/family/tide/water_crown.png")
const HD := preload("res://shaders/distillery_acid.gdshader")
const FLAT := preload("res://shaders/distillery_acid_canvas.gdshader")
const LIME := Color(1.16,1.0,.30)
const GLASS := Color("d6ffab")
const CHIPS := [Rect2(22,4,20,11), Rect2(14,34,9,18), Rect2(37,48,11,10)]
const FLIGHT := .22
# Nonnegative shape.w is the pool's skill number (0 for a dormant trap).
# Negative selectors mirror distillery_acid.gdshaderinc.
const DROP := -1
const VENT := -2
const LANDING := -3
const JET := -4
static var _frames := {}


static func compose(p) -> bool:
	var s: Dictionary = p.state
	if s.get("form","") == "bottle" or float(s.get("elapsed",0.0)) < float(s.get("travel",0.0)):
		_throw(p)
		return true
	var age: float = p.age
	var fade := smoothstep(0.0,.025 if p.number == 89 else .29,float(s.get("left",1.0)))
	var points: Array = s.get("points",[])
	match p.number:
		82:
			for i in range(1,points.size(),2):
				var a: Vector2 = points[i-1]
				var b: Vector2 = points[i]
				var axis := a.direction_to(b) if not a.is_equal_approx(b) else Vector2.RIGHT
				_film(p,(a+b)*.5,p.width*.5,age,fade,axis,a.distance_to(b)*.5)
				_break(p,s.goal,age,83.0)
				for end: Vector2 in [a,b]:
					var k := 1.0 - (1.0-clampf(age/.18,0,1))**2
					_spray(p,Vector2(s.goal).lerp(end,k),age,65,fade)
		83:
			for i in points.size():
				if points.find(points[i]) != i: continue
				_film(p,points[i],p.radius,age,fade)
				_break(p,points[i],age,p.radius*1.75)
				_spatter(p,points[i],age,p.radius)
		87:
			_leak(p,fade)
		_:
			var axis: Vector2 = s.get("drift",Vector2.RIGHT)
			_film(p,p.position,p.radius,age,fade,axis)
			_break(p,s.get("goal",p.position),age,clampf(p.radius*1.42,80*p.body_scale,159*p.body_scale))
			if p.number in [81,85,86,89,90]:
				var splash: float = s.get("extent",p.radius)
				_spatter(p,s.get("goal",p.position),age,splash*.42 if p.number == 85 else splash)
				_simmer(p,p.position,p.radius,age,fade)
			match p.number:
				84: _rim(p,fade)
				88:
					if s.has("wake"): _boil(p,age-s.wake,fade)
				90:
					if s.has("splash_at"): _fountain(p,s.splash_at,s.splash_radius,s.splash_age)
	return true


static func contact(p, size: float) -> void:
	# Keep each damage tick below the number. The last #89 hit empties
	# the remaining liquid upward, independently of the retiring cast.
	if p.radius < 30.0*p.body_scale:
		_spray(p,p.position,p.age,size*.86,.58,2,.21)
		return
	_spray(p,p.position,p.age,size*1.26,1.0,0,.34,CROWN)
	for i in 5:
		var t: float = p.phase
		var offset := Vector2.from_angle(i*2.4)*size*t*(.27+.03*i)
		_drop(p,p.position+offset,4.0*t*(1.0-t)*(34.0+i*8.0),t,11.0,1.0-t*t)


static func _throw(p) -> void:
	var s: Dictionary = p.state
	var t: float = p.phase
	var lift := lerpf(34.0,8.0,t)
	var spin := (t*TAU+.34)*(-1.0 if p.direction.x < 0 else 1.0)
	if p.number == 83 and s.has("spots"):
		var arc := sin(t*PI)
		for i in s.spots.size():
			var at := Vector2(s.origin).lerp(s.spots[i],t)
			at += Vector2(s.axis).orthogonal()*(i-1)*28.0*arc
			p.vial(at,lift+(64.0+(i-1)*21.0)*arc,spin+.64*(i-1))
	else:
		p.vial(p.position,lift+p.height,spin)


# The film, vents, flying beads and six curved streams share one shader.
# Preserve one material per pooled sprite. The full atlas gives a 0..1 UV quad.
static func _paint(p, center: Vector3, x: Vector3, y: Vector3, shape: Vector4, clock: Vector4) -> void:
	var slot: int = p.cursor
	p.quad(0,center,x*(64.0/ACID.get_width()),y*(64.0/ACID.get_height()),1.0,0,Color.WHITE,ACID)
	if p.cursor == slot: return
	var sprite = p.sprites[slot]
	var mat: ShaderMaterial = sprite.get_meta(&"acid") if sprite.has_meta(&"acid") else null
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = HD if p.world else FLAT
		sprite.set_meta(&"acid",mat)
	if p.world:
		if sprite.material_override != mat: sprite.material_override = mat
	elif sprite.material != mat: sprite.material = mat
	match int(shape.w):
		LANDING: mat.render_priority = -1
		JET, DROP, VENT: mat.render_priority = 8
		_: mat.render_priority = -2
	mat.set_shader_parameter(&"shape",shape)
	mat.set_shader_parameter(&"timing",clock)


static func _film(p, at: Vector2, r: float, age: float, opacity: float, axis := Vector2.RIGHT, half := 0.0) -> void:
	if opacity <= .01: return
	var inner := float(p.state.get("inner",0.0)) if p.number == 84 else 0.0
	var x := Vector3(axis.x,0,axis.y)*(2.0*(r+half+7.0))
	var y := Vector3(-axis.y,0,axis.x)*(2.0*(r+7.0))
	var style: int = 0 if p.state.get("dim",false) else p.number
	var seed := fposmod(at.dot(Vector2(.017,.021)),TAU) if style in [83,87] else 0.0
	_paint(p,p.at(at,-2.0),x,y,Vector4(r,half,inner,style),Vector4(age,p.phase,opacity*p.alpha,seed))


static func _cell(tex: Texture2D, frame: int) -> AtlasTexture:
	if not _frames.has(tex):
		var cols := 8 if tex == ACID or tex == SPRAY else 6
		var size := tex.get_size()/Vector2(cols,24.0/cols)
		var cells: Array[AtlasTexture] = []
		for i in (CHIPS.size() if tex == VIAL else 24):
			var crop := AtlasTexture.new()
			crop.atlas = tex
			var corner := Vector2(i%cols,floori(float(i)/cols))*size
			# Cut the horizontal pool baseline off the upright steam and spray.
			if tex == VIAL: crop.region = CHIPS[i]
			elif tex == ACID: crop.region = Rect2(corner+Vector2(25,33),Vector2(90,32))
			elif tex == SPRAY: crop.region = Rect2(corner+Vector2(5,12),Vector2(120,42))
			else: crop.region = Rect2(corner,size)
			crop.filter_clip = true
			cells.append(crop)
		_frames[tex] = cells
	return _frames[tex][clampi(frame,0,23)]


static func _sprite(p, tex: Texture2D, frame: int, at: Vector2, lift: float, w: float, h: float, opacity: float, angle := 0.0) -> void:
	if opacity <= .01: return
	var crop := _cell(tex,frame)
	var x: Vector3 = p.right*cos(angle)+p.down*sin(angle)
	var y: Vector3 = p.down*cos(angle)-p.right*sin(angle)
	p.quad(0,p.at(at,lift),x*(64.0*w/crop.get_width()),y*(64.0*h/crop.get_height()),opacity,0,GLASS if tex==VIAL else LIME,crop)


static func _spray(p, at: Vector2, age: float, size: float, opacity: float, lift := 0.0, duration := .32, tex: Texture2D = SPRAY) -> void:
	if age < 0.0 or age >= duration: return
	var t := age/duration
	var h := size*(.68 if tex==CROWN else .48)
	var height := h*(.22 if tex==CROWN else .45)
	_sprite(p,tex,1+floori(t*16),at,lift+height,size,h,opacity*(1.0-smoothstep(.47,1.0,t)))


static func _drop(p, at: Vector2, lift: float, t: float, size: float, opacity: float, angle := 0.0) -> void:
	if opacity <= .01: return
	var x: Vector3 = p.right*cos(angle)+p.down*sin(angle)
	var y: Vector3 = p.down*cos(angle)-p.right*sin(angle)
	var speed := absf(2.0*t-1.0)
	var stretch := 1.0+.95*speed*speed
	var w := size/sqrt(stretch)
	var h := size*stretch
	_paint(p,p.at(at,lift),x*w,y*h,Vector4(0,0,0,DROP),Vector4(0,0,opacity*p.alpha,0))


# A handful of heavy globs clear the breaking glass and fall back into the
# expanding film. The small line, ring and leak have their own splash paths.
static func _spatter(p, at: Vector2, age: float, r: float) -> void:
	if age >= .58: return
	var scale := clampf(r/100.0,.56,1.25)
	for i in (3 if p.number == 83 else 6):
		var flight := .25+.03*((i*5)%6)
		var t := age/flight
		var axis := Vector2.from_angle(.28+i*2.40)
		var span := r*(.63+.078*(i%5))
		var height := (32.0+9.0*((i*2)%5))*scale
		var spot := at+axis*span*minf(t,1.0)
		if t >= 1.0:
			var landed := (age-flight)/.18
			if landed < 1.0 and p.number != 83:
				var diameter := 32.0*scale
				_paint(p,p.at(spot,0),Vector3.RIGHT*diameter,Vector3.BACK*diameter,
					Vector4(0,0,0,LANDING),Vector4(landed,0,p.alpha,i*1.76))
			continue
		var velocity := Vector3(axis.x*span,4.0*height*(1.0-2.0*t),axis.y*span)
		var angle := atan2(-velocity.dot(p.right),velocity.dot(p.down))
		var w := (8.0+2.0*(i%3))*scale
		_drop(p,spot,height*4.0*t*(1.0-t),t,w,1.0-smoothstep(.89,1.0,t),angle)


static func _simmer(p, at: Vector2, r: float, age: float, fade: float) -> void:
	if age <= .14 or fade <= .01: return
	var opacity: float = fade*smoothstep(.14,.38,age)*p.alpha
	for i in 5:
		var cycle := (age-.14)*(.86+i*.09)+i*.41
		var t := fposmod(cycle,1.0)
		var theta := i*TAU/5.0+.6+.31*sin(i*3.72+floorf(cycle)*4.92)
		var site := at+Vector2.from_angle(theta)*r*(.61+.15*cos(i*3.1+floorf(cycle)*2.27))
		var unit := minf(r*.017,1.84)*(1.0+.16*cos(3.8*i))
		_paint(p,p.at(site,unit*11.2),p.right*24.0*unit,p.down*32.0*unit,
			Vector4(0,0,0,VENT),Vector4(t,0,opacity,i*2.54))


static func _break(p, at: Vector2, age: float, size: float, lift := 0.0) -> void:
	if age >= .34: return
	_spray(p,at,age,size*.92,.65,lift,.28,CROWN)
	for i in CHIPS.size():
		var t := clampf(age/(.22+.04*i),0,1)
		if t >= 1: continue
		var chip: Vector2 = CHIPS[i].size*.63*p.body_scale
		var spot := at+Vector2.from_angle(i*2.4-.3)*(12.0+i*6.0+size*.16)*t
		var z := lerpf(lift+7.0,0.0,t)+4*t*(1.0-t)*(32.0-i*7.0)
		_sprite(p,VIAL,i,spot,z,chip.x,chip.y,1.0-smoothstep(.65,1.0,t),i+t*(5.0-i))


static func _rim(p, fade: float) -> void:
	# Small crests trace the moving band. No bubbles stay behind in the hole.
	var radius: float = (p.radius+float(p.state.get("inner",0.0)))*.5
	for i in 3:
		var t := fposmod(p.age*1.9+.37*i,1.0)
		var angle: float = p.age*1.83+i*2.1
		var spot: Vector2 = p.position+Vector2.from_angle(angle)*radius
		_spray(p,spot,t,minf(70.0,radius*.74),fade,.0,.76)


static func _boil(p, age: float, fade: float) -> void:
	for i in 3:
		var t := fposmod(age*2.55+i*.37,1.0)
		var site: Vector2 = p.position+Vector2.from_angle(i*2.32+.4)*p.radius*(.36+.1*i)
		var w: float = p.radius*(.94-.11*i)
		_sprite(p,ACID,(floori(age*32)+7*i)%24,site,w*.17,w,w*.36,fade)
		_spray(p,site,t,w,fade,0,.85,CROWN)
		_drop(p,site+Vector2.RIGHT*(i-1)*w*.26*t,4*t*(1-t)*w*.69,t,13.0,fade)


static func _leak(p, fade: float) -> void:
	var r: float = p.state.extent*.48
	_break(p,p.state.goal,p.age,76.0,31.0)
	for drop in p.state.get("drops",[]):
		var age: float = p.age-drop.land
		if age < 0:
			var t := clampf((p.age-drop.start)/(drop.land-drop.start),0,1)
			_drop(p,Vector2(drop.source).lerp(drop.at,t),38*(1.0-t*t),t,15.0,fade)
		else:
			var opacity := fade*smoothstep(0.0,.24,drop.end-p.age)
			_film(p,drop.at,r,age,opacity)
			_spray(p,drop.at,age,r*1.52,opacity)


static func _fountain(p, at: Vector2, r: float, age: float) -> void:
	if age < 0.0 or age > FLIGHT+.28: return
	_spray(p,at,age,clampf(r*1.18,105,172),1.0,0,FLIGHT,CROWN)
	# Place the streams in six vertical planes. A slight turn relative to
	# the screen keeps even the front and back arcs from collapsing edge-on.
	var heading := Vector2(p.right.x,p.right.z).angle()
	var center: Vector3 = p.at(at,0)
	for i in 6:
		var axis := Vector2.from_angle(heading+i*TAU/6.0+.10*sin(i*3.8))
		var end := at+axis*r*(.90+.06*sin(i*4.9))
		if age >= FLIGHT:
			_spray(p,end,age-FLIGHT,clampf(r*(.66+.1*(i%2)),60.0,114.0),1.0,0,.28,CROWN)
			continue
		var path: Vector3 = p.at(end,0)-center
		var height := clampf(r*.63,55,96)*(1.0+.19*cos(i*3.2))
		var span := path.length()
		var width := clampf(r*.076,7,11)
		var middle: Vector3 = center+path*.5-p.down*height*.5
		var clock := Vector4(age/FLIGHT,p.alpha,i,0)
		_paint(p,middle,path*(1.0+width*2.0/span),p.down*(height+width*2.0),Vector4(span,height,width,JET),clock)
