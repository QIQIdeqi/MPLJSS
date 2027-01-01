extends SceneTree
const F := preload("res://tests/ai_prayer/fixture.gd")
const A := F.ARCHIVE
const C := F.CATALOG
const W := F.FORGE
const STAR := W.STAR_WORKSHOP
var failed := []
var checks := 0

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failed.append(why)
		push_error(why)

func _initialize() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()

func _duplicate_roster() -> void:
	var path := F.directory()+"/duplicates.cfg"
	var p := F.stocked(path)
	var made: Array[String] = []
	for style in [["凝霞","dawn","heavy"],["秋溟","dusk","heavy"],["长露","plain","quick"]]:
		var id := F.bottle(p,style[0],style[1],style[2])
		check(not id.is_empty(),"ordinary source and verified version committed")
		if id.is_empty():
			return
		made.append(id)
	p=F.reload_profile(path)
	var before := p.snapshot()
	var duplicate := [made[0],made[1]]
	var variants := [made[0],made[2]]
	var rest := ["sk_fireball_v1","sk_fireball_v2","sk_condensing_tube"]
	check(made[0]!=made[1] and p.quality_skill_stock().get(made[1])==1,"separate cosmetic records in stock")
	check(not p.can_pack_skills(duplicate) and not p.stage_gate_loadout(duplicate) and not p.set_quality_loadout(duplicate),"cosmetics cannot add a slot")
	check(not p.reserve_quality_skills(duplicate) and before==p.snapshot() and p.writes==0,"duplicate rejected without payment")
	const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
	check(REACTIONS.preview(duplicate+rest).is_empty(),"no duplicate resonance from name or tone")
	check(p.can_pack_skills(variants) and not REACTIONS.preview(variants+rest).is_empty(),"different mechanics and distinct native variants keep slots")
	p.save.set_value("quality_skills","loadout",duplicate)
	check(p.quality_loadout()==[made[0]],"old duplicate preset is filtered without consuming the spare")
	check(p.set_quality_loadout(variants) and F.reload_profile(path).quality_loadout()==variants,"distinct native variants survive reload")

# An older owner must not overwrite a newer slot through management APIs.
# These paths run without a draft and may outlive the workshop window.
func _late_archive() -> void:
	for operation in ["equip","stage","reserve","repair","retire","save","static"]:
		var path := F.directory()+"/lifecycle.cfg"
		var first := F.stocked(path)
		var id := F.bottle(first,"焕焰","dawn","heavy")
		check(not id.is_empty(),"initial lifecycle bottle "+operation)
		if id.is_empty():
			return
		if operation=="retire":
			check(first.reserve_quality_skills([id]),"prepare retired test item")
			STAR.put(first,{})
			check(first.save_profile(),"commit a spent item")
		var old := F.reload_profile(path)
		var live := F.reload_profile(path)
		live.material_inventory.dew += 17
		check(live.save_profile(),"new slot writes independently "+operation)
		var current := FileAccess.get_sha256(path)
		var prior := old.snapshot()
		match operation:
			"equip":
				check(not old.set_quality_loadout([id]),"stale equip blocked")
			"stage":
				check(not old.stage_gate_loadout([id]),"stale staging blocked")
			"reserve":
				check(not old.reserve_quality_skills([id]),"stale reservation blocked")
			"repair":
				var asset := A.asset_path(A.scope(old),old.save.get_value(A.SECTION,"records")[id].sha)
				check(DirAccess.remove_absolute(ProjectSettings.globalize_path(asset))==OK,"remove stale synthetic item")
				check(not A.repair(old,id) and not FileAccess.file_exists(asset),"stale reconstruction blocked")
				check(A.repair(live,id) and C.available(id,live),"current slot can still repair")
			"retire":
				check(A.dependencies(old,id).is_empty(),"retirement otherwise eligible")
				check(not A.set_retired(old,id),"stale retirement blocked")
				check(A.set_retired(live,id),"current owner can retire")
				current = FileAccess.get_sha256(path)
			"save":
				check(not old.save_profile() and old.last_error==ERR_BUSY,"final stale write guard")
			"static":
				check(F.STORE.write_save(old.save,path)==ERR_BUSY,"shared static writer guard")
		check(old.snapshot()==prior,"stale operation keeps old snapshot "+operation)
		check(FileAccess.get_sha256(path)==current and F.reload_profile(path).material_inventory.dew==live.material_inventory.dew,
			"no overwrite of newer slot "+operation)

