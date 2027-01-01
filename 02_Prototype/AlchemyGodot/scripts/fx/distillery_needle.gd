extends RefCounted
## A silver sewing needle with a hollow gold eye and a loose silk tail.
## The glints, thrust and launch accents use art/vfx/distillery/NOTICE.md.
const THREAD := preload("res://scripts/fx/distillery_thread.gd")
const INK := [Color.TRANSPARENT,Color("301a56"),Color("7542c4"),Color("c081ff"),
	Color("ffc167"),Color("fff6cf"),Color("f9efff"),Color("fffaff"),Color("ffa3e2")]
const EYE := [
	"    111     1",
	"  1144411  141",
	" 145555541 171",
	"145111115414741111111111111",
	"151     157577777777777777777777777771",
	"141     145466666666666666666666666667777777",
	"144111114124333333333333333333333311111",
	" 144444411 12111111111111",
	"  112211   141",
	"    11      1",
]
static var pins: Array[Texture2D] = []
static var blade: Texture2D
const LIGHT := Color("f8caff")

# Eight reusable phases. The eye and blade stay rigid as the silk kinks.
static func _bake() -> void:
	if not pins.is_empty(): return
	for i in 8:
		var img := Image.create(76,18,false,Image.FORMAT_RGBA8)
		for x in 36:
			var wave := (35.0-x)/35.0
			var y := roundi(9.0+wave*5.0*sin(x*.28-i*TAU/8))
			img.set_pixel(x,y+1,Color("8b44ed",.81*(1-wave)))
			img.set_pixel(x,y,Color("ffc5ff",1.0-wave))
			if x<30: img.set_pixel(x,roundi(8.0+wave*6.0*cos(x*.22-i*TAU/8)),Color("e480ff",.75*(1-wave)))
		for y in EYE.size():
			var line: String = EYE[y]
			for x in line.length():
				if line[x]==" ": continue
				var tone := int(line[x])
				if x>14 and abs(x-3+y/2-i*6)<2 and tone>1: tone = 7
				img.set_pixel(x+31,y+4,INK[tone])
		pins.append(ImageTexture.create_from_image(img))
	var curve := Image.create(36,58,false,Image.FORMAT_RGBA8)
	for y in 58:
		var v := absf(y-28.5)/29.0
		var rim := 33.0-30.0*v*v
		for x in 36:
			var w := rim-x
			if w<0 or w>13*(1.0-v): continue
			var tone := 7 if w<2.0 else (8 if w<4.0 else (3 if w<7.0 else 2))
			curve.set_pixel(x,y,INK[tone])
	blade = ImageTexture.create_from_image(curve)

static func _pin(p, center: Vector3, axis: Vector3, scale: float, alpha := 1.0) -> void:
	var y: Vector3 = p.normal_axis(axis)
	var tex := pins[floori(p.age*32)%8]
	# The logical point is just behind the leading tip. Do not extend the
	# entire streak behind the caster during the first frame.
	var body := center-axis*(24.0*scale)
	p.quad(0,body,axis*64*scale,y*64*scale,alpha,0,Color.WHITE,tex)
	p.quad(46,body+axis*6*scale,axis*22*scale,y*21*scale,alpha*.88,1,Color("ffdf99"))

