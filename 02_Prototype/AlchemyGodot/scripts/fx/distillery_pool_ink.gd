extends RefCounted
## Mist beds use the same footprints as combat. Keep the original #91 bank
## and its PixelFX vapour animation as the common visual reference.
const MIST := preload("res://art/vfx/family/tide/mist_zone.png")
const CLOUD := preload("res://art/vfx/family/tide/water_vapour.png")
const HD := preload("res://shaders/acid_pixelfx_range.gdshader")
const CANVAS := preload("res://shaders/acid_pixelfx_canvas.gdshader")
const FOG := Color(.82,.95,1.0)
static var _frames := {}

static func compose(p) -> bool:
	var s: Dictionary = p.state
	if s.get("form","") == "bottle" or float(s.get("elapsed",0.0)) < float(s.get("travel",0.0)):
		return false
	var fade := smoothstep(0.0,.2,float(s.get("left",1.0)))
	var time: float = p.age - float(s.get("wake",0.0))
	var points: Array = s.get("points",[])
	match p.number:
		92,93,97:
			for i in range(1,points.size(),2):
				_lane(p,points[i-1],points[i],fade)
		96:
			# Thin out overlapping patches without dropping the head of the trail.
			var prev := Vector2.INF
			for i in range(points.size()-1,-1,-1):
				var spot: Vector2 = points[i]
				if prev.distance_to(spot) < p.radius*.55: continue
				var life := 1.0 if i==points.size()-1 else 1.0-smoothstep(1.30,1.74,p.age-s.trail[i].time)
				_bed(p,spot,p.radius,fade*life*.78)
				_puff(p,spot,p.radius,fposmod((p.age-s.trail[i].time)*.73+.31,1.0),fade*life)
				prev = spot
		_:
			if p.number == 100:
				fade *= 1.0-smoothstep(.29,.37,p.phase) + smoothstep(.60,.67,p.phase)
				if p.phase >= .60: time -= .60*s.duration
			if not s.has("bank_gone"): _fog(p,p.position,time,fade)
			if p.number == 99:
				for spot: Vector2 in points:
					_bed(p,spot,s.wisp_radius,fade*.82)
					_puff(p,spot,s.wisp_radius*1.42,.5+.28*sin(p.age*6.0),fade)
			elif p.number==95:
				_puff(p,p.position+Vector2(s.axis).orthogonal()*p.radius*cos(p.phase*TAU)*.48,p.radius*1.35,.5,fade)
			elif p.number==98 and s.has("wake") and time<.48:
				for i in 6:
					var a := clampf(time/.48,0.0,1.0)
					_puff(p,p.position+Vector2.from_angle(i*TAU/6)*p.radius*.82*sqrt(a),p.radius*.84,a,fade)
	return true

static func _bed(p, at: Vector2, r: float, opacity: float, axis := Vector2.RIGHT, half := 0.0) -> void:
	if opacity <= .01 or r < .01: return
	var tex: Texture2D = MIST
	var x := Vector3(axis.x,0,axis.y) * (128.0*(r+half)/tex.get_width())
	var y := Vector3(-axis.y,0,axis.x) * (128.0*r/tex.get_height())
	var slot: int = p.cursor
	p.quad(0,p.at(at,-2.0),x,y,1.0,0,Color.WHITE,tex)
	if p.cursor == slot: return
	var sprite = p.sprites[slot]
	var mat: ShaderMaterial
	if sprite.has_meta(&"pool_film"):
		mat = sprite.get_meta(&"pool_film")
	else:
		mat = ShaderMaterial.new()
		mat.shader = HD if p.world else CANVAS
		mat.render_priority = -2
		sprite.set_meta(&"pool_film",mat)
	if p.world:
		if sprite.material_override != mat: sprite.material_override = mat
	elif sprite.material != mat: sprite.material = mat
	mat.set_shader_parameter(&"atlas",tex)
	mat.set_shader_parameter(&"mist",true)
	mat.set_shader_parameter(&"lane",half/r)
	mat.set_shader_parameter(&"age",p.age)
	mat.set_shader_parameter(&"atlas_frame",floori(p.age*15)%24)
	mat.set_shader_parameter(&"strength",opacity*p.alpha)

static func _card(p, tex: Texture2D, frame: int, at: Vector2, lift: float, w: float, h: float, alpha: float, tint := Color.WHITE) -> void:
	if alpha <= .01: return
	if not _frames.has(tex):
		var cols := 6
		var size := tex.get_size() / Vector2(cols,24.0/cols)
		var cells: Array[AtlasTexture] = []
		for i in 24:
			var crop := AtlasTexture.new()
			crop.atlas = tex
			var corner := Vector2(i%cols,floori(float(i)/cols))*size
			crop.region = Rect2(corner,size)
			crop.filter_clip = true
			cells.append(crop)
		_frames[tex] = cells
	var cell: AtlasTexture = _frames[tex][clampi(frame,0,23)]
	p.quad(0,p.at(at,lift),p.right*(64.0*w/cell.get_width()),p.down*(64.0*h/cell.get_height()),alpha,0,tint,cell)

static func _puff(p, at: Vector2, size: float, phase: float, fade: float) -> void:
	_card(p,CLOUD,floori(phase*24),at,4.0+phase*7.0,size,size*.36,sin(phase*PI)*fade*.65,FOG)

static func _fog(p, at: Vector2, time: float, fade: float) -> void:
	var r: float = p.radius
	_bed(p,at,r,fade)
	if p.state.get("dim",false): return
	for i in 3:
		var a := fposmod(time*.74+i*.34,1.0)
		var site := at+Vector2(a-.5,(i-1)*.41)*r
		_puff(p,site,r,a,fade*(1.4 if p.number==94 else 1.0))
		if time < .45:
			var opening := clampf(time/.45,0,1)
			var dir := Vector2.from_angle(i*TAU/3.0)
			_puff(p,at+dir*r*opening*.44,r,opening,fade)

static func _lane(p, a: Vector2, b: Vector2, fade: float) -> void:
	var span := a.distance_to(b)
	var axis := a.direction_to(b) if span>.01 else Vector2.RIGHT
	var width: float = p.width
	_bed(p,(a+b)*.5,width*.5,fade,axis,span*.5)
	var count := clampi(ceili(span/60.0),2,10)
	for i in count:
		var along := (i+.5)/count
		var phase := fposmod(p.age*.76+i*.36,1.0)
		if p.number == 97:
			# Plumes travel out along both banks. Leave the path readable.
			along = fposmod(along+p.age*.43,1.0)
			for signum in [-1,1]:
				var site: Vector2 = a.lerp(b,along)+axis.orthogonal()*width*.32*signum
				_puff(p,site,width*.93,phase,fade)
		else:
			_puff(p,a.lerp(b,along),width*1.32,phase,fade*(1.25 if p.number==92 else .92))
