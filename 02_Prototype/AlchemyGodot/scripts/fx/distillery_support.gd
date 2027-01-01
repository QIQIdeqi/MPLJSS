extends RefCounted
## A little hand-cut wing and a handful of apothecary marks over the existing
## PixelFX seals, blooms and splashes. The wing follows travel, not the target.
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
enum Cut { FEATHER, CROSS, DROP, LEAF, SLIP, SHIMMER, COUNT }
const PALETTE := {
	"d":Color("403468"),"b":Color("6751bc"),"v":Color("9586fa"),"p":Color("efa9ff"),
	"t":Color("89ddff"),"c":Color("cafaff"),"w":Color.WHITE,"y":Color("ffdf8a"),
	"g":Color("147476"),"a":Color("34c79a"),"m":Color("87ffbd"),"l":Color("d8ffaa"),
}
const MINT := Color(.55,1.35,.85)
const DAWN := Color(1.22,.94,.67)
const IRIS := Color(1.11,.86,1.25)
static var _sheet: Texture2D
static var _water: Texture2D


static func _pixels(img: Image, cell: int, x: int, y: int, lines: Array) -> void:
	for j in lines.size():
		for i in lines[j].length():
			var key: String = lines[j][i]
			if key!=" ":
				img.set_pixel(cell*32+x+i,y+j,PALETTE[key])


static func _prepare() -> void:
	if _sheet: return
	var img := Image.create(32*Cut.COUNT,32,false,Image.FORMAT_RGBA8)
	_pixels(img,Cut.FEATHER,1,8,[
		"                           wc",
		"                       wwwww",
		"                   wwwcccww",
		"             ww wwwccctwwc",
		"          wwwc wcctttwwwt",
		"        wwccccttttwwwwtv",
		"       wcccttttwwwwt  v",
		"     wcccttwwwwwttvvv",
		"    wctwwwwwttvvvb",
		"  ywwwwwctvvv   b",
		" ywwdpvvvvvbbb",
		"wy  bvvv   d",
		"    pbdd",
	])
	_pixels(img,Cut.CROSS,9,9,[
		"    ggggg", "    gwwwg", "    gwwwg", "    gwwwg",
		"gggggwwwggggg", "gwwwwwwwwwwwg", "gmwwwwwwwwwmg", "gaaaaaaaaaaag",
		" ggggwwmgggg", "    gwwmg", "    gwmmg", "    gaaag", "     ggg"
	])
	_pixels(img,Cut.DROP,8,5,[
		"       w","      ww","      wcw","     wctw","    wccctw","    wccmtw",
		"   wctmamtw","  wcwmmmaatt","  wwwmmaagtt"," wwwlmmaaaatt",
		" wwwmmaaaaggt"," wcmmmaaaggat"," wcmaaaaaggmt"," tmmaaaagmmct",
		"  tmaaagmlwc","  tcmmmllwwc","   tccwwwct","    gtcccg","      gg"
	])
	_pixels(img,Cut.LEAF,9,10,[
		"         lw","      llww","    lmmwwa","   mmmwwag","  mmmwwaag",
		" lmmwwaag"," mmwwaag"," mwwaag"," wawgg","yg"
	])
	for x in 32:
		var u := x/31.0
		var arc := 7.0*sin(u*PI)
		for y in 32:
			var v := y-16.0
			var streak := absf(v+arc)
			var tip := sin(PI*u)*(.6+u)
			if streak<4*tip:
				var edge := Color(.58,.45,1,.72*(1.0-streak/(4*tip)))
				if streak<1.5*tip: edge = Color("a4ddff")
				if streak<.81*tip: edge = Color.WHITE
				img.set_pixel(Cut.SLIP*32+x,y,edge)
			elif absf(v+arc-6)<.8 and u>.23 and u<.82:
				img.set_pixel(Cut.SLIP*32+x,y,Color("efabffbe"))
			var px := x-16.0
			var rad := Vector2(px,v).length()
			var star := Color(.72,.52,1.0,.6*(1.0-smoothstep(1.0,10.0,rad)))
			if (absf(px)+.72)*(absf(v)+.42)<6.5: star = Color.WHITE
			img.set_pixel(Cut.SHIMMER*32+x,y,star)
	_sheet = ImageTexture.create_from_image(img)


