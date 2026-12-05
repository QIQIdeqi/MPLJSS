@tool
extends VBoxContainer

signal open_picture_book(path: String)
signal resume_picture_book
signal preview_avg_requested(plan: Resource, avg_id: String, step_id: String)

const OFFICIAL_PLAN := "res://stories/town_quest_plan.tres"
const BOOK := preload("res://scripts/picture_book/book.gd")
const STORY_PLAN := preload("res://scripts/story_workbench/plan.gd")
const ACTION_CATALOG := preload("res://scripts/story_workbench/action_catalog.gd")
const WORKSHOP_CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const MATERIAL_CATALOG := preload("res://data/materials/material_data.gd")
const INTERACTION_PROMPT := preload("res://ui/story_ui/interaction_prompt.gd")
const MAP := preload("res://addons/story_workbench/village_map.gd")
const TAB_NAMES := ["剧情任务", "AVG 串", "绘本", "NPC 库", "交互按钮"]
const BUTTON_TAB := 4
const CATEGORIES := ["chapters", "avgs", "books", "npcs", "interaction_buttons"]
const AREAS := {"exterior":"村庄室外", "interior":"药屋室内"}
const COMPLETIONS := {"immediate":"到达即完成", "fact":"满足剧情事实", "level_clear":"指定关卡 Boss 胜利", "departure":"出战", "return":"战后回村", "interaction":"点击村内交互按钮"}
const ENTRIES := {"reuse":"NPC 已在场才可对话", "spawn":"轮到这一步时让 NPC 出场"}
const EXITS := {"stay":"留在当前位置", "fade":"行走并淡出（1 秒）", "move":"走到同 NPC 的下一步", "release":"恢复日常站位和功能"}
const AVAILABILITY := {"resident":"默认常驻", "later":"后期加入（条件）", "guest":"任务临时出现"}

const AVG_ACTION_TIMES := {"always":"无论看完还是跳过", "natural":"只在正常看完时", "skip":"只在跳过对话时"}

var plan: Resource
var _path := OFFICIAL_PLAN
var _dirty := false
var _disk_digest := ""
var _draft_origin_digest := ""
var _draft_origin_path := ""
var _draft_conflicted := false
var _tab := 0
var _selection := ["", "", "", "", ""]
var _advanced_open := {}
var _step_by_owner := {}
var _tabs: TabBar
var _body: HSplitContainer
var _picture_host: VBoxContainer
var _picture_editor: Control
var _picture_editor_open := false
var _picture_session := false
var _list: ItemList
var _form: VBoxContainer
var _status: Label
var _modal: AcceptDialog
var _validation: AcceptDialog
var _issue_list: ItemList
var _issue_detail: RichTextLabel
var _issue_go: Button
var _draft_file: FileDialog
var _confirmation: ConfirmationDialog
var _id_dialog: ConfirmationDialog
var _id_input: LineEdit
var _id_error: Label
var _confirmed_action: Callable
var _file: FileDialog
var _on_file: Callable

func _ready() -> void:
	if _tabs != null:
		return
	var heading := HBoxContainer.new()
	add_child(heading)
	var title := Label.new()
	title.text = "剧情工作台"
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_button(heading, "重新载入", func():
		if _dirty:
			_ask("放弃未保存的修改并重新载入？", func(): load_plan(_path))
		else:
			load_plan(_path))
	_button(heading, "检查计划", func(): _report_validation())
	var drafts := MenuButton.new()
	drafts.text = "本机草稿"
	drafts.tooltip_text = "保留或恢复未保存的修改，不直接替换正式计划"
	heading.add_child(drafts)
	drafts.get_popup().add_item("导出草稿…", 0)
	drafts.get_popup().add_item("打开草稿…", 1)
	drafts.get_popup().id_pressed.connect(func(id: int):
		if id == 0:
			_choose_draft_export()
		else:
			_choose_draft_open())
	_button(heading, "保存计划", func(): save_plan(_path))

	_tabs = TabBar.new()
	add_child(_tabs)
	for tab_title in TAB_NAMES:
		_tabs.add_tab(tab_title)
	_tabs.current_tab = _tab
	_tabs.tab_changed.connect(func(index: int): _tab = index; _render())
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_body = HSplitContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_body)
	_picture_host = VBoxContainer.new()
	_picture_host.name = "PictureEditorTabBody"
	_picture_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picture_host.hide()
	add_child(_picture_host)
	_modal = AcceptDialog.new()
	add_child(_modal)
	_build_validation_dialog()
	_draft_file = FileDialog.new()
	_draft_file.access = FileDialog.ACCESS_USERDATA
	_draft_file.filters = PackedStringArray(["*.tres ; 剧情计划草稿"])
	_draft_file.file_selected.connect(func(path: String):
		var safe_path := _draft_local_path(path)
		if _draft_file.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
			export_draft(safe_path)
		elif _dirty:
			_ask("打开草稿会替换当前未保存的修改。继续吗？", func(): restore_draft(safe_path))
		else:
			restore_draft(safe_path))
	add_child(_draft_file)
	_confirmation = ConfirmationDialog.new()
	_confirmation.confirmed.connect(func():
		var action := _confirmed_action
		_confirmed_action = Callable()
		if action.is_valid():
			action.call())
	_confirmation.canceled.connect(func(): _confirmed_action = Callable())
	add_child(_confirmation)
	_id_dialog = ConfirmationDialog.new()
	_id_dialog.title = "新建交互按钮"
	_id_dialog.ok_button_text = "创建"
	_id_dialog.get_ok_button().disabled = true
	var id_form := VBoxContainer.new()
	_id_dialog.add_child(id_form)
	_note(id_form, "为按钮设置一个长期使用的 ID，如 guard_hint。保存后可以改文字，不改 ID。")
	_id_input = LineEdit.new()
	_id_input.placeholder_text = "例如 guard_hint"
	_id_input.text_changed.connect(func(value: String): _update_new_button_id(value))
	id_form.add_child(_id_input)
	_id_error = _note(id_form, "")
	_id_dialog.confirmed.connect(func(): _add_registry_button(_id_input.text))
	add_child(_id_dialog)
	_file = FileDialog.new()
	_file.access = FileDialog.ACCESS_RESOURCES
	_file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file.file_selected.connect(func(path: String):
		var action := _on_file
		_on_file = Callable()
		if action.is_valid():
			action.call(path))
	_file.canceled.connect(func(): _on_file = Callable())
	add_child(_file)
	if plan != null:
		_update_status("已载入")
		_render()
	else:
		load_plan(_path)

func _status_text(message: String = "") -> String:
	var draft_marker := "  ·  旧版本草稿，不可覆盖正式计划" if _draft_conflicted else ""
	return "%s%s%s%s" % [_path, "  ·  有未保存修改" if _dirty else "", draft_marker, "  ·  " + message if not message.is_empty() else ""]

func _update_status(message: String = "") -> void:
	if _status != null:
		_status.text = _status_text(message)

func has_unsaved_changes() -> bool:
	return _dirty

func _touch() -> void:
	if not _dirty:
		_dirty = true
		_update_status()

func load_plan(path: String = OFFICIAL_PLAN) -> bool:
	var loaded: Resource
	if ResourceLoader.exists(path):
		loaded = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if loaded == null or not loaded.has_method("validate"):
		_update_status("无法载入正式剧情计划（未创建空白文件）")
		if _body != null:
			_render()
		return false
	plan = loaded
	_path = path
	_disk_digest = FileAccess.get_sha256(path)
	_draft_origin_digest = _disk_digest
	_draft_origin_path = path
	_draft_conflicted = false
	_dirty = false
	_update_status("已载入")
	_render()
	return true

func save_plan(path: String = OFFICIAL_PLAN) -> bool:
	if plan == null:
		return false
	if _draft_conflicted:
		_message("不能覆盖正式计划", "此草稿基于其他版本。请保留草稿作为参考，重新载入当前正式计划后手动合并需要的改动。")
		return false
	if path == _path and not _disk_digest.is_empty() and FileAccess.get_sha256(path) != _disk_digest:
		_message("保存冲突", "磁盘上的计划已经被其他编辑器修改。为避免覆盖，不能直接保存；请从「本机草稿」导出当前修改，再重新载入。")
		return false
	if not _report_validation(false):
		return false
	var error := ResourceSaver.save(plan, path)
	if error != OK:
		_message("保存失败", error_string(error))
		return false
	_path = path
	_disk_digest = FileAccess.get_sha256(path)
	_draft_origin_digest = _disk_digest
	_draft_origin_path = path
	_draft_conflicted = false
	_dirty = false
	_update_status("已保存")
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan.call_deferred()
	return true

