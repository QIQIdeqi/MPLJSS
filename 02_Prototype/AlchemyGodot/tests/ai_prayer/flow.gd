extends SceneTree
const F := preload("res://tests/ai_prayer/fixture.gd")
const LOCAL := preload("res://tests/ai_prayer/loopback.gd")
const HOST := preload("res://scripts/ai/gateway.gd")
const DRAFT := preload("res://scripts/ai/prayer/draft.gd")
const W := F.FORGE
const C := F.CATALOG
var fixture := LOCAL.new()
var host
var provider
var failures := []
var checks := 0

func _initialize() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()

func check(value: bool, why: String) -> void:
	checks += 1
	if not value:
		failures.append(why)
		push_error(why)

func restart(alias := "private-slot") -> void:
	if is_instance_valid(host):
		host.queue_free()
	provider = fixture.transport(alias)
	host = HOST.new(provider)
	root.add_child(host)

func _run() -> void:
	root.add_child(fixture)
	if not fixture.open():
		printerr("Loopback unavailable")
		quit(2)
		return
	restart()
	var p := F.stocked()
	var before := p.snapshot()
	var draft := DRAFT.new(p,host)
	var dialog := draft.begin_edit()
	check(dialog.placeholder=="请许下你的愿望吧" and dialog.value.is_empty() and not draft.has_prayer(),"separate new editor")
	check(draft.confirm_edit(dialog.ticket,"  远处先打  ") and draft.text()=="远处先打" and draft.has_prayer(),"confirm")
	check(not draft.confirm_edit(dialog.ticket,"重复确认"),"one OK per editor")
	dialog=draft.begin_edit()
	check(dialog.value=="远处先打","edit starts at saved prayer")
	draft.cancel_edit(dialog.ticket)
	check(not draft.confirm_edit(dialog.ticket,"过期编辑") and draft.text()=="远处先打","cancel protects previous wish")
	var old := draft.begin_edit()
	dialog=draft.begin_edit()
	draft.cancel_edit(old.ticket)
	check(not draft.confirm_edit(old.ticket,"旧框") and not draft.confirm_edit(dialog.ticket," ") and draft.text()=="远处先打","old editor ignored")
	check(draft.confirm_edit(dialog.ticket,"新的愿望") and draft.text()=="新的愿望","valid edit after validation error")
	check(not draft.confirm("  ") and draft.text()=="新的愿望","invalid input preserves last confirmed edit")
	dialog=draft.begin_edit()
	var again := DRAFT.new(p,host)
	var replacement := again.begin_edit()
	check(not again.confirm_edit(dialog.ticket,"上一会话") and not draft.confirm_edit(dialog.ticket,"已失效"),"session ticket isolation")
	again.cancel_edit(replacement.ticket)
	draft=again
	check(draft.confirm("停步后攻击最远的敌人"),"replace")
	await process_frame
	check(fixture.requests.is_empty() and p.snapshot()==before and p.writes==0 and provider.dials==0,"pure modal")
	dialog=draft.begin_edit()
	draft.clear()
	check(not draft.confirm_edit(dialog.ticket,"过期输入") and not draft.has_prayer(),"clear invalidates editor")
	dialog=draft.begin_edit()
	var plain := await draft.refine(F.BASE,0,1,1,0)
	check(plain.ok and plain.skill==F.BASE and fixture.requests.is_empty(),"ordinary path")
	check(not draft.confirm_edit(dialog.ticket,"上一炉") and not draft.has_prayer(),"next sequence rejects stale OK")
	p = F.stocked()
	draft = DRAFT.new(p,host)
	draft.confirm("停下脚步时瞄准最远的怪")
	dialog=draft.begin_edit()
	check(draft.begin_brew(1)=={"ok":true,"prayer":true} and draft.busy() and draft.status()=="brewing","capture at open")
	check(not draft.confirm_edit(dialog.ticket,"太晚了") and not draft.confirm("已经开炉") and not draft.begin_brew(1).ok and draft.begin_edit().is_empty(),"frozen during original minigame")
	check(fixture.requests.is_empty() and p.writes==0,"original bonus first, no calls yet")
	var result := await draft.refine(F.BASE,0,1,1,0)
	check(result.ok and result.get("learned",false) and fixture.requests.size()==1 and p.writes==1,"first issue " + str(result))
	if not result.ok:
		print("TEST FAILED ",result," peer errors=",fixture.errors)
		quit(1)
		return
	var id: String = result.skill
	var row := C.definition(id)
	check(row.origin_action==F.BASE and row.cast_when=="still" and row.target_order=="far" and row.range_units>6.0,"compiled intent")
	check(not draft.has_prayer() and draft.receipt().usage=={"input":620,"output":79},"consume and fee receipt")
	check(await draft.refine(F.BASE,0,1,1,0)==result and fixture.requests.size()==1 and p.writes==1,"double click")
	check(not p.save.encode_to_text().contains("瞄准最远的怪"),"wish not persisted")
	draft.close()
	check(not draft.confirm("旧会话") and not (await draft.refine(F.BASE,0,2,1,0)).ok,"closed")
	var other := F.stocked()
	draft = DRAFT.new(other,host)
	draft.confirm("临时草稿")
	other.load_profile()
	check(not draft.has_prayer() and not (await draft.refine(F.BASE,0,1,1,0)).ok,"reload invalidates")
	p = F.stocked()
	draft = DRAFT.new(p,host)
	check(draft.confirm("已取消") and draft.begin_brew(1).ok,"pre-cancel frozen")
	draft.clear()
	check((await draft.refine(F.BASE,0,1,1,0)).get("state")=="stale" and p.writes==0 and not draft.busy(),"cleared capture cannot become a regular sale")
	check(draft.begin_brew(1)=={"ok":true,"prayer":false} and (await draft.refine(F.BASE,0,1,1,0)).ok,"deliberate ordinary sale")
	await _resumption()
	await _same_product()
	await _bad_receipt()
	await _bad_bill()
	await _missing_source()
	await _framing()
	await _negative()
	check(fixture.errors.is_empty(),"HTTP protocol "+str(fixture.errors))
	print("PRAYER HTTP checks=",checks," native_loopback_requests=",fixture.requests.size()," failed=",failures)
	host.queue_free()
	fixture.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func _resumption() -> void:
	var p := F.stocked(F.directory()+"/retry.cfg")
	check(p.save_profile(),"create private slot")
	var draft := DRAFT.new(p,host)
	draft.confirm("炉次恢复")
	var start := fixture.requests.size()
	provider.offline = true
	var result := await draft.refine(F.BASE,0,1,1,0)
	check(result.get("state")=="unsent" and draft.has_prayer() and fixture.requests.size()==start,"positive unsent")
	provider.offline = false
	p.reject = true
	result = await draft.refine(F.BASE,0,1,1,0)
	check(not result.ok and draft.has_prayer() and draft.status()=="local_pending" and p.quality_skill_stock()=={"sk_soul_needle":1} and fixture.requests.size()==start+1,"local failure")
	var original := draft.receipt()
	draft.close()
	restart("different-connection")
	p = F.reload_profile(p.save_path)
	draft = DRAFT.new(p,host)
	draft.confirm("炉次恢复")
	result = await draft.refine(F.BASE,0,1,1,0)
	check(result.get("state")=="occupied" and provider.dials==0,"wrong connection cannot recover")
	restart()
	draft = DRAFT.new(p,host)
	draft.confirm("篡改后的愿望")
	result = await draft.refine(F.BASE,0,1,1,0)
	check(result.get("state")=="occupied" and provider.dials==0,"wrong intent cannot recover")
	draft.confirm("炉次恢复")
	result = await draft.refine(F.BASE,0,1,1,0)
	check(result.ok and draft.receipt()==original and provider.dials==0 and fixture.requests.size()==start+1,"cold local retry")
	fixture.mode = "duplicate"
	p = F.stocked()
	draft = DRAFT.new(p,host)
	draft.confirm("重复回执")
	result = await draft.refine(F.BASE,0,1,1,0)
	check(not result.ok and p.writes==0, "provider response cannot be billed twice")
	fixture.mode = "chunked"
	p = F.stocked()
	draft = DRAFT.new(p,host)
	draft.confirm("分块")
	result = await draft.refine(F.BASE,0,1,4,2,"shape")
	check(result.ok and result.get("outputs",{}).size()>1,"chunked and multiple action types")
	fixture.mode = "ok"

