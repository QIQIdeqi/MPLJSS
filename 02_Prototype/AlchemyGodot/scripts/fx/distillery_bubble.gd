extends RefCounted
## Water-orb, crown, droplets and ripples from the shared PixelFX sheets.
## The attached cast and the detached rupture each own a single half of the motion.
const HD := preload("res://shaders/distillery_bubble.gdshader")
const FLAT := preload("res://shaders/distillery_bubble_canvas.gdshader")
const FILM := preload("res://art/vfx/family/tide/water_bead.png")
const ORB := 1
const CROWN := 9
const RING := 17
const BEAD := 33

static func compose(p, _form: String, points: Array) -> bool:
	var s: Dictionary = p.state
	var age: float = p.age
	var at: Vector2 = p.position
	var r: float = p.radius
	if s.get("circling",false):
		r = s.extent
		match p.number:
			72,74:
				var veil: bool = p.number==72
				p.radius = r*(1.20*p.body_scale if veil else 1.45)
				_surface(p,at,points,age,1.0,1.0,veil)
			73:
				for i in [-1,0,1]: _ball(p,at+p.direction.orthogonal()*i*r,r*.44,age)
			75:
				var rolled := r*lerpf(.34,1.15,p.phase)
				_ball(p,at,rolled,age,1.0,s.get("roll",age*15.0))
			77:
				var join := smoothstep(0,.63,p.phase)
				if join<1.:
					var offset: Vector2 = p.direction.orthogonal()*r*(1.0-join)
					_ball(p,at-offset,r*.45,age)
					_ball(p,at+offset,r*.45,age)
				else:
					var grow := smoothstep(.63,.80,p.phase)
					_ball(p,at,r*lerpf(.45,.93,grow),age,1.+.17*sin(grow*PI))
			_:
				_ball(p,at,r*.57,age)
		return true
	if age<=0: return true
	var flight := age * float(s.get("speed_ratio",1.0))
	match p.number:
		72,74:
			var veil: bool = p.number==72
			var growth := smoothstep(0,.12,flight) if veil else float(s.inflate)
			_surface(p,at,points,age,growth,1.0,veil)
		73:
			for spot in points: _ball(p,spot,r,age)
		75:
			_ball(p,at,r,age,1.0,s.roll)
		76:
			p.floor_stamp(RING,Vector2(s.origin).lerp(s.goal,.68),19.0,.78)
			_ball(p,at,r,age)
		77:
			if not points.is_empty():
				for spot in points: _ball(p,spot,s.extent*.45,age)
			else:
				_ball(p,at,r,age,1.0+sin((flight-.48)*26.0)*maxf(.0,.24-(flight-.48)))
		79:
			if s.phase==0:
				_ball(p,at,r,age)
			else:
				var base := float(s.extent)*.57
				var elapsed := float(s.reform_elapsed)
				var inflate := float(s.reform)
				# The departing droplets belong to the impact until they turn.
				if elapsed>=.18 and elapsed<.52:
					_droplets(p,at,base*p.body_scale,elapsed,true)
				if inflate>0.0:
					_ball(p,at,base*.76*inflate,elapsed,1.0+.16*sin(inflate*TAU))
		_:
			if p.number==80: p.alpha = .80
			var wobble := 1.0+.10*sin(age*22) if s.has("wake") else 1.0
			_ball(p,at,r,age,wobble)
	return true

static func _ball(p, at: Vector2, radius: float, age: float, squash := 1.0, roll := 0.0, flash := false) -> void:
	# Anchored ground and trigger bubbles already use the cast's area.
	if p.number not in [74,80]: radius *= p.body_scale
	var rolling: bool = p.number==75
	var ratio := 1.0/squash
	var lift := 21.0+radius*.56+2.8*sin(age*5.0)
	if rolling:
		# Sprite is billboarded. Its lower rim is a projected radius below the
		# centre. Keep the contact patch in the ground plane at every scale.
		p.floor_stamp(RING,at,radius*.77,.68,.74,p.direction.angle())
		# Anchor in screen space to keep the rim tangent on steep camera pitches.
		var center: Vector3 = p.at(at,-4.0)-p.down*radius*ratio
		var turn := roll*(-1.0 if p.direction.x<0 else 1.0)
		var a: Vector3 = p.right*radius*3.12*squash
		var b: Vector3 = p.down*radius*3.12*ratio
		p.quad(ORB,center,a*cos(turn)+b*sin(turn),b*cos(turn)-a*sin(turn),.98,0,Color(1.6,1.38,1.2) if flash else Color.WHITE)
		return
	var span := radius*3.12
	p.stamp(ORB,at,lift,span*squash,0,ratio/squash,.97,0,Color(1.72,1.38,1.20) if flash else Color.WHITE)
	if not flash and radius>15.0:
		p.stamp(BEAD,at+Vector2(-radius*.48,0),lift+radius*.44,radius*.49,0,1.0,.97)

