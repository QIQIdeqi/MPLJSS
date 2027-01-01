extends RefCounted
## Existing PixelFX atlas for release, streaks, ground glyphs and impact.
## See art/vfx/family/NOTICE.md for the source and licence.
const HD := preload("res://shaders/distillery_orb.gdshader")
const FLAT := preload("res://shaders/distillery_orb_canvas.gdshader")
const PLANE := preload("res://art/vfx/family/crystal/roller_glass.png")
const SPELL := preload("res://scripts/skills/ether_orb.gd")
const LILAC := Color("dea4ff")
const BLUSH := Color("ffbcef")
enum Shape { CORE, RIM, MOON, PIECE, DROP, STAR, FULL, WAKE }

static func _shape(p, shape: int, point: Vector3, size: float, angle := 0.0, height := 1.0, fade := 1.0) -> void:
	if fade<.02 or size<1.0: return
	var slot: int = p.cursor
	var x: Vector3 = p.right*cos(angle)+p.down*sin(angle)
	var y: Vector3 = p.down*cos(angle)-p.right*sin(angle)
	p.quad(0,point,x*size*(64.0/PLANE.get_width()),y*size*height*(64.0/PLANE.get_height()),fade,0,Color.WHITE,PLANE)
	if slot==p.cursor: return
	var part = p.sprites[slot]
	var mat: ShaderMaterial = part.get_meta(&"ether_glass") if part.has_meta(&"ether_glass") else null
	if not mat:
		mat = ShaderMaterial.new()
		mat.shader = HD if p.world else FLAT
		if p.world: mat.render_priority = mini(3+slot,31)
		part.set_meta(&"ether_glass",mat)
	if p.world:
		if part.material_override!=mat: part.material_override = mat
	elif part.material!=mat:
		part.material = mat
	mat.set_shader_parameter(&"ink",Vector4(shape,p.age,fade*p.alpha,size))

static func _streak(p, a: Vector2, b: Vector2, width: float, fade: float) -> void:
	var dir := a.direction_to(b)
	if dir.is_zero_approx(): return
	var shaft: Vector3 = p.at(b,24)-p.at(a,24)
	p.quad(23,p.at(a,24)+shaft*.5,shaft,p.normal_axis(p.screen_axis(dir))*width,fade)

static func compose(p) -> bool:
	var s: Dictionary = p.state
	var t: float = p.age
	var at: Vector2 = p.position
	var n: int = p.number
	if n==165 and s.get("circling",false):
		p.radius = float(s.extent)*(.29+.62*p.phase)
	if n==168 and not s.get("circling",false):
		_rain(p)
		return true
	var center: Vector3 = p.at(at,24)
	var scale: float = p.body_scale
	var direction: Vector3 = p.screen_axis(p.direction)
	var angle := atan2(direction.dot(p.down),direction.dot(p.right))
	if t<.13 and not s.get("circling",false) and not s.has("orbit_contact"):
		p.stamp(27,s.origin,24,52+t*140,angle,.44,1.0-t/.13,-p.frame,LILAC)
	if n==166 and s.has("spray"):
		var age: float = t-s.spray
		var opacity := 1.0-smoothstep(.14,SPELL.BACKWASH_TIME,age)
		for node: Vector2 in s.points:
			var delta: Vector3 = p.at(node,24)-center
			var a := atan2(delta.dot(p.down),delta.dot(p.right))
			var length := minf(delta.length(),57.0)
			_shape(p,Shape.WAKE,p.at(node,24)-delta.normalized()*length*.48,length,a,.35*scale,opacity)
			_shape(p,Shape.DROP,p.at(node,24),31*scale,a+PI,.53,opacity)
		return true
	if n==169 and s.has("mark"):
		if s.has("burst_at"): return true
		var progress := smoothstep(0,.27,t-s.mark)
		_shape(p,Shape.CORE,center,38+17*progress)
		_shape(p,Shape.RIM,center,112-68*progress,t*7,1,.81)
		return true
	if n==167 and s.has("eclipse"):
		var path: Array = s.get("trail",[])
		for i in range(maxi(1,path.size()-5),path.size()):
			_streak(p,path[i-1].at,path[i].at,19*scale,.94)
		p.floor_stamp(19,s.pivot,s.extent*1.52,.60,1,0,LILAC)
	elif n not in [162,163,164] and (not s.get("circling",false) or s.get("straight_shot",false)):
		var width: float = (2.0*p.radius if n==165 else 30.0)*scale
		var tail := minf(63,Vector2(s.origin).distance_to(at))
		if tail>3: _shape(p,Shape.WAKE,center-direction*tail*.49,tail,angle,minf(.68,width/tail),.84)
	match n:
		162:
			var span := (75.0 if s.get("circling",false) else float(p.radius)*2.58)*scale
			_shape(p,Shape.RIM,center,span,t*3)
			_shape(p,Shape.STAR,center+(p.right*cos(t*8)+p.down*sin(t*8))*span*.36,20*scale)
		163:
			var apart: float = s.get("apart",1.0)
			if s.get("circling",false): apart = 1.-smoothstep(.6,1.,p.phase)
			var spin := t*8.8
			var arm: Vector3 = p.right*cos(spin)+p.down*sin(spin)
			_shape(p,Shape.CORE,center,(17+17*(1.0-apart))*scale)
			for i in [0,1]:
				_shape(p,Shape.MOON,center+arm*(1-2*i)*apart*19*scale,49*scale,spin+i*PI)
		164:
			var press: float = s.get("press",0.0)
			if s.get("circling",false): press = smoothstep(.78,1.,p.phase)
			var width := lerpf(70,37,press)*scale
			var extent := lerpf(.59,1.23,press)
			_shape(p,Shape.DROP,center-direction*width*.415,width,angle,extent)
			if press>0.0: _shape(p,Shape.STAR,center,(24+press*13)*scale)
		_:
			var size := (2.56*float(p.radius) if n==165 else (43.0 if n==170 else 37.0))*scale
			_shape(p,Shape.CORE,center,size,t*1.5)
			if n in [165,170]:
				var offset: Vector3 = (p.right*cos(t*11)+p.down*sin(t*11))*size*.52
				_shape(p,Shape.STAR,center+offset,17*scale)
				_shape(p,Shape.STAR,center-offset,13*scale)
	return true