# Reconstruct the old renderer's exact 64px receipt independently. A second
# valid representation cannot authorize a different manifest or operation.
func _legacy_glyph() -> void:
	var path := F.directory()+"/prior-print.cfg"
	var p := F.stocked(path)
	var owner := A.scope(p)
	var d := F.DESIGN.duplicate()
	d.contact = "push_slow"
	var pair := A._rebuild(owner,F.BASE,d,F.PLAN.VERSION)
	check(pair.has("record"),"canonical new stamp")
	if not pair.has("record"):
		return
	var previous: Dictionary = pair.record.duplicate(true)
	var icon := A.RESOURCES.ICONS.marked(F.BASE,F.PLAN.TONES[d.tone],d.contact)
	var enlarged: Image = icon.get_image().duplicate()
	enlarged.resize(64,64,Image.INTERPOLATE_CUBIC)
	previous.resources.glyph_sha = A.RESOURCES._pixels(enlarged)
	check(previous.resources.glyph_sha!=pair.record.resources.glyph_sha,"print differs from inventory glyph")
	var sha := F.PLAN.digest(previous)
	var id := A._id(sha)
	var op := F.PLAN.digest([owner,"earlier"])
	var resp := F.PLAN.digest([d])
	var proof := {"v":F.PLAN.VERSION,"owner":owner,"operation":op,"response":resp,"entries":{id:{"action":F.BASE,"design":d}}}
	check(F.RECORDS.put(A._projection_path(owner,op),proof),"earlier staged projection")
	var batch := A.prepare(owner,{F.BASE:d},{"operation":op,"response":resp})
	check(batch.get("aliases",{}).get(F.BASE)==id,"resume exact earlier print")
	if not batch.has("refs"):
		return
	var asset := A.asset_path(owner,sha)
	check(F.RECORDS.read(asset)==previous,"preserve the exact old record")
	check(A.prepare(owner,{F.BASE:d},{"operation":op,"response":F.PLAN.digest(["different"])}).is_empty(),"different response rejected")
	for field in ["glyph_sha","vial_sha","action_hash"]:
		var altered := previous.duplicate(true)
		altered.resources[field]=F.PLAN.digest(["forgery"])
		check(A._rebuild(owner,F.BASE,d,F.PLAN.VERSION,F.PLAN.digest(altered)).is_empty(),"reject changed "+field)
	var unpaid := previous.duplicate(true)
	unpaid.balance={}
	check(A._rebuild(owner,F.BASE,d,F.PLAN.VERSION,F.PLAN.digest(unpaid)).is_empty(),"old print cannot omit pricing")
	var forecast := W.forecast_prayer(p,F.BASE,0,1,1,0,"")
	batch.stamp=forecast.stamp
	var settled := W._settle(p,F.BASE,0,1,1,0,"",batch)
	check(settled.get("skill")==id and p.set_quality_loadout([id]),"equip verified older print")
	var reopened := F.reload_profile(path)
	check(reopened!=null and reopened.quality_loadout()==[id],"reopen older print")
	if reopened==null:
		return
	var disk := FileAccess.get_sha256(path)
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(asset))==OK,"drop synthetic earlier print")
	reopened.refresh_prayers()
	check(id in reopened.missing_prayers and A.repair(reopened,id) and F.RECORDS.read(asset)==previous,"exact offline restoration of earlier print")
	check(reopened.writes==0 and FileAccess.get_sha256(path)==disk and reopened.quality_loadout()==[id],"no rewrite or second payment")
	var fresh := A.prepare(owner,{F.BASE:d},{"operation":F.PLAN.digest([owner,"new"]),"response":resp})
	check(fresh.get("aliases",{}).get(F.BASE)==A._id(F.PLAN.digest(pair.record)),"new operation always writes 48px receipts")

