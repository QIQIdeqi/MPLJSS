extends RefCounted
## V0.3.2 a 试玩范围。雾门只展示两张地图；村庄和独立粮仓是流程场景。
## 无垠边野可遇到同型首领，但不写入战役的庄园主通关事实。

const END_TEXT := "试玩已结束，请期待正式版"
const MAPS := [&"greyford_01", &"greyford_wilds"]
const MANOR := &"greyford_01_boss"
const CLEAR_FACT := "c01_cleared"


static func allows_map(id: StringName) -> bool:
	return id in MAPS


static func allows_scene(id: StringName) -> bool:
	return allows_map(id) or id == MANOR or id == &"village_greyford"


static func allows_resume(checkpoint: Dictionary) -> bool:
	var entry := str(checkpoint.get("entry_level", ""))
	var scene := str(checkpoint.get("scene_level", ""))
	var state: Variant = checkpoint.get("state")
	var run_id: Variant = checkpoint.get("run_id")
	return allows_map(entry) and (scene == entry or (entry == "greyford_01" and scene == MANOR)) \
		and run_id is String and not run_id.is_empty() and state is Dictionary and state.get("run_id") == run_id


static func is_complete(save: ConfigFile) -> bool:
	if save == null:
		return false
	var progress: Variant = save.get_value("story_workbench", "progress", {})
	if not progress is Dictionary or progress.get("version") != 1:
		return false
	var facts: Variant = progress.get("facts")
	return facts is Dictionary and facts.get(CLEAR_FACT, false) == true
