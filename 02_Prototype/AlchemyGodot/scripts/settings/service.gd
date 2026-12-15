extends Node
## Settings are global to the installation, not a character or run.
signal changed(section: String, key: String, value: Variant)
signal save_status(message: String)

const PANEL := preload("res://scripts/settings/panel.gd")
const DOMAINS := {
	"graphics": "res://scripts/settings/graphics.gd",
	"controls": "res://scripts/settings/controls.gd",
	"audio": "res://scripts/settings/audio.gd",
}
const DEFAULT_PATH := "user://game_settings.cfg"
const ART := preload("res://scripts/hd2d/art_direction.gd")
const FOLIO := preload("res://scripts/hd2d/folio.gd")

var config_path := DEFAULT_PATH
var _values := ConfigFile.new()
var _modules: Dictionary = {}
var _save_timer: Timer
var _dirty := false
var _panel: CanvasLayer
var _applying := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_cmdline_user_args().has("--migration-test") and config_path == DEFAULT_PATH:
		config_path = ""
	if not config_path.is_empty() and _values.load(config_path) != OK:
		_values.clear()
	ART.configure(read_value("presentation", "hd2d", true))
	if self == get_node_or_null("/root/GameSettings") and ART.enabled():
		get_tree().root.theme = FOLIO.theme()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.25
	_save_timer.timeout.connect(flush)
	add_child(_save_timer)
	for section in DOMAINS:
		if ResourceLoader.exists(DOMAINS[section]):
			_modules[section] = load(DOMAINS[section])
		_apply(section)

func read_value(section: String, key: String, fallback: Variant) -> Variant:
	return _values.get_value(section, key, fallback)

func select_art(hd2d: bool) -> void:
	if ART.forced():
		return
	ART.configure(hd2d)
	if self == get_node_or_null("/root/GameSettings"):
		get_tree().root.theme = FOLIO.theme() if ART.enabled() else null
		# The settings dialog has local overrides. Rebuild on the next open.
		if is_instance_valid(_panel) and not _panel.visible:
			_panel.queue_free()
			_panel = null
	_values.set_value("presentation", "hd2d", hd2d)
	_queue_save()
	flush()

func write_value(section: String, key: String, value: Variant) -> void:
	if not DOMAINS.has(section) or key.is_empty():
		return
	if _values.has_section_key(section, key) and _values.get_value(section, key) == value:
		return
	_values.set_value(section, key, value)
	_apply(section)
	changed.emit(section, key, value)
	_queue_save()

func reset_section(section: String) -> void:
	if not DOMAINS.has(section):
		return
	if _values.has_section(section):
		_values.erase_section(section)
	_apply(section)
	changed.emit(section, "", null)
	_queue_save()

func _apply(section: String) -> void:
	if _applying or not _modules.has(section):
		return
	_applying = true
	_modules[section].apply(self)
	_applying = false

func _queue_save() -> void:
	if config_path.is_empty():
		return
	_dirty = true
	_save_timer.start()

func flush() -> Error:
	if not _dirty or config_path.is_empty():
		return OK
	_save_timer.stop()
	var temp := config_path + ".tmp"
	var err := _values.save(temp)
	if err == OK:
		err = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(config_path))
	if err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		save_status.emit("未能写入设置。本次有效，退出后可能丢失。")
		return err
	_dirty = false
	save_status.emit("已保存")
	return OK

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		flush()

func create_tab(section: String) -> Control:
	if _modules.has(section):
		return _modules[section].create_tab(self)
	var label := Label.new()
	label.text = "本版本尚未接入这一类设置。"
	return label

func is_capturing_key() -> bool:
	return _modules.has("controls") and _modules["controls"].has_method("capturing") and _modules["controls"].capturing()

func open_panel(pause_scene := true) -> void:
	if is_instance_valid(_panel) and _panel.visible:
		return
	if not is_instance_valid(_panel):
		_panel = PANEL.new()
		add_child(_panel)
	_panel.open(self, pause_scene)

func panel_open() -> bool:
	return is_instance_valid(_panel) and _panel.visible