static func compose(p) -> void:
	_bake()
	var s: Dictionary = p.state
	var n: int = p.number
	var axis: Vector3 = p.screen_axis(p.direction)
	var gain: float = sqrt(float(s.get("power",1)))*p.body_scale
	var tip: Vector3 = p.at(p.position,26)
	var routed := bool(s.get("circling",false))
	if routed and n==157:
		var offset: Vector2 = p.direction.orthogonal()*float(s.extent)*2.55
		THREAD._ribbon(p,p.position-offset,p.position+offset,sin(p.age*26)*4.5,0,p.age,0,Vector4(.36,.68,0,0))
		for i in [-1,1]:
			_pin(p,p.at(p.position+offset*i,26),axis,gain*.83)
		return
	if routed and n!=154:
		_pin(p,tip,axis,gain*(1.36 if n==152 else (.65 if n==153 else .87)))
		return
	var t: float = p.age
	if t<.12 and not routed and not s.has("orbit_contact"):
		var light := 1.0-t/.12
		var origin: Vector2 = s.origin
		p.stamp(46,origin,28,50*gain,0,1,light,1,LIGHT)
		if n==159 and s.get("radial",false):
			p.floor_stamp(19,origin,21+t*475,light,1,0,LIGHT)
		else:
			var base: Vector3 = p.at(origin,26)+axis*20
			p.quad(27,base,axis*62*gain,p.normal_axis(axis)*25*gain,light,1,LIGHT)
	if t<=0 and not routed: return
	if s.get("phase",0)==1:
		if n==158:
			var u := 1.0-clampf((s.wake-t)/.20,0,1)
			_pin(p,tip+axis*(15.0-24.0*smoothstep(.58,1,u)),axis,gain)
			p.stamp(46,p.position,26,22+23*u,0,1,.95,1,LIGHT)
		else:
			var u := smoothstep(0,.12,.12-float(s.wake)+t)
			for i in [-1,1]:
				var dir: Vector3 = (p.down+p.right*i).normalized()
				_pin(p,tip-dir*26*(1-u),dir,.62+.25*u)
		return
	if n==153 or (n==159 and s.radial):
		for point: Vector2 in s.points:
			_pin(p,p.at(point,26),p.screen_axis(Vector2(s.origin).direction_to(point)),gain*(.65 if n==153 else .76))
		return
	if n==157:
		if s.points.size()!=2: return
		THREAD._ribbon(p,s.points[0],s.points[1],sin(t*26.0)*4.5,0,t,0,Vector4(.36,.68,0,0))
		for point: Vector2 in s.points:
			_pin(p,p.at(point,26),axis,gain*.83)
		return
	if n==154:
		var lateral: Vector3 = p.normal_axis(axis)
		p.quad(0,tip-axis*14*gain,axis*64*gain,lateral*64*gain,1.0,0,Color.WHITE,blade)
		p.quad(0,tip-axis*24*gain,axis*64*gain,lateral*67*gain,.30,0,LIGHT,blade)
		return
	var factor := gain*(1.36 if n==152 else 1.0)
	var room := clampf(Vector2(s.origin).distance_to(p.position)/48.0,.43,1.0)
	_pin(p,tip,axis,factor*room)

static func impact(p, size: float) -> void:
	_bake()
	var u: float = p.phase
	var at: Vector2 = p.position
	var center: Vector3 = p.at(at,24)
	var fade := 1.0-smoothstep(.42,1.0,u)
	if p.state.get("mark")=="pin":
		p.floor_stamp(19,at,26,fade,1,0,LIGHT)
		for i in [-1,1]:
			var dir: Vector3 = (p.down+p.right*.60*i).normalized()
			_pin(p,p.at(at,4)-dir*22*(1-smoothstep(0,.12,u)),dir,.77,fade)
		return
	var cross: bool = p.state.get("mark")=="cross"
	var span := size*(1.6 if cross else (1.26 if p.number==152 else 1.0))
	for i in [-1,1]:
		var dir: Vector3 = (p.right+p.down*i*(1.0 if cross else .57)).normalized()
		var reach := span*(.94+.66*sin(u*PI))*(1.0 if i==1 or cross else .52)
		p.quad(27,center,dir*reach,p.normal_axis(dir)*span*.29,fade,1-p.frame,LIGHT)
	p.stamp(46,at,24,span*.87,0,1,fade,2-p.frame,Color("fff0ba"))
	if u<.67: p.stamp(11,at,24,span*1.18,0,1,.83*(1.0-u/.67))
	for i in 3:
		var axis := Vector2.from_angle(i*TAU/3.0+at.y*.35)
		var location := at+axis*span*.70*(1-pow(1-u,2))
		p.stamp(46,location,24+12*sin(PI*u),span*.34,0,1,fade,2-p.frame,LIGHT)
