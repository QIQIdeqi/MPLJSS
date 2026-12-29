extends SceneTree

const BATTLE := preload("res://scripts/run/quality_battle.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const MANIFEST := ["sk_condensing_tube","sk_bubble","sk_wave","sk_fireball","sk_mist_flask"]
var failures := 0
var assertions := 0

func check(ok: bool, message: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		push_error(message)

func fresh(ids := MANIFEST):
	var battle := BATTLE.new()
	battle.setup(null,ids)
	battle.configure_talents({},"catalyst-proof")
	battle.sync_level(4,"catalyst-proof")
	return battle

func resumed(ids: Array, snapshot: Dictionary):
	var battle := BATTLE.new()
	battle.setup(null,ids)
	battle.restore(snapshot,4)
	return battle

func _initialize() -> void:
	for bottle in BATTLE.CATALYST_TYPES:
		var battle = fresh()
		check(battle.grant_catalyst(bottle),"grant "+str(bottle))
		var offer: Dictionary = battle.catalyst_preview()
		check(offer.usable and offer.type==bottle and offer.source==MANIFEST[4] and offer.target not in MANIFEST,"legal preview "+str(bottle))
		check(bottle=="wild" or CATALOG.family(offer.target)==bottle,"catalyst family match")
		check(not battle.grant_catalyst("star"),"full bag cannot replace the preview")
		var copy = resumed(MANIFEST,battle.snapshot())
		check(copy.catalyst_preview()==offer,"resume never rerolls the offer")
		check(copy.use_catalyst() and copy.catalyst.is_empty() and copy.active[4]==offer.target and copy.active.slice(0,4)==MANIFEST.slice(0,4),"only the fifth active slot changes")
		check(copy.planned==MANIFEST and copy.recipe.family=="tide","ownership and lead are fixed")
		check(copy.grant_catalyst("wild") and not copy.use_catalyst(),"second bottle waits")
		check(copy.catalyst.source==MANIFEST[4] and copy.catalyst.target not in MANIFEST,"next bottle uses original roster")
		var live = resumed(MANIFEST,copy.snapshot())
		check(live.active==copy.active and live.temporary_skill==offer.target,"temporary replacement survives handoff")
		live.advance(19.5,true)
		live.advance(35.0,false)
		check(live.elapsed==20.0 and live.window_left==0 and live.beat==0 and live.active==copy.active,"empty exploration banks one charge without consuming the guest")
		live.advance(0.5,true)
		check(live.window_left==7.5 and live.beat==1 and live.last==offer.after,"one automatic mixed resonance immediately on arrival")
		live.advance(2.5,true)
		var running = resumed(MANIFEST,live.snapshot())
		check(running.window_left==5.0 and running.effects.kind==running.recipe.kind and running.beat==1,"preserve paid window without retrigger")
		running.advance(5.0,false)
		check(running.active==MANIFEST and running.window_left==0 and running.elapsed==8.0,"eight elapsed seconds restore the original even in exploration")
		check(running.catalyst_preview().usable,"held second bottle becomes usable after return")
		running.advance(12.0,true)
		check(running.beat==2 and running.last==running.recipe,"same cadence continues on original recipe")
		var after = resumed(MANIFEST,running.snapshot())
		check(after.discard_catalyst() and running.discard_catalyst(),"player can discard without changing skills")
		check(after.grant_catalyst("wild") and running.grant_catalyst("wild") and after.catalyst==running.catalyst,"future RNG unchanged by loading")
	_test_borrowing()
	_test_exhausted()
	_test_migration()
	_test_opening_and_lead()
	print("CATALYST_FLOW checks=",assertions," failures=",failures)
	quit(0 if failures==0 else 1)

func _test_borrowing() -> void:
	var battle = fresh()
	var owner: String = MANIFEST[4]
	var kit = battle.runes
	for item in [["quick",1],["follow",2]]:
		check(kit.grant_bag(item[0],item[0]),"grant original rune")
		var uid: String = kit.receipts[item[0]].uid
		check(kit.relocate(uid,owner,item[1]),"equip original rune")
	var in_flight: int = kit.start_serial(owner)
	battle.grant_catalyst("crystal")
	var offer: Dictionary = battle.catalyst_preview()
	check(offer.borrowed==["速炼"] and offer.dormant==["随行"],"explicit active and dormant rune names")
	battle.use_catalyst()
	var guest: String = battle.temporary_skill
	var guest_cast: int = kit.start_serial(guest)
	check(kit.rank(guest,"quick")==1 and kit.rank(guest,"follow")==0,"guest borrows supported rune only")
	check(kit.rank(guest,"quick",guest_cast)==1 and kit.rank(owner,"follow",in_flight)==1,"both cast snapshots keep own runes")
	check(owner in kit.hosts and guest not in kit.hosts and owner not in kit.combat_hosts() and guest in kit.combat_hosts(),"rewards use original hosts and combat uses live skills")
	check(not kit.targets("follow").any(func(t): return t.host == owner),"the draft hides dormant runes from the incompatible guest")
	check(kit.targets("quick").any(func(t): return t.host == owner and t.kind == "upgrade" and t.level == 2),"a compatible rune stays upgradable on the owner")
	var saved = resumed(MANIFEST,battle.snapshot())
	check(saved.runes.rank(guest,"quick")==1 and saved.runes.rank(guest,"follow")==0,"borrowed mapping survives save")
	battle.advance(28.0,true)
	check(kit.rank(owner,"follow")==1 and kit.rank(guest,"quick")==0 and kit.rank(guest,"quick",guest_cast)==1,"return restores original slot while launched spells retain guest snapshot")
	check(kit.targets("follow").any(func(t): return t.host == owner and t.kind == "upgrade" and t.level == 2),"the dormant rune becomes upgradable again after the guest leaves")
	check(kit.slots[owner].size()==3 and kit.instances.size()==2,"fifth skill keeps all three sockets and its two original items")

func _test_exhausted() -> void:
	var ids := ["sk_furnace_lens","sk_furnace_lens_v4","sk_soul_needle","sk_mist_flask","sk_mica_armor"]
	var battle = fresh(ids)
	for id in CATALOG.ids():
		check(BATTLE._legal_guest(ids,id)==(id not in ids),"all unoccupied recipes are eligible "+id)
	check(battle.grant_catalyst("star") and battle.catalyst_preview().usable and battle.catalyst.target not in ids,"unused variants remain available")
	battle.catalyst.target = ids[0]
	check(not battle.use_catalyst() and not battle.catalyst.is_empty() and battle.active==ids and battle.discard_catalyst(),"conflicting target costs nothing and discard frees space")
	check(battle.grant_catalyst("wild") and battle.catalyst.target not in ids,"wild excludes equipped variants")
	var partial = fresh(ids.slice(0,4))
	check(not partial.offer_catalyst(true) and not partial.grant_catalyst("wild"),"incomplete group cannot roll bottles")
	var first = fresh(ids)
	check(first.offer_catalyst(false) and first.first_bottle_received,"first completed encounter grants guaranteed bottle")
	first.discard_catalyst()
	check(not first.offer_catalyst(false),"subsequent ordinary encounter gives no bottle")

func _test_migration() -> void:
	var former := {"planned":["sk_soul_needle"],"field_mix":["sk_fire_oil","sk_mist_flask"],
		"runes":{"slots":{"sk_fire_oil":["1"]},"marks":{"1":{"host":"sk_fire_oil"}}}}
	var rekeyed := BATTLE.compatible_roster(former)
	check(BATTLE.saved_slot_order(former)==["sk_soul_needle","sk_firewall","sk_mist_flask"],"in-field brews keep their place")
	check(rekeyed.runes.marks["1"].host=="sk_firewall" and rekeyed.runes.slots.has("sk_firewall"),"field brew keeps sockets")
	check(former.field_mix[0]=="sk_fire_oil" and is_same(rekeyed,BATTLE.compatible_roster(rekeyed)),"migrate once without mutating the source")
	var battles = fresh()
	var old: Dictionary = {"version":1,"planned":MANIFEST.duplicate(),"active_order":[MANIFEST[4],MANIFEST[2],MANIFEST[0],MANIFEST[1],MANIFEST[3]],
		"elapsed":5.99,"beat":24,"rewarded_level":4,"shares":{"a":14},"remaining":{"a":8},"runes":battles.runes.snapshot()}
	var current = resumed(MANIFEST,old)
	check(current.active==MANIFEST and BATTLE.saved_slot_order(old)==MANIFEST,"v1 ignores obsolete order")
	check(current.elapsed==0 and current.beat==0 and current.window_left==0 and current.last.is_empty(),"migration grants no free resonance")
	check(not current.snapshot().has("active_order") and not current.snapshot().has("shares"),"new checkpoints omit removed state")

func _test_opening_and_lead() -> void:
	var ids := ["sk_fireball","sk_soul_needle","sk_firewall","sk_soul_orb","sk_mist_flask"]
	for count in 5:
		var partial := BATTLE.new()
		partial.setup(null,ids.slice(0,count))
		partial.configure_talents({},"partial")
		partial.sync_level(5,"partial")
		partial.advance(42.0,true)
		check(partial.active==ids.slice(0,count) and partial.recipe.is_empty() and partial.beat==0 and partial.elapsed==0.0 and partial.runes.pending_count()==4, "partial build %d never gains slots or charges" % count)
	var battle := BATTLE.new()
	battle.setup(null,ids)
	battle.configure_talents({},"opening")
	check(battle.recipe.kind=="star_221" and battle.runes.hosts.has(ids[4]), "level one uses the first tied pair, fifth slot already accepts runes")
	check(battle.grant_catalyst("aether") and battle.catalyst_preview().after.kind=="aether_32" and battle.use_catalyst(), "guest switches majority away from the first slot")
	var snapshot: Dictionary = battle.snapshot()
	var live := BATTLE.new()
	live.setup(null,ids)
	live.restore(snapshot,1)
	check(live.active==battle.active and live.active==BATTLE.saved_slot_order(snapshot) and live.recipe.kind=="aether_32", "level-one saved guest uses the same preview and battle recipe")
	live.sync_level(2,"opening")
	check(live.active==battle.active and live.runes.pending_count()==1,"upgrading preserves the guest and grants a reward")
	live.advance(20.0,true)
	check(live.effects.kind=="aether_32" and live.window_left==8,"majority effect reaches the gameplay window")
	var old: Dictionary = live.snapshot()
	old.effects.window.kind="star_32"
	old.effects.memory={"previous_family":true}
	live.restore(old,2)
	check(live.effects.kind=="aether_32" and not live.effects.memory.has("previous_family") and live.window_left==8 and live.beat==1,"former first-color saves retain timing and migrate effect without duplicate trigger")
	live.advance(8.0,true)
	check(live.active==ids and live.recipe.kind=="star_221", "guest expiry returns to first tied pair")