# A continuous membrane in the ground plane, with a raised lip. It stays
# legible even when the player aims directly towards the camera.
static func _surface(p, at: Vector2, points: Array, age: float, growth: float, fade: float, veil: bool) -> void:
	if fade<.01 or growth<.01: return
	var axis: Vector2 = p.direction
	var span: float = p.radius
	var depth: float = p.state.extent*.50
	if veil and points.size()==2:
		axis = Vector2(points[0]).direction_to(points[1])
		span = Vector2(points[0]).distance_to(points[1])*.5
		at = (Vector2(points[0])+Vector2(points[1]))*.5
		depth = 16.5
	elif veil and p.state.get("circling",false):
		axis = axis.orthogonal()
		depth = 16.5
	span *= .18+.82*growth
	depth *= .35+.65*growth
	# Both the live and the detached film retain scaled endpoints. Only
	# the transverse dimensions still need the cast's original multiplier.
	var scale := float(p.state.get("body_scale",1.0)) if veil else 1.0
	if veil: depth *= scale
	var x := Vector3(axis.x,0,axis.y)*span
	var y := Vector3(-axis.y,0,axis.x)*depth
	var rise: float = (10.0*scale if veil else 4.0)*growth
	if veil:
		# Choose the normal pointing down-screen, to avoid edge-on collapse.
		if y.dot(p.down)<0: y = -y
		y -= Vector3.UP*rise
	var slot: int = p.cursor
	p.quad(0,p.at(at,rise),x*(128.0/FILM.get_width()),y*(128.0/FILM.get_height()),1.0,0,Color.WHITE,FILM)
	if slot==p.cursor: return
	var sprite = p.sprites[slot]
	var mat: ShaderMaterial = sprite.get_meta(&"bubble_film") if sprite.has_meta(&"bubble_film") else null
	if mat==null:
		mat = ShaderMaterial.new()
		mat.shader = HD if p.world else FLAT
		mat.render_priority = 1
		sprite.set_meta(&"bubble_film",mat)
	if p.world: sprite.material_override = mat
	else: sprite.material = mat
	mat.set_shader_parameter(&"film",Vector4(span,depth,age,fade*p.alpha))
	mat.set_shader_parameter(&"veil",veil)
	if not veil:
		# A low, swelling dome. The smaller beads wander inside the lip.
		for i in 3:
			var offset := .63*sin(age*2.2+i*2.0)
			var spot: Vector2 = at+axis*span*offset+axis.orthogonal()*depth*.38*cos(age*2.2+i*2.0)
			p.stamp(BEAD,spot,rise+3.0,(11.0+5.0*i)*growth,0,.82,fade*.84,i)
		return
	for signum in [-1,1]:
		var end: Vector2 = at+axis*signum*span*.94
		p.stamp(ORB,end,rise+4.0,23.0*growth*scale,0,1.0,fade,-signum*3)
		var bead: Vector2 = at+axis*signum*span*(.56+.12*sin(age*4.3))
		p.stamp(BEAD,bead,rise+depth*.46,14.0*growth*scale,0,.96,fade,signum*3)

static func impact(p) -> void:
	var s: Dictionary = p.state
	var center: Vector2 = p.position
	var elapsed: float = p.age
	var time: float = s.age+elapsed
	var r: float = p.radius
	var skin := 1.0-smoothstep(.040,.112,elapsed)
	var backflow: bool = p.number==79 and s.phase==0
	if p.number in [72,74]:
		var shrink := 1.0-smoothstep(.0,.16,elapsed)
		_surface(p,center,s.points,time,shrink,shrink,p.number==72)
		center = center.lerp(s.contact,.52)
		r = float(s.extent)*.62
	elif skin>0.0:
		p.alpha = skin
		_ball(p,center,r,time,1.0+.26*sin(clampf(elapsed/.115,0,1)*PI),s.roll,true)
		p.alpha = 1.0
	var u := clampf((elapsed-.044)/.366,0.0,1.0)
	if u>0:
		var radius := clampf(r*1.62,33.0,79.0)
		var fade := 1.0-smoothstep(.68,1.0,u)
		var splash := radius*(1.8+.42*smoothstep(0,.34,u))
		p.stamp(CROWN,center,17.0+radius*.21,splash,0,.94,fade,floori(u*11.99)-p.frame)
		p.floor_stamp(RING,center,radius*(.35+.85*sqrt(u)),fade*.86)
	if not backflow or elapsed<.18:
		_droplets(p,center,r,elapsed,backflow)

static func _droplets(p, at: Vector2, r: float, elapsed: float, backflow: bool) -> void:
	var u := clampf((elapsed-.05)/.33,0,1)
	if u<=0: return
	var retract := smoothstep(.18,.52,elapsed)
	for i in 7:
		var dir := Vector2.from_angle(i*TAU/7.0+.22)
		var travel := 1.0-(1.0-u)**2
		var height := lerpf(23.0,1.0,u)+sin(u*PI)*(26.0+6.0*(i%3))
		var fade := 1.0-smoothstep(.60,1.0,u)
		if backflow:
			travel = minf(.84,travel*1.33)*(1.0-retract)
			height = lerpf(height,34.0,retract)
			fade = 1.0-retract*retract
		var point: Vector2 = at+(dir+p.direction*.32)*travel*r*(1.45+.26*(i%3))
		p.stamp(BEAD,point,height,13.0+3.0*(i%3),0,1.13,fade,i)