static func prepare_pond() -> void:
	if not _water:
		var water := Image.create(96,96,false,Image.FORMAT_RGBA8)
		for x in 96:
			for y in 96:
				var pt := Vector2(x-47.5,y-47.5)
				var d := pt.length()
				var angle := pt.angle()
				var rim := 46.5+sin(8*angle)*.6+cos(13*angle)*.69
				if d>rim: continue
				var pool := Color(.06,.42,.41,.53)
				if d>rim-1.6: pool = Color("a4ffe4eb")
				elif d>rim-5: pool = Color(.14,.82,.58,.65)
				elif absf(d-37.0)<1 and cos(6*angle)>.15: pool = Color("d6ffb9dc")
				elif absf(d-27.0)<.8 and sin(4*angle)>.12: pool = Color("bbffcdc4")
				elif absf(d-(21.0+8.0*cos(5.0*angle)))<1: pool = Color("9affb7a6")
				water.set_pixel(x,y,pool)
		_water = ImageTexture.create_from_image(water)


static func _pond(p, at: Vector2, r: float, fade: float) -> void:
	prepare_pond()
	var slot: int = p.cursor
	var center: Vector3 = p.at(at,-4)
	var x_axis := Vector3.RIGHT*r
	var z_axis := Vector3.BACK*r
	if p.world and p.ground_height.is_valid():
		var seal := preload("res://scripts/fx/distillery_seal.gd")
		x_axis.y = seal._slope(p,at,Vector2.RIGHT*r,center.y)
		z_axis.y = seal._slope(p,at,Vector2.DOWN*r,center.y)
	p.quad(0,center,x_axis*1.37,z_axis*1.37,fade,0,Color.WHITE,_water)
	if p.world and p.cursor>slot:
		var card = p.sprites[slot]
		if not card.material_override:
			card.material_override = p.HD_ATLAS.sheet(_water,Vector2i.ONE,card.billboard,card.render_priority)


static func _tile(p, cell: int, at: Vector3, x: Vector3, y: Vector3, fade: float, dye := Color.WHITE) -> void:
	var slot: int = p.cursor
	p.quad(0,at,x*2.0,y*2.0,fade,0,dye,_sheet)
	if slot==p.cursor: return
	var quad = p.sprites[slot]
	if quad.hframes!=Cut.COUNT:
		quad.hframes = Cut.COUNT
		if p.world:
			quad.material_override = p.HD_ATLAS.sheet(_sheet,Vector2i(Cut.COUNT,1),quad.billboard,quad.render_priority)
	quad.frame = cell


static func _mark(p, cell: int, at: Vector3, span: float, angle: float, opacity: float, dye := Color.WHITE) -> void:
	var axis: Vector3 = p.right*cos(angle)+p.down*sin(angle)
	_tile(p,cell,at,axis*span,p.normal_axis(axis)*span,opacity,dye)


static func _glow(p, pos: Vector2, at: float, span: float, fade: float, dye: Color) -> void:
	p.stamp(46,pos,at,span,0,1,fade,1-p.frame,dye)


static func _medicine(p) -> void:
	var n: int = p.number
	var s: Dictionary = p.state
	var at: Vector2 = p.position
	var t: float = p.age
	var r: float = p.radius
	var a := smoothstep(0,.16,float(s.left))
	var hover := sin(t*4.7)*3
	match n:
		182,185:
			var lift := 21.0+float(p.height)+hover
			var size := 63.0 if n==182 else 42.0
			var turn := 0.0 if n==182 else .27*sin(t*7)
			_glow(p,at,lift,size,.64,MINT)
			_mark(p,Cut.DROP,p.at(at,lift),size,turn,a)
			p.floor_stamp(47,at,size*.46,.63*a)
		183:
			# The first stream has its own receipt; the second swells into
			# the push wave when the dose is consumed.
			p.floor_stamp(47,at+Vector2.RIGHT*24,9+48*t,a)
		184:
			for i in 4:
				var mist := at+Vector2.from_angle(i*TAU/4+t*1.74)*r*.64
				p.stamp(35,mist,15+sin(t*7+i)*6,r*1.08,.24*i,.72,a*.82,i*3,MINT)
				_mark(p,Cut.LEAF,p.at(mist,16+sin(t*7+i)*10),28,t*5+i,a)
			p.floor_stamp(47,at,r,.57*a)
		186:
			var beat := clampf((t-float(s.get("thorns",0)))/.5,0.0,1.0)
			_pond(p,at,r,a)
			p.floor_stamp(47,at,r*(.25+.76*beat),a*(1.0-beat),1,0,MINT)
			for i in 5:
				var loc := at+Vector2.from_angle(i*TAU/5+floorf(float(s.phase)*.5)*.32)*r*.68
				_mark(p,Cut.LEAF,p.at(loc,5+32*sin(PI*beat)),32,.78+i*.24,a*(1.0-beat))
			_glow(p,at,5,r*.96,.44*(1.0-beat),MINT)
		187:
			var stock := float(s.get("stock",0))/maxf(1.0,float(s.runtime.value("heal")))
			var orbit := at+Vector2(cos(t*2.6)*39,sin(t*2.6)*19)
			p.vial(orbit,36+hover,.23*sin(t*4),a)
			_glow(p,orbit,36+hover,24+stock*33,a*.67,MINT)
		188:
			if s.phase==2:
				p.stamp(38,at,31,110,0,1.02,a*.69,0,DAWN)
				p.floor_stamp(45,at,47,a*.97,1,0,DAWN)
			else:
				var point := at+Vector2(35,0)
				p.vial(point,46+hover,0,a)
				p.stamp(38,point,46+hover,51+hover,0,1,a*.67,0,MINT)
		189:
			for i in 3-int(s.phase):
				var center: Vector3 = p.at(at,42+hover)+p.right*(32-i*64)
				_mark(p,Cut.DROP,center,34.0,.27-i*.54,a)
		190:
			var charge := smoothstep(.0,.34,float(s.still))
			p.floor_stamp(45,at,r*(.26+.74*charge),.7*a,1,0,MINT)
			for i in 4:
				var bud := at+Vector2.from_angle(i*PI/2+charge)*r*(.26+.74*charge)
				_mark(p,Cut.LEAF,p.at(bud,5),34,-i*PI*.5,a)


