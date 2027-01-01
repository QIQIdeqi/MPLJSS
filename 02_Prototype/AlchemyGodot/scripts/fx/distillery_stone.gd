extends RefCounted
## PixelFX ground rings, chips and crystalline bursts use the existing atlas
## and its original licence (art/vfx/family/NOTICE.md).
const HD := preload("res://shaders/distillery_stone.gdshader")
const FLAT := preload("res://shaders/distillery_stone_canvas.gdshader")
const PLANE := preload("res://art/vfx/family/crystal/roller_glass.png")

static func compose(p) -> bool:
	var s: Dictionary = p.state
	var origin: Vector2 = p.position
	var radius: float = p.radius
	var at: float = p.age
	var spin: float = s.get("roll",0.0)
	if p.direction.x<0: spin = -spin
	if s.get("circling",false):
		var turn := float(s.get("roll",p.phase*TAU*3.0))
		var signum := -1.0 if p.direction.x<0 else 1.0
		var r := float(s.extent)
		match p.number:
			112: _rock(p,origin,r*1.15,0,turn*signum)
			113:
				var flip := fposmod(turn*.25,1.0)
				var angle := (floorf(turn*.25)+smoothstep(.03,.94,flip))*PI*.5
				_rock(p,origin,r*.88,88.0*flip*(1.0-flip),angle*signum)
			114:
				for i in [-1,0,1]:
					_rock(p,origin+p.direction.orthogonal()*i*r,r*.44,0,(turn+i*2.3)*signum,.74)
			116:
				var crest := .5-.5*cos(turn*1.7)
				_rock(p,origin,r*(.77+.46*crest),10.0*crest,turn*signum)
			117: _rock(p,origin,r*.8*(1.30-.82*p.phase),0,turn*signum)
			_: _rock(p,origin,r*.80,0,turn*signum)
		return true
	if at<=0.0: return true
	if p.number==114:
		for i in s.points.size():
			_rock(p,s.points[i],radius,0.0,spin+i*2.3,.74)
		return true
	if p.number==118 and s.get("dim",false):
		p.alpha = .83
		p.floor_stamp(18,origin,radius*1.22,.96)
		_rock(p,origin,radius,0.0,at*5.0)
		return true
	var distance := float(s.get("distance",0.0))
	var dir: Vector2 = p.direction
	match p.number:
		115:
			if s.has("fork"):
				_fork(p)
				return true
		116:
			# A receding crest of smaller rocks. Their soles and the main
			# body's sole are independently projected onto the terrain.
			for i in range(3,0,-1):
				var age := distance-29.0*i
				if age<=0.0: continue
				var offset := origin-dir*29.0*i
				var lift := 15.0-14.0*cos(age*TAU/132.0)
				var size := (32.0-i*6.0)*smoothstep(0.0,22.0,age)
				if size>1.0:
					p.stamp(37,offset,size*.31,size*2.9,0.0,.83,.75,i*4)
					_rock(p,offset,size,lift,spin-i)
		119:
			if s.has("launch"):
				_rebound(p,spin)
				return true
	# A short spray at the trailing corner follows the travelled distance.
	if p.number!=113 and p.height<15.0:
		for i in (5 if p.number==117 else 2):
			var t := fposmod(distance/79.0+i*.38,1.0)
			var pos := origin-dir*minf(distance,radius*(.56+1.53*t))
			pos += dir.orthogonal()*radius*(.57+.4*t)*(-1 if i%2==0 else 1)
			var chip := 26.0 if p.number==117 else 17.0
			p.stamp(36,pos,4.0*t*(1.0-t)*(12.0+i*4.0),chip*(1.0-.45*t),i+spin,.82,1.0-t)
	_rock(p,origin,radius,p.height,spin)
	return true

static func _fork(p) -> void:
	var s: Dictionary = p.state
	var span := maxf(0.0,s.distance-s.reach*.4)
	var flash := 1.0-smoothstep(0.0,76.0,span)
	if flash>0:
		p.stamp(27,s.fork,s.extent*.66,s.extent*3.9,PI*.5,.17,flash,-p.frame,Color("cafffb"))
		p.stamp(46,s.fork,s.extent*.6,s.extent*1.7,0,1.0,flash,1-p.frame)
	for branch in s.branches:
		var dir: Vector2 = branch.dir
		var pos: Vector2 = branch.pos
		var size: float = branch.radius
		var spin: float = (s.roll+span/size)*(-1.0 if dir.x<0.0 else 1.0)
		var t := fposmod(span/58.0+dir.angle(),1.0)
		var behind := pos-dir*minf(span,size*(.73+2.3*t))
		behind += dir.orthogonal()*(t-.5)*size
		p.stamp(36,behind,40.0*t*(1.0-t),size*.91,spin,.79,1.0-t)
		_rock(p,pos,size,0.0,spin)

