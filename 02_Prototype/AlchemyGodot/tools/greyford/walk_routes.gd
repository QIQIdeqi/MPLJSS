extends SceneTree
## Same script for base + candidate. A* proposes waypoints only. Actual movement
## uses Input actions and the production Lilita CharacterBody2D, no dashing.
const STEP:=12
const CONTROL:=[&"move_right",&"move_left",&"move_down",&"move_up"]
var village
var player: CharacterBody2D
var grid:=AStarGrid2D.new()
var report:Dictionary={}
var failed:=false
func _initialize():run.call_deferred()
func vlist(p:Vector2)->Array:return [p.x,p.y]
func run():
	var menu=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	menu.save_path="user://qa_route_%d_%d.cfg"%[OS.get_process_id(),Time.get_ticks_usec()]
	root.add_child(menu);current_scene=menu
	menu.get_node("Actions/Start").pressed.emit();menu.prologue.finish_prologue();village=current_scene
	for n in 8:await physics_frame
	player=village.player
	var start:Vector2=village.cottage.DOOR+Vector2.DOWN*22.
	var gate:Vector2=village.GATE+Vector2.DOWN*57.
	var extent:=Rect2(start,Vector2.ZERO).expand(gate).grow(1050)
	if village.village_layout.layout.has("markers"):
		for raw in village.village_layout.layout.markers.values():
			extent=extent.expand(village.village_layout.to_pixel(village.village_layout.vec(raw)))
	var lo:=Vector2i((extent.position/STEP).floor());var hi:=Vector2i((extent.end/STEP).ceil())
	grid.region=Rect2i(lo,hi-lo+Vector2i.ONE);grid.cell_size=Vector2(STEP,STEP);grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES;grid.update()
	var q:=PhysicsShapeQueryParameters2D.new()
	# Single-pixel clearance for stable input and not cutting corners.
	var circle:=CircleShape2D.new();circle.radius=player.get_node("Feet").shape.radius+2.;q.shape=circle;q.collision_mask=player.collision_mask;q.exclude=[player.get_rid()]
	var space:=player.get_world_2d().direct_space_state
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var node:=Vector2i(x,y);q.transform=Transform2D(0,Vector2(node)*STEP)
			if not space.intersect_shape(q,1).is_empty():grid.set_point_solid(node)
	report={"engine":Engine.get_version_info().string,"scene":village.scene_file_path,"method":"real menu; A* proposes collision-checked waypoints; real physics input actions only per leg; seed player only at start of benchmark","speed":player.WALK_SPEED,"rate":Engine.physics_ticks_per_second,"door_px":vlist(start),"gate_px":vlist(gate),"loop":[]}
	print("GRID a=",available(start)," b=",available(gate)," s=",grid.region," gate=",gate)
	player.position=start
	for i in 3:
		var out=await walk(start,gate);var back={}
		if out.ok:back=await walk(player.position,start)
		report.loop.append({"out":out,"back":back});print("ROUTE ",i," ",JSON.stringify(report.loop[-1]))
		if not out.ok or not back.get("ok",false): failed=true;break
	if OS.get_environment("GREYFORD_ALL")=="1" or get_script().resource_path.ends_with("village_v2_full_review.gd"): await extra_routes()
	var dest:=OS.get_environment("GREYFORD_ROUTE")
	if not dest.is_empty():
		var fp:=FileAccess.open(dest,FileAccess.WRITE);fp.store_string(JSON.stringify(report,"  "))
	quit(int(failed))
func available(at:Vector2)->Vector2i:
	var center:=Vector2i((at/STEP).round()); var best:=Vector2i(99999,99999);var dist:=INF
	for dx in range(-4,5):
		for dy in range(-4,5):
			var p:=center+Vector2i(dx,dy)
			if not grid.region.has_point(p) or grid.is_point_solid(p):continue
			var end:=Vector2(p)*STEP
			if at.distance_squared_to(end)<dist and not blocked(at,end):best=p;dist=at.distance_squared_to(end)
	return best
func blocked(a:Vector2,b:Vector2)->bool:
	if a.distance_squared_to(b)<.25:return false
	return player.test_move(Transform2D(0,a),b-a)
func path_to(a:Vector2,b:Vector2)->PackedVector2Array:
	var start:=available(a);var end:=available(b)
	if start.x==99999 or end.x==99999:return []
	var pts:=grid.get_point_path(start,end)
	if pts.is_empty():return []
	pts.insert(0,a);pts.push_back(b);var result:=PackedVector2Array([a])
	var j:=0
	while j<pts.size()-1:
		var far:=j+1
		for k in range(j+1,pts.size()):
			if blocked(pts[j],pts[k]):break
			far=k
		result.append(pts[far]);j=far
	return result
func release():
	for a in CONTROL:Input.action_release(a)
func walk(a:Vector2,b:Vector2)->Dictionary:
	return await follow(path_to(a,b),a,b)