static func impact(p, _size: float) -> void:
	_prepare()
	var at: Vector2 = p.position
	var n: int = p.number
	var u: float = p.phase
	var fade := 1.0-smoothstep(.38,1.0,u)
	var dose := int(p.state.get("dose",1))
	var radius: float = p.radius
	var rise := _rise(u)
	var signum := -1.0 if dose%2==1 else 1.0
	if n==183:
		p.stamp(5,at+Vector2(signum*24,0),23,83,.0,1.26,fade,0,MINT)
		if dose==2: p.floor_stamp(47,at,radius*(.22+.78*rise),fade)
	if n==190 and dose==2:
		for i in 6:
			var root := at+Vector2.from_angle(i*TAU/6)*radius*.77
			_mark(p,Cut.LEAF,p.at(root,12+rise*17),53.0,.8+i*.21,fade)
		p.floor_stamp(45,at,radius,fade,1,0,MINT)
	var small := n in [184,186]
	var span := 41.0 if small else (92.0 if n==182 else 72.0)
	p.stamp(42,at,17+u*21,span,0,1,fade)
	if not small:
		var count := 4 if float(QUALITY.current().decorative_density)>=.5 else 2
		for i in count:
			var az := TAU*i/count+.64+rise*.78
			var leaf := at+Vector2.from_angle(az)*(11+31*rise)
			_mark(p,Cut.LEAF,p.at(leaf,10+u*44),32+9*sin(i*2.5),az-.76,fade)
		_glow(p,at,23,span*1.36,(1.0-rise)*.65,MINT)
	var cross: Vector3 = p.at(at,33+38*rise)+p.right*signum*(30+6*rise)
	_mark(p,Cut.CROSS,cross,(28.0 if small else 42.0)*(.7+.49*sin(u*PI)),0,fade)


static func _wings(p, center: Vector3, axis: Vector3, size: float, flap: float, fade: float, tint: Color) -> void:
	# Lift the two fans together. Keep the narrow quills near the heel.
	for side in [-1.0,1.0]:
		var outer: Vector3 = p.right*side
		var base: Vector3 = center+outer*11.0-axis*3.0
		for i in 2:
			var angle := .33+i*.49+flap*.22
			var unit: Vector3 = outer*cos(angle)-p.down*sin(angle)
			var span := size*(1.0-.19*i)
			_tile(p,Cut.FEATHER,base+unit*span*.43,unit*span,p.normal_axis(unit)*span*side,fade,tint)