func _same_product() -> void:
	var p := F.stocked(F.directory()+"/repeated.cfg")
	p.save.set_value("quality_skills","stock",{F.BASE:6})
	p.save.set_value("story_workbench","progress",{"facts":{"c01_cleared":true}})
	var draft := DRAFT.new(p,host)
	draft.confirm("同一口味")
	var first := await draft.refine(F.BASE,6,1,1,0)
	check(first.ok and first.teaching and first.before==0 and first.after==1,"separate stock with teaching")
	check(not W.preview(p,F.BASE).teaching,"no repeated guaranteed teaching")
	p.save.set_value("quality_skills","pity",{F.BASE:3})
	draft.confirm("同一口味")
	var next := await draft.refine(F.BASE,6,2,1,0)
	check(next.ok and not next.first and next.skill==first.skill and next.before==1 and next.after==2,"identical resources merged")
	check(p.quality_skill_stock().get(F.BASE)==6 and p.quality_skill_stock().get(next.skill)==2 and p.save.get_value("prayer_skills","records",{}).size()==1,"independent counts")
	var again := await draft.refine(F.BASE,6,2,1,0)
	check(again==next and p.writes==2,"base stock replay with separate counts")
	var wrong := await draft.refine(F.BASE,1,2,1,0)
	check(not wrong.ok and p.writes==2,"product count cannot replay a different ordinary recipe")