static func _rain(p) -> void:
	var s: Dictionary = p.state
	var t: float = p.age
	var r: float = p.radius
	var at: Vector2 = p.position if t>0 else s.origin
	var fade := 1.0-smoothstep(1.16,1.36,t)
	var grow := .45+.55*smoothstep(0,.17,t)
	p.floor_stamp(19,at,r*grow,.75*fade,1,0,LILAC)
	var pulse := fposmod(t-SPELL.RAIN_FIRST,SPELL.RAIN_STEP)
	if t>=SPELL.RAIN_FIRST:
		p.floor_stamp(14,at,r*(.18+.73*smoothstep(0,.19,pulse)),.47*(1.0-smoothstep(.08,.23,pulse)))
	for i in 6:
		var elapsed := t-i*.022
		if elapsed<0: continue
		var wave := floori(elapsed/SPELL.RAIN_STEP)
		if wave>=SPELL.RAIN_COUNT: continue
		var f := clampf((elapsed-wave*SPELL.RAIN_STEP)/SPELL.RAIN_FIRST,0,1)
		var spoke := Vector2.from_angle(i*2.4+wave*1.35)
		var dest := at+spoke*r*(.26+.12*i)
		var start: Vector3 = p.at(dest,2)
		var star: Vector3 = start+(-p.down*124.0+p.right*24.0)*(1-f*f)
		if f<1:
			p.quad(23,star-p.down*12,p.down*37,p.right*9,.76)
			_shape(p,Shape.STAR,star,(22+(i%3)*6)*p.body_scale,t*2+i)
		else:
			p.stamp(46,dest,3,34,0,1,.9,-p.frame,BLUSH)

static func impact(p, size: float) -> void:
	var u: float = p.phase
	var at: Vector2 = p.position
	var center: Vector3 = p.at(at,24)
	var fade := 1.0-smoothstep(.47,1.0,u)
	if not p.state.has("ether_tail"):
		# A small contact accent stays local even during a six-enemy rain tick.
		p.stamp(11,at,22,minf(58,size*1.16),0,1,fade)
		p.stamp(27,at,24,69,.42,.32,1.0-smoothstep(.12,.7,u),-p.frame,BLUSH)
		return
	var radius: float = p.radius
	match p.number:
		162:
			for i in 7:
				var a := i*TAU/7.0+.36
				# Let the lower arc skim the floor before the shards fade.
				var out: Vector3 = p.right*cos(a)+p.down*minf(.56,sin(a))
				var shift := radius*.94*(1.0-(1.0-u)*(1.0-u))
				var raised: Vector3 = center-p.down*14.0*smoothstep(0,.36,u)
				_shape(p,Shape.PIECE,raised+out*shift,radius*2.58,a,1,fade)
				_shape(p,Shape.STAR,raised+out*(shift+radius*.95),17+9*(i%2),a,1,fade)
		163:
			_shape(p,Shape.FULL,center,56+19*sin(u*PI),0,1,1.0-smoothstep(.27,.6,u))
			_shape(p,Shape.RIM,center,55+76*u,0,1,fade)
		164:
			var axis: Vector3 = p.screen_axis(p.direction)
			var normal: Vector3 = p.normal_axis(axis)
			for i in [-1,1]:
				_shape(p,Shape.STAR,center+normal*(i*39*u)-axis*u*27,27,u,1,fade)
			p.stamp(11,at,23,92,0,1,fade)
		165,169:
			var collapse: bool = p.number==169
			var front := smoothstep(0,.37,u)
			p.floor_stamp(19,at,radius*(.16+.84*front),fade,1,0,LILAC)
			p.stamp(11,at,20,radius*1.72,0,1,1.0-smoothstep(.25,.7,u))
			if collapse:
				var retreat := 1.0-smoothstep(.13,.83,u)
				for i in 6:
					var dir := Vector2.from_angle(TAU*i/6+.31)
					var edge := at+dir*radius*2.05*retreat
					_streak(p,edge,edge.lerp(at,.32),17,fade)
					_shape(p,Shape.STAR,p.at(edge,24),20,0,1,fade)
				_shape(p,Shape.CORE,center,39*fade)
		_:
			_shape(p,Shape.STAR,center,60*fade,u)
			_shape(p,Shape.RIM,center,radius*(1+2*u),u,1,fade)