static func _wind(p) -> void:
	var s: Dictionary = p.state
	var n: int = p.number
	var elapsed: float = s.elapsed
	var pos: Vector2 = p.position
	var axis: Vector3 = p.screen_axis(p.direction)
	if axis.length_squared()<.2: axis = p.right
	var lateral: Vector3 = p.normal_axis(axis)
	var gain := float(s.get("thrust",0))
	var drive := clampf(gain/.58,0.0,1.0)
	var moving: bool = s.get("running",false)
	var open := clampf((elapsed-float(s.get("gust",0.0)))/.32,0.0,1.0)
	var opacity := smoothstep(0,.22,float(s.left))
	var flutter := sin(elapsed*(10.0+14.0*drive))
	var center: Vector3 = p.at(pos,12)
	var dye := IRIS
	if n in [193,196,197]: dye = Color(.67,1.32,1.0)
	if n in [192,198,200]: dye = DAWN
	p.alpha = opacity
	if n==197:
		# Boundary stays in world space even after the player has left.
		var r: float = p.radius
		p.floor_stamp(19,pos,r,.84 if not s.dim else .45,1,0,dye)
		for i in 5:
			var angle := TAU*i/5+elapsed*1.92
			var point := pos+Vector2.from_angle(angle)*r*.78
			var tangent: Vector3 = p.screen_axis(Vector2.from_angle(angle+PI*.5))
			_tile(p,Cut.FEATHER,p.at(point,9+sin(elapsed*4+i)*6),tangent*33,p.normal_axis(tangent)*33,.88,dye)
		return
	if s.dim:
		if n==193:
			# The second gust gathers between the two visible crests.
			_mark(p,Cut.FEATHER,center+axis*17,29,elapsed*3.0,.75)
		else:
			for i in 2:
				var a := elapsed*2.3+i*PI
				var offset := Vector2(cos(a)*29,sin(a)*15)
				_mark(p,Cut.FEATHER,p.at(pos+offset,11+sin(a)*5),29,.44*sin(a)-.37,.88,dye)
			if n==200:
				p.floor_stamp(45,pos,34+2.0*flutter,.69,1,0,DAWN)
			elif n==198:
				_mark(p,Cut.SHIMMER,center+axis*38,49,.1,.97)
		return
	var flare := 1.0-open
	var size := 24.0+13.0*drive+8.0*flare
	if n==192: size *= .82
	if n==194: size *= .78
	if n==199 and s.phase==0: size *= .74
	if not moving: size *= .78
	if open<1.0:
		_glow(p,pos,12,93*flare,.85*flare,dye)
		p.floor_stamp(47,pos,(18+_rise(open)*32),flare,1,0,dye)
	if moving:
		var span := 44.0+drive*64.0+flare*19
		if n==194: span = 174-73*p.phase
		if n==192: span = 76.0-35.0*p.phase
		if n==199 and s.phase>0: span = 132
		var crest := 11.0+drive*5.0
		for i in [-1.0,1.0]:
			var side: Vector3 = lateral*i
			var shift := sin(elapsed*14+i*1.6)*.09
			var brush: Vector3 = center-axis*span*(.52+shift)+side*crest
			_tile(p,Cut.SLIP,brush,axis*span,side*37,.65+drive*.35,dye)
			var step := fposmod(elapsed*(1.6+drive)+i*.27,1.0)
			var trace: Vector3 = center-axis*span*step+side*(12+sin(step*PI)*9)
			_mark(p,Cut.SHIMMER,trace,22+drive*17,step,1.0-step*.75)
		if n in [192,198] or (n==199 and s.phase>0):
			_tile(p,Cut.SLIP,center+axis*20,lateral*63,-axis*47,.75,dye)
		if n==192 or n==200:
			for side in [-1.0,1.0]:
				var spark: Vector3 = center+axis*25+lateral*side*12
				_tile(p,Cut.FEATHER,spark,axis*28,lateral*side*28,.93,dye)
		if n==199 and s.phase>0:
			var pivot := fposmod((elapsed-float(s.gust))*1.6,1.0)
			_mark(p,Cut.FEATHER,center+Vector3.UP*8-axis*37+lateral*(pivot-.5)*71,42,4.2*pivot,1.0-pivot)
		if n==196:
			var count := clampi(1+floori(float(s.get("run",0))/.35),1,4)
			for i in count:
				var chevron: Vector3 = center-axis*(28+18*i)
				_tile(p,Cut.SLIP,chevron,lateral*26,axis*27,.92,dye)
		if n==193 or n==194:
			var drift := fposmod(elapsed*2,1.0)
			var mark: Vector3 = center-axis*span*(.45+drift*.66)+lateral*flutter*6.0
			_mark(p,Cut.FEATHER,mark,26.0,drift*4.1,1.0-drift,dye)
	_wings(p,center,axis,size,flutter,.99,dye)


static func _rise(u: float) -> float:
	return 1.0-(1.0-u)*(1.0-u)


static func compose(p) -> void:
	if p.age<=0 and p.state.get("elapsed",0.0)<=0: return
	_prepare()
	if p.number>=191:
		_wind(p)
	else:
		_medicine(p)
