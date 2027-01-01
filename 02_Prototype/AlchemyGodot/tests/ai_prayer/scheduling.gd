extends SceneTree
const F := preload("res://tests/ai_prayer/fixture.gd")
const LOCAL := preload("res://tests/ai_prayer/loopback.gd")
const HOST := preload("res://scripts/ai/gateway.gd")
const DRAFT := preload("res://scripts/ai/prayer/draft.gd")
const W := F.FORGE
var fixture := LOCAL.new()
var host
var provider
var failures := []
var checks := 0
var results := {}
var guards := {}

func _initialize() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		push_error(why)

func _issue(draft: RefCounted, name: String) -> void:
	results[name] = await draft.refine(F.BASE,0,1,1,0)

func _guard(tag: String) -> bool:
	return guards.get(tag,false)

func _submit(tag: String, foreground: bool) -> void:
	var owner := F.PLAN.digest([fixture.serial,tag])
	var key := HOST.operation_id(owner,"QA",1)
	var task := F.PLAN.task(tag,W.recipe(F.BASE),[F.BASE])
	guards[tag] = true
	results[tag] = await host.submit(owner,key,F.PLAN.digest(tag),task,F.PLAN.normalize.bind([F.BASE]),_guard.bind(tag),foreground)

func _until(checker: Callable, label: String) -> void:
	var limit := Time.get_ticks_msec()+6000
	while not checker.call() and Time.get_ticks_msec()<limit:
		await process_frame
	check(checker.call(),label)

func _before_opening() -> void:
	var path := F.directory()+"/before-opening.cfg"
	var p := F.stocked(path)
	p.material_inventory.husk_gold = 2
	p.material_inventory.twine_vine = 2
	p.save.set_value("quality_skills","manor_formulas",true)
	check(p.save_profile(),"persist recipe before modal")
	p = F.reload_profile(path)
	var draft := DRAFT.new(p,host)
	var start := fixture.requests.size()
	check(draft.confirm("带回本炉") and W.brew_potion(p,"shape",10,1,1).ok,"legitimate potions use own receipt")
	check(draft.has_prayer() and draft.begin_brew(1).ok and p.writes==1 and fixture.requests.size()==start
		and W.potion_stock(p).shape==11,"same ConfigFile save before opening stays usable")
	draft.close()
	p=F.reload_profile(path)
	var early := F.reload_profile(path)
	draft=DRAFT.new(p,host)
	draft.confirm("另一会话已改档")
	var replacement := F.reload_profile(path)
	replacement.material_inventory.dew = 12
	check(replacement.save_profile(),"replace slot before the accepted brew")
	var after := FileAccess.get_sha256(path)
	check(draft.begin_brew(1).get("state")=="slot_changed" and not draft.has_prayer() and p.writes==0
		and after==FileAccess.get_sha256(path),"reject stale disk between modal confirmation and acceptance")
	draft=DRAFT.new(early,host)
	draft.confirm("早先读档")
	var result := await draft.refine(F.BASE,0,1,1,0)
	check(result.get("state")=="slot_changed" and early.writes==0 and after==FileAccess.get_sha256(path)
		and fixture.requests.size()==start,"stale even if another session wrote before creating the modifier")
	check(not early.save.encode_to_text().contains("_prayer_revision"),"revision never serialized")
	draft.close()

