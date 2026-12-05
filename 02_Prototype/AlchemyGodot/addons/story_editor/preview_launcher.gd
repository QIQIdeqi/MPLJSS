@tool
extends RefCounted
## Isolated, immutable snapshot for the standalone village preview. It never
## writes the official plan or the player's progress.cfg.
const STORE = preload("res://scripts/run/profile_store.gd")
const Catalog = preload("res://scripts/story_workbench/action_catalog.gd")
const Plan = preload("res://scripts/story_workbench/plan.gd")
const ProfileActions = preload("res://scripts/story_workbench/profile_actions.gd")
const Quest = preload("res://scripts/story_workbench/quest_runtime.gd")
const DIR := "user://story_workbench_previews"
const RUNNER := "res://addons/story_editor/preview_runner.gd"

static func prepare(plan: Resource, avg_id: String, step_id: String) -> String:
	return str(prepare_result(plan, avg_id, step_id).get("path", ""))

static func prepare_result(plan: Resource, avg_id: String, step_id: String) -> Dictionary:
	if not plan is Plan:
		return _failure("没有可预览的正式剧情计划。")
	var issues: PackedStringArray = plan.validate()
	if not issues.is_empty():
		return _failure(issues[0])
	var avg: Dictionary = plan.find_avg(avg_id)
	var selected := -1
	var steps: Array = avg.get("steps", [])
	for i in steps.size():
		if str(steps[i].get("id", "")) == step_id:
			selected = i
			break
	if selected < 0:
		return _failure("找不到所选 AVG 步骤：" + step_id)
	# Keep the complete reference graph: a task button from the village may
	# legitimately refer to an authored task, and an NPC move may target another AVG.
	var cloned: Resource = plan.duplicate(true)
	var key := Crypto.new().generate_random_bytes(8).hex_encode()
	var preview_task_id := "preview_task_" + key
	var completed_tasks := {}
	var completed_steps := {}
	var facts := {}
	var before_target := true
	for chapter: Dictionary in cloned.chapters:
		for task: Dictionary in chapter.get("steps", []):
			completed_tasks[str(task.id)] = true
			for action: Dictionary in task.get("actions", []):
				var command := Catalog.normalize(action)
				if str(command.get("kind", "")) != "start_avg":
					if before_target:
						_seed_fact_action(command, facts)
					continue
				var other_id := str(command.get("id", ""))
				if other_id == avg_id:
					before_target = false
				if before_target:
					for earlier: Dictionary in cloned.find_avg(other_id).get("steps", []):
						_seed_completed_step(earlier, completed_steps, facts)
	# An unbound AVG can be previewed even before the designer adds a task.
	if before_target:
		completed_steps.clear()
		facts.clear()
	for i in selected:
		_seed_completed_step(steps[i], completed_steps, facts)
	var target: Dictionary = steps[selected]
	var npc: Dictionary = cloned.find_npc(str(target.get("npc_id", "")))
	var fact_id := str(npc.get("fact", ""))
	if str(npc.get("availability", "")) == "later" and not fact_id.is_empty() and not Plan.avg_sets_fact(target, fact_id):
		var visit := str(npc.get("visit_fact", ""))
		var preview_fact := visit if str(target.get("entry", "reuse")) == "spawn" and not visit.is_empty() else fact_id
		facts[preview_fact] = true
	# Authored chapters remain first for ordering/visibility validation. The
	# isolated profile marks those tasks done, so only this extra task is live.
	cloned.chapters.append({"id":"preview_chapter_" + key,"title":"隔离试玩","steps":[{"id":preview_task_id,"title":"预览：" + str(avg.get("title", avg_id)),"description":"前往选中的村内交互点","target_id":str(steps[selected].get("npc_id", "")),"when":{"kind":"immediate","id":""},"actions":[{"uid":"preview_avg","kind":"start_avg","id":avg_id}]}]})
	var snapshot_issues: PackedStringArray = cloned.validate()
	if not snapshot_issues.is_empty():
		return _failure(snapshot_issues[0])
	var base := "%s/%s_%d" % [DIR, key, Time.get_ticks_usec()]
	var config := ConfigFile.new()
	config.set_value("preview", "step", step_id)
	config.set_value(Quest.SAVE_SECTION, Quest.STATE_KEY, {
		"version": Quest.SAVE_VERSION,
		"opening_completed": true,
		"facts": facts,
		"completed_task_ids": completed_tasks,
		"completed_avg_step_ids": completed_steps,
	})
	var profile := STORE.new()
	profile.setup(config, base + "/progress.cfg")
	var progress := Quest.new()
	progress.setup(cloned, config, {"grant_materials":ProfileActions.grant_materials, "unlock_recipe":ProfileActions.unlock_recipe},
		{"profile_store":profile, "recipe_source_label":"隔离预览"})
	progress.refresh()
	if progress.has_failed_action():
		return _failure(str(progress.last_action_result.get("message", "所选步骤的开聊前动作失败。")))
	if progress.active_avg_step_id() != step_id:
		return _failure("未能进入所选 AVG 步骤：" + step_id)
	# Nothing is created on disk until validation and dry initialization pass.
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base)) != OK:
		return _failure("无法创建隔离预览目录。")
	if ResourceSaver.save(cloned, base + "/plan.tres") != OK or not profile.save_profile():
		_cleanup(base)
		return _failure("无法保存隔离预览，请检查存储空间。")
	return {"path":base, "error":""}

static func _failure(message: String) -> Dictionary:
	return {"path":"", "error":message}

static func _cleanup(base: String) -> void:
	var dir := DirAccess.open(base)
	if dir == null:
		return
	for name: String in ["plan.tres", "progress.cfg", "progress.cfg.tmp", "progress.cfg.bak"]:
		if dir.file_exists(name):
			dir.remove(name)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(base))

static func _seed_completed_step(step: Dictionary, completed: Dictionary, facts: Dictionary) -> void:
	var id := str(step.get("id", ""))
	if not id.is_empty():
		completed[id] = true
	for phase: String in ["before", "after"]:
		for action: Variant in Plan.avg_actions(step, phase):
			if action is Dictionary and str(action.get("on", "always")) != "skip":
				_seed_fact_action(Catalog.normalize(action), facts)

static func _seed_fact_action(action: Dictionary, facts: Dictionary) -> void:
	if str(action.get("kind", "")) != "set_fact":
		return
	var id := str(action.get("id", ""))
	if not id.is_empty():
		if bool(action.get("value", true)):
			facts[id] = true
		else:
			facts.erase(id)

static func launch(plan: Resource, avg_id: String, step_id: String) -> bool:
	return bool(launch_result(plan, avg_id, step_id).get("started", false))

static func launch_result(plan: Resource, avg_id: String, step_id: String) -> Dictionary:
	var report := prepare_result(plan, avg_id, step_id)
	var base := str(report.get("path", ""))
	if base.is_empty():
		return {"started":false, "error":str(report.get("error", ""))}
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", RUNNER, "--", base])
	if OS.create_process(OS.get_executable_path(), args) <= 0:
		_cleanup(base)
		return {"started":false, "error":"Godot 未能启动预览进程。"}
	return {"started":true, "error":""}
