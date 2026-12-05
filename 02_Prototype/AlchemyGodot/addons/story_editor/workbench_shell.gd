@tool
extends Control
## One authoring screen: the picture editor is a component of the workbench's book tab.
const PictureWorkspace = preload("res://addons/picture_book/workspace.gd")
const Preview = preload("res://addons/story_editor/preview_launcher.gd")
const Workbench = preload("res://addons/story_workbench/workspace.tscn")

var book_workspace: Control
var task_workspace: Control
var return_button: Button
var _return_tab := 2
var _has_book_session := false
var _quit_dialog: ConfirmationDialog

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	task_workspace = Workbench.instantiate()
	task_workspace.name = "TaskWorkspace"
	add_child(task_workspace)
	task_workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	task_workspace.open_picture_book.connect(open_picture_book)
	task_workspace.resume_picture_book.connect(_resume_picture_book)
	task_workspace.preview_avg_requested.connect(_preview_avg)

	return_button = Button.new()
	return_button.name = "ReturnFromPictureBook"
	return_button.text = "返回绘本目录"
	return_button.pressed.connect(_return_to_tasks)
	book_workspace = PictureWorkspace.new()
	book_workspace.name = "EmbeddedPictureWorkspace"
	book_workspace.embedded = true
	task_workspace.install_picture_editor(book_workspace, return_button)
	book_workspace.document_saved.connect(_on_picture_book_saved)

	if not Engine.is_editor_hint() and get_parent() == get_tree().root:
		get_tree().auto_accept_quit = false
		_quit_dialog = ConfirmationDialog.new()
		_quit_dialog.title = "退出剧情工作台"
		_quit_dialog.dialog_text = "剧情计划或绘本仍有未保存的修改。确定放弃并退出吗？"
		_quit_dialog.ok_button_text = "放弃并退出"
		_quit_dialog.cancel_button_text = "继续编辑"
		_quit_dialog.confirmed.connect(get_tree().quit)
		add_child(_quit_dialog)

func open_picture_book(path: String) -> void:
	var from_tab: int = task_workspace.current_story_tab()
	if _has_book_session and not path.is_empty() and book_workspace.document_path == path:
		_show_picture_book(from_tab, path)
		return
	book_workspace.guard_replacement(func() -> void:
		if path.is_empty():
			book_workspace.new_document()
		elif not book_workspace.open_document(path):
			task_workspace.report_authoring_status("无法打开绘本：" + path)
			return
		_has_book_session = true
		_show_picture_book(from_tab, path))

func _show_picture_book(from_tab: int, path: String) -> void:
	_return_tab = from_tab
	return_button.text = "返回绘本目录" if from_tab == 2 else "返回原页签"
	task_workspace.set_picture_editor_open(true, true)
	task_workspace.show_books(path)

func _resume_picture_book() -> void:
	if _has_book_session:
		_show_picture_book(2, book_workspace.document_path)

func _preview_avg(plan: Resource, avg_id: String, step_id: String) -> void:
	var report := Preview.launch_result(plan, avg_id, step_id)
	if report.started:
		task_workspace.report_authoring_status("已启动隔离预览进程 · " + step_id)
	else:
		task_workspace.report_authoring_status("无法启动预览：" + str(report.error))

func _on_picture_book_saved(path: String) -> void:
	_has_book_session = true
	task_workspace.accept_picture_book(path)

func _return_to_tasks() -> void:
	stop_previews()
	task_workspace.set_picture_editor_open(false, _has_book_session)
	task_workspace.show_story_tab(_return_tab)

func stop_previews() -> void:
	if is_instance_valid(book_workspace):
		book_workspace.finish_display()

func has_unsaved_changes() -> bool:
	var book_dirty := false
	if is_instance_valid(book_workspace):
		book_workspace.flush_inline_edit()
		book_dirty = bool(book_workspace.dirty)
	return (is_instance_valid(task_workspace) and task_workspace.has_unsaved_changes()) or book_dirty

func save_existing_documents() -> void:
	if is_instance_valid(book_workspace):
		book_workspace.flush_inline_edit()
		if book_workspace.dirty and not book_workspace.document_path.is_empty():
			book_workspace.save_document(book_workspace.document_path)
	if is_instance_valid(task_workspace) and task_workspace.has_unsaved_changes():
		task_workspace.save_current_plan()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _quit_dialog != null:
		if has_unsaved_changes():
			_quit_dialog.popup_centered()
		else:
			get_tree().quit()
