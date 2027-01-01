extends RefCounted
## PixelFX sparks, glints and chips use the project atlas (art/vfx/family/NOTICE.md).
## Upright facets attach at the ground contact; moving cracks use the XZ plane.
const HD := preload("res://shaders/distillery_crystal.gdshader")
const FLAT := preload("res://shaders/distillery_crystal_canvas.gdshader")
const PLANE := preload("res://art/vfx/family/crystal/stone_fault.png")
enum Surface { SPIRE, RAY, WAVE, HALO, SEAM, ECHO, NEEDLE }

static func _draw(p, mode: int, center: Vector3, x: Vector3, y: Vector3, t: float, a: float) -> void:
	if a<.015: return
	var slot: int = p.cursor
	p.quad(0,center,x*(64.0/PLANE.get_width()),y*(64.0/PLANE.get_height()),a,0,Color.WHITE,PLANE)
	if slot==p.cursor: return
	var sprite = p.sprites[slot]
	var mat: ShaderMaterial = sprite.get_meta(&"crystal_surface") if sprite.has_meta(&"crystal_surface") else null
	if not mat:
		mat = ShaderMaterial.new()
		mat.shader = HD if p.world else FLAT
		sprite.set_meta(&"crystal_surface",mat)
	var priority := -1 if mode>=Surface.WAVE and mode!=Surface.NEEDLE else mini(3+slot,31)
	if p.world:
		if mat.render_priority!=priority: mat.render_priority = priority
		if sprite.material_override!=mat: sprite.material_override = mat
	elif sprite.material!=mat:
		sprite.material = mat
	mat.set_shader_parameter(&"shape",mode)
	mat.set_shader_parameter(&"paint",Vector4(t,a*p.alpha,x.length(),y.length()))

static func _ring(p, center: Vector2, radius: float, t: float, fade: float, halo := false) -> void:
	var size := radius*2.43
	_draw(p,Surface.HALO if halo else Surface.WAVE,p.at(center,0),Vector3.RIGHT*size,Vector3.BACK*size,t,fade)

static func _seam(p, a: Vector2, b: Vector2, t: float, opacity: float, echo_width := 0.0) -> void:
	var x: Vector3 = p.at(b,0)-p.at(a,0)
	if x.length_squared()<1.0: return
	var width: float = echo_width if echo_width>0. else 36.*p.body_scale
	var y := Vector3(-x.z,0,x.x).normalized()*width
	var span := x+x.normalized()*width if echo_width>0. else x
	_draw(p,Surface.ECHO if echo_width>0. else Surface.SEAM,p.at(a,0)+x*.5,span,y,t,opacity)

static func _spire(p, point: Vector2, time: float, span: float, lift: float, tilt: float) -> void:
	if time<0.0 or time>.33: return
	var a := (1.0-smoothstep(.155,.33,time))
	var rise := (.08+smoothstep(0,.067,time)*1.11-.19*smoothstep(.067,.135,time))*a
	var broad: bool = p.number==103 and span>40*p.body_scale
	var up: Vector3 = (p.right*tilt-p.down)*rise*lift*(1.0 if broad else 1.14)
	var foot: Vector3 = p.at(point,-.9)
	var width := span*(1.0 if broad else .55)*(.71+.29*rise)
	_draw(p,Surface.SPIRE if broad else Surface.NEEDLE,foot+up*.48,p.right*width,-up,time/.33,sqrt(a))

