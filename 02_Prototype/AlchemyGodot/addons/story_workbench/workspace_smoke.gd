extends SceneTree

const WORKSPACE := preload("res://addons/story_workbench/workspace.tscn")
const ACTION_CATALOG := preload("res://scripts/story_workbench/action_catalog.gd")
const MAP := preload("res://addons/story_workbench/village_map.gd")
var _qa_path := "user://story_workbench_ui_fixture_%s.tres" % OS.get_process_id()

var _checks := 0
var _failures := 0
var _workbench: Control

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1440, 900)
	_workbench = WORKSPACE.instantiate()
	root.add_child(_workbench)
	await process_frame
	_check(_workbench.plan != null, "正式剧情计划载入")
	var plan: Resource = _workbench.plan
	if plan == null:
		quit(1)
		return
	_check(plan.validate().is_empty(), "正式计划校验")
	_check(_workbench._tabs.tab_count == 5, "正式工作台包含五个页签")
	_check(_workbench._level_options("departure").has("greyford_01") and not _workbench._level_options("departure").has("greyford_01_boss"), "出战条件仅列玩家可选择的普通关卡")
	_check(_workbench._level_options("level_clear").has("greyford_01_boss") and not _workbench._level_options("level_clear").has("greyford_01"), "胜利条件仅列真正上报胜利的 Boss 关")
	_check(_workbench._level_options("return").has("greyford_01") and _workbench._level_options("return").has("greyford_01_boss"), "回村能引用普通场及 Boss 场")

	var chapter: Dictionary = plan.chapters[0]
	var first_task: Dictionary = chapter.steps[0]
	var original_count: int = first_task.actions.size()
	var add_action := _button(_workbench, "＋ 添加剧情操作")
	_check(add_action != null, "任务步骤有剧情操作入口")
	if add_action != null:
		add_action.pressed.emit()
	_check(first_task.actions.size() == original_count + 1, "剧情操作可插入")
	if first_task.actions.size() > original_count:
		var action: Dictionary = first_task.actions.back()
		_check(not String(action.get("uid", "")).is_empty(), "新操作持有稳定 ID")
		_check(action.kind == "enqueue_book" and action.has("boundary"), "任务新增操作使用共享动作协议")
		_check(_option(_workbench._form, "grant_materials") != null and _option(_workbench._form, "start_avg") != null, "任务动作下拉从动作目录读取")
		_test_invalid_draft(first_task, String(chapter.id))
		_workbench._move(first_task.actions, first_task.actions.size() - 1, -1)
		_check(first_task.actions[original_count - 1] == action, "调整顺序不改变操作 ID")
		first_task.actions.erase(action)
	_workbench._render_detail()

	var old_step_count: int = chapter.steps.size()
	var insert_button := _button(_workbench, "＋")
	if insert_button != null:
		insert_button.pressed.emit()
	_check(chapter.steps.size() == old_step_count + 1, "任务节点可在当前节点后插入")
	var delete_button := _button(_workbench._form, "删除…")
	if delete_button != null:
		delete_button.pressed.emit()
	_check(chapter.steps.size() == old_step_count + 1, "删除须等待二次确认")
	if _workbench._confirmation.visible:
		_workbench._confirmation.confirmed.emit()
		_workbench._confirmation.hide()
	_check(chapter.steps.size() == old_step_count, "确认后才删除任务节点")

	_workbench._select(1, "avg_v02")
	await process_frame
	var preview_payload: Array = []
	_workbench.preview_avg_requested.connect(func(draft: Resource, avg_id: String, step_id: String):
		preview_payload.assign([draft, avg_id, step_id]))
	var preview := _button(_workbench, "从这一步预览")
	if preview != null:
		preview.pressed.emit()
	_check(preview_payload == [plan, "avg_v02", "V02"], "AVG 预览准确传递草稿、串 ID 和步骤 ID")
	var map_heading := _label(_workbench._form, "站位预览")
	_check(map_heading != null and map_heading.autowrap_mode == TextServer.AUTOWRAP_OFF, "狭窄分栏的地图标题禁止逐字换行")
	var legacy_appearance := _button(_workbench._form, "仅替换此步形象…")
	var advanced := _check_button(_workbench._form, "高级设置")
	_check(legacy_appearance != null and not legacy_appearance.is_visible_in_tree(), "AVG 默认隐藏少用的形象覆盖")
	if advanced != null:
		advanced.button_pressed = true
	_check(legacy_appearance != null and legacy_appearance.is_visible_in_tree(), "AVG 可展开高级配置")
	var player_name_label := _label(_workbench._form, "此步用不同的显示名（留空沿用 NPC 名称）")
	_check(player_name_label != null and _label(_workbench._form, "交互显示名（可空）") == null, "同一显示名只保留一个入口")
	var avg: Dictionary = plan.find_avg("avg_v02")
	var step: Dictionary = avg.steps[0]
	var map := _map(_workbench)
	_check(map != null, "AVG 含可视布局画布")
	if map != null:
		var world := Vector2(643,384)
		var view: Vector2 = map._project(world)
		_check(map._allowed(world), "画布坐标对应村庄可走区域")
		_check(not map._allowed(map._bounds.position - Vector2.ONE) and not map._allowed(Vector2(327, 210)), "不可将室外任务放进不可通行区域")
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = view
		click.ctrl_pressed = true
		map._gui_input(click)
		click.pressed = false
		map._gui_input(click)
		_check(step.position == world, "贴近 NPC 时 Ctrl 点击也可准确设置站位")
		click.ctrl_pressed = false
		var move_count := [0]
		map.point_changed.connect(func(_value: Vector2): move_count[0] += 1)
		click.pressed = true
		click.position = map._project(world) + Vector2(7, -4)
		map._gui_input(click)
		click.pressed = false
		map._gui_input(click)
		_check(step.position == world and move_count[0] == 0, "点 NPC 图标或金点不应移动或污染草稿")
		step["exit"] = "fade"
		map.show_arrow = true
		map.exit_direction = Vector2.RIGHT
		click.pressed = true
		var dir_count := [0]
		map.direction_changed.connect(func(_value: Vector2): dir_count[0] += 1)
		click.position = map._tip() + Vector2(0, 7)
		map._gui_input(click)
		click.pressed = false
		map._gui_input(click)
		_check(dir_count[0] == 0, "点箭头边缘不应旋转离场方向")
		click.pressed = true
		click.position = map._tip()
		map._gui_input(click)
		var drag := InputEventMouseMotion.new()
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		drag.position = view + Vector2(0, 30)
		map._gui_input(drag)
		click.pressed = false
		map._gui_input(click)
		_check(Vector2(step.direction).dot(Vector2.DOWN) > 0.97, "拖动箭头调整离场方向不改变站位")
		_check(step.position == world, "拖箭头不移动 NPC")
	var lines_count := PackedStringArray(step.lines).size()
	var add_line := _button(_workbench, "＋ 添加一行台词")
	if add_line != null:
		add_line.pressed.emit()
	_check(step.lines.size() == lines_count + 1 and step.speakers.size() == step.lines.size(), "台词按说话人／内容配对新增")
	_workbench._swap_dialogue(step, lines_count, -1)
	_check(step.lines[lines_count - 1] == "", "台词与说话人一起调整顺序")
	_workbench._swap_dialogue(step, lines_count - 1, 1)
	var pair: Array = _workbench._dialogue_pair(step)
	pair[0].pop_back()
	pair[1].pop_back()
	_workbench._store_dialogue(step, pair)
	await _test_avg_actions(step)
	_test_avg_delete_and_reorder(plan, step)

	_workbench._select(3, "npc_guard_stay")
	await process_frame
	_check(_map(_workbench) != null, "NPC 共享库含默认站位画布")
	_check(plan.npcs.size() == 4, "复用 NPC 不复制定义")
	_check(_label(_workbench._form, "能力 ID（逗号分隔）") == null and _label(_workbench._form, "日常对话（可空）") == null and _label(_workbench._form, "商店 ID（可空）") == null, "NPC 不重复配置具体按钮功能")
	await _test_registry(plan)
	_workbench.show_books("res://picture_books/prologue/prologue.tres")
	var opened := [""]
	_workbench.open_picture_book.connect(func(path: String): opened[0] = path)
	var open_book := _button(_workbench, "在本页编辑绘本")
	if open_book != null:
		open_book.pressed.emit()
	_check(opened[0] == "res://picture_books/prologue/prologue.tres", "绘本入口发出正确资源路径")
	_workbench.accept_picture_book(opened[0])
	_check(plan.books.size() == 1, "已引用绘本不会重复注册")
	_check(_workbench.has_unsaved_changes(), "策划改动标记待保存")
	var reload_plan := _button(_workbench, "重新载入")
	if reload_plan != null:
		reload_plan.pressed.emit()
	_check(_workbench._confirmation.visible, "重载前要求确认未保存的修改")
	_workbench._confirmation.canceled.emit()
	_workbench._confirmation.hide()
	_check(_workbench.has_unsaved_changes() and _workbench.plan == plan, "取消重载保留同一份草稿")
	_check(_workbench.save_plan(_qa_path), "正式格式保存到隔离 QA 路径")
	_check(not _workbench.has_unsaved_changes() and _workbench.load_plan(_qa_path), "保存后重载")
	_check(_workbench.plan.find_avg_step("V02").position == Vector2(643,384), "拖放站位序列化")
	_check(_workbench.plan.find_avg_step("V02").exit == "fade", "离场模式序列化")
	_check(_workbench.plan.find_npc("npc_guard_stay").interaction_button_ids.has("qa_registry_button"), "NPC 按钮引用被序列化")
	var saved_button: Dictionary = _workbench.plan.find_interaction_button("qa_registry_button")
	_check(saved_button.action.kind == "submit_task" and saved_button.action.id == "qa_workbench_task" and not saved_button.has("target_id"), "按钮以共用动作结构保存")
	_check(_workbench.plan.find_avg_step("V02").after_actions.back().on == "skip", "AVG 完成动作时机被序列化")
	_check(_workbench.plan.find_interaction_button("qa_registry_button").icon == "res://art/village_hd/npcs/npc_guard_stay.png", "按钮图标资源随引用序列化")
	_test_disk_conflict()
	DirAccess.remove_absolute(_qa_path)
	print("story_workbench_ui: %d/%d checks passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)

func _test_invalid_draft(step: Dictionary, chapter_id: String) -> void:
	# The first row may be valid; the newest incomplete row must give feedback.
	_check(_contains_visible_issue(_workbench._form), "缺字段的动作在卡片内给出提示")
	_check(not _workbench._report_validation(false) and _workbench._validation.visible, "不完整动作在有边界的诊断列表中阻止正式保存")
	if _workbench._issue_list.item_count > 0:
		var route: Dictionary = _workbench._issue_list.get_item_metadata(0)
		_check(route.get("tab", -1) == 0 and route.get("id", "") == chapter_id and route.get("step", "") == step.id, "校验能定位具体任务步骤")
		_workbench._issue_go.pressed.emit()
		_check(_workbench.current_story_tab() == 0 and not _workbench._validation.visible, "点击定位返回任务并关闭诊断")
	var draft_path := _qa_path.replace(".tres", "_incomplete.tres")
	_check(_workbench.export_draft(draft_path) and _workbench.has_unsaved_changes(), "不完整草稿可单独恢复但不算已保存")
	var draft := ResourceLoader.load(draft_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(draft != null and not PackedStringArray(draft.call("validate")).is_empty(), "导出保留未填完整的动作")
	DirAccess.remove_absolute(draft_path)

func _contains_visible_issue(node: Node) -> bool:
	if node.name == "ActionIssue" and node is Label and node.is_visible_in_tree() and not node.text.is_empty():
		return true
	for child in node.get_children():
		if _contains_visible_issue(child):
			return true
	return false

func _test_avg_delete_and_reorder(plan: Resource, step: Dictionary) -> void:
	_workbench._select(1, "avg_v03")
	_workbench._delete_top()
	_check(_workbench._modal.title == "资源仍被引用" and "移动到此步" in _workbench._modal.dialog_text, "整串删除识别其他串的移动目的地")
	_workbench._modal.hide()
	var delete_step := _button(_workbench._form, "删除…")
	if delete_step != null:
		delete_step.pressed.emit()
	_check(_workbench._modal.title == "步骤仍被引用" and not _workbench._confirmation.visible, "直接删除 AVG 目的地受到相同保护")
	_workbench._modal.hide()
	var origin := step.duplicate(true)
	var destination := step.duplicate(true)
	origin.id = "qa_origin"
	origin.exit = "move"
	origin.move_target_step_id = "qa_destination"
	destination.id = "qa_destination"
	destination.exit = "stay"
	var route := {"id":"qa_reorder_avg", "title":"验证移动", "steps":[origin, destination]}
	plan.avgs.append(route)
	_check(not _workbench._move_workflow_step(route.steps, 1, -1, true) and route.steps[0].id == "qa_origin", "不能通过重排使既有移动目标跑到源步骤之前")
	_workbench._modal.hide()
	plan.avgs.erase(route)

func _test_disk_conflict() -> void:
	var changed: Dictionary = _workbench.plan.find_avg_step("V02")
	changed["target"] = "待恢复的一行草稿"
	_workbench._touch()
	var export_path := _qa_path.replace(".tres", "_recover.tres")
	_check(_workbench.export_draft(export_path), "当前修改可导出本机草稿")
	changed["target"] = "尚未同意放弃的草稿"
	_workbench._draft_file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_workbench._draft_file.file_selected.emit(export_path)
	_check(_workbench._confirmation.visible and changed.target == "尚未同意放弃的草稿", "打开草稿前须确认替换现有修改")
	_workbench._confirmation.canceled.emit()
	_workbench._confirmation.hide()
	_check(_workbench.plan.find_avg_step("V02").target == "尚未同意放弃的草稿", "取消打开草稿不替换当前记录")
	_check(_workbench.restore_draft(export_path) and not _workbench._draft_conflicted, "同一正式基线可恢复原草稿")
	_check(_workbench.has_unsaved_changes() and _workbench.plan.find_avg_step("V02").target == "待恢复的一行草稿", "恢复草稿不切换当前文件也不丢修改")
	var disk := FileAccess.open(_qa_path, FileAccess.READ_WRITE)
	if disk != null:
		disk.seek_end()
		disk.store_string("\n; second editor simulation\n")
		disk.close()
	var before := FileAccess.get_sha256(_qa_path)
	_check(not _workbench.save_current_plan() and FileAccess.get_sha256(_qa_path) == before, "正式保存遇到外部更新拒绝覆盖")
	_workbench._modal.hide()
	_check(_workbench.export_draft(export_path), "外部更新后仍可导出本机草稿")
	_check(_workbench.restore_draft(export_path) and _workbench._draft_conflicted, "旧基线草稿可打开作为参考但标记冲突")
	_check(not _workbench.save_current_plan() and FileAccess.get_sha256(_qa_path) == before and _workbench.has_unsaved_changes(), "冲突草稿无法覆盖较新的正式文件")
	_workbench._modal.hide()
	DirAccess.remove_absolute(export_path)

func _test_avg_actions(step: Dictionary) -> void:
	var button := _button(_workbench._form, "＋ 添加对话后动作")
	var before_count: int = step.get("after_actions", []).size()
	if button != null:
		button.pressed.emit()
	var actions: Array = step.get("after_actions", [])
	_check(actions.size() == before_count + 1, "AVG 新增共用动作")
	if actions.size() <= before_count:
		return
	_check(_option(_workbench._form, "enqueue_book") != null and _option(_workbench._form, "start_avg") == null, "AVG 动作下拉同目录，禁止嵌套串")
	var pick := _option(_workbench._form, "set_fact")
	if pick != null:
		_choose_metadata(pick, "set_fact")
	await process_frame
	var scope := _option(_workbench._form, "skip")
	if scope != null:
		_choose_metadata(scope, "skip")
	var fact := _label(_workbench._form, "剧情事实 ID")
	if fact != null and fact.get_parent() is VBoxContainer:
		var field := fact.get_parent().get_child(fact.get_index() + 1) as LineEdit
		if field != null:
			field.text = "qa_avg_action"
			field.text_changed.emit(field.text)
	_check(actions.back().kind == "set_fact" and actions.back().get("id", "") == "qa_avg_action", "AVG 使用统一动作字段 ID")
	_check(actions.back().get("on", "") == "skip", "只有跳过对话才执行的动作可配置")
	var before := _check_button(_workbench._form, "设置开聊前动作")
	if before != null:
		before.button_pressed = true
	var new_before := _button(_workbench._form, "＋ 添加开聊前动作")
	if new_before != null:
		new_before.pressed.emit()
	await process_frame
	var before_actions: Array = step.get("before_actions", [])
	_check(before_actions.size() == 1 and before_actions[0].kind == "set_fact" and not before_actions[0].has("on"), "开聊前动作不提供看完/跳过选择")
	# The verification draft intentionally retains the valid after action so the
	# persistence check covers it. Remove the incomplete before-action test row.
	before_actions.clear()


func _test_registry(plan: Resource) -> void:
	_workbench._select(4, "greyford_guard_status")
	await process_frame
	var guard_button: Dictionary = plan.find_interaction_button("greyford_guard_status")
	_check(not guard_button.is_empty(), "正式守卫提示进入共享按钮库")
	var advanced := _check_button(_workbench._form, "高级设置")
	if advanced != null:
		advanced.button_pressed = true
	_check(_button(_workbench._form, "＋ 增加阶段提示") != null and not ACTION_CATALOG.button_action(guard_button).get("hints", []).is_empty(), "守卫按事实变化的对话可配置")
	var add := _button(_workbench, "＋ 新建")
	if add != null:
		add.pressed.emit()
	_workbench._id_input.text = "bad id"
	_workbench._id_input.text_changed.emit("bad id")
	_check(_workbench._id_dialog.visible and _workbench._id_dialog.get_ok_button().disabled, "新按钮要求有意填写稳定 ID")
	_workbench._id_input.text = "qa_registry_button"
	_workbench._id_input.text_changed.emit("qa_registry_button")
	_check(not _workbench._id_dialog.get_ok_button().disabled, "符合规则的唯一 ID 可以创建")
	_workbench._id_dialog.confirmed.emit()
	_workbench._id_dialog.hide()
	var entry: Dictionary = plan.find_interaction_button("qa_registry_button")
	_check(not entry.is_empty(), "新按钮进入同一个工作台的注册表")
	if entry.is_empty():
		return
	var icon_button := _button(_workbench._form, "选择图标…")
	if icon_button != null:
		icon_button.pressed.emit()
		_workbench._file.file_selected.emit("res://art/village_hd/npcs/npc_guard_stay.png")
		_workbench._file.hide()
	var live := _workbench._form.find_child("InteractionButtonPreview", true, false) as Button
	var thumb := _workbench._form.find_child("SelectedInteractionIcon", true, false) as TextureRect
	var selected: int = _workbench._list.get_selected_items()[0]
	_check(live != null and live.get_parent().get_parent().get_index() < _workbench._form.find_child("DetailsScroll", true, false).get_index(), "实机预览固定在配置滚动区上方")
	_check(live != null and live.key_view.text == "F" and live.icon_view.visible and live.icon_view.texture.resource_path == entry.icon and live.mouse_filter == Control.MOUSE_FILTER_IGNORE, "选图后使用真实 F 互动组件和精确资源，不执行按钮")
	_check(thumb != null and thumb.visible and thumb.texture == live.icon_view.texture and _workbench._list.get_item_icon(selected) == thumb.texture, "图标同步到选择区和左侧列表")
	var label_input: LineEdit
	for field in _workbench._form.find_children("*", "LineEdit", true, false):
		if field.text == entry.label:
			label_input = field
			break
	_check(label_input != null, "互动文案可编辑")
	if label_input != null:
		label_input.text = "测试登记"
		label_input.text_changed.emit(label_input.text)
		_check(live.action_view.text == "测试登记" and entry.label == label_input.text, "文字实时更新同一预览节点")
	var clear := _button(_workbench._form, "移除图标")
	if clear != null:
		clear.pressed.emit()
	_check(not live.icon_view.visible and not thumb.visible and _workbench._list.get_item_icon(selected) == null, "移除图标即同步清除，不留旧图")
	if icon_button != null:
		icon_button.pressed.emit()
		_workbench._file.file_selected.emit("res://art/village_hd/npcs/npc_guard_stay.png")
		_workbench._file.hide()
	var task := {"id":"qa_workbench_task","title":"交互验证","description":"","target_id":"npc_guard_stay","when":{"kind":"immediate","id":""},"actions":[]}
	plan.chapters.append({"id":"qa_workbench_chapter","title":"验收","steps":[task]})
	var choose_kind := _option(_workbench._form, "submit_task")
	_check(choose_kind != null and _option(_workbench._form, "start_avg") == null, "交互按钮复用动作表单，只显示按钮可用类型")
	if choose_kind != null:
		_choose_metadata(choose_kind, "submit_task")
	await process_frame
	_check(_label(_workbench._form, "显示内容") == null, "任务按钮不显示提示文案等无关参数")
	var select_task := _option(_workbench._form, "qa_workbench_task")
	if select_task != null:
		_choose_metadata(select_task, "qa_workbench_task")
	await process_frame
	var bind_task := _button(_workbench._form, "将此按钮设为任务完成条件")
	if bind_task != null:
		bind_task.pressed.emit()
	_check(_workbench._confirmation.visible and task.when.kind == "immediate", "快捷绑定不会默默替换任务条件")
	if _workbench._confirmation.visible:
		_workbench._confirmation.confirmed.emit()
		_workbench._confirmation.hide()
	_check(task.when == {"kind":"interaction", "id":"qa_registry_button"}, "确认后在任务使用同一个交互按钮 ID")
	_workbench._select(0, "qa_workbench_chapter")
	var task_delete := _button(_workbench._form, "删除…")
	if task_delete != null:
		task_delete.pressed.emit()
	_check(_workbench._modal.title == "步骤仍被引用" and not _workbench._confirmation.visible, "任务步骤被交互按钮提交时不可删除")
	_workbench._modal.hide()
	_workbench._delete_top()
	_check(_workbench._modal.title == "资源仍被引用", "整条任务串也不能绕开交互按钮引用保护")
	_workbench._modal.hide()
	_workbench._select(3, "npc_guard_stay")
	var attach := _option(_workbench._form, "qa_registry_button")
	if attach != null:
		_choose_metadata(attach, "qa_registry_button")
	await process_frame
	var npc: Dictionary = plan.find_npc("npc_guard_stay")
	_check(String(npc.interaction_button_ids.back()) == "qa_registry_button", "NPC 追加按钮引用，不复制按钮")
	var open := _button(_workbench._form, "打开此按钮配置")
	if open != null:
		open.pressed.emit()
	_check(_workbench._tab == 4, "从 NPC 直接打开对应按钮配置")
	_check(not _workbench._references(4, "qa_registry_button").is_empty(), "共享按钮保留 NPC 及任务引用保护")

func _label(node: Node, caption: String) -> Label:
	if node is Label and node.text == caption:
		return node
	for child in node.get_children():
		var found := _label(child, caption)
		if found != null:
			return found
	return null

func _check_button(node: Node, caption: String) -> CheckButton:
	if node is CheckButton and node.text == caption:
		return node
	for child in node.get_children():
		var found := _check_button(child, caption)
		if found != null:
			return found
	return null

func _option(node: Node, metadata: String) -> OptionButton:
	if node is OptionButton:
		for i in node.item_count:
			if str(node.get_item_metadata(i)) == metadata:
				return node
	for child in node.get_children():
		var found := _option(child, metadata)
		if found != null:
			return found
	return null

func _choose_metadata(field: OptionButton, metadata: String) -> void:
	for i in field.item_count:
		if str(field.get_item_metadata(i)) == metadata:
			field.select(i)
			field.item_selected.emit(i)
			return

func _button(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption:
		return node
	for child in node.get_children():
		var found := _button(child, caption)
		if found != null:
			return found
	return null

func _map(node: Node) -> Control:
	if node.get_script() == MAP:
		return node
	for child in node.get_children():
		var found := _map(child)
		if found != null:
			return found
	return null

func _check(value: bool, title: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(title)
