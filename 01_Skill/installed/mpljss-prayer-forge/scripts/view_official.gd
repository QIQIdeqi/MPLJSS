extends SceneTree
## Offline editor harness. Only the isolated copy is available to the normal menu.
const SLOT := "user://campaign_probe.cfg"
const RECORDS := preload("res://scripts/ai/records.gd")

func _initialize() -> void:
	var home := OS.get_environment("HOME").simplify_path()
	if not OS.has_feature("editor") or Engine.is_editor_hint() or OS.has_environment("MPLJSS_PRAYER_OPENAI_API_KEY") \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--prayer-isolated"]) \
			or not home.begins_with("/tmp/prayer-view-") or home.get_base_dir()!="/tmp" \
			or not OS.get_user_data_dir().simplify_path().begins_with(home+"/prayer-qa-data/"):
		quit(2)
		return
	_open.call_deferred(home)

func _open(home: String) -> void:
	var expected := RECORDS.read(home+"/expected.json")
	var data := ConfigFile.new()
	var store = load("res://scripts/run/profile_store.gd")
	if expected.is_empty() or store==null or not store.can_instantiate() or store.load_save(data,SLOT)!=OK:
		quit(2)
		return
	var ref: Dictionary = data.get_value("prayer_skills","records",{}).get(expected.skill,{})
	if ref.get("sha")!=expected.sha or ref.get("operation")!=expected.operation or ref.get("response")!=expected.response:
		printerr("QA slot and forge receipt differ")
		quit(1)
		return
	var archive = load("res://scripts/ai/prayer/archive.gd")
	var source = archive.for_practice(SLOT) if archive!=null and archive.can_instantiate() else null
	if source==null or expected.skill not in source.ids:
		printerr("Game rejected archived skill")
		quit(1)
		return
	print("Verified isolated skill. Active checkpoint = ",data.has_section_key("quality_run","active"))
	if DisplayServer.get_name()=="headless":
		quit(0)
		return
	var scene := load("res://scenes/menu.tscn") as PackedScene
	if scene==null:
		quit(1)
		return
	var menu = scene.instantiate()
	menu.save_path = SLOT
	if change_scene_to_node(menu)!=OK:
		quit(1)