static func _spikes(p) -> void:
	var s: Dictionary = p.state
	var t: float = p.age
	var r: float = s.extent
	var n: int = p.number
	var v: Array = s.points
	# Radius already includes the size rune. Remove it before the native
	# power curve so the facets and their contact seam scale identically.
	var scale: float = p.body_scale
	var k := clampf(sqrt(float(s.power))*sqrt(r/(51.2*scale)),.8,1.65)*scale
	var tilt := clampf(float(p.direction.x)*.32,-.32,.32)
	if n==103:
		if t<.09:
			_ring(p,p.position,r*.8,t,.53)
			return
		_ring(p,p.position,r*(.50+.39*smoothstep(.09,.25,t)),t,1.0-smoothstep(.12,.39,t))
		_spire(p,p.position,t-.083,61*k,100*k,tilt*.31)
		for i in [-1,1]:
			_spire(p,p.position+Vector2(i*17*k,4),t-.113,24*k,47*k,i*.43)
		return
	if n==109:
		if s.dim:
			p.alpha = .94
			_ring(p,p.position,r*.42,t,.8)
			p.stamp(46,p.position,9,31*scale,0.0,1.0,.8)
			return
		var pulse := t-float(s.wake)
		var front := smoothstep(0,.14,pulse)
		_ring(p,s.foot,p.radius*(.22+.78*front),pulse,1.0-smoothstep(.14,.38,pulse))
		p.floor_stamp(18,s.foot,p.radius*(.18+.58*front),.9*(1.0-smoothstep(.06,.26,pulse)),1,0,Color("b5ecff"))
		return
	if n==106:
		for i: int in s.sites.size():
			var age := t-.13*i
			if age<-.13: break
			var site: Vector2 = s.sites[i]
			if i>0:
				var prior: Vector2 = s.sites[i-1]
				var branch := prior.lerp(site,smoothstep(-.13,0,age))
				_seam(p,prior,branch,age,1.0-smoothstep(.02,.21,age))
			if age<0: break
			_ring(p,site,p.radius*(.33+.67*smoothstep(0,.12,age)),age,1.0-smoothstep(.06,.21,age))
			_spire(p,site,age,44*k,(72-6*i)*k,tilt*.46)
		return
	if n==107:
		var trail: Array = s.get("crest",[])
		for i in trail.size():
			var back := trail.size()-i-1
			if i>0: _seam(p,trail[i-1],trail[i],t,1.0-smoothstep(.51,.69,t))
			_spire(p,trail[i],.055+back*.057+maxf(0,t-.5),29*k,48*k,tilt)
		return
	if v.size()<2: return
	var a: Vector2 = v[0]
	var b: Vector2 = v[1]
	if n==102:
		for i in 3:
			var end: Vector2 = v[2*i+1]
			_seam(p,a,end,t,1.0-smoothstep(.18,.39,t))
			_spire(p,a.lerp(end,.67),t-.018*absf(i-1),52*k,(73-13*absf(i-1))*k,tilt+.12*(i-1))
		return
	if n==105:
		_seam(p,s.origin,b,t,1.0-smoothstep(.35,.54,t))
		var u := .065+maxf(0,t-.35)*1.36
		_spire(p,b,u,48*k,65*k,tilt*1.75)
		for i in [-1,1]:
			var wing: Vector2 = b+p.direction.orthogonal()*i*r*.56-p.direction*minf(19,t*650)
			_spire(p,wing,u,29*k,39*k,tilt*.7+i*.26)
		p.floor_stamp(18,b,r*.83,.65*(1.0-smoothstep(.32,.55,t)))
		return
	if n==108: t -= float(s.wake)
	if n==110 and t>=.30:
		var progress := smoothstep(.34,.52,t)
		_seam(p,a,b,t,1.0-smoothstep(.31,.45,t))
		if t>=.34:
			_seam(p,a,b,.267+.733*progress,1.0-smoothstep(.50,.68,t),2.66*r)
		return
	_seam(p,a,b,t,1.0-smoothstep(.19,.41,t))
	var count := 5 if n==104 else clampi(roundi(a.distance_to(b)/67),2,5)
	for i in count:
		var f := (i+.5)/count
		var delay := .0 if n in [104,108] else f*.09
		var size := k*(.66 if n==104 else 1.0)
		var age := (t-delay)*(1.6 if n==110 else 1.0)
		_spire(p,a.lerp(b,f),age,38*size,(52+8*(i%2))*size,tilt)

static func _prism(p, at: Vector2, axis: Vector3, size: float, progress: float, opacity: float) -> void:
	var y: Vector3 = p.normal_axis(axis)
	var center: Vector3 = p.at(at,26)
	p.quad(3,center,axis*size*.56,y*size,opacity,0,Color.WHITE,p.EMBER)
	_draw(p,Surface.SPIRE,center+y*size*.105,axis*size*.31,y*size*.57,progress,opacity)
	p.stamp(46,at,26,size*.57,0,1,opacity)

