extends SceneTree

const Preview = preload("res://addons/story_editor/preview_launcher.gd")
const Quest = preload("res://scripts/story_workbench/quest_runtime.gd")
const PLAN_PATH := "res://stories/town_quest_plan.tres"
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)

func run() -> void:
	var plan: Resource = load(PLAN_PATH)
	var original := FileAccess.get_sha256(PLAN_PATH)
	var original_chapters: int = plan.chapters.size()
	var original_guard: Dictionary = plan.find_npc("npc_guard_stay").duplicate(true)
	var folders := preview_folders()
	var invalid: Resource = plan.duplicate(true)
	invalid.find_avg_step("V01")["after_actions"] = [{"kind":"enqueue_book","id":"qa_missing_book","boundary":"pre"}]
	var rejected := Preview.prepare_result(invalid, "avg_v01", "V01")
	expect(rejected.path.is_empty() and "V01" in rejected.error and "qa_missing_book" in rejected.error,
		"malformed draft identifies the exact failed step and reference before launching")
	expect(preview_folders() == folders, "invalid drafts create no partial preview directory")
	var missing := Preview.prepare_result(plan, "avg_v01", "qa_nonexistent_step")
	expect(missing.path.is_empty() and "qa_nonexistent_step" in missing.error,
		"an outdated selection is distinguished from invalid authoring")
	var fixture: Resource = plan.duplicate(true)
	fixture.chapters.append({"id":"preview_test_chapter", "steps":[{"id":"preview_test_task", "when":{"kind":"interaction","id":"preview_test_button"}, "actions":[]}]})
	fixture.interaction_buttons.append({"id":"preview_test_button", "label":"交付任务",
		"action":{"kind":"submit_task", "id":"preview_test_task"}})
	fixture.find_npc("npc_guard_stay")["interaction_button_ids"] = ["preview_test_button"]
	fixture.find_avg_step("V01")["after_actions"] = [
		{"kind":"set_fact", "id":"qa_preview_earlier_fact", "on":"natural"},
		{"kind":"set_fact", "id":"qa_preview_skip_fact", "on":"skip"},
	]
	expect(fixture.validate().is_empty(), "task-button reference fixture validates")
	for sample: Array in [["avg_v01", "V01"], ["avg_v03", "V03"], ["avg_v04", "V04"]]:
		var base := Preview.prepare(fixture if sample[1] == "V03" else plan, sample[0], sample[1])
		expect(base.begins_with(Preview.DIR + "/"), "preview uses isolated session dir")
		if base.is_empty():
			continue
		var saved := ConfigFile.new()
		var saved_plan: Resource = load(base + "/plan.tres")
		expect(saved.load(base + "/progress.cfg") == OK and not saved.has_section("town_story") and int(saved.get_value(Quest.SAVE_SECTION, Quest.STATE_KEY, {}).get("version", 0)) == Quest.SAVE_VERSION, "preview uses versioned progress only")
		if sample[1] == "V03":
			var button: Dictionary = saved_plan.find_interaction_button("preview_test_button")
			expect(not saved_plan.find_task("preview_test_task").is_empty() and button.get("action", {}).get("id") == "preview_test_task",
				"isolated preview retains canonical action nested under shared button")
			var progress := Quest.new()
			progress.setup(saved_plan, saved)
			expect(progress.fact("qa_preview_earlier_fact") and not progress.fact("qa_preview_skip_fact"),
				"preview seeds authored facts for normally finished earlier AVG without assuming skip-only effects")
		expect(saved.get_value("material_inventory", "dew", 0) == 0 and saved.get_value("material_inventory", "fire_powder", 0) == 0,
			"preview snapshot does not execute rewards from skipped earlier C01 steps")
		var before_profile := FileAccess.get_sha256(base + "/progress.cfg")
		var before_plan := FileAccess.get_sha256(base + "/plan.tres")
		var output := []
		var status := OS.execute(OS.get_executable_path(), PackedStringArray(["--headless","--path",ProjectSettings.globalize_path("res://"),"--script",Preview.RUNNER,"--",base,"--check"]), output, true)
		var transcript: String = "".join(output)
		expect(status == 0 and transcript.contains("STORY_PREVIEW_RUNNER_PASS active=" + sample[1]), "real village preview starts selected AVG: " + transcript)
		expect(FileAccess.get_sha256(base + "/progress.cfg") == before_profile and FileAccess.get_sha256(base + "/plan.tres") == before_plan,
			"opening preview's actual village does not apply actions to the preview snapshot before any player input")
		for file: String in DirAccess.get_files_at(base):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(base + "/" + file))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(base))
	expect(FileAccess.get_sha256(PLAN_PATH) == original and plan.chapters.size() == original_chapters
		and plan.chapters[0].id == "p01_greyford" and plan.find_npc("npc_guard_stay") == original_guard
		and plan.find_interaction_button("preview_test_button").is_empty()
		and not plan.find_avg_step("V01").has("after_actions"), "preview preserves production file, AVG, NPC and shared button graph")
	if errors == 0:
		print("STORY_WORKBENCH_PREVIEW_PASS V01 interior V03 exterior V04 isolated process, shared button references and versioned progress")
	quit(1 if errors else 0)


func preview_folders() -> PackedStringArray:
	return DirAccess.get_directories_at(Preview.DIR) if DirAccess.dir_exists_absolute(Preview.DIR) else PackedStringArray()
