extends "res://tests/campaign_v5_quest_compat.gd"
## Test the real action and the two temporary slots on each later field.
const R = preload("res://scripts/trial_battle.gd")
const Profile = preload("res://scripts/run/profile_store.gd")

func tap_mix(stage):
	var key:=InputEventKey.new()
	key.keycode=KEY_Q
	key.physical_keycode=KEY_Q
	key.pressed=true
	root.push_input(key)
	await process_frame
	key=key.duplicate()
	key.pressed=false
	root.push_input(key)
	await process_frame
	return stage.get_node_or_null("Interface/NovicePage")

func run():
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	for id in ["manor_03","pilgrimage_04","capital_05"]:
		var f=load("res://scenes/levels/%s.tscn"%id).instantiate()
		f.save_path="user://mix222_"+id+".cfg"
		f.field_seed=27711
		f.save.set_value("trial","starter","mist")
		f.save.set_value("trial","foraged",true)
		f.save.set_value("quality_skills","version",Profile.QUALITY_SAVE_VERSION)
		f.save.set_value("quality_skills","stock",{R.MIST:1})
		f.save.set_value("quality_skills","loadout",[R.MIST])
		root.add_child(f)
		current_scene=f
		f.set_physics_process(false)
		f.player.set_physics_process(false)
		await physics_frame
		var g=f.quality_gathering
		var battle=f.quality_battle
		expect(f.startup_complete and g.tracking and f.trial_battle!=null and battle.active==[R.MIST],id+" one bottle entry")
		expect(g.mix_options()==[R.NEEDLE,R.OIL],id+" both real partners available")
		g._physics_process(0.1)
		expect("野外调和" in str(g.shortcut_rows) and "野外调和" not in g.route.text,id+" low stock guidance in HUD only")
		var menu=await tap_mix(f)
		expect(menu!=null and paused and menu.mode=="mix",id+" Q opens the field book")
		if menu:
			menu.book.get_node("Mix0").pressed.emit()
			await process_frame
			expect(not paused and R.can_react(battle.active) and battle.field_mix==[R.NEEDLE],id+" dew pair goes live")
			expect(not g.mix_available(),id+" no free second choice")
			var locked=await tap_mix(f)
			expect(locked and locked.book.has_node("Close") and not locked.book.has_node("Mix0"),id+" explain how exploration unlocks the next choice")
			if locked: locked.book.get_node("Close").pressed.emit()
			await process_frame
			g.sites[0].harvested=true
			expect(g.mix_available() and g.add_sample(R.OIL),id+" sample unlocks second choice")
			expect(not g.mix_available() and battle.field_mix.size()==2 and battle.active.size()==3,id+" no third sample")
			var transfer:Dictionary=f.capture_run().quality_battle
			expect(f.QUALITY_BATTLE.saved_slot_order(transfer)==[R.MIST,R.NEEDLE,R.OIL] and transfer.planned==[R.MIST],id+" paid and borrowed slots stay distinct at gate")
			expect(f.profile_store.quality_skill_stock()=={R.MIST:1},id+" no stock charge on Q")
		paused=false
		current_scene=null
		f.free()
		await process_frame
	print("FIELD_MIX_222 checks=",checks," failures=",failed)
	quit(int(failed>0))