static func _mirror(p) -> void:
	var s: Dictionary = p.state
	var n: int = p.number
	var t: float = p.age
	var v: Array = s.points
	var scale: float = p.body_scale
	var k := sqrt(float(s.power))*scale
	if n==133:
		if t<=0: return
		_ring(p,s.goal,p.radius*.87,t/.32,1.0-smoothstep(.18,.32,t),true)
		_ring(p,s.goal,p.radius*(.68+.32*smoothstep(0,.18,t)),t,.66*(1.0-smoothstep(.09,.24,t)))
		return
	if n==139:
		# The seal records the launch point. It folds inward on the firing frame.
		p.alpha = 1.0
		var charge: float = s.charge
		var release := 0.0 if s.dim else smoothstep(0,.16,t-float(s.wake))
		var extent := (24.0+59.0*charge)*(1.0-.78*release)*scale
		var light := (.56+.44*charge)*(1.0-release)
		if light>.01:
			p.floor_stamp(14,s.origin,extent*.84,light,1,0,Color("9eeeff"))
			_ring(p,s.origin,extent,charge*2.2,light,true)
			for i in 3:
				var glint: Vector2 = s.origin+Vector2.from_angle(i*TAU/3+charge*2.65)*extent
				p.stamp(46,glint,3,(15+19*charge)*scale,0,1,light)
		if s.dim: return
	if v.size()<2: return
	if n==138 and t>=.51: t -= .51
	if n==137: t -= .14
	if n==139: t -= float(s.wake)
	if n==140: t -= .36
	var progress := clampf(t/.29,0,1)
	var fade := .82 if s.dim else 1.0-smoothstep(.12,.29,t)
	if fade<.01: return
	var thick := clampf(float(s.width)*1.46,24.0*scale,49.0*scale)
	if n==132: thick = 25*k
	if n==140: thick *= 1.28
	var height := 5.0*scale if s.dim else thick*(1.04-.55*progress)
	for i in range(0,v.size()-1,2):
		var a: Vector2 = v[i]
		var b: Vector2 = v[i+1]
		if a.distance_squared_to(b)<1: continue
		if n==132: a += p.direction*minf(26.0,a.distance_to(b)*.25)
		var dir: Vector3 = p.screen_axis(b-a)
		var lateral: Vector3 = p.normal_axis(dir)
		if n not in [132,136] and (n!=135 or i==0):
			a = a.move_toward(b,minf(22.0,a.distance_to(b)*.21))
		var x: Vector3 = p.at(b,26)-p.at(a,26)
		_draw(p,Surface.RAY,p.at(a,26)+x*.5,x,lateral*height,progress,fade)
		if (n!=132 or i==2) and (n!=135 or i==0):
			_prism(p,a,dir,(48.0 if n in [134,140] else 65.0)*k,progress,fade)
		if n==136 or (n==135 and i==0):
			_prism(p,b,dir,57*k,progress,fade)
		elif not s.dim:
			p.stamp(46,b,26,31*k,0,1,fade)
		if not s.dim and progress<.66:
			var point := a.lerp(b,.12+progress*1.27)
			p.stamp(27,point,26,47*k,0,.80,fade,1,Color("e3faff"))

static func compose(p) -> void:
	if p.age<=0: return
	if p.number<111: _spikes(p)
	else: _mirror(p)

# The flare begins on the actual contact frame, independent of cast age.
# No camera shake or global freeze on mass hits.
static func impact(p, size: float) -> void:
	var u: float = p.phase
	var pos: Vector2 = p.position
	var lift := 19.0 if p.number<121 else 26.0
	var tilt := fposmod(pos.x*.17+pos.y*.037,1.1)-.55
	var fade := 1.0-smoothstep(.56,1.0,u)
	if p.number>=141 and p.number<=150:
		# The ward owns the large fracture. Only mark the struck enemy here.
		var spark := 35.0+10.0*sin(PI*u)
		p.stamp(46,pos,lift,spark,tilt,1,fade,1-p.frame,Color("c4faff"))
		if u<.46:
			p.stamp(27,pos,lift,spark,tilt,.36,1.0-u/.46,-p.frame,Color("9fdaff"))
		return
	var span := size*(1.09+.34*sin(u*PI))
	p.stamp(10,pos,lift,span,tilt,.91,fade)
	if u<.5:
		p.stamp(27,pos,lift,span*1.42,tilt,.29,1.0-u*2.0,-p.frame,Color("fff6bd"))
		p.stamp(46,pos,lift,span*.88,tilt,1.0,1.0-u*2.0,1-p.frame)
	if p.number<121 and p.radius>=30*p.body_scale:
		_ring(p,pos,p.radius*(.26+smoothstep(0,.59,u)),u,fade)
	if u>.12:
		var flight := 1.0-(1.0-u)*(1.0-u)
		for i in [-1,1]:
			var loc := pos+Vector2(i*size*.42*flight,tilt*14)
			p.stamp(44,loc,lift+size*.34*sin(PI*u)-u*12,size*.29,tilt+i*u*5,.47,fade)
