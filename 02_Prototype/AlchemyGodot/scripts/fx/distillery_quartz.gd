extends RefCounted
## Quartz cuts share the combat sweep endpoints in both views. Glints, trails
## and seals use the PixelFX sheets credited in art/vfx/distillery/NOTICE.md.
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
# Ink, shadow, violet and sky faces, polished bevels, reflected pink.
const PALETTE := [
	Color.TRANSPARENT, Color("24173d"), Color("3e2c85"), Color("6243c5df"),
	Color("3889ffdd"), Color("61edff"), Color("c4ffff"), Color.WHITE,
	Color("ff9cde")
]
const FACETS := [
	"          11111",
	"         17777777771111",
	"        17666655555777777711",
	"       1766655554444456677777777",
	"     11766554444456677777555311",
	"    1567777777777775544322811",
	"   154324677555444333322811",
	"  15423467443333332222811",
	" 1542336743333222222811",
	"157888877333222288811",
	"   111188888888811",
	"       11111111",
]
static var _facets: Array[ImageTexture] = []
static var _edge: ImageTexture
static var _sweep: ImageTexture

# Bake the moving reflection only once. The angled band breaks at the spine.
static func _prepare() -> void:
	if _edge: return
	for frame in 8:
		var blade := Image.create(32,12,false,Image.FORMAT_RGBA8)
		for y in FACETS.size():
			var line: String = FACETS[y]
			for x in line.length():
				if line[x]==" ": continue
				var index := int(line[x])
				var band := x+(y-5)*(2 if y<5 else 1)-frame*5
				if index>1 and abs(band)<=1: index = 7
				elif index>2 and band==4: index = 6
				blade.set_pixel(x,y,PALETTE[index])
		_facets.append(ImageTexture.create_from_image(blade))
	# Two short, fading strokes follow the tips. The middle stays clear.
	var sweep := Image.create(40,40,false,Image.FORMAT_RGBA8)
	for y in 40:
		for x in 40:
			var point := Vector2(x-19.5,y-19.5)
			var k := 1.0-fposmod(-point.angle()-.12,PI)/1.54
			if k<=0.0: continue
			var gap := point.length()-16.0
			if absf(gap)<1.0:
				sweep.set_pixel(x,y,Color("dcffff",k))
			elif gap>-.9-4.2*k and gap<0:
				sweep.set_pixel(x,y,Color("558aff",k*.78))
			elif absf(gap-3.0)<.55 and k<.78:
				sweep.set_pixel(x,y,Color("ffc9f6",k*.88))
	_sweep = ImageTexture.create_from_image(sweep)
	# A narrow white edge and translucent refraction carry the full cut width.
	var edge := Image.create(96,32,false,Image.FORMAT_RGBA8)
	for x in 96:
		var k := (x+.5)/96.0
		var arc := sin(PI*k)
		var lip := roundi(23.0-14.0*arc)
		var width := roundi(arc*(15.0-7.0*k))
		edge.set_pixel(x,lip,Color.WHITE)
		for y in range(1,width+1):
			var f := float(y)/width
			var ink := Color("85faff") if f<.41 else (Color("659aff") if f<.7 else Color("9c74ff"))
			edge.set_pixel(x,lip+y,Color(ink,1.0-.91*f))
		if arc>.62: edge.set_pixel(x,lip-1,Color.WHITE)
		if k>.11 and k<.64: edge.set_pixel(x,lip-4,Color("c8fcff",arc*.86))
		if k>.32 and k<.91: edge.set_pixel(x,lip+width+2,Color("ffbdf7",arc*.76))
	_edge = ImageTexture.create_from_image(edge)

static func _blade(p, center: Vector3, axis: Vector3, span: float, depth: float,
		opacity := 1.0, tint := Color.WHITE) -> void:
	if not p.state.has("cut_at"):
		span *= p.body_scale
		depth *= p.body_scale
	var light := axis.dot(p.right)*.66-axis.dot(p.down)*.74
	var glint := roundi(3.5+2.3*light+1.2*sin(p.age*16.0))
	p.quad(0,center,axis*span*2.0,p.normal_axis(axis)*depth*(64.0/12.0),opacity,0,tint,_facets[glint])