func _bad_receipt() -> void:
	var p := F.stocked(F.directory()+"/damaged.cfg")
	p.save_profile()
	var draft := DRAFT.new(p,host)
	var owner := F.ARCHIVE.scope(p)
	var ticket := HOST.operation_id(owner,"alchemy",1)
	var base := HOST.location(owner,ticket)
	draft.confirm("清单损坏")
	p.reject=true
	var result := await draft.refine(F.BASE,0,1,1,0)
	check(not result.ok and draft.status()=="local_pending","local-only candidate")
	var text := FileAccess.get_file_as_string(base+"/finished.json")
	check(not text.contains("清单损坏") and not text.contains("output_text") and not text.contains("Authorization"),"no raw reply or prompt persisted")
	var f := FileAccess.open(base+"/finished.json",FileAccess.WRITE)
	f.store_string(text.replace("凝霞","星火"))
	f.close()
	var count := fixture.requests.size()
	p = F.reload_profile(p.save_path)
	restart()
	draft=DRAFT.new(p,host)
	draft.confirm("清单损坏")
	result=await draft.refine(F.BASE,0,1,1,0)
	check(result.get("state")=="unknown" and p.writes==0 and fixture.requests.size()==count and provider.dials==0,"damaged receipt no resend")
	draft.clear()
	check((await draft.refine(F.BASE,0,1,1,0)).ok and p.writes==1 and fixture.requests.size()==count,"explicit remove still permits ordinary craft")

func _replace_record(path: String, data: Dictionary) -> void:
	var out := FileAccess.open(path,FileAccess.WRITE)
	out.store_string(F.RECORDS.encode(data))
	out.close()

func _bad_bill() -> void:
	restart()
	var path := F.directory()+"/bills.cfg"
	var p := F.stocked(path)
	p.save_profile()
	var draft := DRAFT.new(p,host)
	var owner := F.ARCHIVE.scope(p)
	var operation := HOST.operation_id(owner,"alchemy",1)
	var done := HOST.location(owner,operation)+"/finished.json"
	draft.confirm("回执边界")
	p.reject=true
	var result := await draft.refine(F.BASE,0,1,1,0)
	check(not result.ok and draft.status()=="local_pending","local receipt before usage damage")
	var seal := F.RECORDS.read(done)
	var bill: Dictionary = seal.item.bill
	var ledger := HOST._bill_path(bill.response)
	var before := FileAccess.get_sha256(path)
	var requests := fixture.requests.size()
	var none := bill.duplicate(true)
	none.usage={}
	check(HOST._valid_bill(none,bill.binding) and HOST._valid_bill(bill,bill.binding),"usage absent counters or confirmed counters")
	# Even if both copies match and the outer seal is intact, metadata must
	# obey the same type and size gates as the live provider parser.
	for bad in ["absent",null,[],{"input":1},{"input":-1,"output":0},{"input":0.5,"output":2},
			{"input":1000000,"output":1},{"input":2,"output":1,"raw":"extra"},{"input":true,"output":0}]:
		var damaged := seal.duplicate(true)
		if bad is String:
			damaged.item.bill.erase("usage")
		else:
			damaged.item.bill.usage=bad
		damaged.sha = F.RECORDS.encode(damaged.item).sha256_text()
		_replace_record(ledger,damaged.item.bill)
		_replace_record(done,damaged)
		p=F.reload_profile(path)
		draft=DRAFT.new(p,host)
		draft.confirm("回执边界")
		result=await draft.refine(F.BASE,0,1,1,0)
		check(result.get("state")=="unknown" and not draft.receipt().has("usage") and p.writes==0
			and fixture.requests.size()==requests and FileAccess.get_sha256(path)==before,"malformed fee metadata, no replay")
	_replace_record(ledger,bill)
	_replace_record(done,seal)
	p=F.reload_profile(path)
	draft=DRAFT.new(p,host)
	draft.confirm("回执边界")
	result=await draft.refine(F.BASE,0,1,1,0)
	check(result.ok and p.writes==1 and draft.receipt().usage==bill.usage and fixture.requests.size()==requests,"verified original bill restored without redial")
	draft.close()