func _choose_draft_export() -> void:
	if plan == null:
		_message("未载入计划", "没有可导出的草稿。")
		return
	_draft_file.title = "将未保存的修改导出到本机草稿"
	_draft_file.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_draft_file.current_dir = "user://"
	_draft_file.current_file = "剧情计划草稿_%d.tres" % int(Time.get_unix_time_from_system())
	_draft_file.popup_centered_ratio(0.58)

func _choose_draft_open() -> void:
	_draft_file.title = "打开本机剧情计划草稿"
	_draft_file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_draft_file.current_dir = "user://"
	_draft_file.current_file = ""
	_draft_file.popup_centered_ratio(0.58)

func _draft_local_path(path: String) -> String:
	var folder := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/") + "/"
	var full := ProjectSettings.globalize_path(path).simplify_path()
	if not full.begins_with(folder) or not full.ends_with(".tres"):
		return ""
	if full == ProjectSettings.globalize_path(_path).simplify_path():
		return ""
	return "user://" + full.trim_prefix(folder)

func export_draft(path: String) -> bool:
	var safe_path := _draft_local_path(path)
	if plan == null or safe_path.is_empty():
		_message("未导出", "草稿须为本机数据目录中与当前计划分开的 .tres 文件。")
		return false
	# Put origin metadata only on the copy, never on the live plan. A draft
	# recovered from an old base cannot gain overwrite access by re-exporting.
	var snapshot := plan.duplicate(true)
	snapshot.set_meta("story_workbench_origin", {"path":_draft_origin_path, "digest":_draft_origin_digest})
	var error := ResourceSaver.save(snapshot, safe_path)
	if error != OK:
		_message("导出失败", error_string(error))
		return false
	_update_status("已导出草稿：" + ProjectSettings.globalize_path(safe_path))
	return true

