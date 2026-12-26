extends "res://tests/rune_draft_flow.gd"
## A repeatable UI + cast test. Keep the recorded playtest clock separate.
const MIST := "sk_mist_flask"

func _run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	if DisplayServer.get_name()!="headless": folder=OS.get_environment("PLAY_OUT")
	if not await _enter_field():
		quit(1)
		return
	var hud=stage.get_node("Interface/CombatHUD")
	var spells=stage.alchemy_system.skills
	var rt=spells.runtime_for(MIST)
	var at:Vector2=stage.player.position+Vector2(125,-22)
	var old_serial:int=kit.start_serial(MIST)
	for tier in [1,2]:
		kit.enqueue("area_%d"%tier)
		kit.queue.front().offers=["area_up","damage_up","kill_chain"]
		_check(stage.open_rune_editor(MIST) and paused and panel.visible,"same editor as gameplay")
		_settle()
		await process_frame
		_move(STONE_LEFT)
		panel._process(.51)
		await _capture("area-card-"+str(tier))
		_drag_to(STONE_LEFT,_bottle(MIST))
		_button(_bottle(MIST),false)
		_settle()
		await process_frame
		_check(not paused and kit.rank(MIST,"area_up")==tier and stage._area_gains.has(MIST),"real pointer drop arms one preview")
		var stale:={"event":"zone_start","target":at,"state":{"kind":"zone","radius":90.0,"family_cast":{"serial":old_serial}}}
		stage._area_receipt(MIST,stale)
		_check(stage._area_gains.has(MIST),"old projectile cannot claim preview")
		spells._begin_cast(rt,stage.player.position)
		old_serial=spells._family_cast.serial
		var radius:float=rt.radius_px()*spells.stat_factor(rt,"area_up",spells._family_cast)
		var old:float=rt.radius_px()*(1.0+kit.stat_bonus("area_up",tier-1))
		spells._resolve_projectile({"impact":"zone_on_hit","finished":false,"runtime":rt,"pos":at,
			"shared_hits":{},"radius":radius,"family_cast":spells._family_cast},at,[],func():pass)
		_check(stage._area_gains.is_empty() and hud._area_left>0.0,"matching zone consumes the receipt")
		_check(hud._area_at==at and hud._area_radii.is_equal_approx(Vector2(old,radius)),"same landing point and actual tier radii")
		print("AREA_RECEIPT ",tier," ",hud._area_radii)
		await _capture("area-ground-"+str(tier))
		hud._process(1.2)
		_check(hud._area_left<=0.0,"comparison expires without player input")
	current_scene=null
	stage.queue_free()
	await process_frame
	print("AREA_221 checks=%d failures=%d"%[checks,failures])
	quit(0 if failures==0 else 1)
