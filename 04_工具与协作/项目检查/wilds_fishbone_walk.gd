extends SceneTree
## Outside exported project. Run from repo root:
## godot --headless --fixed-fps 60 --path 02_Prototype/AlchemyGodot --script "$PWD/04_工具与协作/项目检查/wilds_fishbone_walk.gd" -- --migration-test
## With GPU use --fixed-fps 60 and append --capture after --migration-test for a midpoint atlas inspection.
const ROUTE := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const KEY := Vector2i(0,-4)
const MID := Vector2i(64,56)
const ACTIONS := ["move_left","move_right","move_up","move_down"]
var field
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,why:String) -> void:
	if not ok:
		push_error(why)
		failed = true

func capture(label:String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://.godot/fishbone_"+label+".png")==OK,label)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	field=load("res://scenes/levels/greyford_wilds.tscn").instantiate()
	field.field_seed=1
	field._seed_prepared=true
	root.add_child(field)
	current_scene=field
	await process_frame
	field.set_physics_process(false) # No hostile aggro/combat in this movement fixture.
	var chunk:Dictionary=field._load_chunk(KEY)
	var space=field._chunk_space[KEY]
	var player:CharacterBody2D=field.player
	check(chunk.biome=="fishbone" and field.terrain_seed==1,"expected signed fishbone")
	var nav:=ROUTE.build(space,16.0)
	nav.default_estimate_heuristic=AStarGrid2D.HEURISTIC_MANHATTAN
	var a:Vector2i=chunk.seams[Vector2i.LEFT].cell+Vector2i(3,0)
	var b:Vector2i=chunk.seams[Vector2i.RIGHT].cell-Vector2i(3,0)
	var direct:=nav.get_id_path(a,b)
	check(direct[direct.size()>>1]==MID,"baseline road midpoint")
	# Counterfactual obstruction affects the search only, never production collision.
	var obstruction:=Rect2i(MID-Vector2i(6,6),Vector2i(13,13))
	nav.fill_solid_region(obstruction)
	var path:=nav.get_id_path(a,b)
	print("FISH direct=",direct.size()-1," alternate=",path.size()-1," collider_count=",field._chunk_physics[KEY].get_child_count())
	if path.is_empty():
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--capture"):
		player.set_physics_process(false)
		field.place_player_for_gate(space.cell_center(path[60]))
		field.encounter.sync_active_chunk(KEY)
		for i in 160:
			field._stream()
			field.world_events.tick(0.0)
			await process_frame
			if i>8 and field._art_painters.is_empty() and field._chunk_art.has(KEY):
				break
		check(field.active_key==KEY and field._chunk_art.has(KEY),"visible target")
		await capture("road")
		for pressed in [true,false]:
			var event:=InputEventKey.new()
			event.keycode=KEY_M
			event.physical_keycode=KEY_M
			event.pressed=pressed
			root.push_input(event,true)
		await capture("atlas")
		check(field.topology_ui.atlas,"M atlas opened")
	else:
		# Place only once, then use the unmodified Lilita input and physics.
		field.place_player_for_gate(space.cell_center(a))
		field.encounter.sync_active_chunk(KEY)
		await physics_frame
		check(player.is_physics_processing() and not player.locked,"controller active")
		var ticks:=0
		var contacts:=0
		var stuck:=0
		var worst:=0
		var flank:=false
		for j in range(1,path.size()):
			var to:Vector2=space.cell_center(path[j])
			for i in 20:
				var delta:=to-player.position
				if delta.length()<=2.6:
					break
				var dir:=delta.normalized()
				var strengths:=[-dir.x,dir.x,-dir.y,dir.y]
				for k in 4:
					if strengths[k]>0:
						Input.action_press(ACTIONS[k],strengths[k])
					else:
						Input.action_release(ACTIONS[k])
				var old:=player.position
				await physics_frame
				ticks+=1
				contacts+=player.get_slide_collision_count()
				stuck=stuck+1 if player.position.distance_to(old)<0.01 else 0
				worst=maxi(worst,stuck)
				var cell:Vector2i=space.point_cell(player.position)
				flank=flank or (cell.x==55 and cell.y<=38)
				check(not obstruction.has_point(cell) and field.lab_can_walk(player.position,9.0),"off path at "+str(cell))
			check(player.position.distance_to(to)<=2.6,"missed "+str(path[j])+" at "+str(player.position))
			if failed:
				break
		for action in ACTIONS:
			Input.action_release(action)
		check(flank and space.point_cell(player.position)==b and worst==0,"reach exit via curved flank without stalls")
		print("FISH_WALK ticks=",ticks," slide_contacts=",contacts," longest_stall=",worst," exit=",space.point_cell(player.position)," flank=",flank)
	field.queue_free()
	for i in 4:
		await process_frame
	quit(int(failed))
