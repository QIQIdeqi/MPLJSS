extends RefCounted
const ATELIER_MENU := "res://scenes/menu.tscn"
const TRIAL := "res://scenes/ai_alchemy/trial.tscn"
const OUTDOORS := "res://scenes/ai_alchemy/wilds.tscn"

static func start(tree: SceneTree, specs: Array, book: Dictionary, trial: bool, field_seed := 0) -> bool:
	if not preload("res://scripts/ai_alchemy/access.gd").allowed(tree):
		return false
	var packed := load(TRIAL if trial else OUTDOORS) as PackedScene
	if not packed:
		return false
	var field = packed.instantiate()
	if not field.has_method("prepare_ink") or not field.prepare_ink(specs,book):
		field.free()
		return false
	if not trial:
		field.field_seed = field_seed if field_seed > 0 else randi_range(1,2147483628)
		field._seed_prepared = true
	if tree.change_scene_to_node(field) != OK:
		field.free()
		return false
	return true

static func back(tree: SceneTree, book: Dictionary) -> bool:
	var packed := load(ATELIER_MENU) as PackedScene
	if packed:
		var menu = packed.instantiate()
		menu.set_meta("ai_return",book)
		if book.has("menu_save_path"):
			menu.save_path = book.menu_save_path
		tree.paused = false
		if tree.change_scene_to_node(menu) == OK:
			return true
		menu.free()
	return false
