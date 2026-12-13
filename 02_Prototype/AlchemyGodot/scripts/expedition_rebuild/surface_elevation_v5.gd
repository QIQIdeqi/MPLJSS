extends RefCounted
## A cell owns a single ground height (battle pixels). The two ramp mouths
## are walkable; only the banks add solids. No independent collision overlay.
const RAMP := 1
const TOP := 2
const BANK := 3
const RISE := 72.0
const PAD := 3 # unbroken outside lane even for the R28 chase grid

static func apply(layout: Dictionary, turns: int) -> void:
	var grid: Dictionary = layout.grid
	var w: int = grid.size.x
	match layout.biome:
		"fishbone":
			_rolling(grid,w,turns,layout.seed)
		"plain","valley":
			_terrace(layout,grid,w)

static func _rolling(grid:Dictionary,w:int,turns:int,seed_:int) -> void:
	var h := PackedFloat32Array()
	var tags := PackedByteArray()
	h.resize(w*w)
	tags.resize(w*w)
	var phase := posmod(seed_,13)*0.4
	# Bend the ridge line across the merchant road. A 4-cell border stays
	# exactly zero, including closed terrain beside the apertures.
	for y in range(4,w-4):
		var fade := smoothstep(3.0,21.0,mini(y,w-1-y))
		var shift := sin(y*.083+phase)*6.0
		for x in range(4,w-4):
			var i := x+y*w if turns%2==0 else y+x*w
			var crest := .5+.5*cos((x-54.0+shift)*.128)
			h[i] = lerpf(-24.0,RISE,crest)*fade*smoothstep(3.0,21.0,mini(x,w-1-x))
			tags[i] = RAMP
	grid.height_px = h
	grid.height_tags = tags
	grid.elevation_kind = "rolling"

static func _terrace(layout:Dictionary,grid:Dictionary,w:int) -> void:
	var origin: Vector2 = grid.origin
	var cell: float = grid.cell_size
	var free: PackedByteArray = grid.open.duplicate()
	# Protect gameplay footprints before searching for a shelf. A blocked
	# center must not shift an encounter, boss door or pre-existing track.
	for site:Dictionary in layout.sites+layout.combat_sites:
		_reserve(free,w,(site.position-origin)/cell,site.radius/cell)
	for point:Vector2 in layout.boss_candidates+[layout.start]:
		_reserve(free,w,(point-origin)/cell,4)
	for landmark:Dictionary in layout.landmarks:
		_reserve(free,w,(landmark.center-origin)/cell,landmark.radius/cell)
	for path:Dictionary in layout.paths:
		_reserve_track(free,w,path.points,origin,cell)
	for cluster:Dictionary in layout.dressing_clusters:
		_reserve_track(free,w,cluster.get("loop",PackedVector2Array()),origin,cell)
	if layout.biome=="valley":
		for i in w*w:
			if grid.bridge[i]:
				free[i]=0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout.seed,layout.key,"terrace"])
	# Entire footprint + clear rim gives a local connectivity certificate:
	# every old ingress can walk around the shelf in either direction.
	var original: PackedByteArray = grid.open
	var budget := original.count(1)-ceili(.67*w*w) if layout.biome=="plain" else w*w
	var best := -INF
	var choice := Vector2i.ZERO
	var along := Vector2i.ZERO
	var span := Vector2i.ZERO
	var candidates := 0
	for trial in 1600:
		var axis := Vector2i.RIGHT if rng.randi()%2==0 else Vector2i.DOWN
		var half := Vector2i(14,7) if trial<160 else (Vector2i(11,5) if trial<540 else Vector2i(9,4))
		var margin := half if axis.x else Vector2i(half.y,half.x)
		var outer := margin+Vector2i.ONE*PAD
		var c := Vector2i(rng.randi_range(outer.x+4,w-5-outer.x),rng.randi_range(outer.y+4,w-5-outer.y))
		# Two cells on either side plus two extra at each tapered end.
		if budget<4*(2*half.x-1)+12 or free[c.y*w+c.x]==0:
			continue
		if _fits(free,w,c,margin) and _fits(original,w,c,outer):
			var normal := Vector2i(axis.y,axis.x)
			# Prefer room to fan out, beside an existing bluff or running
			# into an actual road. Never turn a reserved pad into a bank.
			for grow in range(1,4):
				if not _fits(free,w,c,margin+normal*grow) or not _fits(original,w,c,outer+normal*grow):
					break
				half.y+=1
			var score := float(half.x+half.y*2)
			for sign_:int in [-1,1]:
				for offset:int in [-4,0,4]:
					var p := c+normal*(half.y+PAD+2)*sign_+axis*offset
					if p.x<0 or p.x>=w or p.y<0 or p.y>=w or not original[p.y*w+p.x]:
						score+=2.0
				var landing := Vector2(c+axis*half.x*sign_)+Vector2.ONE*.5
				var nearest := 12.0
				for path:Dictionary in layout.paths:
					for point:Vector2 in path.points:
						nearest=minf(nearest,landing.distance_to((point-origin)/cell))
				score+=12.0-nearest
			if score>best:
				best=score
				choice=c
				along=axis
				span=half
			candidates+=1
			if candidates==8:
				break
	if candidates:
		_raise(grid,w,choice,along,span)
	# No safe pair of approaches: preserve the entire original layout.