static func _rebound(p, spin: float) -> void:
	var s: Dictionary = p.state
	var dir: Vector2 = p.direction
	var radius: float = p.radius
	var scuff := clampf((p.age-s.wake)/.19,0.0,1.0)
	if scuff<1.0:
		for i in [-1,1]:
			var chip: Vector2 = s.launch-dir*radius*scuff+dir.orthogonal()*i*radius*(.45+scuff)
			p.stamp(36,chip,66.0*scuff*(1.0-scuff),radius*.8,i*scuff*5.0,.75,1.0-scuff)
	_rock(p,p.position,radius,p.height,spin,1.0-.13*s.sink)

# Keep the visible lower rim above the sampled floor even with an oblique HD
# camera. A cube's support height grows as it tips onto a corner.
static func _rock(p, at: Vector2, radius: float, lift: float, spin: float, stretch := 1.0) -> void:
	radius *= p.body_scale
	var foot: Vector3 = p.at(at,-4.0)
	var shadow := radius*(1.0-.005*lift)
	_facet(p,foot,shadow,0.0,.48,0.0,.59,true)
	var extent := absf(cos(spin))+absf(sin(spin)) if p.number==113 else 1.0
	var center: Vector3 = foot-p.down*(radius*extent*stretch+lift)
	_facet(p,center,radius,spin,stretch,0.0,1.0)

# One shader material per pooled slot. Using the whole texture gives both
# Sprite3D and Sprite2D the same 0..1 coordinates without a second atlas.
static func _facet(p, center: Vector3, r: float, spin: float, stretch: float, piece: float, fade: float, shadow := false) -> void:
	var diameter := r*(2.88 if p.number==113 else 2.08)
	var x: Vector3 = Vector3.RIGHT if shadow else p.right
	var y: Vector3 = Vector3.BACK if shadow else p.down
	var slot: int = p.cursor
	p.quad(0,center,x*diameter*(64.0/PLANE.get_width()),
			y*diameter*stretch*(64.0/PLANE.get_height()),fade,0,Color.WHITE,PLANE)
	if slot==p.cursor: return
	var sprite = p.sprites[slot]
	var mat: ShaderMaterial = sprite.get_meta(&"stone") if sprite.has_meta(&"stone") else null
	if mat==null:
		mat = ShaderMaterial.new()
		mat.shader = HD if p.world else FLAT
		mat.render_priority = mini(3+slot,32)
		sprite.set_meta(&"stone",mat)
	if p.world:
		if sprite.material_override!=mat: sprite.material_override = mat
	elif sprite.material!=mat: sprite.material = mat
	mat.set_shader_parameter(&"pose",Vector4(r,cos(spin),sin(spin),p.alpha*fade))
	mat.set_shader_parameter(&"kind",0 if shadow else p.number)
	mat.set_shader_parameter(&"half_sign",piece)

static func impact(p) -> void:
	var progress: float = p.phase
	var at: Vector2 = p.position
	var r: float = p.state.core
	var spin: float = p.state.roll*(-1.0 if p.direction.x<0 else 1.0)
	var axis: Vector3 = p.right*cos(spin)+p.down*sin(spin)
	axis = axis.lerp(p.right*(-1.0 if cos(spin)<0 else 1.0),.48).normalized()
	var separation := 1.0-pow(1.0-progress,3.0)
	var fade := 1.0-smoothstep(.55,.94,progress)
	p.floor_stamp(18,at,p.radius*(.32+.86*separation),fade)
	p.stamp(6,at,r*.84,p.radius*2.08,0.0,1.04,fade)
	if progress<.41:
		p.stamp(8,at,r*.8,p.radius*1.46,0.0,1.0,1.0-progress/.41)
	if p.number==119:
		# Carry the last airborne pose into the impact before it crumbles.
		var crush := smoothstep(0.0,.27,progress)
		if crush<1.0: _rock(p,at,r*(1.0-.68*crush),0.0,spin,.82-.58*crush)
	else:
		var lift := r*(1.0-progress)+4.0*progress*(1.0-progress)*60.0
		for side in [-1,1]:
			var half_size := r*(1.0-progress*.69)
			var offset: Vector3 = axis*side*separation*r*1.4
			var center: Vector3 = p.at(at,-4.0)+offset-p.down*maxf(lift,half_size+offset.dot(p.down))
			_facet(p,center,half_size,spin+side*progress*3.1,1.0,side,fade)
	for i in 8:
		var t := clampf(progress*(1.0+.08*(i%4)),0,1)
		var dir := Vector2.from_angle(i*TAU/8.0+.24)
		var point: Vector2 = at+dir*p.radius*(.09+(.76+.16*(i%2))*t)
		var height := 4.0*t*(1.0-t)*(38.0+12.0*(i%3))
		p.stamp(36,point,height,22.0+5.0*(i%3),i+t*7.0,.61,1.0-t*t)
	if progress<.35:
		p.stamp(27,at,r*.91,r*4.6,spin+PI*.5,.14,1.0-progress/.35,-p.frame,Color("fff5a2"))
