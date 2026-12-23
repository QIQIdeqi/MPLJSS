extends SceneTree
## 可选录像。只读取 verify_journey 的合成三招测试夹具，无模型请求、无麦克风、无写档。
## 用 Godot --write-movie 和 --fixed-fps 渲染真实 3D 场景与音效。
const SHELF := preload("res://scripts/ai_alchemy/archive.gd")
const COMPILER := preload("res://scripts/ai_alchemy/compiler.gd")
const ROUTE := preload("res://scripts/ai_alchemy/combat/route.gd")
const BOOK := "res://scenes/ai_alchemy/book.tscn"
const ORDER := ["chain","field","ward"]
# 三条可公开的 QA 输入，仅用于回放标注。正式收藏不会储存提示词或转写。
const EXAMPLES := {
	"chain":"自动发出冰链，像蓝色闪电一样在三个目标间跳跃，短暂冻结敌人。",
	"field":"在最密集的地方洒下燃烧药池，三次脉动后爆裂，画出金色星芒和螺旋尾迹。",
	"ward":"我想要一个可以恢复生命的魔法阵 请在受伤时发动，以羽毛为纹，分四次治疗。"
}
var path := ""
var shelf := SHELF.new()
var failed := false

func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	var folder := OS.get_environment("AI_QA_REPLAY")
	if not folder.is_absolute_path() or not FileAccess.file_exists(folder.path_join("qa_source.txt")):
		quit(2)
		return
	var test_user := folder.path_join("data").path_join(ProjectSettings.get_setting("application/config/custom_user_dir_name"))
	var fixture := ConfigFile.new()
	if fixture.load(test_user.path_join("progress.cfg"))!=OK or fixture.get_value("material_inventory","legacy_marker",0)!=36:
		quit(2)
		return
	path = test_user.path_join(SHELF.PATH.get_file())
	shelf._path=path
	shelf.open()
	if shelf.locked or shelf.slots.size()!=3 or shelf.entries.size()!=3:
		quit(2)
		return
	for i in 3:
		if shelf.entries[i].source!="ollama" or shelf.entries[i].spec.shape!=ORDER[i]:
			quit(2)
			return
	play.call_deferred()

func show_for(seconds: float) -> void:
	var frames := ceili(seconds*Engine.physics_ticks_per_second)
	for i in frames: await physics_frame

func play() -> void:
	var before := FileAccess.get_sha256(path)
	for record: Dictionary in shelf.entries:
		var book = load(BOOK).instantiate()
		book.archive._path=path
		root.add_child(book)
		current_scene=book
		book._inspect(record)
		book.wish.text=EXAMPLES[record.spec.shape]
		book._count()
		book._apply_choices(record.spec)
		var kind := "语音校对示例" if record.spec.shape=="ward" else "文字咒语示例"
		book.notify_user("%02d  /  03    ·    %s    ·    本机模型收藏回放    ·    五桩试放" % [ORDER.find(record.spec.shape)+1,kind])
		await show_for(2.95)
		if not ROUTE.start(self,[record.spec],{},true):
			quit(1)
			return
		await scene_changed
		var stage = current_scene
		stage.arrange(5)
		await show_for(2.30 if record.spec.shape=="chain" else 3.55)
		print("AI_RECORD ",record.id," ",stage.ink.stats)
		if stage.ink.stats.damage<=0 and stage.ink.stats.healing<=0:
			failed=true
		unload_current_scene()
	if not ROUTE.start(self,shelf.loadout(),{},false,983031855):
		quit(1)
		return
	await scene_changed
	var world=current_scene
	await show_for(6.50)
	print("AI_RECORD_WILDS ",world.ink.stats)
	if world.ink.stats.damage<=0 or world.ink.slots.size()!=3 or before!=FileAccess.get_sha256(path):
		failed=true
	for item: Dictionary in world.ink.slots:
		if COMPILER.identifier(item.spec) not in shelf.slots:
			failed=true
	unload_current_scene()
	await process_frame
	print("AI_RECORD_DONE failed=",failed)
	quit(1 if failed else 0)
