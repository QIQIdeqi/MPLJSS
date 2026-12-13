extends RefCounted
## Plan in the generator's canonical orientation, then rotate the whole
## landform together with the walk mask. Heights are logical world pixels.
const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const CAP := 3.0
const APRON := 27.0
const PLATFORM := 2
const APPROACH := 1

static func edge_height(seed_:int, anchor:Vector2i, axis_:int, token:int) -> float:
	# Slowly changing districts bias the elevation but don't force every
	# exit in a chunk to the same level. The shared edge, not either chunk,
	# owns its grade. Independent of mount order and coordinate sign.
	var position := Vector2(anchor) + (Vector2(.5,0) if axis_==0 else Vector2(0,.5))
	var country := sin(position.x*.31+seed_*.41)*.60+sin(position.y*.36-seed_*.27)*.40
	var shift := posmod(hash([token,"relief-height-v1"]),5)-2
	return clampf(roundf(country*2.5+shift)*16.0,-64.0,64.0)

static func apply(grid:Dictionary, biome:String, spec:Dictionary, ports:Dictionary, turns:int) -> void:
	var n:int = grid.size.x
	var h := PackedFloat32Array()
	h.resize(n*n)
	var tags := PackedByteArray()
	tags.resize(n*n)
	var mean := 0.0
	for seam:Dictionary in ports.values():
		mean += float(seam.height_px)*.25
	var canyon:bool = spec.get("canyon",false)
	var facing:float = spec.get("facing",1.0)
	var phase:float = spec.get("phase",0.0)
	var pivot:Vector2 = spec.get("pivot",Vector2(n-1,n-1)*.5)
	var short_y:float = spec.get("pinch",28.0)
	var long_y:float = spec.get("pullback",82.0)
	var spine:PackedVector2Array = spec.get("spine",PackedVector2Array())
	var crest:PackedFloat32Array = spec.get("crest",PackedFloat32Array())
	var sampled_spine := PackedVector2Array()
	if biome == "fishbone":
		for x in n:
			sampled_spine.append(_spine_at(x,spine,crest))
	for y:int in n:
		for x:int in n:
			var p := _canonical(Vector2(x,y),n,turns)
			var height := mean*.64
			match biome:
				"plain":
					# The oak sits in a continuous transverse fold, not on
					# a detached rounded platform. The two flanks differ.
					var s := (p.y-pivot.y)*facing+(p.x-pivot.x)*.27+sin(p.x*.052+phase)*6.0
					height+=lerpf(-26.0,66.0,smoothstep(-23.0,15.0,s))
				"valley":
					# Both bridges cross the same escarpment. One is the
					# shorter climb; the gentler approach extends inland.
					var river := 55.0+sin(p.y*.072+phase)*7.6+sin(p.y*.16+phase*.4)*2.3
					var t_short := 1.0-smoothstep(0.0,30.0,absf(p.y-short_y))
					var t_long := 1.0-smoothstep(0.0,30.0,absf(p.y-long_y))
					var bend := (p.x-river)*facing
					var banks := lerpf(-38.0,72.0,smoothstep(-lerpf(19.0,12.0,t_short),lerpf(22.0,36.0,t_long),bend))
					if canyon:
						# Each timber deck owns a distinct level; the
						# continuous banks meet it before the crossing.
						var short_deck := (1.0-smoothstep(3.0,16.0,absf(p.y-short_y)))
						var long_deck := (1.0-smoothstep(5.0,19.0,absf(p.y-long_y)))
						var center := lerpf(river,roundf(55.0+sin(short_y*.072+phase)*7.6+sin(short_y*.16+phase*.4)*2.3),short_deck)
						center = lerpf(center,roundf(55.0+sin(long_y*.072+phase)*7.6+sin(long_y*.16+phase*.4)*2.3),long_deck)
						var landing := 1.0-smoothstep(8.5,22.0,absf(p.x-center))
						banks=lerpf(banks,26.0,landing*short_deck)
						banks=lerpf(banks,-14.0,landing*long_deck)
					height+=banks
				"fishbone":
					var profile := sampled_spine[int(p.x)]
					# The spine climbs, traverses and descends in sequence.
					# Toll yards belong to the adjoining lower benches.
					height+=profile.y-45.0*smoothstep(4.0,18.0,absf(p.y-profile.x))
				"maze":
					# Treat the long woodland spine as a watershed: trails
					# climb one side and return along a lower forest margin.
					var split := (p.x-pivot.x)*facing+(p.y-pivot.y)*.19+sin(p.y*.060+phase)*7.0
					height+=lerpf(-31.0,61.0,smoothstep(-24.0,16.0,split))
			h[x+y*n]=clampf(height,-SURFACE.MAX_RELIEF_PX,SURFACE.MAX_RELIEF_PX)
	# Start with a neutral perimeter. Each shared apron replaces a section
	# of that perimeter with the same full width and identical edge heights.
	# A constant first three cells also gives matching normals at the weld.
	var edge_shape:Dictionary = {}
	for d:Vector2i in DIRS:
		var info:Dictionary = ports[d]
		edge_shape[d]=[int(info.center),float(info.width_cells-1)*.5,float(info.height_px)]
	for y:int in n:
		for x:int in n:
			var border := mini(mini(x,n-1-x),mini(y,n-1-y))
			if border >= APRON:
				continue
			var idx := x+y*n
			# Hold the actual bridge and both ends flat, even at the outer
			# edge of the apron. Both flanks reach the lip before the deck.
			var ramp := APRON
			if canyon:
				var p := _canonical(Vector2(x,y),n,turns)
				ramp -= 6.0 * (1.0 - smoothstep(16.0,33.0,absf(p.x-55.0)))
			var flat := smoothstep(CAP,ramp,float(border))
			var total := 0.0
			var weighted := 0.0
			var winning := 0.0
			var boundary := 0.0
			var inside_cap := false
			for d:Vector2i in DIRS:
				var depth := float(x if d==Vector2i.LEFT else (n-1-x if d==Vector2i.RIGHT else (y if d==Vector2i.UP else n-1-y)))
				if depth>=APRON:
					continue
				var lateral := float(y if d.x!=0 else x)
				var data:Array = edge_shape[d]
				var offset := absf(lateral-data[0])
				var width := float(data[1])
				if depth<=CAP:
					var rim := 1.0-smoothstep(width+1.0,width+8.0,offset)
					if depth==border and (not inside_cap or rim>winning):
						inside_cap=true
						winning=rim
						boundary=float(data[2])*rim
				var weight := (1.0-smoothstep(CAP,ramp,depth)) * (1.0-smoothstep(width+1.0,width+8.0+maxf(0,depth-CAP)*.58,offset))
				total+=weight
				weighted+=float(data[2])*weight
				winning=maxf(winning, weight) if not inside_cap else winning
			if inside_cap:
				h[idx]=boundary
			elif total>.0001:
				h[idx]=h[idx]*flat + weighted/total*winning
			else:
				h[idx]*=flat
	# Only steep playable strips are transit-only; flat crowns and floors
	# remain open for fights. Existing boundaries still own collision.
	for y:int in range(1,n-1):
		for x:int in range(1,n-1):
			var i := x+y*n
			if not grid.open[i]:
				continue
			var grade := maxf(absf(h[i+1]-h[i-1]),absf(h[i+n]-h[i-n]))*.5
			if grade>=5.5 and biome in ["valley","fishbone","maze","plain"]:
				tags[i]=APPROACH
			elif h[i]>mean*.64+30.0 and grade<3.8:
				tags[i]=PLATFORM
	grid.height_px=h
	grid.height_tags=tags
	grid.elevation_kind={"plain":"oak_watershed","valley":"dual_bank","fishbone":"ridge_road","maze":"forest_watershed"}.get(biome,"level_heart")
	grid.elevation_version=2

static func _spine_at(x:float, points:PackedVector2Array, heights:PackedFloat32Array) -> Vector2:
	if points.size()<2 or points.size()!=heights.size():
		return Vector2(56.0,0.0)
	for j:int in range(1,points.size()):
		if x <= points[j].x:
			var t := smoothstep(points[j-1].x,points[j].x,x)
			return Vector2(lerpf(points[j-1].y,points[j].y,t),lerpf(heights[j-1],heights[j],t))
	return Vector2(points[-1].y,heights[-1])

static func _canonical(p:Vector2,n:int,turns:int) -> Vector2:
	match turns:
		1: return Vector2(p.y,n-1-p.x)
		2: return Vector2(n-1-p.x,n-1-p.y)
		3: return Vector2(n-1-p.y,p.x)
	return p