static func _spin(p, center: Vector3, axis: Vector3, span: float, strength: float) -> void:
	var diameter: float = span*2.0*p.body_scale # 40 px texture, tip radius 16 px in a 64 px cell
	p.quad(0,center,axis*diameter,p.normal_axis(axis)*diameter,.76*strength,0,Color.WHITE,_sweep)
	var tilt := absf(axis.dot(p.right))
	_blade(p,center,axis,span,span*(.34+.08*tilt))
	# Only the raised point catches the light as it turns towards the sky.
	var flash := smoothstep(.5,.98,absf(axis.dot(p.down)))*strength
	var tip: Vector3 = axis*signf(-axis.dot(p.down))*span*.43*p.body_scale
	p.quad(27,center+tip,p.right*24,p.down*21,flash,1-p.frame,Color("dfffff"))

static func _cut(p, start: Vector3, end: Vector3, axis: Vector3, depth: float, fade: float) -> void:
	var across := end-start
	if across.length_squared()<1.0: return
	p.quad(0,(start+end)*.5,across*(64.0/96.0),p.normal_axis(axis)*depth*2.0,fade,0,Color.WHITE,_edge)

static func _trail(p, lift: float, seconds: float, thickness: float) -> void:
	var path: Array = p.state.get("trail",[])
	var stride := 2 if float(QUALITY.current().decorative_density)<.5 else 1
	for i in range(path.size()-1,0,-stride):
		var a: Vector2 = path[maxi(0,i-stride)].at
		var b: Vector2 = path[i].at
		var fade := clampf(1.0-(p.age-path[i].time)/seconds,0,1)
		var start: Vector3 = p.at(a,lift)
		var end: Vector3 = p.at(b,lift)
		var normal: Vector3 = p.normal_axis(p.screen_axis(b-a))
		p.quad(7,(start+end)*.5,(end-start)*1.3,normal*thickness*fade,.72*fade,i,Color.WHITE,p.EMBER)

static func _cross(p, elapsed: float) -> void:
	var points: Array = p.state.points
	var tearing: bool = p.number==127
	var fade := 1.0-smoothstep(.16,.31,elapsed)
	for i in range(0,points.size(),2):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i+1]
		var axis: Vector3 = p.screen_axis(b-a)
		var first: Vector3 = p.at(a,23)
		var last: Vector3 = p.at(b,23)
		var thick := (26.0 if tearing else 32.0)*(.55+.45*fade)
		_cut(p,first,last,axis,thick,fade)
		if tearing:
			# Four crystal tips drag the two cuts out of one central split.
			var length := minf(21.0,first.distance_to(last)*.42)
			_blade(p,first+axis*length*.4,-axis,length,length*.36,fade)
			_blade(p,last-axis*length*.4,axis,length,length*.36,fade)
		elif elapsed<.14:
			_blade(p,last-axis*10,axis,24,9,fade)
	p.stamp(27,p.position,23,65.0,0,.76,fade*.80,2-p.frame,Color(.64,.87,1.0))

static func _mark(p) -> void:
	var s: Dictionary = p.state
	var age: float = p.age-s.marked_at
	var fade := smoothstep(0,.18,float(s.left))
	var size := .40+.64*smoothstep(0,.13,age)+.12*sin(age*9.0)
	# Use the same unprojected ground glyph and slope samples as the seals.
	p.floor_stamp(14,p.position,float(s.extent)*size*fade,.92*fade)
	var origin: Vector3 = p.at(p.position,22)
	var axis: Vector3 = (p.right-p.down*.70).normalized()
	var extent := 17.0
	if s.has("cut_at"):
		axis = p.normal_axis(axis)
		extent += 42.0*smoothstep(0,.065,p.age-s.cut_at)
	_cut(p,origin-axis*extent,origin+axis*extent,axis,maxf(15,extent*.5),fade)

