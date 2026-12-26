extends "res://tests/campaign_v5_quest_compat.gd"
## No progress shortcuts. Validate generated placements and real handoff data separately from play time.
class QuietSite extends RefCounted:
	const USE_RADIUS:=72.0
	var center:=Vector2(220,220)
	var walked:=1.0
	var distance_due:=0.0
	func quiet_offer(): return true
	func has_navigation_marker(): return true
	func navigation_target(): return center
	func offer_caption(): return "滴试 · 车辙里发亮的粉"

func run():
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	for id in ["manor_03","pilgrimage_04","capital_05"]:
		var stage=enter(id,456932699,true)
		stage.set_physics_process(false)
		stage.player.set_physics_process(false)
		await physics_frame
		for x in range(-1,2):
			for y in range(-1,2):
				if not stage.chunks.has(Vector2i(x,y)): stage._load_chunk(Vector2i(x,y))
		var ev=stage.world_events
		var types:={}
		var first:={}
		var matches:=0
		var stable:=true
		for k in ev._chunks:
			var entries:Array=ev._chunks[k].duplicate(true)
			var again:=entries.duplicate(true)
			ev._resolve_chunk_profiles(entries)
			ev._resolve_chunk_profiles(again)
			for i in entries.size():
				var site:Dictionary=entries[i]
				if site.major or site.kind<0: continue
				stable=stable and site.kind==again[i].kind and (not site.has("allowed") or site.kind in site.allowed)
				types[site.kind]=true
				if not first.has(k): first[k]=site.kind
		for k in first:
			for dir in [Vector2i.RIGHT,Vector2i.DOWN]:
				if first.has(k+dir) and first[k]==first[k+dir]: matches+=1
		expect(stable and first.size()>=6,id+" preserves deterministic supported choices")
		expect(types.size()>=3 and matches<=4,id+" varied first contacts across nearby regions")
		var g=stage.quality_gathering
		var at:Vector2=stage.player.position
		var coord:Vector2i=stage.chunk_at(at)
		var ledger=stage.boss_gate_progress
		ledger.complete(coord,at)
		ledger.complete(coord,at+Vector2(3,0))
		expect(g.tracking and g.region_counted(at) and ledger.completed.size()==1,id+" always counts a region once")
		expect("本区已计" in g._road_clue(at,ev),id+" calls out region credit")
		var quiet:=QuietSite.new()
		expect("取样" in g._trail(quiet.center+Vector2(72,0),quiet,"事件") and "取样" not in g._trail(quiet.center+Vector2(73,0),quiet,"事件"),"optional clues only prompt at real reach")
		current_scene=null
		stage.free()
		await process_frame
	var road=enter("trade_road_02",27711,true)
	road.set_physics_process(false)
	road.player.set_physics_process(false)
	await physics_frame
	var sample=road.capture_run()
	current_scene=null
	road.free()
	await process_frame
	var arena=load("res://scenes/levels/trade_road_02_boss.tscn").instantiate()
	arena.save_path="user://road_transfer_%d.cfg"%OS.get_process_id()
	arena.save.set_value("trial","starter","mist")
	arena.stage_active=false
	sample.gathering={"sites":[{"harvested":true},{"harvested":false}]}
	arena.incoming_run=sample
	root.add_child(arena)
	current_scene=arena
	arena.activate_stage()
	arena.set_physics_process(false)
	arena.player.set_physics_process(false)
	await physics_frame
	var journal=arena.get_node("QuestJournal")
	arena.story_quest.set_fact("V04")
	arena.story_quest.set_fact("V05")
	expect(not arena.save.get_value("trial","road_sample",false) and not arena.road_shielded(),"unsettled sample alone does not grant rematch protection")
	for left in [3,2,0]:
		arena.quality_battle.film_charges=left
		expect("◆ 取得石样" in journal._record(),"sample remains checked with %d charges"%left)
	arena.incoming_run.road_attempt=1
	expect(arena.road_shielded() and "◆ 取得石样" in journal._record(),"real sample and retry support agree")
	arena.incoming_run.gathering.sites=[{"harvested":false},{"harvested":true}]
	expect(not arena.road_shielded() and "◇ 取得石样" in journal._record(),"copper alone gives no sample or protection")
	arena.incoming_run.gathering={}
	expect(not arena.carrying_road_sample(),"empty old checkpoint stays valid")
	arena.save.set_value("trial","road_sample",true)
	expect("◆ 取得石样" in journal._record() and not arena.road_shielded(),"a past sample does not apply a fresh shield")
	current_scene=null
	arena.free()
	await process_frame
	print("REGION_221 checks=",checks," failures=",failed)
	quit(int(failed>0))
