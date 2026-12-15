extends SceneTree
const C:=preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const E:=preload("res://scripts/expedition_rebuild/surface_elevation_v5.gd")
const SPACE:=preload("res://scripts/expedition_rebuild/grid_space.gd")
const NAV:=preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const W:=C.W
const N:=W*W
const DIRS:=[-1,1,-W,W]
func relief(layout:Dictionary) -> Dictionary:
	var g:Dictionary=layout.grid
	var walls:PackedByteArray=g.open.duplicate()
	var reserved:=PackedByteArray()
	reserved.resize(N)
	reserved.fill(1)
	var bcount:=0
	if g.has("height_tags"):
		for i in N:
			if g.height_tags[i]==3:
				walls[i]=1
			elif g.height_tags[i]==2:
				bcount+=1
	var dist:=PackedInt32Array()
	dist.resize(N)
	dist.fill(9999)
	for m:Dictionary in layout.terrain_marks:
		if m.kind=="river":
			E._reserve(reserved,W,(m.center-g.origin)/C.CELL,10)
			continue
		if not m.kind in ["giant_tree","woods","ridge"]:
			continue
		var box:=Rect2i((m.bounds.position-g.origin)/C.CELL,m.bounds.size/C.CELL).intersection(Rect2i(1,1,W-2,W-2))
		for y in range(box.position.y,box.end.y):
			for x in range(box.position.x,box.end.x):
				if not walls[x+y*W]:
					dist[x+y*W]=0
	for site:Dictionary in layout.sites+layout.combat_sites:
		E._reserve(reserved,W,(site.position-g.origin)/C.CELL,site.radius/C.CELL+1)
	for p:Vector2 in layout.boss_candidates+[layout.start]:
		E._reserve(reserved,W,(p-g.origin)/C.CELL,5)
	var safe:=PackedInt32Array()
	safe.resize(N)
	for i in N:
		var x:=i%W
		var y:=i/W
		if not reserved[i] or g.gorge[i] or g.bridge[i] or min(x,y,W-1-x,W-1-y)<=3:
			safe[i]=0
		else:
			safe[i]=9999
	for values:PackedInt32Array in [safe,dist]:
		for i in range(W+1,N-W-1):
			if i%W==0 or i%W==W-1:
				continue
			values[i]=min(values[i],values[i-1]+3,values[i-W]+3,values[i-W-1]+4,values[i-W+1]+4)
		for i in range(N-W-2,W,-1):
			if i%W==0 or i%W==W-1:
				continue
			values[i]=min(values[i],values[i+1]+3,values[i+W]+3,values[i+W+1]+4,values[i+W-1]+4)
	var h:=PackedFloat32Array()
	h.resize(N)
	for i in N:
		h[i]=clampf(mini(76-dist[i],safe[i])*3,0,72)
	g.open=walls
	var space:=SPACE.new()
	space.setup(layout)
	var route:=NAV.build(space,28)
	var crest:=PackedByteArray()
	crest.resize(N)
	for i in N:
		if h[i]==72 and not route.is_point_solid(Vector2i(i%W,i/W)):
			crest[i]=1
	var largest:=0
	var strong:=0
	var entrances:=[]
	for i in N:
		if crest[i]==0:
			continue
		var queue:=PackedInt32Array([i])
		crest[i]=0
		var cursor:=0
		var anchored:=false
		while cursor<queue.size():
			var at:=queue[cursor]
			cursor+=1
			anchored=anchored or dist[at]<=7
			for d:int in DIRS:
				if crest[at+d]:
					crest[at+d]=0
					queue.append(at+d)
		largest=maxi(largest,queue.size())
		if anchored and queue.size()>strong:
			strong=queue.size()
			var pairs: Array[Vector2i]=[]
			var span:=0.0
			entrances=[]
			for at in queue:
				var start:=Vector2i(at%W,at/W)
				for d:Vector2i in C.CARDINAL:
					var q:=start+d
					if h[q.x+q.y*W]>=72:
						continue
					for j in 17:
						var i2:=q.x+q.y*W
						if route.is_point_solid(q) or h[i2]>h[i2-d.x-d.y*W]:
							break
						if h[i2]==0:
							if space.segment_clear(space.cell_center(start),space.cell_center(q),28):
								for other in pairs:
									if other.distance_to(q)>span:
										span=other.distance_to(q)
										entrances=[other,q]
								pairs.append(q)
							break
						q+=d
			if span<16: entrances=[]
	return {"crest":largest,"B_total":bcount,"attached":strong,"entries":entrances}
func _initialize():
	var total:={}
	for x in range(-3,4):
		for y in range(-4,4):
			var k:=Vector2i(x,y)
			var kind:=C.biome_at(1,k)
			if kind not in ["plain","valley"]:
				continue
			var layout:=C.generate(1,k)
			var res:=relief(layout)
			print(k," ",kind," ",res)
			if not total.has(kind):
				total[kind]={"n":0,"valid":0,"crest":0,"B":0}
			total[kind].n+=1
			total[kind].valid+=int(res.attached>=120 and not res.entries.is_empty())
			total[kind].crest+=res.attached
			total[kind].B+=res.B_total
	print(total)
	quit()