func _run() -> void:
	_legacy_glyph()
	_late_archive()
	_duplicate_roster()
	var path := F.directory()+"/profile.cfg"
	var p := F.stocked(path)
	var before := p.snapshot()
	var forecast := W.forecast_prayer(p,F.BASE,0,1,1,0,"")
	check(p.snapshot()==before and p.writes==0, "preview isolated")
	var batch := F.bundle(p,forecast)
	check(batch.has("refs"), "stage manifest")
	if not batch.has("refs"):
		quit(1)
		return
	var id: String = batch.aliases[F.BASE]
	check(not C.known(id) and before==p.snapshot(),"no publication during staging")
	p.reject = true
	var result := W._settle(p,F.BASE,0,1,1,0,"",batch)
	check(not result.ok and before==p.snapshot() and not C.known(id), "save rollback unbinds")
	p.reject = false
	var corrupt := batch.duplicate(true)
	corrupt.refs[id].sha = "../outside"
	check(not W._settle(p,F.BASE,0,1,1,0,"",corrupt).ok and before==p.snapshot(),"foreign path")
	var other := F.stocked(F.directory()+"/profile.cfg")
	check(not W._settle(other,F.BASE,0,1,1,0,"",batch).ok, "slot mismatch")
	result = W._settle(p,F.BASE,0,1,1,0,"",batch)
	check(result.ok and result.get("skill")==id and result.get("first",false) and p.writes==2,"one commit " + str(result))
	check(p.save.get_value(A.SECTION,"stock",{}) == {id:1} and not p.save.get_value("quality_skills","stock",{}).has(id), "separate namespace")
	check(id in p.quality_inventory_ids() and id not in C.ids(),"separate inventory, native codex")
	check(result.before==0 and result.after==1 and p.has_crafted_skill(F.BASE) and not p.save.get_value("quality_skills","crafted",{}).has(id),"product stock and native formula discovery")
	check(not C.SKILLS.has(id) and C.available(id,p) and not C.available(id,other),"owner projection")
	check(W.candidates(id).is_empty() and W.recipe(id) == W.recipe(F.BASE), "not an ordinary recipe")
	check(W._settle(p,F.BASE,0,1,1,0,"",batch)==result and p.writes==2, "receipt idempotent")
	check(p.set_quality_loadout([id]) and not other.set_quality_loadout([id]),"owner-only loadout")
	var reloaded := F.reload_profile(path)
	check(reloaded!=null and reloaded.quality_loadout()==[id] and C.available(id,reloaded), "reload")
	check(not A.set_retired(reloaded,id),"dependent delete blocked")
	var asset := A.asset_path(batch.owner,batch.refs[id].sha)
	var saved := FileAccess.get_file_as_string(asset)
	var f := FileAccess.open(asset,FileAccess.WRITE)
	f.store_string("{}")
	f.close()
	var damaged := F.reload_profile(path)
	check(id in damaged.missing_prayers and not damaged.quality_skill_stock().has(id) and id in damaged.missing_quality_skills(),"bad asset quarantined")
	check(not reloaded.reserve_quality_skills([id]), "no use after damage")
	var normal := W.brew(damaged,F.BASE,0,2)
	check(normal.ok and damaged.save.get_value(A.SECTION,"stock",{}).get(id)==1, "unrelated craft preserves references")
	var prior := damaged.snapshot()
	var writes := damaged.writes
	var current := FileAccess.get_sha256(path)
	var proof := A._projection_path(batch.owner,batch.refs[id].operation)
	var previous := F.RECORDS.read(proof)
	var tamper := previous.duplicate(true)
	tamper.entries[id].design.name="新火"
	f = FileAccess.open(proof,FileAccess.WRITE)
	f.store_string(F.RECORDS.encode(tamper))
	f.close()
	check(not A.repair(other,id) and not A.repair(damaged,"../../wrong"),"repair cannot select another profile or arbitrary path")
	check(not A.repair(damaged,id) and FileAccess.get_file_as_string(asset)=="{}","a different valid design cannot replace the original")
	f = FileAccess.open(proof,FileAccess.WRITE)
	f.store_string(F.RECORDS.encode(previous))
	f.close()
	check(A.repair(damaged,id) and damaged.missing_prayers.is_empty() and FileAccess.get_file_as_string(asset)==saved,"recover the identical validated bundle")
	check(damaged.snapshot()==prior and damaged.writes==writes and FileAccess.get_sha256(path)==current,"repair preserves inventory, receipt and disk slot")
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(asset))==OK,"remove synthetic asset")
	damaged.refresh_prayers()
	check(id in damaged.missing_prayers and A.repair(damaged,id) and A.repair(damaged,id)
		and FileAccess.get_file_as_string(asset)==saved and damaged.writes==writes,"missing file recovered once without payment")
	var recovered := F.reload_profile(path)
	check(recovered.quality_loadout()==[id] and recovered.missing_prayers.is_empty(),"repair")
	check(recovered.reserve_quality_skills([id]), "same reserve")
	recovered.save.set_value("quality_run","active",{"state":{"planned":[id]}})
	check("battle" in A.dependencies(recovered,id) and not A.set_retired(recovered,id), "active checkpoint")
	recovered.save.erase_section("quality_run")
	check("talent" in A.dependencies(recovered,id),"talent dependency")
	STAR.put(recovered,{})
	check(A.set_retired(recovered,id) and not C.available(id,recovered) and FileAccess.file_exists(asset), "soft delete")
	check(not A.repair(recovered,id),"repair never reactivates a retired item")
	check(A.set_retired(recovered,id,false) and C.available(id,recovered),"recover retired")
	for kind in ["","shape","mechanism","trigger"]:
		for buff in 4:
			var plain := F.stocked()
			var prayer := F.stocked()
			var order := W.forecast_prayer(prayer,F.BASE,0,1,7,buff,kind)
			var resources := F.bundle(prayer,order)
			var x := W.brew_batch(plain,F.BASE,0,1,7,buff,kind)
			var y := W._settle(prayer,F.BASE,0,1,7,buff,kind,resources)
			check(y.ok and y.learned,"batch commit " + kind + str(buff) + str(y.get("message","")))
			if not y.ok:
				continue
			for k in ["successes","failures","produced","spent_main","spent_aux","pity","guaranteed","gained","refunded"]:
				check(x.get(k)==y.get(k),"roll agreement "+k)
			check(plain.material_inventory==prayer.material_inventory and W.potion_stock(plain)==W.potion_stock(prayer),"economy")
			for source in x.outputs:
				var alias: String = resources.aliases[source]
				check(x.outputs[source]==y.outputs.get(alias) and STAR.state(prayer).personal[alias]==x.outputs[source],"talent per item")
	print("PRAYER STORAGE checks=",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
