extends SceneTree
const Plan = preload("res://scripts/story_workbench/plan.gd")
const Quest = preload("res://scripts/story_workbench/quest_runtime.gd")
const Npcs = preload("res://scripts/story_workbench/npc_runtime.gd")

func _initialize() -> void:
	var plan := Plan.new()
	plan.npcs.append({"id":"officer","name":"调查官","availability":"later","fact":"joins_later","visit_fact":"invited_early","area":"exterior","position":Vector2(500,380)})
	plan.avgs.append({"id":"visit","steps":[{"id":"early_talk","npc_id":"officer","entry":"spawn","exit":"fade","position":Vector2(550,380),"direction":Vector2.RIGHT,"speakers":["调查官"],"lines":["我只是短暂来访。"]}]})
	plan.chapters.append({"id":"test","steps":[{"id":"early","when":{"kind":"immediate"},"actions":[{"kind":"avg","id":"visit"}]}]})
	var q := Quest.new()
	q.setup(plan,ConfigFile.new())
	q.refresh()
	var npcs := Npcs.new()
	npcs.setup(plan,q)
	var ok: bool = plan.validate().is_empty() and not npcs.rows.officer.visible
	q.set_fact("invited_early")
	npcs.update(0.0,"exterior")
	ok = ok and npcs.rows.officer.visible and npcs.rows.officer.ready and not q.fact("joins_later")
	q.complete_avg_step("early_talk")
	npcs.complete(plan.find_avg_step("early_talk"))
	npcs.update(1.0,"exterior")
	ok = ok and not npcs.rows.officer.visible and not q.fact("joins_later")
	npcs.setup(plan,q)
	ok = ok and not npcs.rows.officer.visible
	q.set_fact("joins_later")
	npcs.update(0.0,"exterior")
	ok = ok and npcs.rows.size() == 1 and npcs.rows.officer.visible and npcs.rows.officer.position == Vector2(500,380)
	if ok:
		print("STORY_NPC_VISIT_PASS explicit_visit no_early_residency completed_exit reload late_join single_ID")
	quit(0 if ok else 1)
