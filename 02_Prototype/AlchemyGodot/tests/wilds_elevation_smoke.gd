extends SceneTree
const C := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const E := preload("res://scripts/expedition_rebuild/surface_elevation_v5.gd")
const Space := preload("res://scripts/expedition_rebuild/grid_space.gd")
const Route := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
var failed := 0
var checks := 0

func check(ok:bool, note:String) -> void:
	checks += 1
	if not ok:
		failed += 1
		if failed<=6:
			push_error(note)

func _initialize() -> void:
	var counts := {}
	var usec := 0
	for x in range(-3,4):
		for y in range(-4,4):
			var begin := Time.get_ticks_usec()
			# Explicit V1 control: this test checks named terrace sockets and
			# the original zero-height rim. V2 gets independent full-loop QA.
			var layout := C.generate(1,Vector2i(x,y),true)
			usec += Time.get_ticks_usec()-begin
			var g:Dictionary = layout.grid
			var mode:String = g.get("elevation_kind","flat")
			var label := str(layout.biome,":",mode)
			counts[label]=counts.get(label,0)+1
			if mode=="flat":
				check(layout.biome!="fishbone" and not g.has("height_px"),"unexpected flat "+label)
				continue
			var h:PackedFloat32Array = g.height_px
			var tags:PackedByteArray = g.height_tags
			var ok := h.size()==C.W*C.W and tags.size()==h.size()
			var peak := 0.0
			var bottom := 0.0
			for i in h.size():
				var col := i%C.W
				var row := i/C.W
				if mini(mini(col,row),C.W-1-maxi(col,row))<=C.APERTURE_DEPTH or g.bridge[i] or g.gorge[i]:
					ok = ok and h[i]==0
				if not g.open[i]:
					continue
				peak = maxf(peak,h[i])
				bottom = minf(bottom,h[i])
				ok = ok and tags[i]!=E.BANK and is_finite(h[i])
				if col>0 and g.open[i-1]:
					ok = ok and absf(h[i]-h[i-1])<=12.01
				if row>0 and g.open[i-C.W]:
					ok = ok and absf(h[i]-h[i-C.W])<=12.01
			check(ok and (mode!="rolling" or bottom< -19.0) and peak>64 and peak<=72.01,"bad grade or edge "+str(layout.key))
			if mode=="terrace":
				_test_links(layout)
	for label:String in ["plain:terrace","valley:terrace","fishbone:rolling","maze:flat"]:
		check(counts.has(label),label)
	print("WILDS ELEVATION V1 CONTROL ",checks-failed,"/",checks," generation_ms=",usec*.001," ",counts)
	quit(int(failed>0))

func _test_links(layout:Dictionary) -> void:
	var space := Space.new()
	space.setup(layout)
	var g:Dictionary = layout.grid
	var c:Vector2i = g.elevation_center
	var a:Vector2i = g.elevation_links[0]
	var b:Vector2i = g.elevation_links[1]
	var step := (b-a).sign()
	var side := Vector2i(step.y,step.x)
	var half_width:int = g.elevation_extent.y
	var low:=c+side*(half_width+2)
	check(g.height_px[c.x+c.y*C.W]==E.RISE and space.contains(space.cell_center(low))
		and not space.segment_clear(space.cell_center(low),space.cell_center(c),9),"solid bank")
	for radius:float in [16.0,28.0]:
		var grid := Route.build(space,radius)
		var approach := space.point_cell(layout.start)
		check(not grid.get_id_path(approach,c).is_empty(),"isolated shelf "+str(layout.key))
		for mouth:Vector2i in [a,b]:
			check(space.segment_clear(space.cell_center(mouth),space.cell_center(c),radius),"ramp clearance")
			var cut := mouth+(c-mouth).sign()*2
			for offset in range(-half_width,half_width+1):
				grid.set_point_solid(cut+side*offset)
			check(grid.get_id_path(approach,c).is_empty()==(mouth==b),"only the second cut seals the shelf")
