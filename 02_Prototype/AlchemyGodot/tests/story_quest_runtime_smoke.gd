extends SceneTree

const Plan = preload("res://scripts/story_workbench/plan.gd")
const Runtime = preload("res://scripts/story_workbench/quest_runtime.gd")
const Catalog = preload("res://scripts/story_workbench/action_catalog.gd")
const Executor = preload("res://scripts/story_workbench/action_executor.gd")
const BOOK_PATH := "res://picture_books/prologue/prologue.tres"
const PRODUCTION_PATH := "res://stories/town_quest_plan.tres"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var production := ResourceLoader.load(PRODUCTION_PATH) as Plan
	_expect(production != null, "production village quest resource loads as the editable plan")
	if production != null:
		var issues := production.validate()
		_expect(issues.is_empty(), "production village quest resource passes validation: %s" % [issues])
		var v03 := production.resolve_move_target("V01")
		_expect(str(v03.get("id", "")) == "V03" and str(v03.get("npc_id", "")) == "npc_captain",
			"production captain shares a stable ID across pharmacy and east road")
		_expect(production.find_task("town_c01_gate").actions[0].materials == {"dew": 1, "fire_powder": 1},
			"production C01 reward is authored as an action on the gated task")
		var v04_actions := Plan.avg_actions(production.find_avg_step("V04"), "after")
		_expect(v04_actions.map(func(a: Dictionary) -> String: return "%s:%s" % [a.kind, a.get("on", "")])
			== ["workshop:natural", "notice:skip"], "V04 teaches brewing without unlocking a recipe")
		_expect(Catalog.button_action(production.find_interaction_button("greyford_guard_status")).kind == "notice",
			"production guard uses same action catalog as task and AVG")
	_test_action_ports()
	_test_review_runtime_regressions()
	_test_review_plan_regressions()
	var plan := _fixture()
	_expect(plan.validate().is_empty(), "fixture passes validation: %s" % [plan.validate()])
	var invalid := plan.duplicate(true) as Plan
	invalid.avgs[0]["steps"][0]["npc_id"] = "unknown"
	invalid.chapters[0]["steps"][0]["actions"].append({"kind": "post_book", "id": "missing", "uid": "intro-before"})
	_expect(invalid.validate().size() == 4, "validation catches duplicate action UID, missing NPC and book, and impossible move")
	_expect(plan.validate().is_empty(), "validation and invalid clone do not mutate original")
	var cross_avg := plan.duplicate(true) as Plan
	var moved_step: Dictionary = cross_avg.avgs[0]["steps"].pop_back()
	cross_avg.avgs[0]["steps"][0]["move_target_step_id"] = "V02"
	cross_avg.avgs.append({"id": "second", "steps": [moved_step]})
	_expect(cross_avg.validate().is_empty() and cross_avg.resolve_move_target("V01") == moved_step,
		"explicit same-NPC destination resolves across AVG strings")
	cross_avg.avgs[0]["steps"][0]["move_target_step_id"] = "V01"
	_expect(cross_avg.validate().size() == 1, "move cannot target its own step")
	var bad_book := plan.duplicate(true) as Plan
	bad_book.books["prologue"] = "res://stories/town_quest_plan.tres"
	_expect(bad_book.validate().size() == 1, "validation refuses paths that are not a picture book")
	var unavailable_npc := plan.duplicate(true) as Plan
	unavailable_npc.npcs[0]["availability"] = "later"
	unavailable_npc.npcs[0]["fact"] = "has_alchemist"
	_expect(unavailable_npc.validate().size() == 1, "reuse cannot self-unlock a late NPC")
	unavailable_npc.avgs[0]["steps"][1]["entry"] = "spawn"
	_expect(unavailable_npc.validate().is_empty(), "spawn may introduce a late NPC and grant permanent presence")
	var introduction: Dictionary = unavailable_npc.find_avg_step("V02")
	introduction["after_actions"] = [{"kind": "set_fact", "id": "has_alchemist", "on": "natural"}]
	_expect(not Plan.avg_sets_fact(introduction, "has_alchemist"), "optional legacy replacement cannot guarantee late membership after a skip")
	introduction.after_actions.append({"kind": "set_fact", "id": "has_alchemist", "on": "skip"})
	_expect(Plan.avg_sets_fact(introduction, "has_alchemist"), "both canonical outcome branches allow reliable late introduction")
	introduction.after_actions.append({"kind": "set_fact", "id": "has_alchemist", "on": "skip", "value": false})
	_expect(not Plan.avg_sets_fact(introduction, "has_alchemist"), "late introduction checks the final ordered effect")

	var data := ConfigFile.new()
	var runtime := Runtime.new()
	runtime.setup(plan, data)
	_expect(runtime.npc_available("captain") and not runtime.npc_available("alchemist") and not runtime.npc_available("visitor"),
		"resident, late and guest differ before unlock")
	_expect(runtime.active_step().id == "V01", "fresh save points to first task")
	_expect(runtime.active_avg_step().is_empty(), "no AVG activates until refresh")
	_expect(runtime.refresh(), "refresh enters first task and writes state")
	_expect(runtime.active_avg_id() == "intro" and runtime.active_avg_step_id() == "V01", "first AVG is available")
	_expect(not runtime.complete_avg_step("V02"), "out-of-order AVG interaction is rejected")
	_expect(runtime.queue_snapshot("pre").size() == 1 and runtime.queue_snapshot("post").is_empty(), "actions after AVG are blocked")
	_expect(not runtime.refresh(), "refresh is idempotent while awaiting interaction")
	_expect(runtime.complete_avg_step("V01") and runtime.avg_step_done("V01") and not runtime.fact("V01"),
		"normal completion writes only its AVG namespace")
	_expect(runtime.active_step().id == "V01" and runtime.active_avg_step_id() == "V02", "completed AVG substep does not end still-running task")
	_expect(runtime.complete_avg_step("V02") and runtime.fact("has_alchemist"), "AVG can unlock a persistent NPC fact")
	_expect(runtime.quest_done("V01") and runtime.avg_done("intro"), "AVG and its current task both complete at last step")
	_expect(runtime.npc_available("alchemist") and not runtime.npc_available("visitor"), "fact unlocks late baseline NPC only")
	_expect(runtime.queue_snapshot("post").size() == 1, "action after AVG enqueues on completion")
	_expect(runtime.active_step().id == "battle", "next quest automatically tracked")
	_expect(not runtime.emit_event("level_clear", "wrong"), "nonmatching level does not advance quest")
	var pre := runtime.queue_snapshot("pre")
	var post := runtime.queue_snapshot("post")
	_expect(runtime.emit_event("level_clear", "greyford_01_boss"), "matching victory event advances task")
	_expect(runtime.queue_snapshot("pre_book").size() == 2 and runtime.queue_snapshot("post_book").size() == 2, "victory queues separate FIFO items")
	_expect(pre.size() == 1 and post.size() == 1, "old boundary snapshot unchanged after newly enqueued books")
	plan.books["prologue"] = "res://picture_books/demo/sample.tres"
	_expect(runtime.queue_snapshot("pre")[0].book_path == plan.books["prologue"] and pre[0].book_path == BOOK_PATH,
		"future snapshots resolve moved book by stable ID without altering frozen batch")
	plan.books["prologue"] = BOOK_PATH
	_expect(not runtime.emit_event("level_clear", "greyford_01_boss"), "repeat victory cannot re-enqueue finished actions")
	var ahead := runtime.queue_snapshot("post")[1]
	_expect(not runtime.finish_queued("post", ahead.token), "later item cannot finish before FIFO head")
	_expect(runtime.finish_queued("post", post[0].token), "completion drains current FIFO head")
	_expect(not runtime.finish_queued("post", post[0].token), "duplicate completion callback harmless")
	_expect(runtime.queue_snapshot("pre").size() == 2, "post completion does not consume pre queue")
	var next_boundary := runtime.queue_snapshot("post")
	_expect(runtime.emit_event("return"), "boundary can fulfill return task")
	_expect(runtime.queue_snapshot("post").size() == 2 and next_boundary.size() == 1, "return-triggered book is deferred to next snapshot")
	_expect(runtime.active_step().id == "future", "next chapter hands off to first task")
	_expect(not runtime.refresh(), "next chapter waits for its independent fact")
	_expect(runtime.set_fact("later_gate"), "fact setter updates host snapshot")
	_expect(runtime.refresh() and runtime.active_step().is_empty(), "fact condition advances second chapter")
	_expect(not runtime.refresh(), "empty plan stays complete on repeat refresh")
	var reloaded := ConfigFile.new()
	_expect(reloaded.parse(data.encode_to_text()) == OK, "save state round-trips as ConfigFile")
	runtime.setup(plan, reloaded)
	_expect(runtime.avg_done("intro") and runtime.quest_done("future"), "task/AVG completion survives reload")
	_expect(str(runtime.queue_snapshot("post")[0].token) == str(ahead.token), "FIFO token is consistent across reload")
	_expect(runtime.queue_snapshot("post").size() == 2, "queued books survive reload without duplicate or loss")
	_expect(not runtime.refresh(), "reload does not restart or mutate the finished plan")

	var obsolete := ConfigFile.new()
	for id in ["V01", "V02", "V03", "V04", "later_gate"]:
		obsolete.set_value("town_story", id, true)
	obsolete.set_value("village", "coins", 31)
	obsolete.set_value("story_workbench", "progress", {
		"quests": {"V01": true},
		"avg_steps": {"V01": true},
		"pre": [{"token": "old-token", "book_id": "prologue"}],
	})
	runtime.setup(plan, obsolete)
	_expect(runtime.refresh(), "missing current narrative initializes independently of obsolete flags")
	_expect(not runtime.quest_done("V01") and not runtime.avg_step_done("V01"), "obsolete completions do not skip new first task")
	_expect(runtime.active_step().id == "V01" and runtime.active_avg_step_id() == "V01",
		"first authored AVG is active even when all obsolete flags are true")
	_expect(not runtime.fact("later_gate") and obsolete.get_value("village", "coins") == 31,
		"obsolete data grants no current facts or changes unrelated player inventory")
	_expect(runtime.queue_snapshot("pre").size() == 1 and runtime.queue_snapshot("pre")[0].token != "old-token",
		"unversioned queues cannot inject old tokens into new progress")
	var state: Dictionary = obsolete.get_value("story_workbench", "progress")
	_expect(state.get("version") == 1 and state.get("facts") is Dictionary
		and state.get("completed_task_ids") is Dictionary and state.get("completed_avg_step_ids") is Dictionary
		and state.get("completed_avg_ids") is Dictionary and state.get("battle_queues") is Dictionary,
		"serialized progress separates versioned facts, task state, AVG completion and battle queues")

	var repeated := Plan.new()
	repeated.chapters = [{"id": "chain", "steps": [
		{"id": "departure1", "when": {"kind": "departure", "id": "zone"}},
		{"id": "departure2", "when": {"kind": "departure", "id": "zone"}}
	]}]
	runtime.setup(repeated, ConfigFile.new())
	_expect(not runtime.emit_event("departure", "other"), "targeted departure waits for intended level")
	_expect(runtime.emit_event("departure", "zone"), "event activates current step")
	_expect(runtime.active_step().id == "departure2", "same event does not also clear newly active step")
	_expect(runtime.emit_event("departure", "zone") and runtime.active_step().is_empty(), "second real event can fulfill successive step")

	# Confirm host rollback rehydrates instead of continuing with a mutated copy.
	var baseline := reloaded.encode_to_text()
	_expect(runtime.queue_snapshot("post").is_empty(), "new setup resets runtime cache")
	runtime.setup(plan, reloaded)
	_expect(runtime.finish_queued("post", ahead.token), "can acknowledge pending book in transaction")
	reloaded.clear()
	_expect(reloaded.parse(baseline) == OK, "baseline available for failed host save")
	runtime.reload_from_save()
	_expect(str(runtime.queue_snapshot("post")[0].token) == str(ahead.token), "transaction rollback restores acknowledged head")
	print("STORY_QUEST_RUNTIME %d/%d checks passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_action_ports() -> void:
	var plan := _fixture()
	var first: Dictionary = plan.find_avg_step("V01")
	first["before_actions"] = [{"uid": "started", "kind": "set_fact", "id": "intro_started"}]
	first["after_actions"] = [
		{"uid": "grant", "kind": "grant_materials", "materials": {"dew": 2}},
		{"uid": "recipe", "kind": "unlock_recipe", "id": "recipe_burst"},
		{"uid": "natural", "kind": "workshop", "on": "natural"},
		{"uid": "skip", "kind": "notice", "text": "已学会配方。", "on": "skip"},
		{"uid": "queue", "kind": "enqueue_book", "id": "prologue", "boundary": "post"}
	]
	var next: Dictionary = plan.find_avg_step("V02")
	next["before_actions"] = [{"uid": "next", "kind": "set_fact", "id": "second_started"}]
	var battle: Dictionary = plan.find_task("battle")
	battle.when = {"kind": "fact", "id": "accepted_victory"}
	battle.actions = [{"uid": "grant", "kind": "grant_materials", "materials": {"dew": 3}}]
	_expect(plan.validate().is_empty(), "shared shape and item catalog accept canonical actions")
	var bad := plan.duplicate(true) as Plan
	bad.find_avg_step("V01").before_actions = [{"kind": "workshop", "on": "natural"}]
	bad.find_avg_step("V01").after_actions[0].materials = {"invented": 1}
	bad.find_avg_step("V01").after_actions[1].id = "missing_recipe"
	_expect(bad.validate().size() == 3, "authoring rejects invalid phase, material and recipe")
	var config := ConfigFile.new()
	var trace: Array[String] = []
	var toggles := {"reject_recipe": true}
	var check_ctx := func(context: Dictionary) -> bool: return bool(context.get("defer_presentation", false))
	var material_port := func(action: Dictionary, context: Dictionary) -> Dictionary:
		trace.append(str(context.get("source")) + ":grant")
		if not check_ctx.call(context) or str(context.get("action_token", "")).is_empty():
			return Executor.result("failed", "Missing action context")
		var count := int(config.get_value("profile_test", "dew", 0))
		config.set_value("profile_test", "dew", count + int(action.materials.get("dew", 0)))
		return Executor.result("done")
	var recipe_port := func(action: Dictionary, context: Dictionary) -> Dictionary:
		trace.append(context.phase + ":recipe")
		if toggles.reject_recipe:
			return Executor.result("failed", "forced port failure")
		config.set_value("profile_test", "recipe", action.id)
		return Executor.result("done")
	var presentation_port := func(action: Dictionary, context: Dictionary) -> Dictionary:
		trace.append(context.completion + ":" + action.kind)
		return Executor.result("done")
	var runtime := Runtime.new()
	runtime.setup(plan, config, {"grant_materials": material_port, "unlock_recipe": recipe_port,
		"workshop": presentation_port, "notice": presentation_port}, {"defer_presentation": true})
	_expect(runtime.refresh() and runtime.fact("intro_started") and runtime.active_avg_step_id() == "V01",
		"AVG before actions commit receipts before conversation becomes available")
	_expect(not runtime.refresh() and not runtime.has_failed_action(), "waiting for a player is not an action failure")
	var baseline := config.encode_to_text()
	_expect(not runtime.complete_avg_step("V01") and runtime.has_failed_action(),
		"failed shared port rejects completion and reports failure")
	_expect(trace == ["avg:grant", "after:recipe"] and not runtime.avg_step_done("V01") and not runtime.fact("second_started"),
		"failure stops subsequent presentation/context and step handoff")
	config.clear()
	_expect(config.parse(baseline) == OK, "host can roll back previously staged inventory")
	runtime.reload_from_save()
	trace.clear()
	toggles.reject_recipe = false
	_expect(runtime.complete_avg_step("V01", "skip") and runtime.fact("second_started") and runtime.active_avg_step_id() == "V02",
		"same transaction can retry, hand off and stage next AVG's before action")
	_expect(trace == ["avg:grant", "after:recipe", "skip:notice"] and config.get_value("profile_test", "dew") == 2
		and config.get_value("profile_test", "recipe") == "recipe_burst", "skip gives only matching UI, recipes and rewards happen once")
	_expect(runtime.queue_snapshot("post").size() == 1, "AVG action enqueues through the shared port")
	_expect(not runtime.complete_avg_step("V01") and runtime.queue_snapshot("post").size() == 1,
		"stale completion can't repeat effects")
	_expect(runtime.complete_avg_step("V02") and runtime.quest_done("V01"), "AVG completion unblocks following task")
	_expect(runtime.refresh() == false and runtime.execute_system_action({"kind": "set_fact", "id": "accepted_victory"}).status == "done",
		"system can issue a fact through the same action executor without changing task order")
	_expect(runtime.refresh() and not runtime.has_failed_action() and config.get_value("profile_test", "dew") == 5,
		"task gift runs only after the accepted condition")
	_expect(not runtime.refresh() and trace.count("task:grant") == 1, "task gift is not duplicated by refresh")
	var system_plan := Plan.new()
	system_plan.books = {"prologue": BOOK_PATH}
	var system_save := ConfigFile.new()
	var system := Runtime.new()
	system.setup(system_plan, system_save)
	var system_action := {"uid": "story-system-test", "kind": "enqueue_book", "id": "prologue", "boundary": "pre"}
	_expect(system.execute_system_action(system_action).status == "done"
		and system.execute_system_action(system_action).status == "done"
		and system.queue_snapshot("pre").size() == 1, "system enqueue is idempotent for a stable event token")
	var conflicting := system_action.duplicate()
	conflicting.boundary = "post"
	_expect(system.execute_system_action(conflicting).status == "failed"
		and system.queue_snapshot("post").is_empty(), "system enqueue refuses conflicting token payload")
	_expect(system.finish_queued("pre", system.queue_snapshot("pre")[0].token), "system entry follows ordinary FIFO acknowledgement")
	system.reload_from_save()
	_expect(system.execute_system_action(system_action).status == "done"
		and system.queue_snapshot("pre").is_empty(), "system receipt prevents replay after playback and reload")
	system_action.erase("uid")
	_expect(system.execute_system_action(system_action).status == "failed", "system queue needs explicit replay identity")

	var natural_plan := _fixture()
	natural_plan.find_avg_step("V01")["after_actions"] = first.after_actions
	var natural := Runtime.new()
	trace.clear()
	natural.setup(natural_plan, config, {"grant_materials": material_port, "unlock_recipe": recipe_port,
		"workshop": presentation_port, "notice": presentation_port}, {"defer_presentation": true})
	natural.reset_progress()
	_expect(natural.refresh() and natural.complete_avg_step("V01", "natural") and "natural:workshop" in trace and "skip:notice" not in trace,
		"natural finish stages workshop but not skip notification")


func _test_review_runtime_regressions() -> void:
	var plan := Plan.new()
	plan.books = {"prologue": BOOK_PATH}
	var broken := ConfigFile.new()
	broken.set_value("story_workbench", "progress", {"version": 1, "battle_queues": {"before": [
		"broken head", {"token": "left", "book_id": "prologue"}, {"token": "left", "book_id": "prologue"},
		{"token": "right", "book_id": "prologue"}, {"book_id": "prologue"},
	]}})
	var runtime := Runtime.new()
	runtime.setup(plan, broken)
	var batch := runtime.queue_snapshot("pre")
	_expect(batch.map(func(row: Dictionary) -> String: return row.get("token", "")) == ["left", "right"],
		"filtered restored queue contains no invalid or duplicate rows and preserves surviving order")
	_expect(runtime.finish_queued("pre", "left") and str(runtime.queue_snapshot("pre")[0].get("token", "")) == "right",
		"acknowledging the visible first book actually removes it despite corrupt raw prefix")
	runtime.reload_from_save()
	_expect(runtime.queue_snapshot("pre").size() == 1 and runtime.finish_queued("pre", "right")
		and runtime.queue_snapshot("pre").is_empty(), "queue repair and FIFO acknowledgement survive reload")

	var revision := _fixture()
	var saved := ConfigFile.new()
	runtime.setup(revision, saved)
	_expect(runtime.refresh() and runtime.queue_snapshot("pre").size() == 1,
		"first authored action has a durable receipt while AVG waits")
	var ops: Array = revision.find_task("V01")["actions"]
	ops[0] = {"uid": "intro-before", "kind": "enqueue_book", "id": "prologue", "boundary": "pre"}
	ops.push_back(ops.pop_front())
	runtime.reload_from_save()
	_expect(runtime.complete_avg_step("V01") and runtime.complete_avg_step("V02")
		and runtime.queue_snapshot("pre").size() == 1 and runtime.queue_snapshot("post").size() == 1,
		"canonicalizing and moving an already receipted action cannot enqueue it again")

	var untracked := Plan.new()
	untracked.chapters = [{"id": "broken", "steps": [{"id": "bad_actions", "actions": "bad"}]}]
	runtime.setup(untracked, ConfigFile.new())
	runtime.refresh()
	_expect(runtime.has_failed_action() and not runtime.quest_done("bad_actions"),
		"malformed task actions cannot silently mark an unexecuted task complete")

	var former := ConfigFile.new()
	var newer := ConfigFile.new()
	runtime.setup(plan, former, {"grant_materials": func(_action: Dictionary, _ctx: Dictionary) -> Dictionary:
		former.set_value("profile_test", "claimed", true)
		return Executor.result(Executor.DONE)})
	runtime.setup(plan, newer)
	var stale := runtime.execute_system_action({"kind": "grant_materials", "materials": {"dew": 1}})
	_expect(stale.status == Executor.BLOCKED and not former.has_section("profile_test"),
		"rebinding to a new profile does not run the previous profile's host callable")

	var orphan := _fixture()
	orphan.find_avg_step("V01")["before_actions"] = [{"kind": "set_fact", "id": "orphaned"}]
	runtime.setup(orphan, ConfigFile.new())
	var orphan_result := runtime.execute_system_action({"kind": "start_avg", "id": "intro"})
	_expect(orphan_result.status == Executor.BLOCKED and not runtime.fact("orphaned") and runtime.active_avg_id().is_empty(),
		"an AVG may not stage effects while lacking an active task to own its completion")

	var avg_plan := _fixture()
	avg_plan.find_avg_step("V01")["after_actions"] = [
		{"kind": "set_fact", "id": "draft_before_wait"},
		{"kind": "unlock_recipe", "id": "recipe_burst"}
	]
	var file := ConfigFile.new()
	runtime.setup(avg_plan, file, {"unlock_recipe": func(_action: Dictionary, _ctx: Dictionary) -> Dictionary:
		return Executor.result(Executor.WAITING)})
	_expect(runtime.refresh() and runtime.active_avg_step_id() == "V01" and not runtime.has_failed_action(),
		"start_avg may still wait for a real player conversation")
	var accepted := file.encode_to_text()
	_expect(not runtime.complete_avg_step("V01") and runtime.has_failed_action() and not runtime.avg_step_done("V01"),
		"noninteractive handled action cannot report success-like waiting after staging an earlier effect")
	file.clear()
	_expect(file.parse(accepted) == OK, "same-config rollback parses after unexpected waiting")
	runtime.reload_from_save()
	_expect(runtime.active_avg_step_id() == "V01" and not runtime.fact("draft_before_wait"),
		"rollback keeps the original active step and no partial effect")


func _test_review_plan_regressions() -> void:
	var wrong := _fixture()
	var battle := wrong.find_task("battle")
	battle.when = {"kind": "departure", "id": "greyford_01_boss"}
	_expect(wrong.validate().size() == 1, "cannot author a Boss-only map as a village departure")
	battle.when = {"kind": "level_clear", "id": "greyford_01"}
	_expect(wrong.validate().size() == 1, "normal field does not emit an accepted victory event")
	battle.when = {"kind": "return", "id": "invented_map"}
	_expect(wrong.validate().size() == 1, "unknown map cannot be a return target")
	battle.when = {"kind": "return", "id": "greyford_01_boss"}
	_expect(wrong.validate().is_empty(), "Boss return can be configured")
	battle.when = {"kind": "return", "id": "greyford_01"}
	_expect(wrong.validate().is_empty(), "normal field return can be configured")
	battle.when = {"kind": "departure", "id": ""}
	_expect(wrong.validate().is_empty(), "any selectable departure remains a legal predicate")

	var guest := _fixture()
	var npc := guest.find_npc("captain")
	npc["availability"] = "guest"
	var v01 := guest.find_avg_step("V01")
	var v02 := guest.find_avg_step("V02")
	_expect(guest.validate().size() >= 1, "referenced reuse-only guest cannot begin the ordered AVG")
	v01["entry"] = "spawn"
	_expect(guest.validate().is_empty(), "guest spawn and ordinary move can reach reuse later in an AVG")
	v01["exit"] = "release"
	_expect(guest.validate().size() == 1, "guest release removes the NPC before a later reuse")
	v02["entry"] = "spawn"
	_expect(guest.validate().is_empty(), "explicit respawn after release is reachable")


func _fixture() -> Plan:
	var plan := Plan.new()
	plan.books = {"prologue": BOOK_PATH}
	plan.npcs = [
		{"id": "captain", "name": "队长", "position": Vector2.ZERO, "area": "interior", "availability": "resident"},
		{"id": "alchemist", "name": "药剂师", "availability": "later", "fact": "has_alchemist"},
		{"id": "visitor", "name": "访客", "availability": "guest"}
	]
	plan.avgs = [{"id": "intro", "title": "访谈", "steps": [
		{"id": "V01", "npc_id": "captain", "speakers": ["队长"], "lines": ["你好。"],
			"entry": "reuse", "exit": "move", "position": Vector2.ZERO, "area": "interior"},
		{"id": "V02", "npc_id": "captain", "speakers": ["队长"], "lines": ["再见。"],
			"entry": "reuse", "exit": "release", "position": Vector2.ONE, "area": "exterior",
			"unlock_fact": "has_alchemist"}
	]}]
	plan.chapters = [
		{"id": "a", "steps": [
			{"id": "V01", "when": {"kind": "immediate"}, "actions": [
				{"kind": "pre_book", "id": "prologue", "uid": "intro-before"},
				{"kind": "avg", "id": "intro", "uid": "talk"},
				{"kind": "post_book", "id": "prologue", "uid": "intro-after"}]},
			{"id": "battle", "when": {"kind": "level_clear", "id": "greyford_01_boss"}, "actions": [
				{"kind": "pre_book", "id": "prologue"},
				{"kind": "post_book", "id": "prologue"}]},
			{"id": "return", "when": {"kind": "return"}, "actions": [{"kind": "post_book", "id": "prologue"}]}
		]},
		{"id": "b", "steps": [{"id": "future", "when": {"kind": "fact", "id": "later_gate"}}]}
	]
	return plan


func _expect(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error("STORY_QUEST_RUNTIME: " + message)
