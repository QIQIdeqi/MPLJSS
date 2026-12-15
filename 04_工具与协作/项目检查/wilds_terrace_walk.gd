extends SceneTree
## Isolated controller QA. No edits to player physics, collision, or inputs.
## godot --headless --fixed-fps 60 --path 02_Prototype/AlchemyGodot --script "$PWD/04_工具与协作/项目检查/wilds_terrace_walk.gd" -- --migration-test
## On a graphical display use --capture and optionally --flat after --migration-test.
const C := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
var field
var failed := false
var flat := false
var player:CharacterBody2D
var samples := PackedFloat32Array()

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, label:String) -> void:
	if not ok:
		if not failed:
			push_error(label)
		failed=true

func move_to(point:Vector2, collide:=false) -> void:
	var delta:=point-player.position
	var action:=("move_right" if delta.x>0 else "move_left") if absf(delta.x)>absf(delta.y) else ("move_down" if delta.y>0 else "move_up")
	Input.action_press(action)
	var contacts:=0
	for i in 250:
		var old:=player.position
		await physics_frame
		samples.append(field.surface_height_px(player.position))
		if player.get_slide_collision_count()>0:
			contacts+=1
			if contacts>=4:
				break
		if point.distance_to(player.position)<2.6:
			break
		check(collide or player.position.distance_to(old)>.01,"stalled")
	Input.action_release(action)
	await physics_frame
	print("walk to ",point," actual=",player.position," hits=",contacts," height=",field.surface_height_px(player.position))
	check(contacts>=4 and player.position.distance_to(point)>24 if collide else contacts==0 and player.position.distance_to(point)<2.6,"unexpected collision or missed endpoint")

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not args.has("--migration-test"):
		quit(2)
		return
	flat=args.has("--flat")
	var capture:=args.has("--capture")
	var key:=Vector2i(2,-3)
	field=load("res://scenes/levels/greyford_wilds.tscn").instantiate()
	field.field_seed=1
	field._seed_prepared=true
	root.add_child(field)
	current_scene=field
	await process_frame
	field.set_physics_process(false)
	player=field.player
	var generated:=C.generate(field.terrain_seed,key)
	if flat:
		generated.grid.height_px.fill(0)
	var chunk:Dictionary=field._load_chunk(key,generated)
	if flat:
		chunk.grid.height_px.fill(0)
	var space=field._chunk_space[key]
	var links:Array=chunk.grid.elevation_links
	var c:Vector2i=chunk.grid.elevation_center
	print("seed=",field.terrain_seed," key=",key," links=",links," center=",c," mask_hash=",hash(chunk.grid.open)," flat=",flat)
	check(links[1].y==links[0].y,"expected horizontal terrace")
	field.place_player_for_gate(space.cell_center(c if capture else links[0]-Vector2i(2,0)))
	field.encounter.sync_active_chunk(key)
	await physics_frame
	if capture:
		player.set_physics_process(false)
		for i in 45:
			field._stream()
			field.world_events.tick(0.0)
			await process_frame
			if i>12 and not field._art_painters.has(key) and field._chunk_art.has(key):
				break
		check(field.active_key==key and field._chunk_art.has(key),"target art not mounted")
		for i in 7:
			await process_frame
		await RenderingServer.frame_post_draw
		print("height_at_center=",field.surface_height_px(player.position))
		check(root.get_texture().get_image().save_png("res://.godot/terrace_"+("flat" if flat else "raised")+".png")==OK,"save")
	else:
		check(player.is_physics_processing() and not player.locked,"controller inactive")
		await move_to(space.cell_center(c))
		var peak:=samples.size()-1
		await move_to(space.cell_center(links[1]+Vector2i(2,0)))
		var step:=0.0
		for j in range(1,samples.size()):
			var dh:=samples[j]-samples[j-1]
			step=maxf(step,absf(dh))
			check(dh>-.01 if j<=peak else dh<.01,"non-monotonic ramp")
		print("frames=",samples.size()," max delta=",step," peak=",samples[peak])
		check(samples[0]==0 and samples[peak]==(0.0 if flat else 72.0) and samples[-1]==0 and step<4,"incorrect profile")
		var low:=c+Vector2i(0,-chunk.grid.elevation_extent.y-2)
		await move_to(space.cell_center(Vector2i(links[1].x+2,low.y)))
		await move_to(space.cell_center(low))
		await move_to(space.cell_center(c),true)
		check(field.surface_height_px(player.position)<0.1,"cliff shortcut gained height")
	field.queue_free()
	for i in 4:
		await process_frame
	print("TERRACE WALK pass=",not failed)
	quit(int(failed))
