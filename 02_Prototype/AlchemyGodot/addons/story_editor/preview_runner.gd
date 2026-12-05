extends SceneTree
## Run an actual village scene with a snapshot from the editor, in its own process.
const VILLAGE_PATH := "res://scenes/levels/village_greyford.tscn"
const PREFIX := "user://story_workbench_previews/"

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	await process_frame # configured RunConfig autoload
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].begins_with(PREFIX):
		quit(2)
		return
	var base := args[0]
	var leaf := base.trim_prefix(PREFIX)
	if leaf.is_empty() or leaf.contains("/") or leaf.contains("\\") or leaf.contains(".."):
		quit(2)
		return
	var path := base + "/progress.cfg"
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		quit(2)
		return
	var plan: Resource = load(base + "/plan.tres")
	if plan == null or not plan.has_method("validate") or not plan.validate().is_empty():
		quit(2)
		return
	var packed := load(VILLAGE_PATH) as PackedScene
	if packed == null:
		quit(2)
		return
	var village = packed.instantiate()
	if not ("story_plan" in village):
		village.free()
		quit(2)
		return
	village.story_plan = plan
	village.save_path = path
	root.add_child(village)
	current_scene = village
	var step: Dictionary = village.story_quest.active_avg_step()
	if step.is_empty() or str(step.get("id", "")) != str(cfg.get_value("preview", "step", "")):
		push_error("AVG 预览未能进入指定步骤。")
		quit(2)
		return
	var location: Vector2 = step.get("position", village.player.position)
	if str(step.get("area", "")) == "interior":
		var door := Vector2(341, 230)
		village.player.position = door
		village.cottage.update(door, 0.3, village.town_night(), false)
		var near := location + Vector2(24 if location.x < 340 else -24, 16)
		if village.cottage.in_footprint(near):
			village.player.position = near
	else:
		village.player.position = location + Vector2(0, 25)
	village.update_town(0.15)
	var npc: Dictionary = village.story_npcs.rows.get(str(step.get("npc_id", "")), {})
	if not bool(npc.get("ready", false)):
		push_error("AVG 预览未能在指定位置安排可交互 NPC。")
		quit(2)
		return
	village.show_town_notice("剧情工作台隔离预览：关闭窗口退出，不影响正式存档。", 4.0)
	if "--check" in args:
		print("STORY_PREVIEW_RUNNER_PASS active=%s npc=%s isolated=%s" % [step.id, step.npc_id, village.save_path == path])
		quit()
