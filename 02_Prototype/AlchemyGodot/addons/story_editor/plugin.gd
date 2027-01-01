@tool
extends EditorPlugin

const Workspace = preload("res://addons/story_editor/workbench_shell.tscn")
var workspace: Control
var dock: EditorDock

func _enter_tree() -> void:
	workspace = Workspace.instantiate()
	workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if _has_main_screen():
		EditorInterface.get_editor_main_screen().add_child(workspace)
		workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_make_visible(false)
	else:
		dock = EditorDock.new()
		dock.name = "StoryEditorDock"
		dock.title = _get_plugin_name()
		# The main-screen constants were added in Godot 4.8.
		dock.available_layouts = ClassDB.class_get_integer_constant("EditorDock", "DOCK_LAYOUT_MAIN_SCREEN")
		dock.default_slot = ClassDB.class_get_integer_constant("EditorDock", "DOCK_SLOT_MAIN_SCREEN")
		dock.add_child(workspace)
		dock.visibility_changed.connect(_dock_visibility_changed)
		add_dock(dock)

func _has_main_screen() -> bool:
	return not ClassDB.class_has_integer_constant("EditorDock", "DOCK_SLOT_MAIN_SCREEN")

func _get_plugin_name() -> String:
	return "剧情"

func _make_visible(value: bool) -> void:
	if dock == null and is_instance_valid(workspace):
		workspace.visible = value
		if not value:
			workspace.stop_previews()

func _dock_visibility_changed() -> void:
	if not dock.is_visible_in_tree():
		workspace.stop_previews()

func _get_unsaved_status(_for_scene: String) -> String:
	if is_instance_valid(workspace) and workspace.has_unsaved_changes():
		return "剧情配置或内嵌绘本有未保存修改，请回剧情页签保存。"
	return ""

func _save_external_data() -> void:
	if is_instance_valid(workspace):
		workspace.save_existing_documents()

func _exit_tree() -> void:
	if is_instance_valid(workspace):
		workspace.stop_previews()
	if is_instance_valid(dock):
		dock.visibility_changed.disconnect(_dock_visibility_changed)
		remove_dock(dock)
		dock.queue_free()
	elif is_instance_valid(workspace):
		workspace.queue_free()
