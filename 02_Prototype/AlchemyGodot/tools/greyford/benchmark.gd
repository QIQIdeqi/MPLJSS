extends SceneTree
## Measure wall intervals of full engine loops, not rendered FPS on a dummy driver.
func _initialize():run.call_deferred()
func stats(values:Array)->Dictionary:
	values.sort()
	return {"p50_ms":values[floori((values.size()-1)*.5)],"p95_ms":values[floori((values.size()-1)*.95)],"p99_ms":values[floori((values.size()-1)*.99)],"max_ms":values[-1]}
func run():
	var menu=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu);current_scene=menu
	await process_frame
	var start:=Time.get_ticks_usec()
	menu.get_node("Actions/Start").pressed.emit()
	menu.prologue.get_node("Controls/Skip").pressed.emit()
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	for i in 15000:
		if current_scene!=menu:break
		await process_frame
	var elapsed:=Time.get_ticks_usec()-start
	var f=current_scene
	if not f or not "village_layout" in f or not f.startup_complete:push_error("Menu/prologue failed");quit(2);return
	var m=f.village_layout;var well:Vector3=m.anchors["Well"]
	f.player.position=m.to_pixel(well+Vector3(0,0,.69))
	for i in 60:await physics_frame
	var t:=Time.get_ticks_usec();var samples:=[];var physics:=[];var starts:=[]
	for i in 900:
		if i%150==0:
			Input.action_release(&"move_right");Input.action_release(&"move_left")
			Input.action_press(&"move_right" if (i/150)%2==0 else &"move_left")
		await process_frame
		var now:=Time.get_ticks_usec();samples.append((now-t)/1000.);t=now
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.)
		starts.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.)
	Input.action_release(&"move_left");Input.action_release(&"move_right")
	var rec:={"engine":Engine.get_version_info().string,"driver":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"entry_wall_ms":elapsed/1000.,"frames":samples.size(),"wall_loop":stats(samples),"sampled_physics":stats(physics),"sampled_process":stats(starts),"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),"static_peak_bytes":OS.get_static_memory_peak_usage(),"submitted_draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"note":"Unpaced engine process intervals at fixed simulation delta. Never report headless timings as rendered frame times or GPU qualification."}
	print("GREYFORD_BENCH ",JSON.stringify(rec))
	quit(0)