static func _fits(mask:PackedByteArray,w:int,c:Vector2i,extent:Vector2i) -> bool:
	for y in range(c.y-extent.y,c.y+extent.y+1):
		var start := y*w+c.x-extent.x
		if mask.slice(start,start+extent.x*2+1).has(0):
			return false
	return true

static func _reserve_track(free:PackedByteArray,w:int,points:PackedVector2Array,origin:Vector2,cell:float) -> void:
	for j in range(1,points.size()):
		var a := (points[j-1]-origin)/cell
		var b := (points[j]-origin)/cell
		var steps := maxi(1,ceili(a.distance_to(b)))
		# One cell between samples plus R16 clearance.
		for k in steps+1:
			_reserve(free,w,a.lerp(b,float(k)/steps),1.25)

static func _reserve(free:PackedByteArray,w:int,p:Vector2,r:float) -> void:
	for y in range(maxi(0,floori(p.y-r)),mini(w,ceili(p.y+r))):
		var dy := maxf(0,absf(y+.5-p.y)-.5)
		var dx := sqrt(maxf(0,r*r-dy*dy))
		for x in range(maxi(0,floori(p.x-dx)),mini(w,ceili(p.x+dx))):
			free[y*w+x]=0

static func _raise(grid:Dictionary,w:int,c:Vector2i,axis:Vector2i,half:Vector2i) -> void:
	var h := PackedFloat32Array()
	var tags := PackedByteArray()
	h.resize(w*w)
	tags.resize(w*w)
	var normal := Vector2i(axis.y,axis.x)
	# Stagger the north/south lobes. The cross-section grows into a
	# shoulder before narrowing again, with no independent per-cell noise.
	var handedness := 1 if hash([grid.origin,c])%2==0 else -1
	var upper := 3
	var lower := 3
	for u in range(1-half.x,half.x):
		var t := minf(1.0,minf((half.x+u)/6.0,(half.x-u)/7.0))
		var x := float(u)/half.x
		var a := 1.0-smoothstep(.04, .85, absf(x+.18*handedness))
		var b := 1.0-smoothstep(.08, .88, absf(x-.22*handedness))
		upper=clampi(3+roundi(a*(half.y-3)),upper-1,upper+1)
		lower=clampi(3+roundi(b*(half.y-3)),lower-1,lower+1)
		for v in range(-upper,lower+1):
			var p := c+axis*u+normal*v
			var i := p.y*w+p.x
			var edge := upper if v<0 else lower
			var lip := 2 if edge>=5 and t>.6 else 1
			h[i]=RISE*t
			if absi(v)>edge-lip:
				grid.open[i]=0
				tags[i]=BANK
			else:
				tags[i]=TOP if t==1.0 else RAMP
	grid.elevation_extent=half
	grid.height_px=h
	grid.height_tags=tags
	grid.elevation_kind="terrace"
	grid.elevation_center=c
	grid.elevation_links=[c-axis*half.x,c+axis*half.x]