static func compose(p) -> bool:
	_prepare()
	var s: Dictionary = p.state
	var at: Vector2 = p.position
	var age: float = p.age
	var axis: Vector3 = p.screen_axis(p.direction)
	var side: Vector3 = p.normal_axis(axis)
	var r := float(s.get("extent",p.radius))*sqrt(float(s.get("power",1.0)))
	# Area and focus can widen the sweep. Keep the solid sliver hand-sized.
	var span := clampf(r*.70,25.0,35.0)
	var center: Vector3 = p.at(at,24.0+p.height)
	if s.has("afterglow"):
		if s.has("cut_at"):
			_cut(p,center-side*r,center+side*r,side,32.0,1.0-p.phase)
		return true
	if s.has("marked_at"):
		_mark(p)
		return true
	if s.has("cut_at") and p.number in [124,127]:
		_cross(p,age-s.cut_at)
		return true
	# Width of a sliver in flight, independent of the delayed cross cut,
	# ground mark and spacing of a pair of converging slivers.
	var sweep: float = r*p.body_scale
	match p.number:
		122:
			_cut(p,center-side*sweep*1.34,center+side*sweep*1.34,side,59*p.body_scale,.97)
			_blade(p,center+axis*5,side,span*1.12,11)
		123:
			_blade(p,center,axis,span*1.56,10)
		124:
			for i in 2:
				var signum := 1 if i==0 else -1
				var spot: Vector2 = s.points[i] if s.points.size()==2 else at
				if s.get("circling",false):
					spot += p.direction.orthogonal()*signum*r*.84*sin(p.phase*TAU)
				var turn: float = signum*(.36+p.phase*1.90)
				var bearing := axis*cos(turn)+side*sin(turn)
				_blade(p,p.at(spot,24),bearing,span,span*.37,.90,Color("aadfff") if i==1 else Color.WHITE)
		125:
			_trail(p,24,.19,26)
			_cut(p,center-side*sweep*1.12,center+side*sweep*1.12,side,38.0*p.body_scale,.92)
			_blade(p,center,side,span*1.32,14)
		126:
			var open := float(s.get("unfold",0))
			if s.get("circling",false):
				open = smoothstep(0,.24,p.phase)*(1.-smoothstep(.8,1.,p.phase))
			var tint := Color("92bbff").lerp(Color.WHITE,open)
			if s.get("flat",false) or (s.get("circling",false) and open>.90):
				_cut(p,center-side*sweep*1.2,center+side*sweep*1.2,side,44*p.body_scale,1.0)
				p.stamp(27,at,24,span*1.72*p.body_scale,0,.9,.68,2-p.frame,Color("81caff"))
			_blade(p,center,side,span*(1.04+.64*open),4.5+13.5*open,.78+.22*open,tint)
		127:
			_blade(p,center,side,span*.79,8)
			_blade(p,center,axis,span*1.14,12)
		128:
			p.floor_stamp(14,at,r,.92 if s.has("wake") else .55)
			_blade(p,center,p.down,span*1.14,13)
		_:
			var spin := age*16
			var strength := 1.0
			if p.number==130 and not s.get("circling",false):
				var k := float(s.get("charge",0.0))
				_trail(p,24,.12,20+12*k)
				span *= .72+.28*k
				strength = k
				axis = p.screen_axis(s.axis)
				side = p.normal_axis(axis)
				spin = float(s.get("spin",0))
				if k>.76:
					var flash := smoothstep(.76,1,k)*(1.0-smoothstep(.04,.16,float(s.get("throw_age",0))))
					p.stamp(27,at,24,59,0,.84,flash*.65,2-p.frame,Color("9edbff"))
			var bearing := side*cos(spin)-axis*sin(spin)
			_spin(p,center,bearing,span,strength)
	return true