func restore_draft(path: String) -> bool:
	var safe_path := _draft_local_path(path)
	if safe_path.is_empty() or not ResourceLoader.exists(safe_path):
		_message("未打开草稿", "请选择本机草稿目录中的 .tres 文件。")
		return false
	var loaded := ResourceLoader.load(safe_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if loaded == null or not loaded.has_method("validate") or not loaded.has_meta("story_workbench_origin"):
		_message("未打开草稿", "此文件不是由剧情工作台导出的草稿。")
		return false
	var origin: Variant = loaded.get_meta("story_workbench_origin")
	if not origin is Dictionary:
		_message("未打开草稿", "草稿缺少来源信息。")
		return false
	plan = loaded
	plan.remove_meta("story_workbench_origin")
	_draft_origin_path = String(origin.get("path", ""))
	_draft_origin_digest = String(origin.get("digest", ""))
	_draft_conflicted = (_draft_origin_path != _path or _draft_origin_digest.is_empty()
		or _draft_origin_digest != _disk_digest or FileAccess.get_sha256(_path) != _disk_digest)
	_dirty = true
	_update_status("草稿已打开")
	_render()
	return true

func install_picture_editor(editor: Control, return_to_catalog: Button) -> void:
	_picture_editor = editor
	var actions := HBoxContainer.new()
	_picture_host.add_child(actions)
	actions.add_child(return_to_catalog)
	_picture_host.add_child(editor)
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL

func set_picture_editor_open(value: bool, has_session: bool) -> void:
	_picture_editor_open = value
	_picture_session = has_session
	_render()

func current_story_tab() -> int:
	return _tab

func show_story_tab(index: int) -> void:
	if index >= 0 and index < _selection.size():
		_select(index, String(_selection[index]))

func report_authoring_status(message: String) -> void:
	_update_status(message)

func save_current_plan() -> bool:
	return save_plan(_path)

func show_books(path: String = "") -> void:
	var selected: String = _selection[2]
	if not path.is_empty():
		for id in _books():
			if String(_books()[id]) == path:
				selected = String(id)
				break
	_select(2, selected)

func accept_picture_book(path: String) -> void:
	if plan == null or not _is_book(path):
		return
	for id in _books():
		if String(_books()[id]) == path:
			return
	var id := _new_id("book")
	_books()[id] = path
	_selection[2] = id
	_touch()
	if _tab == 2:
		_render()

func _is_book(path: String) -> bool:
	return path.begins_with("res://") and ResourceLoader.exists(path) and ResourceLoader.load(path) is BOOK

func _report_validation(positive: bool = true) -> bool:
	if plan == null:
		_message("未载入计划", "没有可检查的资源。")
		return false
	var errors: PackedStringArray = plan.call("validate")
	if not errors.is_empty():
		_show_validation_errors(errors)
		return false
	if positive:
		_message("计划检查通过", "剧情任务、AVG 串、绘本、NPC 和交互按钮均通过检查。")
	return true

func _build_validation_dialog() -> void:
	_validation = AcceptDialog.new()
	_validation.title = "修正问题后再保存"
	_validation.ok_button_text = "返回编辑"
	var contents := VBoxContainer.new()
	_validation.add_child(contents)
	_issue_list = ItemList.new()
	_issue_list.custom_minimum_size = Vector2(510, 218)
	_issue_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contents.add_child(_issue_list)
	_issue_detail = RichTextLabel.new()
	_issue_detail.custom_minimum_size.y = 82
	_issue_detail.selection_enabled = true
	contents.add_child(_issue_detail)
	_issue_go = _button(contents, "定位所选问题", func():
		var selected := _issue_list.get_selected_items()
		if selected.is_empty():
			return
		var route: Dictionary = _issue_list.get_item_metadata(selected[0])
		if route.is_empty():
			return
		if not String(route.get("step", "")).is_empty():
			_step_by_owner[_step_scope(String(route.id), int(route.tab) == 1)] = route.step
		_validation.hide()
		_select(int(route.tab), String(route.id)))
	_issue_list.item_selected.connect(_show_validation_issue)
	add_child(_validation)

func _show_validation_errors(errors: PackedStringArray) -> void:
	_validation.title = "计划有 %d 个问题，尚未保存" % errors.size()
	_issue_list.clear()
	for problem in errors:
		var index := _issue_list.add_item(problem)
		_issue_list.set_item_tooltip(index, problem)
		_issue_list.set_item_metadata(index, _validation_route(problem))
	if not errors.is_empty():
		_issue_list.select(0)
		_show_validation_issue(0)
	_validation.popup_centered(Vector2i(650, 415))

func _show_validation_issue(index: int) -> void:
	_issue_detail.text = _issue_list.get_item_tooltip(index)
	var route: Dictionary = _issue_list.get_item_metadata(index)
	_issue_go.disabled = route.is_empty()

func _validation_route(problem: String) -> Dictionary:
	var segments := problem.split("：", true, 1)[0].split(" / ")
	var parts := {"剧情节点 ":0, "AVG 串 ":1, "绘本 ":2, "NPC ":3, "交互按钮 ":4}
	for prefix: String in parts:
		if not segments[0].begins_with(prefix):
			continue
		var id := segments[0].trim_prefix(prefix)
		var tab := int(parts[prefix])
		if (tab == 2 and not _books().has(id)) or (tab != 2 and _find(_rows(CATEGORIES[tab]), id).is_empty()):
			return {}
		var route := {"tab":tab, "id":id}
		if segments.size() >= 2:
			route["step"] = segments[1].trim_prefix("任务节点 ").trim_prefix("对话步骤 ")
		return route
	return {}

func _message(title: String, message: String) -> void:
	if _modal == null:
		return
	_modal.title = title
	_modal.dialog_text = message
	_modal.popup_centered(Vector2i(580, 180))

func _ask(prompt: String, callback: Callable) -> void:
	_confirmed_action = callback
	_confirmation.title = "请确认"
	_confirmation.dialog_text = prompt
	_confirmation.popup_centered(Vector2i(480, 125))

func _browse(title: String, filters: PackedStringArray, callback: Callable) -> void:
	_on_file = callback
	_file.title = title
	_file.filters = filters
	_file.popup_centered_ratio(0.65)

func _books() -> Dictionary:
	return plan.get("books") if plan != null else {}

func _rows(key: String) -> Array:
	if plan == null:
		return []
	var rows: Variant = plan.get(key)
	return rows if rows is Array else []

func _find(rows: Array, id: String) -> Dictionary:
	for row: Dictionary in rows:
		if String(row.get("id", "")) == id:
			return row
	return {}

func _named_options(rows: Array, allow_empty := false) -> Dictionary:
	var options := {"":"不指定"} if allow_empty else {}
	for row: Dictionary in rows:
		var id := String(row.get("id", ""))
		options[id] = "%s  [%s]" % [row.get("title", row.get("name", row.get("label", id))), id]
	return options

func _book_options(allow_empty := false) -> Dictionary:
	var options := {"":"不指定"} if allow_empty else {}
	for id in _books():
		options[String(id)] = "%s  [%s]" % [String(_books()[id]).get_file().get_basename(), id]
	return options

func _new_id(prefix: String) -> String:
	return prefix + "_" + Crypto.new().generate_random_bytes(5).hex_encode()

func _dispose_children(root: Node) -> void:
	for child in root.get_children():
		root.remove_child(child)
		child.queue_free()

func _select(tab: int, id: String) -> void:
	_selection[tab] = id
	_tab = tab
	if _tabs == null:
		return
	if _tabs.current_tab == tab:
		_render()
	else:
		_tabs.current_tab = tab

func _render() -> void:
	if _body == null:
		return
	var show_picture := _tab == 2 and _picture_editor_open and is_instance_valid(_picture_editor)
	if _picture_host.visible and not show_picture:
		_picture_editor.finish_display()
	_picture_host.visible = show_picture
	_body.visible = not show_picture
	if show_picture:
		return
	_dispose_children(_body)
	if plan == null:
		_note(_body, "正式计划未载入。请确认资源后点击「重新载入」。")
		return
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x = 200
	_body.add_child(sidebar)
	_note(sidebar, ["任务串", "对话串", "绘本引用", "村庄 NPC", "可复用的玩家选项"][_tab])
	var list_actions := HBoxContainer.new()
	sidebar.add_child(list_actions)
	if _tab == 2:
		_button(list_actions, "＋ 引用", _add_top)
		_button(list_actions, "新绘本", func(): open_picture_book.emit(""))
		if _picture_session:
			_button(sidebar, "继续编辑当前绘本", func(): resume_picture_book.emit())
	else:
		_button(list_actions, "＋ 新建", _add_top)
	_button(list_actions, "删除…", _delete_top)
	if _tab == 0:
		_button(list_actions, "↑", func(): _move_top(-1))
		_button(list_actions, "↓", func(): _move_top(1))
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.allow_reselect = true
	if _tab == BUTTON_TAB:
		_list.fixed_icon_size = Vector2i(20, 20)
	sidebar.add_child(_list)
	var labels: Dictionary
	if _tab == 2:
		labels = _book_options()
	else:
		labels = _named_options(_rows(CATEGORIES[_tab]))
	var selected_id: String = _selection[_tab]
	for id in labels:
		var art: Texture2D
		if _tab == BUTTON_TAB:
			art = _button_icon(String(_find(_rows("interaction_buttons"), String(id)).get("icon", "")))
		var index := _list.add_item(labels[id], art)
		_list.set_item_metadata(index, id)
		if selected_id == id:
			_list.select(index)
	if not labels.has(selected_id):
		selected_id = String(labels.keys()[0]) if not labels.is_empty() else ""
		_selection[_tab] = selected_id
		if not selected_id.is_empty():
			_list.select(0)
	_list.item_selected.connect(func(index: int):
		_selection[_tab] = String(_list.get_item_metadata(index))
		_render_detail())
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(detail)
	_form = detail
	_render_detail()

func _add_top() -> void:
	if plan == null:
		return
	if _tab == 2:
		_browse("选择现有绘本资源", PackedStringArray(["*.tres,*.res ; 绘本资源"]), func(path: String):
			if not _is_book(path):
				_message("不能引用", "该资源不是绘本。请选择绘本编辑器保存的资源。")
				return
			var current: Dictionary = _books()
			for key in current:
				if String(current[key]) == path:
					_select(2, String(key))
					return
			accept_picture_book(path))
		return
	if _tab == BUTTON_TAB:
		_id_input.clear()
		_update_new_button_id("")
		_id_dialog.popup_centered(Vector2i(440, 152))
		_id_input.grab_focus()
		return
	var row := {}
	match _tab:
		0:
			row = {"id":_new_id("quest"), "title":"新剧情节点", "steps":[]}
		1:
			row = {"id":_new_id("avg"), "title":"新 AVG 串", "steps":[]}
		3:
			row = {"id":_new_id("npc"), "name":"新 NPC", "position":Vector2(650, 389), "area":"exterior", "appearance":"", "availability":"resident", "fact":"", "interaction_button_ids":[]}
	_rows(CATEGORIES[_tab]).append(row)
	_touch()
	_select(_tab, String(row.id))

func _references(category: int, id: String) -> PackedStringArray:
	var result := PackedStringArray()
	if category == 2 and id == STORY_PLAN.STARTUP_BOOK_ID:
		result.append("主菜单 → 新游戏 / 未完序章继续")
	for chapter: Dictionary in _rows("chapters"):
		for step: Dictionary in chapter.get("steps", []):
			if category == 3 and step.get("target_id", "") == id:
				result.append("%s → %s / 追踪目标" % [chapter.get("title", chapter.id), step.get("title", step.id)])
			for action: Dictionary in step.get("actions", []):
				if _action_references(action, category, id):
					result.append("%s → %s / 任务动作" % [chapter.get("title", chapter.id), step.get("title", step.id)])
	if category == 0:
		for step: Dictionary in _find(_rows("chapters"), id).get("steps", []):
			result.append_array(_task_step_references(String(step.id)))
	if category == 1:
		for step: Dictionary in _find(_rows("avgs"), id).get("steps", []):
			result.append_array(_avg_step_references(String(step.id), id))
	if category in [1, 2]:
		for avg: Dictionary in _rows("avgs"):
			for step: Dictionary in avg.get("steps", []):
				for key: String in ["before_actions", "after_actions"]:
					for action: Dictionary in step.get(key, []):
						if _action_references(action, category, id):
							result.append("%s → %s / 对话动作" % [avg.get("title", avg.id), step.id])
		for button: Dictionary in _rows("interaction_buttons"):
			if _action_references(ACTION_CATALOG.button_action(button), category, id):
				result.append("%s / 交互按钮动作" % button.get("label", button.id))
	if category == BUTTON_TAB:
		for npc: Dictionary in _rows("npcs"):
			if id in npc.get("interaction_button_ids", []):
				result.append("%s / 交互选项" % npc.get("name", npc.id))
		for chapter: Dictionary in _rows("chapters"):
			for step: Dictionary in chapter.get("steps", []):
				var condition: Dictionary = step.get("when", {})
				if condition.get("kind", "") == "interaction" and condition.get("id", "") == id:
					result.append("%s → %s / 完成条件" % [chapter.get("title", chapter.id), step.get("title", step.id)])
	if category == 3:
		for avg: Dictionary in _rows("avgs"):
			for step: Dictionary in avg.get("steps", []):
				if step.get("npc_id", "") == id:
					result.append("%s → %s / 交互对象" % [avg.get("title", avg.id), step.id])
	return result

func _task_step_references(id: String) -> PackedStringArray:
	var refs := PackedStringArray()
	for button: Dictionary in _rows("interaction_buttons"):
		var action := ACTION_CATALOG.button_action(button)
		if action.get("kind", "") == "submit_task" and action.get("id", "") == id:
			refs.append("%s [%s] / 交互按钮提交任务" % [button.get("label", button.id), button.id])
	return refs

func _avg_step_references(id: String, ignore_avg: String = "") -> PackedStringArray:
	var refs := PackedStringArray()
	for avg: Dictionary in _rows("avgs"):
		if String(avg.id) == ignore_avg:
			continue
		for step: Dictionary in avg.get("steps", []):
			if String(step.id) == id or step.get("exit", "") != "move":
				continue
			var explicit := String(step.get("move_target_step_id", ""))
			var destination: Dictionary = plan.call("resolve_move_target", String(step.id))
			if explicit == id or String(destination.get("id", "")) == id:
				refs.append("%s [%s] / 聊完后移动到此步" % [avg.get("title", avg.id), step.id])
	return refs

func _guard_step_delete(step: Dictionary, is_avg: bool, index: int, remove: Callable) -> void:
	var id := String(step.id)
	var refs := _avg_step_references(id) if is_avg else _task_step_references(id)
	if not refs.is_empty():
		_message("步骤仍被引用", "删除前请解除这些引用：\n%s" % "\n".join(refs))
		return
	_ask("删除第 %d 步及其内容？" % (index + 1), remove)

func _move_workflow_step(steps: Array, at: int, delta: int, is_avg: bool) -> bool:
	if at < 0 or at + delta < 0 or at + delta >= steps.size():
		return false
	var moves := {}
	if is_avg:
		for step: Dictionary in steps:
			if step.get("exit", "") == "move":
				var prior: Dictionary = plan.call("resolve_move_target", String(step.id))
				if not prior.is_empty():
					moves[String(step.id)] = String(prior.id)
	var item: Variant = steps[at]
	steps.remove_at(at)
	steps.insert(at + delta, item)
	for from in moves:
		var revised: Dictionary = plan.call("resolve_move_target", String(from))
		if revised.is_empty():
			steps.remove_at(at + delta)
			steps.insert(at, item)
			_message("不能调整此顺序", "步骤「%s」结束后需要让同一个 NPC 走到下一步「%s」。请先修改离场设置或移动目标。" % [from, moves[from]])
			return false
	_touch()
	return true

func _action_references(raw: Dictionary, tab: int, id: String) -> bool:
	var action := ACTION_CATALOG.normalize(raw)
	if String(action.get("id", "")) != id:
		return false
	var kind := String(action.get("kind", ""))
	return (tab == 1 and kind == "start_avg") or (tab == 2 and kind in ["enqueue_book", "play_book"])

func _delete_top() -> void:
	var id: String = _selection[_tab]
	if id.is_empty():
		return
	var tab := _tab
	var refs := _references(tab, id)
	if not refs.is_empty():
		_message("资源仍被引用", "请先解除下列引用，再删除「%s」：\n%s" % [id, "\n".join(refs)])
		return
	_ask("删除「%s」？%s" % [id, "\n只移除引用，不删除绘本原文件。" if tab == 2 else "\n该条目下的内容也会移除。"], func():
		if tab == 2:
			_books().erase(id)
		else:
			var rows := _rows(CATEGORIES[tab])
			rows.erase(_find(rows, id))
		_selection[tab] = ""
		_touch()
		_render())

func _move_top(delta: int) -> void:
	if _tab != 0:
		return
	var rows := _rows("chapters")
	var index := rows.find(_find(rows, _selection[0]))
	_move(rows, index, delta)
	_render()

func _move(rows: Array, at: int, delta: int) -> void:
	var into := at + delta
	if at < 0 or into < 0 or into >= rows.size():
		return
	var item: Variant = rows[at]
	rows.remove_at(at)
	rows.insert(into, item)
	_touch()

func _rerender_here(to_bottom: bool = false) -> void:
	if _form == null:
		return
	var old := _form.find_child("DetailsScroll", true, false) as ScrollContainer
	var scroll_from := old.scroll_vertical if old != null else 0
	_render_detail()
	var fresh := _form.find_child("DetailsScroll", true, false) as ScrollContainer
	if fresh != null:
		_restore_scroll.call_deferred(fresh, scroll_from, to_bottom)

func _restore_scroll(scroll: ScrollContainer, offset: int, to_bottom: bool) -> void:
	if not is_instance_valid(scroll) or not scroll.is_inside_tree():
		return
	await get_tree().process_frame
	if is_instance_valid(scroll) and scroll.is_inside_tree():
		scroll.scroll_vertical = roundi(scroll.get_v_scroll_bar().max_value) if to_bottom else offset

func _render_detail() -> void:
	if _form == null:
		return
	_dispose_children(_form)
	var id: String = _selection[_tab]
	if id.is_empty():
		_note(_form, "还没有条目。点击左侧「＋ 新建」开始配置。")
		return
	match _tab:
		0, 1:
			_workflow(_find(_rows(CATEGORIES[_tab]), id))
		2:
			_book_detail(id)
		3:
			_npc_detail(_find(_rows("npcs"), id))
		BUTTON_TAB:
			_registry_button_detail(_find(_rows("interaction_buttons"), id))

func _step_scope(owner_id: String, is_avg: bool) -> String:
	return ("avg:" if is_avg else "task:") + owner_id

func _workflow(owner: Dictionary) -> void:
	if owner.is_empty():
		return
	var is_avg := _tab == 1
	var owner_selection := _step_scope(String(owner.id), is_avg)
	_caption(_form, "AVG 串" if is_avg else "剧情任务串")
	_text(_form, "名称", String(owner.get("title", "")), func(value: String):
		owner["title"] = value
		_touch()
		_refresh_list_label(value, String(owner.id)))
	_note(_form, "ID：%s  |  %s" % [owner.id, "按步骤依次与 NPC 交互" if is_avg else "第 1 步即解锁条件；全部完成后承接下一任务串"])
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form.add_child(split)
	var steps_panel := VBoxContainer.new()
	steps_panel.custom_minimum_size.x = 155
	split.add_child(steps_panel)
	var buttons := HBoxContainer.new()
	steps_panel.add_child(buttons)
	var steps: Array = owner.get("steps", [])
	if not owner.has("steps"):
		owner["steps"] = steps
	var steps_widget := ItemList.new()
	var selected: Dictionary = _find(steps, String(_step_by_owner.get(owner_selection, "")))
	if selected.is_empty() and not steps.is_empty():
		selected = steps[0]
	if not selected.is_empty():
		_step_by_owner[owner_selection] = selected.id
	var at := steps.find(selected)
	_button(buttons, "＋", func():
		var id := _new_id("talk" if is_avg else "task")
		var row: Dictionary
		if is_avg:
			row = {"id":id, "npc_id":"", "position":Vector2(650,389), "area":"exterior", "entry":"reuse", "exit":"stay", "direction":Vector2.RIGHT, "speakers":PackedStringArray(), "lines":PackedStringArray(), "before_actions":[], "after_actions":[]}
		else:
			row = {"id":id, "title":"新任务", "description":"", "target_id":"", "when":{"kind":"immediate","id":""}, "actions":[]}
		steps.insert(at + 1, row)
		_step_by_owner[owner_selection] = id
		_touch()
		_render_detail(), "在当前步骤后插入")
	if at >= 0:
		_button(buttons, "删除…", func():
			_guard_step_delete(selected, is_avg, at, func():
				steps.erase(selected)
				var neighbor: Dictionary = steps[mini(at, steps.size() - 1)] if not steps.is_empty() else {}
				_step_by_owner[owner_selection] = String(neighbor.get("id", ""))
				_touch()
				_render_detail()))
		_button(buttons, "↑", func():
			if _move_workflow_step(steps, at, -1, is_avg):
				_render_detail()).disabled = at == 0
		_button(buttons, "↓", func():
			if _move_workflow_step(steps, at, 1, is_avg):
				_render_detail()).disabled = at == steps.size() - 1
	steps_widget.size_flags_vertical = Control.SIZE_EXPAND_FILL
	steps_panel.add_child(steps_widget)
	for i in steps.size():
		var item: Dictionary = steps[i]
		steps_widget.add_item(_step_label(item, i, is_avg))
		if i == at:
			steps_widget.select(i)
	steps_widget.item_selected.connect(func(index: int):
		_step_by_owner[owner_selection] = steps[index].id
		_render_detail.call_deferred())
	if selected.is_empty():
		_note(split, "点击 ＋ 添加第一个步骤。")
	elif is_avg:
		_avg_step(split, String(owner.id), selected, func():
			steps_widget.set_item_text(at, _step_label(selected, at, true)))
	else:
		_task_step(_scroll(split), selected, at == 0, func():
			steps_widget.set_item_text(at, _step_label(selected, at, false)))

func _refresh_list_label(label: String, id: String) -> void:
	if _list == null:
		return
	for at in _list.item_count:
		if String(_list.get_item_metadata(at)) == id:
			_list.set_item_text(at, "%s  [%s]" % [label, id])
			return

func _step_label(item: Dictionary, at: int, is_avg: bool) -> String:
	var label := String(item.get("title", ""))
	if is_avg:
		var id := String(item.get("npc_id", ""))
		label = String(_find(_rows("npcs"), id).get("name", "未指定 NPC"))
	return "%02d  %s" % [at + 1, label]

func _task_step(form: Control, step: Dictionary, first: bool, title_changed: Callable) -> void:
	_caption(form, "首步 · 任务串解锁条件" if first else "任务步骤")
	_note(form, "ID：%s" % step.id)
	_text(form, "任务大标题", String(step.get("title", "")), func(value: String):
		step["title"] = value
		_touch()
		title_changed.call())
	_long_text(form, "任务小标题／描述", String(step.get("description", "")), func(value: String): step["description"] = value; _touch())
	var tracking := _named_options(_rows("npcs"), true)
	tracking["gate"] = "雾门（村庄固定挂点）"
	_choice(form, "任务追踪挂点", tracking, String(step.get("target_id", "")), func(id: String): step["target_id"] = id; _touch())
	var condition: Dictionary = step.get("when", {"kind":"immediate", "id":""})
	var kind := String(condition.get("kind", "immediate"))
	_choice(form, "完成条件", COMPLETIONS, kind, func(value: String):
		step["when"] = {"kind":value, "id":""}
		_touch()
		_render_detail.call_deferred())
	match kind:
		"interaction":
			_choice(form, "玩家点击的按钮", _interaction_options(true, String(step.id)), String(condition.get("id", "")), func(value: String):
				condition["id"] = value
				step["when"] = condition
				_touch())
			var button_id := String(condition.get("id", ""))
			if not button_id.is_empty():
				_button(form, "查看此交互按钮", func(): _select(BUTTON_TAB, button_id))
		"fact":
			_text(form, "剧情事实 ID", String(condition.get("id", "")), func(value: String):
				condition["id"] = value.strip_edges()
				step["when"] = condition
				_touch())
		"level_clear", "departure", "return":
			_choice(form, "目标关卡", _level_options(kind), String(condition.get("id", "")), func(value: String):
				condition["id"] = value
				step["when"] = condition
				_touch())
	_caption(form, "任务完成后 · 按顺序执行")
	_action_list(form, step, "actions", "task", "＋ 添加剧情操作")

func _action_list(form: Control, owner: Dictionary, key: String, source: String, add_label: String, timing := false) -> void:
	var actions: Array = owner.get(key, [])
	if source in ["avg_before", "avg_after"]:
		actions = STORY_PLAN.avg_actions(owner, "before" if source == "avg_before" else "after")
	var options := ACTION_CATALOG.options(source)
	for i in actions.size():
		var current: Dictionary = actions[i]
		var action := ACTION_CATALOG.normalize(current)
		var card := _card(form)
		var row := HBoxContainer.new()
		card.add_child(row)
		_note(row, "动作 %02d" % (i + 1), true)
		_order_buttons(row, actions, i, "动作", func():
			owner[key] = actions
			_rerender_here())
		var scope := "%s:%s:%s" % [owner.id, key, action.get("uid", i)]
		_action_form(card, action, source, scope, func(changed: Dictionary):
			actions[i] = changed
			owner[key] = actions
			_touch(), timing)
	_button(form, add_label, func():
		if options.is_empty():
			return
		var kind := "enqueue_book" if source == "task" else "notice"
		if not options.has(kind):
			kind = String(options.keys()[0])
		actions.append(_new_action(kind, {}, timing))
		owner[key] = actions
		_touch()
		_rerender_here(true))

func _new_action(kind: String, previous: Dictionary = {}, timing := false) -> Dictionary:
	var uid := String(previous.get("uid", ""))
	var action := {"kind":kind, "uid":uid if not uid.is_empty() else _new_id("action")}
	if timing or previous.has("on"):
		action["on"] = String(previous.get("on", "always"))
	for spec: Dictionary in ACTION_CATALOG.fields(kind):
		var key := String(spec.get("key", ""))
		var type := String(spec.get("type", "text"))
		if type == "choice":
			var choices: Dictionary = spec.get("options", {})
			if not choices.is_empty():
				action[key] = spec.get("default", choices.keys()[0])
		elif type == "materials":
			action[key] = {}
		elif type == "notice_hints":
			action[key] = []
		else:
			action[key] = spec.get("default", "")
	return action

func _action_form(form: Control, action: Dictionary, source: String, scope: String, changed: Callable, timing := false, button_id := "") -> void:
	var kind := String(action.get("kind", ""))
	var options := ACTION_CATALOG.options(source)
	var issue := Label.new()
	issue.name = "ActionIssue"
	issue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	issue.add_theme_color_override("font_color", Color("#ffce89"))
	var commit := func(revised: Dictionary):
		changed.call(revised)
		_update_action_issue(issue, revised, source)
	_choice(form, "执行动作", options, kind, func(value: String):
		commit.call(_new_action(value, action, timing))
		_rerender_here.call_deferred())
	if timing:
		_choice(form, "何时执行", AVG_ACTION_TIMES, String(action.get("on", "always")), func(value: String):
			action["on"] = value
			commit.call(action))
	for field: Dictionary in ACTION_CATALOG.fields(kind):
		_action_field(form, field, action, scope, commit)
	match kind:
		"enqueue_book":
			_note(form, "入队的绘本按顺序播放：战前在出战前、战后在结束战斗回村前。")
		"workshop":
			_note(form, "打开炼金工房，仍遵守工房自己的解锁规则。")
		"submit_task":
			if not button_id.is_empty():
				_offer_task_binding(form, button_id, String(action.get("id", "")))
	form.add_child(issue)
	_update_action_issue(issue, action, source)

func _update_action_issue(label: Label, action: Dictionary, source: String) -> void:
	var problem := ACTION_CATALOG.validate_shape(action, source)
	label.text = "待配置：%s" % problem if not problem.is_empty() else ""
	label.visible = not label.text.is_empty()

func _action_field(form: Control, field: Dictionary, action: Dictionary, scope: String, changed: Callable) -> void:
	var key := String(field.get("key", ""))
	var title := String(field.get("label", key))
	var type := String(field.get("type", "text"))
	var value := String(action.get(key, field.get("default", ""))) if type not in ["materials", "notice_hints"] else ""
	var set_value := func(new_value: String):
		action[key] = new_value
		changed.call(action)
	match type:
		"book", "avg", "task", "recipe", "choice":
			var choices := _action_choices(type, field)
			_choice(form, title, choices, value, func(selected: String):
				set_value.call(selected)
				_rerender_here.call_deferred())
			if not value.is_empty() and choices.has(value):
				match type:
					"book":
						_button(form, "直接编辑绘本", func(): open_picture_book.emit(String(_books().get(value, ""))))
						_button(form, "查看绘本引用", func(): _select(2, value))
					"avg":
						_button(form, "查看该 AVG 串", func(): _select(1, value))
		"multiline":
			_long_text(form, title, value, set_value)
		"materials":
			_action_materials(form, title, key, action, changed)
		"notice_hints":
			_notice_variants(form, action, scope, changed)
		_:
			_text(form, title, value, func(text: String):
				set_value.call(text.strip_edges() if key == "id" else text))

func _action_choices(type: String, field: Dictionary) -> Dictionary:
	match type:
		"book":
			return _book_options()
		"avg":
			return _named_options(_rows("avgs"))
		"task":
			return _task_options()
		"recipe":
			var recipes := {}
			for item: Dictionary in WORKSHOP_CATALOG.RECIPES:
				recipes[String(item.id)] = "%s  [%s]" % [item.get("name", item.id), item.id]
			return recipes
		_:
			return field.get("options", {})

func _action_materials(form: Control, title: String, key: String, action: Dictionary, changed: Callable) -> void:
	_note(form, title)
	var amounts: Dictionary = action.get(key, {})
	var options := {}
	for item: Dictionary in MATERIAL_CATALOG.MATERIALS:
		var material := String(item.id)
		if not amounts.has(material):
			options[material] = String(item.get("name", material))
	for id: Variant in amounts:
		var row := HBoxContainer.new()
		form.add_child(row)
		_note(row, MATERIAL_CATALOG.name_of(String(id)), true)
		var amount := SpinBox.new()
		amount.min_value = 1
		amount.max_value = 9999
		amount.step = 1
		amount.value = float(amounts[id])
		amount.value_changed.connect(func(value: float):
			amounts[id] = int(value)
			action[key] = amounts
			changed.call(action))
		row.add_child(amount)
		_button(row, "删除…", func():
			_ask("移除给予「%s」的数量？" % MATERIAL_CATALOG.name_of(String(id)), func():
				amounts.erase(id)
				action[key] = amounts
				changed.call(action)
				_rerender_here()))
	if not options.is_empty():
		_choice(form, "添加材料", options, "", func(id: String):
			amounts[id] = 1
			action[key] = amounts
			changed.call(action)
			_rerender_here.call_deferred())

func _offer_task_binding(form: Control, button_id: String, task_id: String) -> void:
	var task: Dictionary = plan.call("find_task", task_id)
	if task.is_empty():
		return
	var condition: Dictionary = task.get("when", {})
	if condition.get("kind", "") == "interaction" and condition.get("id", "") == button_id:
		_note(form, "玩家进行这个任务时，点击即可提交。")
	else:
		_button(form, "将此按钮设为任务完成条件", func():
			_ask("将「%s」的完成条件改为点击此按钮？" % task.get("title", task_id), func():
				task["when"] = {"kind":"interaction", "id":button_id}
				_touch()
				_rerender_here()))


func _level_options(kind: String) -> Dictionary:
	var result := {"":"任意可用关卡"} if kind != "level_clear" else {}
	result.merge(STORY_PLAN.level_condition_targets(kind))
	return result

func _avg_step(parent: Control, avg_id: String, step: Dictionary, npc_changed: Callable) -> void:
	var split := HSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(split)
	var stage := VBoxContainer.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(stage)
	var stage_toolbar := HBoxContainer.new()
	stage.add_child(stage_toolbar)
	var stage_title := _caption(stage_toolbar, "站位预览")
	stage_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(stage_toolbar, "从这一步预览", func():
		preview_avg_requested.emit(plan, avg_id, String(step.id)), "用当前草稿在隔离村庄打开这一步")
	_note(stage, "拖金点摆 NPC；按住 Ctrl 点击可在图标附近落点。淡出时拖箭头定方向。")
	var map := MAP.new()
	stage.add_child(map)
	var position_hint := _note(stage, "")
	_map_bind(map, position_hint, step, true)
	var form := _scroll(split, 312)
	_caption(form, "玩家找谁对话")
	_choice(form, "NPC", _named_options(_rows("npcs")), String(step.get("npc_id", "")), func(id: String):
		var npc := _find(_rows("npcs"), id)
		var first := String(step.get("npc_id", "")).is_empty()
		step["npc_id"] = id
		if first and not npc.is_empty():
			step["position"] = npc.get("position", Vector2(650,389))
			step["area"] = npc.get("area", "exterior")
		_touch()
		npc_changed.call()
		_render_detail.call_deferred())
	var npc_id := String(step.get("npc_id", ""))
	if not npc_id.is_empty():
		_button(form, "查看共用 NPC", func(): _select(3, npc_id))
	_choice(form, "场景", AREAS, String(step.get("area", "exterior")), func(value: String):
		_set_area(step, value)
		_render_detail.call_deferred())
	_choice(form, "何时出现", ENTRIES, String(step.get("entry", "reuse")), func(value: String): step["entry"] = value; _touch())
	_choice(form, "聊完之后", EXITS, String(step.get("exit", "stay")), func(value: String):
		step["exit"] = value
		_touch()
		_render_detail.call_deferred())
	if String(step.get("exit", "")) == "fade":
		_note(form, "NPC 朝箭头所示方向行走，并在 1 秒内淡出。")
	if String(step.get("exit", "")) == "move":
		_choice(form, "移动目的地", _move_options(step), String(step.get("move_target_step_id", "")), func(value: String):
			step["move_target_step_id"] = value
			_touch()
			_render_detail.call_deferred())
		var target: Dictionary = plan.call("resolve_move_target", String(step.id))
		if not target.is_empty():
			if target.get("area", "exterior") == step.get("area", "exterior"):
				map.move_target = target.get("position", Vector2.INF)
			else:
				_note(form, "下一站在另一场景：%s（%s）。" % [AREAS.get(target.get("area", "exterior"), ""), target.get("id", "")])
		map.queue_redraw()
	_caption(form, "玩家看到的台词")
	_dialogue(form, step)
	_caption(form, "玩家结束对话后 · 按顺序执行")
	_action_list(form, step, "after_actions", "avg_after", "＋ 添加对话后动作", true)
	var entrance := _advanced(form, "avg_before:" + String(step.id), "设置开聊前动作")
	_action_list(entrance, step, "before_actions", "avg_before", "＋ 添加开聊前动作")
	var advanced := _advanced(form, "avg:" + String(step.id))
	_note(advanced, "步骤 ID：%s" % step.id)
	_text(advanced, "此步用不同的显示名（留空沿用 NPC 名称）", String(step.get("target", "")), func(value: String):
		var given_name := value.strip_edges()
		if given_name.is_empty():
			step.erase("target")
		else:
			step["target"] = given_name
		map.actor_label = String(step.get("target", _find(_rows("npcs"), npc_id).get("name", npc_id)))
		map.queue_redraw()
		_touch())
	_button(advanced, "仅替换此步形象…", func():
		_browse("仅替换本步 NPC 形象", PackedStringArray(["*.png,*.svg,*.webp ; 图像"]), func(path: String):
			step["appearance_override"] = path
			_touch()
			_rerender_here()))
	if not String(step.get("appearance_override", "")).is_empty():
		_button(advanced, "恢复 NPC 默认形象", func():
			step.erase("appearance_override")
			_touch()
			_rerender_here())
	_text(advanced, "再次交互时的一句提示", String(step.get("repeat_hint", "")), func(value: String):
		step["repeat_hint"] = value
		_touch())
	_choice(advanced, "玩家在哪可开始对话", {"":"按摆放场景", "exterior":AREAS.exterior, "interior":AREAS.interior}, String(step.get("arrival_area", "")), func(value: String):
		step["arrival_area"] = value
		_touch())
	_choice(advanced, "聊完后 NPC 所在场景", {"":"保持原设置", "exterior":AREAS.exterior, "interior":AREAS.interior}, String(step.get("after_area", "")), func(value: String):
		step["after_area"] = value
		_touch())

func _advanced(form: Control, key: String, title: String = "高级设置") -> VBoxContainer:
	var toggle := CheckButton.new()
	toggle.text = title
	toggle.button_pressed = bool(_advanced_open.get(key, false))
	form.add_child(toggle)
	var details := _card(form)
	details.visible = toggle.button_pressed
	toggle.toggled.connect(func(open: bool):
		details.visible = open
		_advanced_open[key] = open)
	return details

func _move_options(step: Dictionary) -> Dictionary:
	var result := {"":"同 AVG 串中下一个同 NPC 步骤"}
	for avg: Dictionary in _rows("avgs"):
		var steps: Array = avg.get("steps", [])
		var current := steps.find(step)
		for i in steps.size():
			var other: Dictionary = steps[i]
			if i <= current or other.get("npc_id", "") != step.get("npc_id", ""):
				continue
			var id := String(other.id)
			result[id] = "%s · 第 %d 步 [%s]" % [avg.get("title", avg.id), i + 1, id]
	return result

func _dialogue(form: Control, step: Dictionary) -> void:
	var lines := PackedStringArray(step.get("lines", []))
	var speakers := PackedStringArray(step.get("speakers", []))
	for i in maxi(lines.size(), speakers.size()):
		var card := _card(form)
		card.set_meta(&"line", i)
		card.add_to_group(&"story_workbench_dialogue_card")
		var row := HBoxContainer.new()
		card.add_child(row)
		_note(row, "第 %02d 句" % (i + 1), true)
		_button(row, "↑", func(): _swap_dialogue(step, i, -1))
		_button(row, "↓", func(): _swap_dialogue(step, i, 1))
		_button(row, "删除…", func():
			_ask("删除第 %d 句台词？" % (i + 1), func():
				var pair := _dialogue_pair(step)
				pair[0].remove_at(i)
				pair[1].remove_at(i)
				_store_dialogue(step, pair)
				_rerender_here()))
		_text(card, "说话人", speakers[i] if i < speakers.size() else "", func(value: String):
			var pair := _dialogue_pair(step)
			pair[0][i] = value
			_store_dialogue(step, pair))
		var line_field := _long_text(card, "台词", lines[i] if i < lines.size() else "", func(value: String):
			var pair := _dialogue_pair(step)
			pair[1][i] = value
			_store_dialogue(step, pair))
		line_field.name = "DialogueText"
		var npc_name := String(_find(_rows("npcs"), String(step.get("npc_id", ""))).get("name", ""))
		if not npc_name.is_empty() and (i >= speakers.size() or speakers[i] != npc_name):
			_button(card, "用交互 NPC 名称", func():
				var pair := _dialogue_pair(step)
				pair[0][i] = npc_name
				_store_dialogue(step, pair)
				_rerender_here())
	_button(form, "＋ 添加一行台词", func():
		var pair := _dialogue_pair(step)
		var npc_name := String(_find(_rows("npcs"), String(step.get("npc_id", ""))).get("name", "莉莉塔"))
		pair[0].append(npc_name)
		pair[1].append("")
		_store_dialogue(step, pair)
		# The advance settings sit after the dialogue list; show the new row.
		var card_count: int = pair[0].size()
		_rerender_here()
		var cards := get_tree().get_nodes_in_group(&"story_workbench_dialogue_card")
		for card in cards:
			if _form.is_ancestor_of(card) and int(card.get_meta(&"line", -1)) == card_count - 1:
				_focus_line.call_deferred(card)
				break)

func _focus_line(card: Control) -> void:
	var scroll := _form.find_child("DetailsScroll", true, false) as ScrollContainer
	await get_tree().process_frame
	if is_instance_valid(scroll) and is_instance_valid(card) and card.is_inside_tree():
		scroll.ensure_control_visible(card)
		var edit := card.find_child("DialogueText", true, false) as TextEdit
		if edit != null:
			edit.grab_focus()

func _dialogue_pair(step: Dictionary) -> Array:
	var speakers := Array(step.get("speakers", []))
	var lines := Array(step.get("lines", []))
	while speakers.size() < lines.size():
		speakers.append("")
	while lines.size() < speakers.size():
		lines.append("")
	return [speakers, lines]

func _store_dialogue(step: Dictionary, pair: Array) -> void:
	step["speakers"] = PackedStringArray(pair[0])
	step["lines"] = PackedStringArray(pair[1])
	_touch()

func _swap_dialogue(step: Dictionary, at: int, delta: int) -> void:
	var pair := _dialogue_pair(step)
	_move(pair[0], at, delta)
	_move(pair[1], at, delta)
	_store_dialogue(step, pair)
	_rerender_here()

func _set_area(row: Dictionary, value: String) -> void:
	var current: Vector2 = row.get("position", Vector2.ZERO)
	row["area"] = value
	if (value == "interior") != MAP.FLOOR.has_point(current):
		row["position"] = Vector2(330,195) if value == "interior" else Vector2(643,384)
	_touch()

func _map_bind(map: Control, hint: Label, row: Dictionary, is_step: bool) -> void:
	var npc_id := String(row.get("npc_id", "") if is_step else row.id)
	var npc := _find(_rows("npcs"), npc_id)
	map.actor_area = String(row.get("area", "exterior"))
	map.actor_position = row.get("position", Vector2.ZERO)
	map.actor_label = String(row.get("target", npc.get("name", npc_id))).strip_edges()
	if map.actor_label.is_empty():
		map.actor_label = npc_id
	map.set_appearance(String(row.get("appearance_override", npc.get("appearance", ""))))
	map.exit_direction = row.get("direction", Vector2.RIGHT)
	map.show_arrow = is_step and String(row.get("exit", "")) == "fade"
	var other_actors: Array = []
	for other: Dictionary in _rows("npcs"):
		if String(other.id) != npc_id and String(other.get("availability", "resident")) == "resident":
			other_actors.append(other)
	map.other_actors = other_actors
	hint.text = _coordinate_caption(row)
	map.point_changed.connect(func(point: Vector2):
		row["position"] = point
		hint.text = _coordinate_caption(row)
		_touch())
	map.direction_changed.connect(func(direction: Vector2):
		row["direction"] = direction
		hint.text = _coordinate_caption(row)
		_touch())
	map.queue_redraw()

func _coordinate_caption(row: Dictionary) -> String:
	var point: Vector2 = row.get("position", Vector2.ZERO)
	var heading: Vector2 = row.get("direction", Vector2.RIGHT)
	var detail := "  ·  离场方向 %03d°（右为 0°）" % posmod(roundi(rad_to_deg(heading.angle())), 360) if String(row.get("exit", "")) == "fade" else ""
	return "%s   X %d   Y %d%s" % [AREAS.get(String(row.get("area", "exterior")), ""), roundi(point.x), roundi(point.y), detail]

func _book_detail(id: String) -> void:
	var form := _scroll(_form)
	var path := String(_books().get(id, ""))
	_caption(form, "正式绘本引用")
	_note(form, "绘本 ID：%s" % id)
	if id == STORY_PLAN.STARTUP_BOOK_ID:
		_note(form, "P00 是新游戏与未看完继续的序章。可修改绘本或替换本 ID 所指文件。")
	_note(form, path)
	_button(form, "在本页编辑绘本", func(): open_picture_book.emit(path))
	_button(form, "替换此 ID 指向的绘本…", func():
		_browse("选择替换资源（保留绘本 ID）", PackedStringArray(["*.tres,*.res ; 绘本资源"]), func(new_path: String):
			if not _is_book(new_path):
				_message("不能替换", "该资源不是绘本。请选择绘本编辑器保存的资源。")
				return
			_books()[id] = new_path
			_touch()
			_render()))
	_caption(form, "使用此绘本的任务")
	_reference_labels(form, 2, id)

func _npc_detail(npc: Dictionary) -> void:
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form.add_child(split)
	var stage := VBoxContainer.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(stage)
	_caption(stage, "默认站位")
	_note(stage, "只设置村庄默认站位。AVG 临时站位在具体步骤中单独配置，不会复制 NPC。")
	var map := MAP.new()
	stage.add_child(map)
	_map_bind(map, _note(stage, ""), npc, false)
	var form := _scroll(split, 300)
	_caption(form, "唯一 NPC 定义")
	_text(form, "名称", String(npc.get("name", "")), func(value: String):
		npc["name"] = value
		map.actor_label = value if not value.strip_edges().is_empty() else String(npc.id)
		map.queue_redraw()
		_refresh_list_label(value, String(npc.id))
		_touch())
	_text(form, "形象资源", String(npc.get("appearance", "")), func(value: String):
		npc["appearance"] = value.strip_edges()
		map.set_appearance(npc.appearance)
		_touch())
	_button(form, "选择形象资源…", func():
		_browse("选择 NPC 形象", PackedStringArray(["*.png,*.svg,*.webp ; 图像"]), func(path: String):
			npc["appearance"] = path
			_touch()
			_render_detail()))
	_choice(form, "默认区域", AREAS, String(npc.get("area", "exterior")), func(value: String):
		_set_area(npc, value)
		_render_detail.call_deferred())
	var availability := String(npc.get("availability", "resident"))
	_choice(form, "出现规则", AVAILABILITY, availability, func(value: String):
		npc["availability"] = value
		_touch()
		_render_detail.call_deferred())
	if availability == "later":
		_text(form, "加入所需剧情事实 ID", String(npc.get("fact", "")), func(value: String):
			npc["fact"] = value.strip_edges()
			_touch())
		_text(form, "提前来访条件（可空）", String(npc.get("visit_fact", "")), func(value: String):
			npc["visit_fact"] = value.strip_edges()
			_touch())
		_note(form, "满足来访条件时，只有明确调入的 AVG 步骤可借用；来访不等于常驻入村。")
	_npc_buttons(form, npc)
	var advanced := _advanced(form, "npc:" + String(npc.id))
	_note(advanced, "NPC ID：%s" % npc.id)
	_caption(advanced, "剧情引用")
	_reference_labels(advanced, 3, String(npc.id))

func _update_new_button_id(raw: String) -> void:
	var id := raw.strip_edges()
	var error := ""
	if not _valid_button_id(id):
		error = "以小写英文字母开头，只使用小写字母、数字和下划线。"
	elif not _find(_rows("interaction_buttons"), id).is_empty():
		error = "此 ID 已被使用。"
	_id_error.text = error if not raw.is_empty() else ""
	_id_dialog.get_ok_button().disabled = id.is_empty() or not error.is_empty()

func _valid_button_id(id: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^[a-z][a-z0-9_]*$")
	return pattern.search(id) != null

func _add_registry_button(raw: String) -> void:
	var id := raw.strip_edges()
	var rows := _rows("interaction_buttons")
	if not _valid_button_id(id) or not _find(rows, id).is_empty():
		return
	rows.append({"id":id, "label":"新交互", "icon":"", "action":_new_action("notice")})
	_touch()
	_select(BUTTON_TAB, id)

func _interaction_options(task_only := false, task_id: String = "") -> Dictionary:
	var options := {}
	for button: Dictionary in _rows("interaction_buttons"):
		var action := ACTION_CATALOG.button_action(button)
		if task_only and (action.get("kind", "") != "submit_task" or String(action.get("id", "")) != task_id):
			continue
		var id := String(button.id)
		options[id] = "%s  [%s]" % [button.get("label", id), id]
	return options

func _npc_buttons(form: Control, npc: Dictionary) -> void:
	_caption(form, "玩家看到的交互选项")
	_note(form, "按此顺序显示。剧情对话到这名 NPC 时，游戏会把「剧情对话」放在最前。")
	var ids := Array(npc.get("interaction_button_ids", []))
	var options := _interaction_options()
	for i in ids.size():
		var id := String(ids[i])
		var button := _find(_rows("interaction_buttons"), id)
		var card := _card(form)
		var row := HBoxContainer.new()
		card.add_child(row)
		_note(row, "%02d  %s" % [i + 1, button.get("label", "找不到按钮")], true)
		_order_buttons(row, ids, i, "交互引用", func():
			npc["interaction_button_ids"] = ids
			_rerender_here())
		_note(card, "ID：%s" % id)
		if not button.is_empty():
			_button(card, "打开此按钮配置", func(): _select(BUTTON_TAB, id))
	for id in ids:
		options.erase(id)
	if not options.is_empty():
		_choice(form, "添加交互按钮 ID", options, "", func(id: String):
			if id not in ids:
				ids.append(id)
				npc["interaction_button_ids"] = ids
				_touch()
				_rerender_here.call_deferred())
	elif _rows("interaction_buttons").is_empty():
		_note(form, "尚未有可用按钮。")
	else:
		_note(form, "已添加所有可用按钮。")
	_button(form, "打开交互按钮库", func(): _select(BUTTON_TAB, _selection[BUTTON_TAB]))

func _registry_button_detail(button: Dictionary) -> void:
	if button.is_empty():
		return
	var id := String(button.id)
	_caption(_form, "实机预览 · 单个可用选项")
	var preview_card := _card(_form)
	var preview := INTERACTION_PROMPT.new()
	preview.preview_only = true
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	preview_card.add_child(preview)
	_refresh_button_preview(button, preview)
	var form := _scroll(_form, 340)
	_note(form, "交互按钮 ID：%s（固定）" % id)
	_text(form, "按钮文字", String(button.get("label", "")), func(value: String):
		button["label"] = value
		_refresh_button_preview(button, preview)
		_refresh_list_label(value, id)
		_touch())
	var icons := HBoxContainer.new()
	form.add_child(icons)
	var thumb := TextureRect.new()
	thumb.name = "SelectedInteractionIcon"
	thumb.custom_minimum_size = Vector2(26, 26)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icons.add_child(thumb)
	var path_label := _note(form, "")
	_button(icons, "选择图标…", func():
		_browse("选择交互按钮图标", PackedStringArray(["*.png,*.svg,*.webp,*.jpg ; 图像"]), func(path: String):
			if _button_icon(path) == null:
				_message("无法选择此图标", "请先导入有效的图像资源。")
				return
			button["icon"] = path
			_touch()
			_refresh_button_preview(button, preview)
			if is_instance_valid(thumb):
				_update_icon_picker(path, thumb, path_label)))
	var remove := _button(icons, "移除图标", func():
		button["icon"] = ""
		_touch()
		_refresh_button_preview(button, preview)
		_update_icon_picker("", thumb, path_label))
	thumb.set_meta("remove_button", remove)
	_update_icon_picker(String(button.get("icon", "")), thumb, path_label)
	_caption(form, "点击之后")
	_action_form(form, ACTION_CATALOG.button_action(button), "button", "button:" + id, func(action: Dictionary):
		button["action"] = action
		for legacy in ["kind", "target_id", "text", "hints", "short", "brief"]:
			button.erase(legacy)
		_touch(), false, id)
	_caption(form, "哪些 NPC 或任务在用")
	_reference_labels(form, BUTTON_TAB, id)

func _refresh_button_preview(button: Dictionary, preview: INTERACTION_PROMPT) -> void:
	var art := _button_icon(String(button.get("icon", "")))
	if is_instance_valid(preview):
		preview.show_preview(INTERACTION_PROMPT.registered_caption(button), art)
	if _tab != BUTTON_TAB or not is_instance_valid(_list):
		return
	for i in _list.item_count:
		if String(_list.get_item_metadata(i)) == String(button.id):
			_list.set_item_icon(i, art)
			break

func _update_icon_picker(path: String, thumb: TextureRect, path_label: Label) -> void:
	thumb.texture = _button_icon(path)
	thumb.visible = thumb.texture != null
	thumb.tooltip_text = path
	thumb.get_meta("remove_button").visible = not path.is_empty()
	path_label.text = path
	path_label.visible = not path.is_empty()

func _button_icon(path: String) -> Texture2D:
	return INTERACTION_PROMPT.load_icon(path)

func _task_options() -> Dictionary:
	var options := {}
	for chapter: Dictionary in _rows("chapters"):
		for task: Dictionary in chapter.get("steps", []):
			options[String(task.id)] = "%s · %s  [%s]" % [chapter.get("title", chapter.id), task.get("title", task.id), task.id]
	return options

func _notice_variants(form: Control, action: Dictionary, scope: String, changed: Callable) -> void:
	var advanced := _advanced(form, "notice:" + scope)
	_text(advanced, "短提示（留空沿用显示内容）", String(action.get("short", "")), func(value: String):
		action["short"] = value
		changed.call(action))
	_caption(advanced, "根据剧情阶段显示不同内容")
	_note(advanced, "从上到下使用首条满足条件的提示，其他情况显示上面的默认内容。")
	var hints := Array(action.get("hints", []))
	for i in hints.size():
		var hint: Dictionary = hints[i]
		var card := _card(advanced)
		var row := HBoxContainer.new()
		card.add_child(row)
		_note(row, "提示 %02d" % (i + 1), true)
		_order_buttons(row, hints, i, "阶段提示", func():
			action["hints"] = hints
			changed.call(action)
			_rerender_here())
		_text(card, "需满足全部事实（逗号分隔）", ", ".join(PackedStringArray(hint.get("requires", []))), func(value: String):
			var facts: Array[String] = []
			for part in value.replace("，", ",").split(",", false):
				var fact := part.strip_edges()
				if not fact.is_empty() and fact not in facts:
					facts.append(fact)
			hint["requires"] = facts
			action["hints"] = hints
			changed.call(action))
		_text(card, "需处于的对话后状态（可空）", String(hint.get("requires_post", "")), func(value: String):
			hint["requires_post"] = value.strip_edges()
			action["hints"] = hints
			changed.call(action))
		_long_text(card, "显示内容", String(hint.get("text", "")), func(value: String):
			hint["text"] = value
			action["hints"] = hints
			changed.call(action))
		_text(card, "短提示（可空）", String(hint.get("short", "")), func(value: String):
			hint["short"] = value
			action["hints"] = hints
			changed.call(action))
	_button(advanced, "＋ 增加阶段提示", func():
		hints.append({"requires":[], "requires_post":"", "text":"", "short":""})
		action["hints"] = hints
		changed.call(action)
		_rerender_here(true))


func _reference_labels(form: Control, category: int, id: String) -> void:
	var refs := _references(category, id)
	if refs.is_empty():
		_note(form, "当前还没有引用。")
	for item in refs:
		_note(form, "• " + item)

func _order_buttons(parent: Control, rows: Array, at: int, label: String, refresh: Callable) -> void:
	_button(parent, "↑", func(): _move(rows, at, -1); refresh.call()).disabled = at == 0
	_button(parent, "↓", func(): _move(rows, at, 1); refresh.call()).disabled = at == rows.size() - 1
	_button(parent, "删除…", func():
		_ask("删除第 %d 项%s？" % [at + 1, label], func():
			rows.remove_at(at)
			_touch()
			refresh.call()))

func _button(parent: Node, title: String, callback: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = title
	b.tooltip_text = tip
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _caption(parent: Node, text: String) -> Label:
	var label := _note(parent, text)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color("#e4d49e"))
	return label

func _note(parent: Node, text: String, expand: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _scroll(parent: Control, minimum := 252) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "DetailsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = minimum
	parent.add_child(scroll)
	var contents := VBoxContainer.new()
	contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contents.add_theme_constant_override("separation", 8)
	scroll.add_child(contents)
	return contents

func _card(form: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#293139")
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel", style)
	form.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	return box

func _text(form: Control, title: String, value: String, changed: Callable) -> void:
	_note(form, title)
	var field := LineEdit.new()
	field.text = value
	field.text_changed.connect(changed)
	form.add_child(field)

func _long_text(form: Control, title: String, value: String, changed: Callable) -> TextEdit:
	_note(form, title)
	var field := TextEdit.new()
	field.text = value
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.custom_minimum_size.y = 56
	field.text_changed.connect(func(): changed.call(field.text))
	form.add_child(field)
	return field

func _choice(form: Control, title: String, options: Dictionary, current: String, changed: Callable) -> void:
	_note(form, title)
	var field := OptionButton.new()
	field.fit_to_longest_item = false
	if not options.has(current):
		field.add_item("请选择" if current.is_empty() else "无对应项：%s" % current)
		field.set_item_disabled(0, true)
		field.select(0)
	for key in options:
		field.add_item(String(options[key]))
		var index := field.item_count - 1
		field.set_item_metadata(index, key)
		if String(key) == current:
			field.select(index)
	field.item_selected.connect(func(index: int): changed.call(String(field.get_item_metadata(index))))
	form.add_child(field)