func follow(pts:PackedVector2Array,a:Vector2,b:Vector2)->Dictionary:
	var visited:Array=[];var distance:=0.;var frames:=0
	if pts.is_empty():return {"ok":false,"error":"no collision-clear grid path","from":vlist(a),"to":vlist(b)}
	var before:=Time.get_ticks_usec()
	for j in range(1,pts.size()):
		var g:=pts[j]
		var steps:=0;var stuck:=0
		while player.position.distance_to(g)>3.8 and steps<1200:
			var prev:=player.position;var direction:Vector2=player.position.direction_to(g)
			var strengths:=[direction.x,-direction.x,direction.y,-direction.y]
			for i in CONTROL.size():
				if strengths[i]>0:Input.action_press(CONTROL[i],strengths[i])
				else:Input.action_release(CONTROL[i])
			await physics_frame
			var ds:=prev.distance_to(player.position);distance+=ds;frames+=1;steps+=1;stuck=stuck+1 if ds<.2 else 0
			if stuck>=10:break
		release()
		visited.append(vlist(player.position))
		if player.position.distance_to(g)>4.1:return {"ok":false,"error":"actual player movement blocked","locked":player.locked,"facing":player.facing,"at":vlist(player.position),"waypoint":vlist(g),"visited":visited,"frames":frames}
	release()
	return {"ok":true,"path_px":snappedf(distance,.01),"sim_seconds":frames/float(Engine.physics_ticks_per_second),"run_wall_seconds":(Time.get_ticks_usec()-before)/1000000.,"frames":frames,"visited":visited}

func extra_routes():
	var m=village.village_layout;report["district_routes"]={}
	var tracks:Dictionary={}
	for r:Dictionary in m.layout.roads:
		tracks[r.id]=r.points
	for row in m.layout.bridges:
		tracks[row.id]=[row.a,row.b]
	report["segmented"]={}
	var start:Vector2=village.cottage.DOOR+Vector2.DOWN*22.
	var gate:Vector2=village.GATE+Vector2.DOWN*57.
	for route:String in ["WillowSlip","WellStair"]:
		var bridge:Array=tracks.WestBridge;var path:Array=tracks[route]
		var mid:int=6 if route=="WillowSlip" else floori(path.size()*.5)
		var checkpoints:=[["bridge-west",m.to_pixel(m.vec(bridge[0]))],["bridge-east",m.to_pixel(m.vec(bridge[1]))],["approach",m.to_pixel(m.vec(path[0]))],["mid-grade",m.to_pixel(m.vec(path[mid]))],["crest",m.to_pixel(m.vec(path[-1]))],["gate",gate]]
		player.position=start;await physics_frame
		var legs:=[]
		for c in checkpoints:
			var leg=await walk(player.position,c[1]);legs.append({"name":c[0],"walk":leg})
			if not leg.ok:failed=true;break
		report.segmented[route]=legs
	for id in ["WestBridge","WellStair","WillowSlip","NorthPatrol","GuardWalk","TrainingWest","TrainingEast","GardenEntrance","QuietTerraceRim","GardenStair","MillStair","LowBankLoop","MillCourt"]:
		var raw:Array=tracks[id];var pts:=PackedVector2Array()
		for wp in raw:pts.append(m.to_pixel(m.vec(wp)))
		player.position=pts[0];await physics_frame
		var fwd=await follow(pts,pts[0],pts[-1]);pts.reverse()
		player.position=pts[0];await physics_frame
		var back=await follow(pts,pts[0],pts[-1])
		report.district_routes[id]={"out":fwd,"back":back}
		print("AXIS ",id," ",fwd.ok," ",back.ok," ",fwd.get("at",[])," ",fwd.get("waypoint",[]))
		if not fwd.ok or not back.ok:failed=true
	var body=village.village_view.world_view.scenery.full_layout
	var mill=body.get_node("Watermill/WatermillFacets").wheel
	var tip:Vector3 = mill.to_global(Vector3(0,-mill.rim_radius,mill.outer_rim_z-.07))
	var east:PackedVector3Array=body.points(m.layout.paths.south_bank)
	report["mill_paddle_bottom"]=[tip.x,tip.y,tip.z];report["mill_bank_x"]=body._shore_x(east,tip.z)
	report["catalog_errors"]=Array(village.level_catalog.validation_errors())
	report["destinations"]=[]
	for ent in village.level_catalog.selectable_levels():report.destinations.append(str(ent.level_id))
	report["practice"]=[]
	for i in 3:
		var at:Vector3=m.practice_targets[i]+Vector3(0,0,.7)
		player.position=m.to_pixel(at);await physics_frame
		for k in 20:await physics_frame
		var yard=village.practice_yard
		var available:bool=yard.available(m,player.position,village.BASIC_BOLT_REACH)
		var action:=InputEventAction.new();action.action=&"interact";action.pressed=true
		village.town_input(action)
		for k in 120:await physics_frame
		var fired:=is_instance_valid(yard.stage);var hp:Array=[];var fb:=[]
		if fired:
			for enemy:Dictionary in yard.stage.enemies:hp.append(enemy.get("hp",-1))
			for numeral in yard.stage.straw_fx.numbers:fb.append(str(numeral.text))
			village.town_input(action)
		report.practice.append({"i":i,"available":available,"active":fired,"health":hp,"hits":fb})
