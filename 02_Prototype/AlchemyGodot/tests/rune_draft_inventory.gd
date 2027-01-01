extends SceneTree

const RUNES := preload("res://scripts/skills/quality_runes.gd")
const NEEDLE := "sk_soul_needle"
const FLASK := "sk_blast_flask"
const ORB := "sk_soul_orb"
const BOLT := "magic_bolt"

var failures := 0
var changes := 0

func _initialize() -> void:
	_test_queue_and_socket()
	_test_maxed_queue()
	_test_early_reward_order()
	_test_socket_drop()
	_test_upgrade_and_move()
	_test_full_slots_and_reforge()
	_test_legacy_load()
	print("RUNE_DRAFT_INVENTORY ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _test_queue_and_socket() -> void:
	var kit := RUNES.new()
	kit.set_hosts([NEEDLE, FLASK])
	kit.random.seed = 9107
	kit.configure_talents({"c1": 2, "c2": 1, "c8": 1, "w5": 1, "w7": 1}, false, "pierce", true)
	var first := "draft:level:2"
	var second := "draft:level:3"
	kit.enqueue(first)
	_check(kit.is_early_choice(1) and not kit.is_early_choice(2), "Only the advance choice at level one has the opening caption")
	kit.enqueue(second)
	_check(not kit.is_early_choice(1), "A backlog of rewards is not an opening choice")
	kit.enqueue(first)
	var cards := kit.current_offers()
	_check(kit.pending_count() == 2 and cards.size() == 3 and "pierce" in cards, "Queue deduplicates rewards and honours the fixed offer")
	var rev := kit.offer_revision()
	var other: String = cards[1] if cards[0] == "pierce" else cards[0]
	_check(kit.seal(first, other, rev), "Seal only the other card")
	var before := kit.snapshot()
	_check(not kit.has_method("claim_reserve") and not kit.claim(first, "pierce", NEEDLE, 0, "", rev), "Old store action removed and retained card callbacks expire")
	rev = kit.offer_revision()
	_check(not kit.claim(second, "pierce", NEEDLE, 0, "", rev) and not kit.claim(first, other, NEEDLE, 0, "", rev), "Cannot claim queued or removed cards")
	_check(not kit.claim(first, "pierce", "", -1, "", rev) and not kit.grant_bag(first, "pierce"), "Empty target and bag grants cannot bypass the queue")
	_check(not kit.claim(first, "pierce", FLASK, 0, "", rev) and before == kit.snapshot(), "Failed drops leave RNG, inventory and receipts intact")
	kit.changed.connect(func(): changes += 1)
	_check(kit.claim(first, "pierce", NEEDLE, 0, "", rev) and changes == 1, "Direct equip emits one checkpoint")
	var uid: String = kit.slots[NEEDLE][0]
	_check(kit.reserve_ids().is_empty() and kit.queue[0].id == second and kit.queue[0].offers.is_empty(), "Next reward remains unrevealed")
	_check(not kit.claim(first, "pierce", NEEDLE, 0, uid, rev) and not kit.claim(first, "pierce", NEEDLE, 0, uid), "A second release cannot spend another reward")
	_check(kit.relocate(uid, "", -1), "Unequipping still retains the owned item")
	var shown := kit.current_offers()
	var heated: String = kit.queue[0].furnace
	_check(heated in shown and other not in shown, "Furnace and seal apply to the next level")
	var saved := kit.snapshot()
	kit.restore(saved)
	_check(kit.current_offers() == shown and kit.reserve_ids() == [uid], "Resume preserves revealed choices and reserves")
	var action: Dictionary = kit.reward_actions(heated)[0]
	var target: String = action.host
	_check(kit.claim(second, heated, target, action.slot, action.old, kit.offer_revision()), "Furnace rune can be equipped directly")
	_check(kit.rank(target, heated) == 2 and kit.receipts[second].level == 2, "Furnace reward equips at rank II")
	kit.restore(kit.snapshot())
	_check(kit.rank(target, heated) == 2 and kit.reserve_ids() == [uid] and not kit.has_pending(), "Restored furnace rank II is not duplicated in reserve")
	kit.enqueue("draft:level:4")
	var old := kit.current_offers()
	var key: String = kit.queue[0].id
	rev = kit.offer_revision()
	_check(kit.refresh(key, rev) and not kit.refresh(key, rev) and kit.refresh_left == 1, "Repeated refresh costs exactly one charge")
	_check(kit.current_offers().any(func(r): return r not in old) and other not in kit.current_offers(), "Refresh really changes the choices and keeps the seal")

func _test_early_reward_order() -> void:
	var kit := RUNES.new()
	kit.configure_talents({"c2": 1}, true, "", false)
	kit.enqueue("early:level:2")
	kit.current_offers()
	var early: Dictionary = kit.queue[0].duplicate(true)
	kit.enqueue("quick:1")
	kit.enqueue("quick:2")
	kit.prioritize_earned_rewards(2)
	_check(kit.queue[0] == early, "Once earned, the Lv.2 choice stays in queue order")
	kit.prioritize_earned_rewards(1)
	kit.prioritize_earned_rewards(1)
	_check(kit.queue[0].id == "quick:1" and kit.queue[1].id == "quick:2" and kit.queue[2] == early, "Immediate rewards precede the optional draft in original order")
	for key in ["quick:1", "quick:2"]:
		var offers := kit.current_offers()
		var action: Dictionary = kit.reward_actions(offers[0])[0]
		_check(kit.claim(key,offers[0],action.host,action.slot,action.old,kit.offer_revision()), "Claim additional reward without pre-claiming")
	_check(kit.is_early_choice(1) and kit.queue[0] == early, "Previously revealed optional draft remains intact")

func _test_maxed_queue() -> void:
	var kit := RUNES.new()
	kit.set_hosts([NEEDLE, ORB])
	kit.configure_talents({"c2":1, "w7":1}, false, "pierce", false)
	var uid := kit._create_item("pierce", 2)
	var other := kit._create_item("pierce", 1)
	_check(kit.relocate(uid, NEEDLE, 0) and kit.relocate(other, ORB, 0), "Both hosts start below max rank")
	kit.enqueue("prior:level:2")
	kit.current_offers()
	var prior: Dictionary = kit.queue[0].duplicate(true)
	_check("pierce" in prior.offers and kit.targets("pierce").size() == 2, "Two upgradable instances share an offer")
	kit.enqueue("event:1")
	kit.prioritize_earned_rewards(1)
	kit.queue[0].offers = ["pierce", "split", "concentrate"]
	kit.current_offers()
	_check(kit.claim("event:1", "pierce", NEEDLE, 0, uid, kit.offer_revision()), "Event reaches rank III")
	_check(kit.is_maxed("pierce") and kit.targets("pierce").is_empty() and kit.rank(ORB,"pierce") == 1, "One rank III excludes all duplicates without affecting another host")
	_check(kit.queue[0].fixed == "" and "pierce" not in kit.queue[0].offers and kit.offer_revision() > prior.revision, "A queued fixed offer expires at the upgrade")
	_check(not kit.claim(prior.id, "pierce", ORB, 0, other, prior.revision), "Stale receipt cannot upgrade a second copy")
	_check(kit.relocate(uid, "", -1) and kit.is_maxed("pierce") and "pierce" not in kit.compass_choices(), "Rank III in storage still suppresses the roll")
	var saved := kit.snapshot()
	saved.queue = [prior]
	saved.receipts["legacy:stored"] = {"uid":uid,"rune":"pierce","level":3}
	saved.forge_cache["1/2"] = ["pierce", "split"]
	var loaded := RUNES.new()
	loaded.set_hosts([NEEDLE, ORB])
	loaded.restore(saved)
	_check("pierce" not in loaded.queue[0].offers and "pierce" not in loaded.reforge_cache["1/2"] and loaded.random.state == kit.random.state, "Restore prunes stale queued and forge cards without consuming RNG")
	var updated := loaded.current_offers()
	_check(updated.size() == 3 and "pierce" not in updated and updated.all(func(r): return not loaded.is_maxed(r)), "Reopen fills the vacancy without duplicates")
	_check(loaded.reserve_ids() == [uid] and loaded.receipts["legacy:stored"].uid == uid and loaded.relocate(uid, NEEDLE, 0), "Old stored awards retain their receipt and can still be equipped")
	_check(loaded.rank(NEEDLE,"pierce") == 3 and loaded.grant_bag("compass:1","concentrate"), "Rank and non-draft talent grants survive migration")

func _test_socket_drop() -> void:
	var kit := RUNES.new()
	kit.set_hosts([NEEDLE])
	kit.configure_talents({"w7": 1}, false, "pierce", false)
	_check(kit.slots[NEEDLE].size()==3 and not kit.slots.has(BOLT) and kit.hosts==[NEEDLE], "Only the equipped skill has three sockets")
	kit.grant_bag("start", "quick")
	kit.relocate(kit.receipts.start.uid, NEEDLE, 2)
	var key := "drop:level:2"
	kit.enqueue(key)
	kit.current_offers()
	var rev := kit.offer_revision()
	var saved := kit.snapshot()
	_check(kit.reward_actions("pierce")[0].slot == 0, "A bottle click still targets the first vacancy")
	for slot in [-1, 2, 3, 4, 5]:
		_check(not kit.claim(key, "pierce", NEEDLE, slot, "", rev), "Reject occupied or out-of-bounds socket %d" % slot)
	_check(not kit.claim(key, "pierce", NEEDLE, 2, kit.receipts.start.uid, rev) and saved == kit.snapshot(), "No implicit replacement while empty slots remain")
	_check(kit.claim(key, "pierce", NEEDLE, 1, "", rev), "Drop on the second empty socket")
	_check(kit.slots[NEEDLE][0] == "" and kit.slots[NEEDLE][1] == kit._uid(NEEDLE, "pierce") and kit.rank(NEEDLE, "pierce") == 1, "A direct drop respects the chosen socket")

func _test_upgrade_and_move() -> void:
	var kit := RUNES.new()
	kit.set_hosts([NEEDLE, FLASK, ORB])
	kit.configure_talents({"w7": 1}, false, "pierce", false)
	kit.grant_bag("start", "pierce")
	var uid: String = kit.receipts.start.uid
	_check(kit.relocate(uid, NEEDLE, 0), "Equip needle")
	kit.enqueue("move:level:2")
	kit.current_offers()
	_check(kit.claim("move:level:2", "pierce", NEEDLE, 0, uid, kit.offer_revision()), "Receiving a duplicate upgrades this host")
	_check(kit.instances.size() == 1 and kit.rank(NEEDLE, "pierce") == 2, "Upgrade reuses the bound instance")
	kit.grant_bag("extra", "pierce")
	var extra: String = kit.receipts.extra.uid
	_check(not kit.relocate(extra, NEEDLE, 1) and not kit.relocate(uid, FLASK, 0), "No manual merge or incompatible transfer")
	var cast := kit.start_serial(NEEDLE)
	_check(not kit.relocate(uid,BOLT,0) and not kit.relocate(uid,ORB,3) and not kit.relocate(uid,ORB,4), "No bolt or extra skill sockets with a roster")
	_check(kit.relocate(uid, ORB, RUNES.SOCKET_COUNT-1) and kit.rank(ORB, "pierce") == 2, "Move retains rank")
	_check(kit.rank(NEEDLE, "pierce") == 0 and kit.rank(NEEDLE, "pierce", cast) == 2, "In-flight cast keeps its original snapshot")
	_check(kit.relocate(uid, "", -1) and not kit.relocate(uid, "", -1), "Unequip returns the item exactly once")
	_check(kit.reserve_ids() == [uid, extra] and kit.instances[uid].level == 2, "Reserve distinguishes same-type items")

func _test_full_slots_and_reforge() -> void:
	var kit := RUNES.new()
	kit.configure_talents({"w7": 1, "c10": 1}, true, "pierce", false)
	_check(kit.hosts == [BOLT] and kit.slots[BOLT].size() == 10, "Ten bolt sockets without a talent")
	var stones := kit.GENERAL + ["burst","bounce","enlarge","shrink"]
	for i in stones.size():
		var rune: String = stones[i]
		kit.grant_bag(rune, rune)
		_check(kit.relocate(kit.receipts[rune].uid, BOLT, i), "Equip ten-slot magic bolt")
	kit.enqueue("full:level:2")
	kit.current_offers()
	var old: String = kit.slots[BOLT][9]
	var rev := kit.offer_revision()
	_check(kit.reward_actions("pierce").size() == 10, "Full host requires a replacement slot")
	_check(not kit.claim("full:level:2", "pierce", BOLT, 9, "", rev), "A stale empty slot cannot overwrite an item")
	_check(kit.claim("full:level:2", "pierce", BOLT, 9, old, rev) and kit.reserve_ids() == [old], "Displaced item returns to reserve")
	kit.grant_bag("material", "concentrate")
	var second: String = kit.receipts.material.uid
	var options := kit.preview_reforge(old, second)
	_check(options.size() == 3 and not kit.relocate(old, BOLT, 9), "Reforge locks the inputs")
	kit.restore(kit.snapshot())
	_check(kit.reserve_ids() == [old, second] and not kit.relocate(second, BOLT, 9), "Locked inputs stay visible after resume")
	kit.cancel_reforge()
	_check(kit.preview_reforge(second, old) == options, "Reopening a reforge cannot reroll that pair")
	var saved := kit.snapshot()
	_check(not kit.confirm_reforge("concentrate") and kit.snapshot() == saved, "Invalid reforge never eats the materials")
	_check(kit.confirm_reforge(options[0]) and not kit.confirm_reforge(options[0]), "Reforge pays exactly once")
	_check(kit.reserve_ids() == [kit.receipts["talent:reforge"].uid] and kit.slots[BOLT].size() == 10, "Only the new item remains in reserve")

func _test_legacy_load() -> void:
	var kit := RUNES.new()
	kit.set_hosts([NEEDLE])
	kit.grant_bag("legacy", "quick")
	kit.relocate(kit.receipts.legacy.uid, NEEDLE, 1)
	kit.grant_bag("legacy_extra", "extract")
	var saved := kit.snapshot()
	saved.version = 2
	saved.slots[NEEDLE].resize(2)
	saved.slots[BOLT] = ["",""]
	kit.restore(saved)
	_check(not kit.slots.has(BOLT) and kit.slots[NEEDLE].size() == RUNES.SOCKET_COUNT and kit.rank(NEEDLE, "quick") == 1 and kit.reserve_ids() == [kit.receipts.legacy_extra.uid], "Legacy two-slot save restores bindings and unbound items")
	var empty := RUNES.new()
	var old := empty.snapshot()
	old.ten = false
	old.slots[BOLT] = ["","1",""]
	old.items = {"1":{"rune":"pierce","level":2}}
	empty.restore(old)
	_check(empty.slots[BOLT].size()==10 and empty.slots[BOLT][1]=="1" and empty.rank(BOLT,"pierce")==2, "Old empty roster expands to ten sockets without losing the rune")
	empty.set_hosts([FLASK])
	_check(not empty.slots.has(BOLT) and empty.reserve_ids()==["1"] and empty.instances["1"].level==2, "A field skill retires the bolt binding and returns its leveled rune")
	_check(empty.targets("pierce").is_empty() and not empty.relocate("1",BOLT,0), "The retired host no longer admits a bolt-only offer or transfer")