func _run() -> void:
	root.add_child(fixture)
	if not fixture.open():
		quit(2)
		return
	provider = fixture.transport()
	host = HOST.new(provider)
	root.add_child(host)
	await _before_opening()
	fixture.hold = true
	_submit("A",false)
	_submit("B",false)
	await _until(func(): return fixture.requests.size()==2,"two running")
	_submit("C",false)
	_submit("D",true)
	_submit("E",true)
	guards.E=false
	await _until(func(): return results.has("E"),"queued invalidation")
	check(fixture.requests==["A","B"] and results.E.state=="cancelled","invalidated job never sent")
	fixture.hold=false
	await _until(func(): return results.size()==5,"drained")
	check(fixture.peak==2 and fixture.requests==["A","B","D","C"],"foreground first, non-preemptive")
	for tag in ["A","B","C","D"]:
		check(results[tag].state==HOST.SUCCESS,"scheduler return "+tag)
	var p := F.stocked()
	var draft := DRAFT.new(p,host)
	draft.confirm("只发一次")
	fixture.hold=true
	_issue(draft,"first")
	_issue(draft,"second")
	await _until(func(): return fixture.requests.size()==5,"actual boundary")
	check(results.second.state=="busy" and draft.busy() and p.writes==0,"no double charge or early reveal")
	check(not draft.confirm("处理中禁止替换"),"edit race")
	fixture.hold=false
	await _until(func(): return results.has("first"),"first complete")
	check(results.first.ok and p.writes==1 and fixture.requests.size()==5,"one publication")
	p = F.stocked()
	draft = DRAFT.new(p,host)
	draft.confirm("关闭后不入库")
	fixture.hold=true
	_issue(draft,"gone")
	await _until(func(): return fixture.requests.size()==6,"sent before close")
	draft.close()
	fixture.hold=false
	await _until(func(): return results.has("gone"),"cancelled callback")
	check(not results.gone.ok and p.writes==0 and not p.save.has_section("prayer_skills"),"late callback blocked")
	var replacement := DRAFT.new(p,host)
	check(not replacement.has_prayer(),"new session has no draft")
	replacement.confirm("关闭后不入库")
	var resumed := await replacement.refine(F.BASE,0,1,1,0)
	check(resumed.ok and fixture.requests.size()==6 and p.writes==1,"explicit same intent only, no resend")
	p = F.stocked()
	draft = DRAFT.new(p,host)
	draft.confirm("队列后断开")
	_issue(draft,"disconnected")
	host.use_connection(fixture.transport("other"))
	await _until(func(): return results.has("disconnected"),"invalidated before send")
	check(fixture.requests.size()==6 and p.writes==0 and not results.disconnected.ok,"switch before issue")
	check(draft.status()=="connection_changed" and (await draft.refine(F.BASE,0,1,1,0)).get("state")=="connection_changed" and fixture.requests.size()==6,"new endpoint needs confirmed intent")
	p = F.stocked()
	draft = DRAFT.new(p,host)
	draft.confirm("换档不串单")
	fixture.hold=true
	_issue(draft,"changed")
	await _until(func(): return fixture.requests.size()==7,"in flight")
	p.setup(ConfigFile.new())
	fixture.hold=false
	await _until(func(): return results.has("changed"),"different slot")
	check(not results.changed.ok and p.writes==0 and not draft.has_prayer(),"old callback does not write new profile")
	p = F.stocked()
	draft = DRAFT.new(p,host)
	draft.confirm("材料已变")
	fixture.hold=true
	_issue(draft,"changed_items")
	await _until(func(): return fixture.requests.size()==8,"ingredient in flight")
	p.material_inventory.fire_powder=0
	fixture.hold=false
	await _until(func(): return results.has("changed_items"),"ingredient revalidated")
	check(not results.changed_items.ok and p.writes==0,"changed material stops commit")
	p = F.stocked()
	p.save.set_value("quality_skills","pity",{})
	var rng := RandomNumberGenerator.new()
	for n in 3000:
		rng.seed = ("%s:quality:%s:1" % [n,F.BASE]).hash()
		if rng.randf()>=0.91:
			p.workshop.seed=n
			break
	draft = DRAFT.new(p,host)
	draft.confirm("失手测试")
	var miss := await draft.refine(F.BASE,0,1,1,W.Buff.PROTECT)
	check(miss.ok and not miss.learned and p.writes==1 and not draft.has_prayer() and fixture.requests.size()==8,"failed natural roll, no API")
	check(not p.save.has_section("prayer_skills") and p.material_count("fire_powder")==20,"protect no changes")
	# A concurrent save writer must keep its new state even when the old
	# request has returned successfully. Neither path needs a second POST.
	var path := F.directory()+"/parallel.cfg"
	p = F.stocked(path)
	check(p.save_profile(),"persist disk owner")
	draft = DRAFT.new(p,host)
	draft.confirm("存档另开")
	check(draft.begin_brew(1).ok,"lock accepted wish")
	var other := F.reload_profile(path)
	other.material_inventory.dew=17
	check(other.save_profile(),"intervening writer before settlement")
	var changed := await draft.refine(F.BASE,0,1,1,0)
	check(changed.get("state")=="slot_changed" and not draft.has_prayer() and p.writes==1 and fixture.requests.size()==8,"changed disk before request")
	p=F.reload_profile(path)
	draft=DRAFT.new(p,host)
	draft.confirm("存档替换")
	fixture.hold=true
	_issue(draft,"replaced")
	await _until(func(): return fixture.requests.size()==9,"one disk-backed job issued")
	other=F.reload_profile(path)
	other.material_inventory.dew=16
	check(other.save_profile(),"another session writes during request")
	var new_digest := FileAccess.get_sha256(path)
	fixture.hold=false
	await _until(func(): return results.has("replaced"),"same-path replacement")
	check(results.replaced.get("state")=="slot_changed" and p.writes==0 and not draft.has_prayer()
		and FileAccess.get_sha256(path)==new_digest and F.reload_profile(path).material_count("dew")==16,"never clobber another same-slot session")
	check(not (await draft.refine(F.BASE,0,1,1,0)).ok and fixture.requests.size()==9,"rejected callback cannot retry over new slot")
	draft.clear()
	check(draft.status()=="slot_changed" and draft.begin_edit().is_empty() and not draft.begin_brew(1).ok,"clearing an old session cannot clear a disk conflict")
	draft=DRAFT.new(p,host)
	check(not draft.confirm("旧会话重开") and not (await draft.refine(F.BASE,0,1,1,0)).ok and p.writes==0,"same stale instance remains blocked")
	var reloaded := F.reload_profile(path)
	draft=DRAFT.new(reloaded,host)
	check(draft.confirm("重新读档") and not reloaded.prayer_slot_changed,"fresh profile owns new state")
	draft.close()
	fixture.mode="limited"
	_submit("rate",true)
	await _until(func(): return results.has("rate"),"provider rate limit")
	var at := Time.get_ticks_msec()
	fixture.mode="ok"
	_submit("next",true)
	await _until(func(): return results.has("next"),"cooldown released")
	check(Time.get_ticks_msec()-at>=950 and fixture.requests.count("rate")==1,"429 cooldown, no issued retry")
	check(fixture.errors.is_empty(),"protocol")
	print("PRAYER SCHEDULING checks=",checks," peak=",fixture.peak," requests=",fixture.requests.size()," failed=",failures)
	host.queue_free()
	fixture.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
