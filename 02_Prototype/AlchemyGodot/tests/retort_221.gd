extends "res://tests/manor_battle_flow.gd"
## Mechanic regression. These fixed encounters are never timed playtest samples.
const PAIR := ["sk_firewall","sk_mist_flask"]
const FULL := ["sk_condensing_tube","sk_bubble","sk_mist_flask","sk_fireball","sk_wave"]
var departure:Dictionary

func fixture(ids:Array,trial:bool) -> void:
	field=load(OUTSKIRTS).instantiate()
	field.stage_active=false
	field.field_seed=77
	if trial: field.save.set_value("trial","starter","mist")
	field.incoming_run=departure.duplicate(true)
	field.incoming_run.quality_battle={"version":2,"planned":ids}
	root.add_child(field)
	current_scene=field
	start()
	await physics_frame
	await physics_frame
	check(boss.mist_hunt==trial and field.quality_battle.active==ids,"fixture: campaign, ordered kit and starter flag")
	room.stain_rent(2)
	check(room.stained==0,"no advance credit before the summon")
	tick(164)
	check(room.members.size()==6 and is_equal_approx(boss.max_hp,2400.0),"summon count unchanged; landlord gains 50% HP")

func resolve(expected:int) -> void:
	var xp:int=field.xp
	var loot:int=field.coins
	var drops:int=field.pickups.size()
	var before:float=boss.entry.hp
	tick(638)
	check(room.action=="rent" and room._main.stained==expected,"rent warning matches the actual projected payment")
	if expected==2:
		await frame("rent-warning")
	var savepoint:Dictionary=room.snapshot()
	room.restore(savepoint)
	check(room.stained==expected,"checkpoint preserves pending shares")
	tick(70)
	var damage:float=before-boss.entry.hp
	print("RENT_PROBE shares=",expected," shield=",room.shield," hp_delta=",damage," dt=",room._cycle)
	check(is_equal_approx(room.shield,(6-expected)*40.0),"only surviving untreated grain grants a ward")
	check(is_equal_approx(damage,16.0*expected),"each treated share bypasses the fresh ward once")
	check(room.rent_turned==expected and is_equal_approx(room.returned_damage,damage) and room.stained==0,"settlement counters are actual HP, not a prediction")
	check(field.xp==xp and field.coins==loot and field.pickups.size()==drops and room.members.is_empty(),"rent counters never grant loot")
	if expected==2:
		await frame("rent-settled")
	room.restore(room.snapshot())
	tick(25)
	check(room.rent_turned==expected and is_equal_approx(before-boss.entry.hp,damage),"restore cannot collect twice")
	tick(351)
	check(room.shield==0.0 and room.stained==0,"shield and dye do not leak to another harvest")
	field.queue_free()
	await process_frame

func spring_case(retry:bool,cleared:bool) -> void:
	await fixture(PAIR,true)
	field.save.set_value("trial","retry",retry)
	boss.first_encounter=not cleared
	var kit=field.quality_battle
	kit.spring="clear"
	for id in PAIR: field.trial_battle.react(field,room.members[0],id)
	check(boss.spring_charge,"all sampled encounters can prime a seal counter")
	tick(361)
	check(room.action=="seal" and "将打断" in boss.attack_hint(),"warning matches a primed sample")
	tick(49)
	check(not boss.spring_charge and room.action!="seal","one real seal consumes the stored sample")
	kit.sealed_waves+=1 # tick() advances the arena without field._physics_process
	field.trial_battle.elapsed+=5.1
	for id in PAIR: field.trial_battle.react(field,room.members[1],id)
	check(kit.pair_hits==2 and boss.spring_charge==cleared,"only revisits can replenish a spent counter")
	field.queue_free()
	await process_frame

func ward_case() -> void:
	await fixture(PAIR,true)
	var kit=field.quality_battle
	var mix=field.trial_battle
	kit.gate_brew="ward"
	boss.quenched=true
	for id in PAIR: mix.react(field,room.members[0],id)
	check(boss.ward_ready and boss.quenched,"double reaction on a straw hand grants ward but saves quench for the boss")
	mix.elapsed+=5.1
	for id in PAIR: mix.react(field,room.members[1],id)
	var entered:float=field.hp
	field.hurt_cooldown=0
	field.hurt(16.0)
	check(is_equal_approx(entered-field.hp,2.0) and kit.ward_block==14 and not boss.ward_ready,"two reactions do not stack, one real hit spends up to fourteen")
	field.hurt_cooldown=0
	field.hurt(5.0)
	check(is_equal_approx(entered-field.hp,7.0) and kit.ward_block==14,"no extra guard without another reaction")
	mix.elapsed+=5.1
	for id in PAIR: mix.react(field,boss.entry,id)
	check(boss.ward_ready and not boss.quenched and boss.counters==1,"boss reaction re-arms ward and spends quench")
	field.hurt_cooldown=0
	field.hurt(7.0)
	check(is_equal_approx(entered-field.hp,7.0) and kit.ward_block==21 and not boss.ward_ready,"small hit records only actual protection")
	print("WARD_PROBE blocked=",kit.ward_block," lost=",entered-field.hp," counters=",boss.counters)
	field.queue_free()
	await process_frame

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	root.size=Vector2i(1280,720)
	if DisplayServer.get_name()!="headless":
		directory=OS.get_environment("HD_FRAMES")
		if not directory.is_absolute_path() or DirAccess.make_dir_recursive_absolute(directory)!=OK:
			quit(2)
			return
	var opening=stage("res://scenes/levels/greyford_01.tscn")
	departure=opening.capture_run()
	opening.queue_free()
	await process_frame
	await fixture(PAIR,true)
	check(field.trial_battle.react(field,room.members[0],PAIR[0])==0.0,"single reagent does nothing")
	check(field.trial_battle.react(field,room.members[1],PAIR[1])==0.0,"different target does not proc")
	check(field.trial_battle.react(field,room.members[0],PAIR[1])==18.0,"real reaction is unchanged")
	check(field.trial_battle.react(field,room.members[1],PAIR[0])==0.0 and room.stained==2,"cooldown rejects a second credit")
	check(not boss.spring_charge,"unsampled reaction cannot stop a seal")
	await resolve(2)
	await ward_case()
	await spring_case(false,false)
	await spring_case(true,false)
	await spring_case(false,true)
	await fixture(PAIR,true)
	await resolve(0)
	await fixture(FULL,true)
	check(field.trial_battle.react(field,room.members[0],PAIR[0])==0.0,"full roster cannot claim small reactions")
	field.quality_battle.reacted.emit()
	await resolve(3)
	await fixture(FULL,true)
	for i in 3: field.quality_battle.reacted.emit()
	room.stain_rent(-1)
	await resolve(6)
	await fixture(PAIR,false)
	room.stain_rent(5)
	await resolve(0)
	print("RETORT_221 checks=%d failures=%d"%[checks,failures])
	quit(0 if failures==0 else 1)
