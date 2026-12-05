extends RefCounted
## Shared campaign effects backed by ProfileStore. The workflow owns the save:
## all changes here are staged in memory in its existing transaction.
const Executor := preload("res://scripts/story_workbench/action_executor.gd")
const STORE := preload("res://scripts/run/profile_store.gd")
const Materials := preload("res://data/materials/material_data.gd")
const WorkshopCatalog := preload("res://scripts/alchemy/workshop_catalog.gd")
const Alchemy := preload("res://scripts/alchemy/alchemy_service.gd")

static func grant_materials(action: Dictionary, context: Dictionary) -> Dictionary:
	var store := context.get("profile_store") as STORE
	if store == null:
		return Executor.result(Executor.BLOCKED, "当前没有可写入的玩家档案。")
	var grant: Dictionary = action.materials
	for key: Variant in grant:
		var id := str(key)
		var quantity := int(grant[key])
		# Check the entire grant before mutation. Guard against overflow as well as missing IDs.
		if Materials.by_id(id).is_empty() or quantity <= 0 or store.material_count(id) > 9223372036854775807 - quantity:
			return Executor.result(Executor.FAILED, "材料发放参数无效：" + id)
	for key: Variant in grant:
		var id := str(key)
		store.material_inventory[id] = store.material_count(id) + int(grant[key])
	return Executor.result(Executor.DONE)

static func unlock_recipe(action: Dictionary, context: Dictionary) -> Dictionary:
	var store := context.get("profile_store") as STORE
	if store == null:
		return Executor.result(Executor.BLOCKED, "当前没有可写入的玩家档案。")
	var id := str(action.id)
	if WorkshopCatalog.recipe(id).is_empty():
		return Executor.result(Executor.FAILED, "配方不存在：" + id)
	store.mark_recipe_found(id)
	if not store.workshop.discoveries.has(id):
		store.workshop.discoveries[id] = {"version":Alchemy.VERSION, "tried":false, "last":str(context.get("recipe_source_label", "剧情解锁"))}
	return Executor.result(Executor.DONE)
