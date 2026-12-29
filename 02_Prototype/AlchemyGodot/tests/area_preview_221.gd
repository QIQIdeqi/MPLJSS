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
	var row=stage.enemy_config.row_for_kind(stage.FIELD_ENEMY.Kind.SLIME)
	var foes:=[stage.add_enemy_at(row,at,90.0)]
	for runtime in spells.runtimes:
		runtime.cooldown_left=40.0
	for tier in [1,2]:
		# Keep a real, pre-upgrade bottle in flight while choosing the rune.
		rt.cooldown_left=0.0
		spells.cast_equipped(1.0/60.0,stage.player.position,foes,stage.damage_brew_enemy)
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
		for frame in 35:
			spells.cast_equipped(1.0/60.0,stage.player.position,foes,stage.damage_brew_enemy)
		_check(stage._area_gains.has(MIST),"old projectile cannot claim preview")
		rt.cooldown_left=0.0
		spells.cast_equipped(1.0/60.0,stage.player.position,foes,stage.damage_brew_enemy)
		_check(stage._area_gains.has(MIST) and hud._area_left<=0.0,"no comparison before the bottle lands")
		var radius:float=rt.radius_px()*spells.stat_factor(rt,"area_up")
		var old:float=rt.radius_px()*(1.0+kit.stat_bonus("area_up",tier-1))
		for frame in 35:
			spells.cast_equipped(1.0/60.0,stage.player.position,foes,stage.damage_brew_enemy)
			if stage._area_gains.is_empty(): break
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
