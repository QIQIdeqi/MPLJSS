extends RefCounted
## Native PixelFX water-orb, waterfall, whirlpool, splash and ripples.
## All contact points come from the live cast. There is no second hit clock.

const DROP := 33
const FALL := 32
const SPRAY := 5
const VORTEX := 13
const RING := 17


static func compose(p) -> bool:
	var s: Dictionary = p.state
	var age: float = p.age
	var at: Vector2 = p.position
	var extent := float(s.get("extent", p.radius))
	if age == 0.0:
		at = s.get("goal",at)
	match p.number:
		52:
			_cascade(p,at,age,extent)
		53,54:
			_shower(p,at,extent)
		55:
			if s.has("afterglow"): return true
			if s.get("phase",0) == 0:
				if age == 0.0: at = s.get("origin",at)+p.direction*18.0
				_drop(p,at,94.0 if age == 0.0 else p.height,37.0*p.body_scale,0)
			else:
				_spring(p,at,age)
		57:
			var gap := 2.05*extent
			var points: Array = s.get("points",[])
			for i in 2:
				var spot: Vector2 = points[i] if points.size() == 2 else at+Vector2.RIGHT*gap*(2*i-1)
				_whirl(p,spot,age,extent,-1.0 if i == 0 else 1.0)
		59:
			if s.get("phase",0) == 0:
				_drop(p,at,92.0 if age == 0.0 else p.height,44.0*p.body_scale,0)
			else:
				_ripple(p,at,age-.18)
		_:
			return false
	return true


static func _cascade(p, at: Vector2, age: float, extent: float) -> void:
	# The top is fixed. The first frame forms in the air, then unfurls down
	# to the splash line. The crest dissolves before the spray settles.
	var length := maxf(.04,smoothstep(.02,.18,age))
	var low := 104.0*(1.0-length)
	var fade := 1.0-smoothstep(.68,.82,age)
	var width := extent*2.02*(.94+.06*cos(age*29.0))
	p.quad(FALL,p.at(at,low+45.0*length),p.right*width,Vector3.DOWN*(126.0*length),fade)
	if age > .15:
		p.floor_stamp(RING,at,extent*.96,.8*fade)
		var beat := fmod(maxf(0.0,age-.18),.15)/.15
		p.stamp(SPRAY,at,8,extent*1.45,0,.6,fade,floori(beat*7.0)-p.frame)


static func _shower(p, at: Vector2, extent: float) -> void:
	var s: Dictionary = p.state
	var row: bool = p.number == 53
	var size: float = (39.0 if row else 25.0)*p.body_scale
	var points: Array = s.get("points",[])
	for i in (3 if row else 12):
		var spot := at
		if not points.is_empty():
			spot = points[i]
		elif row:
			spot += p.direction.orthogonal()*(i-1)*extent*1.28
		else:
			spot += Vector2.from_angle(i*TAU/12)*extent*1.42
		if s.has("splash"):
			var f := float(s.splash)
			p.stamp(SPRAY,spot,6,size*1.45,0,1.0,1.0-f*f,floori(f*11.0)-p.frame)
		else:
			_drop(p,spot,104.0 if p.age == 0.0 else p.height,size,i)


static func _drop(p, at: Vector2, height: float, size: float, index: int) -> void:
	var k := clampf(1.0-height/104.0,0.0,1.0)
	p.floor_stamp(RING,at,size*.43,.38+.48*k)
	p.stamp(DROP,at,height+5.0,size*(1.0-.16*k),0,1.0+.7*k,.99,index*3)


static func _spring(p, at: Vector2, age: float) -> void:
	var start: Vector2 = p.state.spring_start
	var entry := clampf((age-.21)/.19,0,1)
	if entry < 1.0:
		p.stamp(SPRAY,start,6,47.0*p.body_scale,0,.64,1.0-entry*entry,floori(entry*11.0)-p.frame)
	for point: Vector2 in p.state.points:
		p.floor_stamp(RING,point,9.0*p.body_scale,.47)
	p.floor_stamp(VORTEX,at,19.0*p.body_scale,.92)


static func _whirl(p, at: Vector2, age: float, extent: float, spin: float) -> void:
	var scale := (.35+.65*smoothstep(0.0,.11,age))*(1.0-.26*smoothstep(.39,.53,age))
	var width := extent*1.43*scale
	var twist := Vector3.RIGHT*spin
	p.floor_stamp(VORTEX,at,width*.32,.9)
	# Stack narrowing, counter-rotating slices above the two moving feet.
	for i in 4:
		var diameter := width*(.35+.22*i)
		var rise: float = (6.0+i*8.5)*scale*p.body_scale
		var center: Vector3 = p.at(at,rise)+twist*(i*1.7)*sin(age*19.0+i*.45)
		p.quad(VORTEX,center,p.right*diameter*spin,p.down*diameter*.43,.94,2*i)


static func _ripple(p, at: Vector2, elapsed: float) -> void:
	var progress := clampf(elapsed/.49,0.0,1.0)
	var splash := minf(1.0,elapsed/.24)
	if splash < 1.0:
		p.stamp(SPRAY,at,8.0,68.0*p.body_scale,0,.86,1.0-splash*splash,floori(splash*11.0)-p.frame)
	# Pin the source ring to one atlas phase so it never contracts mid-wave.
	for i in 2:
		var k := progress-.15*i
		if k < 0: continue
		var extent: float = p.radius*lerpf(.16,1.0,1.0-(1.0-k)**2)
		var center: Vector3 = p.at(at,0.0)
		var alpha := (1.0-smoothstep(.68,1.0,progress))*(1.0-.38*i)
		p.quad(RING,center,Vector3.RIGHT*extent*2.4,Vector3.BACK*extent*2.4,alpha,-p.frame)
