extends SceneTree
## 高密度战斗预算和真实场景清场。计时只覆盖 AI tick，结果不代表桌面整帧时间。
const COMP := preload("res://scripts/ai_alchemy/compiler.gd")
const PRACTICE := preload("res://scripts/ai_alchemy/practice.gd")
const TARGETS := preload("res://scripts/ai_alchemy/combat/targets.gd")
const TRIAL := "res://scenes/ai_alchemy/trial.tscn"
const WILDS := "res://scenes/ai_alchemy/wilds.tscn"
var checks := 0
var failures := 0

func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks+=1
	if not value:
		if failures<10: printerr("AI_STRESS_FAIL ",label)
		failures+=1

func _spec(i: int) -> Dictionary:
	var raw := PRACTICE.draft("在敌人中间爆开",{"shape":["field","chain","beam","orbit","ring"][i],
			"family":["star","tide","crystal","aether","star"][i],"cost":2,"trigger":"auto"},i)
	raw.merge({"name":"试验"+str(i),"finish":["echo","burst","return","burst","echo"][i],
		"status":"burn","duration":2.5,"power":999.0,"heal":0.0,"ticks":6,"cooldown":3.0,"radius":2.5,
		"speed":580,"reach":5.0,"targets":5,"aim":"cluster" if i==0 else "nearest"}, true)
	return COMP.compile(raw).spec

func run() -> void:
	var spells: Array=[]
	for i in 5:
		spells.append(_spec(i))
	var compiled := COMP.validated_loadout(spells)
	check(compiled.size()==5,"five different legal spells")
	var max_rate := 0.0
	var ceiling := 0.0
	for item: Dictionary in compiled:
		max_rate += item.used / item.spec.cooldown
		ceiling += item.limit / item.spec.cooldown
	check(max_rate<=ceiling+0.0001 and ceiling<=30.0001,"aggregate budget per second")
	for count in [5,TARGETS.MAX_SCAN]:
		var field=load(TRIAL).instantiate()
		check(field.prepare_ink(spells,{}),"stress loadout")
		root.add_child(field)
		current_scene=field
		field.set_physics_process(false)
		field.player.set_physics_process(false)
		field.arrange(5)
		for i in 5:
			# 兼顾 2.4 格轨道与 2.5 格扩散环，确保稀疏组也能真实触发五招。
			field.enemies[i].body.position=field.player.position+Vector2.from_angle((i-2)*0.17)*150.0
		for i in range(5,count):
			var body = field.enemies[0].body.duplicate()
			field.actors.add_child(body)
			body.position = field.player.position + Vector2.from_angle(2.4*i)*(64.0+float(i%21)*8.0)
			field.enemies.append({"body":body,"boss":false,"anchored":true,"wall_practice":true})
		for e in field.enemies:
			e.hp=1e6
			e.max_hp=1e6
		await physics_frame
		var times := PackedInt64Array()
		var ink=field.ink
		var peak_fx := 0
		var duration := 180.0
		var frames := int(duration*30)
		for frame in frames:
			var start := Time.get_ticks_usec()
			ink.tick(1.0/30.0)
			times.append(Time.get_ticks_usec()-start)
			peak_fx=maxi(peak_fx,ink.fx.active_count())
			check(ink.active.size()<=COMP.MAX_ACTIVE and ink.fx.active_count()<=40,"runtime allocation ceiling")
			if frame%120==0:
				await process_frame
		var max_damage:=0.0
		var max_receipts:=0
		for slot: Dictionary in ink.slots:
			check(slot.count>0 and slot.count<=ceili(duration/slot.spec.cooldown)+1,"cooldown budget "+slot.spec.shape)
			max_damage+=slot.count*slot.program.max_damage
			max_receipts+=slot.count*slot.program.receipts
		var stats: Dictionary=ink.stats
		check(stats.casts>100 and stats.peak>=5,"actual concurrent work")
		check(stats.hits>0 and stats.hits<=max_receipts and stats.damage<=max_damage+0.01,"damage and impact budgets")
		if "--raw-us" in OS.get_cmdline_user_args():
			print("INK_TICK_US ", JSON.stringify({"count":count,"stats":stats,"samples":times},"",false,true))
		times.sort()
		print("AI_DENSITY enemies=%d seconds=%.0f frames=%d casts=%d hits=%d contacts_max=%d damage=%.1f power_max=%.1f peak_live=%d peak_fx=%d p50_us=%d p95_us=%d p99_us=%d max_us=%d"%[
			count,duration,frames,stats.casts,stats.hits,max_receipts,stats.damage,max_damage,stats.peak,peak_fx,
			times[frames/2],times[int(frames*0.95)],times[int(frames*0.99)],times[-1]])
		field.clear_combat_effects()
		check(ink.active.is_empty() and ink.fx.active_count()==0 and not ink._cast_sound.playing,"cleared lifecycle")
		var actor_ref=weakref(field.player)
		var runtime_ref=weakref(ink)
		unload_current_scene()
		await process_frame
		await process_frame
		check(not actor_ref.get_ref() and not runtime_ref.get_ref(),"scene releases runtime and player")
	await _empty()
	print("AI_LOADOUT_STRESS checks=%d failures=%d"%[checks,failures])
	quit(int(failures!=0))

func _empty() -> void:
	var empty = load(WILDS).instantiate()
	check(empty.prepare_ink([],{}),"zero slots permitted")
	empty.field_seed=26
	empty._seed_prepared=true
	root.add_child(empty)
	current_scene=empty
	check(empty.ink and empty.ink.slots.is_empty() and empty.quality_battle.active.is_empty(),"empty wilds uses no generated or catalog skills")
	for i in 90: await physics_frame
	check(empty.ink.stats.casts==0 and empty.ink.fx.active_count()==0,"no hidden generation or extra attacks")
	empty.finish(false)
	check(empty.ended and empty.get_node("Interface/RunSettlement/Panel/Summary/Return").text.contains("魔法书"),"settlement labels")
	empty._restart(27)
	for i in 4: await process_frame
	check(current_scene.name=="InkWilds" and current_scene.field_seed==27 and current_scene.ink.slots.is_empty() and current_scene.profile_path().is_empty(),"restart stays in AI")
	current_scene.leave_run()
	for i in 10: await process_frame
	check(current_scene.has_node("Spellbook") and not current_scene.get_node("Actions").visible,"return route")
	unload_current_scene()
	await process_frame
	await process_frame