func _missing_source() -> void:
	restart()
	const N := preload("res://scripts/fx/distillery_needle.gd")
	var action := C.from_number(151)
	var p := F.stocked(F.directory()+"/incomplete.cfg",action)
	var preview := W.preview(p,action)
	var draft := DRAFT.new(p,host)
	draft.confirm("针刃稍慢一些")
	var before := p.snapshot()
	var count := fixture.requests.size()
	N._bake()
	var tail: Texture2D = N.pins.pop_back()
	var result := await draft.refine(action,preview.stock,preview.sequence,1,0)
	N.pins.append(tail)
	check(result.get("state")=="resource_error" and provider.dials==0 and fixture.requests.size()==count
		and p.writes==0 and p.snapshot()==before and draft.has_prayer(),"missing native phase, no connection")
	result=await draft.refine(action,preview.stock,preview.sequence,1,0)
	check(result.ok and result.learned and fixture.requests.size()==count+1 and provider.dials==1
		and C.action_id(result.skill)==action and p.writes==1,"repair before first send")
	draft.close()

func _framing() -> void:
	for mode in ["complete_close","chunked_close","chunked"]:
		restart()
		var p := F.stocked()
		var draft := DRAFT.new(p,host)
		var count := fixture.requests.size()
		fixture.mode = mode
		draft.confirm("确认完整帧")
		var result := await draft.refine(F.BASE,0,1,1,0)
		check(result.ok and p.writes==1 and fixture.requests.size()==count+1,mode+" complete framed response "+result.get("state",""))
		draft.close()

func _negative() -> void:
	for mode in ["server","drop","cut","chunked_cut","garbled","large","redirect","rejected","incomplete","refused","malicious","price","tool","model","double","unsupported","balance","limited"]:
		restart()
		var p := F.stocked(F.directory()+"/failure.cfg")
		p.save_profile()
		var before := p.snapshot()
		var draft := DRAFT.new(p,host)
		var start := fixture.requests.size()
		fixture.mode = mode
		draft.confirm("安全边界")
		var result := await draft.refine(F.BASE,0,1,1,0)
		check(not result.ok and not draft.has_prayer() and p.snapshot()==before and fixture.requests.size()==start+1,mode+" withheld")
		var state: String = result.get("state","")
		check(state in ["unknown","invalid","rejected","limited","unsupported"],mode+" state "+state)
		if mode in ["balance","price"]:
			check(state=="invalid" and not result.has("gap"),"obsolete/malformed provider pricing cannot publish or spend")
		if mode=="unsupported":
			var review: Dictionary = draft.receipt().get("review",{})
			check(state=="unsupported" and review.get("status")=="needs_review" and review.get("category")=="effect","review only, no code")
		check(not (await draft.refine(F.BASE,0,1,1,0)).ok and p.snapshot()==before,mode+" no fallback")
		draft.close()
		restart()
		p = F.reload_profile(p.save_path)
		draft = DRAFT.new(p,host)
		draft.confirm("安全边界")
		result = await draft.refine(F.BASE,0,1,1,0)
		check(result.get("state")==state and provider.dials==0 and fixture.requests.size()==start+1,mode+" cold dedup")
