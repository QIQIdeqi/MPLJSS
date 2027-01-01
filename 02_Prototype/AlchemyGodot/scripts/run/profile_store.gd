class_name ProfileStore
extends RefCounted
# 永久档案存储（V1.1 第8.2节 ProfileStore）
# 统一管理：永久素材库存、炼金能力库存、已结算 run_id（防重复结算）、存档读写。
# 只负责数据，不包含游戏逻辑。

const MATERIALS := preload("res://data/materials/material_data.gd")
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const LEGACY_RECIPES := preload("res://data/materials/recipe_data.gd")
const ENTRY_ITEM_LIMIT := 6
const QUALITY_SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
const QUALITY_SKILL_LIMIT := 5
const QUALITY_SAVE_VERSION := 2
const FORMULA_VERSION := 1

const SAVE_SECTION_MATERIAL := "material_inventory"
const SAVE_SECTION_ABILITY := "ability_inventory"
const SAVE_SECTION_SETTLED := "settled_runs"
const SAVE_SECTION_RECIPES := "recipe_state"

# 配方发现状态（讨论版第7、11章）
const RECIPE_STATE_UNKNOWN := "unknown"   # 未尝试
const RECIPE_STATE_FAILED := "failed"     # 失败（组合已尝试但未命中）
const RECIPE_STATE_FOUND := "found"       # 已发现（成功制作过）

var save: ConfigFile
var material_inventory: Dictionary = {}   # material_id -> int（永久素材库存）
var ability_inventory: Dictionary = {}    # ability_id -> int（炼金能力库存）
var settled_runs: Array = []              # 已结算的 run_id（幂等防重复）
var recipe_states: Dictionary = {}        # recipe_id -> 状态（unknown/failed/found）
var current_tier := 2                     # 旧档字段保留；V2 固定双槽
var save_path := ""
var last_error: Error = OK
# Presentation only. The durable preset still uses quality_skills/loadout.
var just_packed := ""
var workshop: Dictionary = {}
# In-memory only, shared by the owners of this ConfigFile. This never
# becomes a section of the player save or a component of its seed.
const PRAYER_REVISION := &"_prayer_revision"
var prayer_session := 0
var prayer_slot_changed := false
var missing_prayers := PackedStringArray()


func setup(p_save: ConfigFile, p_save_path: String = "") -> void:
	save = p_save
	save_path = p_save_path
	load_profile()

func load_profile() -> void:
	prayer_session += 1
	prayer_slot_changed = false
	material_inventory.clear()
	ability_inventory.clear()
	settled_runs.clear()
	recipe_states.clear()
	for id in MATERIALS.inventory_ids():
		material_inventory[id] = int(save.get_value(SAVE_SECTION_MATERIAL, String(id), 0))
	for id in ABILITIES.ids():
		ability_inventory[id] = 0
	_migrate_collision_items()
	if save.has_section(SAVE_SECTION_ABILITY):
		for id in save.get_section_keys(SAVE_SECTION_ABILITY):
			if not CATALOG.item(id).is_empty():
				ability_inventory[id] = maxi(0, int(save.get_value(SAVE_SECTION_ABILITY, id, 0)))
	settled_runs = save.get_value(SAVE_SECTION_SETTLED, "ids", []).duplicate()
	recipe_states = save.get_value(SAVE_SECTION_RECIPES, "states", {}).duplicate(true)
	current_tier = 2
	workshop = {"pity":[0,0,0], "discoveries":{}, "blueprints":{}, "general":{}, "residue":{},
		"seed":0, "next_sequence":1, "receipt":{}, "favorite":"", "tracked":""}
	var stored: Dictionary = save.get_value("workshop", "state", {})
	for key in workshop:
		if stored.has(key) and typeof(stored[key]) == typeof(workshop[key]):
			workshop[key] = stored[key]
	workshop = workshop.duplicate(true)
	if not stored.has("seed"):
		workshop.seed = int(save.get_value("profile", "workshop_seed", save.encode_to_text().hash()))
	save.set_value("profile", "workshop_seed", workshop.seed)
	if workshop.pity.size() != 3:
		workshop.pity = [0,0,0]
	for index in 3:
		workshop.pity[index] = clampi(int(workshop.pity[index]), 0, 3)
	workshop.next_sequence = maxi(1, int(workshop.next_sequence))
	if not stored.has("discoveries"):
		_migrate_discoveries()
	_migrate_collision_recipe()
	_retire_homing_rune()
	_refund_retired_skill(QUALITY_SKILLS.RETIRED_LAMP,{"fire_powder":5,"copper_filings":3})
	_refund_retired_skill(QUALITY_SKILLS.RETIRED_WEIR,{"dew":5,"poison_sac":3})
	_refund_retired_skill(QUALITY_SKILLS.RETIRED_BLADE,{"earth_core":6,"copper_filings":3})
	_refund_retired_skill(QUALITY_SKILLS.RETIRED_WAX,{"magic_shard":7,"shell_lime":3})
	# V0.2.26 showed one of each by default until the first successful brew.
	# Materialize that implicit inventory once, before a new profile gets its formula version.
	if not _future_save(save) and not save.has_section_key("quality_skills", "potions"):
		var legacy := 1 if save.get_value("quality_skills", "formula_version", 0) == 1 else 0
		save.set_value("quality_skills", "potions", {"shape":legacy, "mechanism":legacy, "trigger":legacy})
	_migrate_formulas()
	_migrate_quality_skills()
	refresh_prayers()

func _refund_retired_skill(retired: String, cost: Dictionary) -> void:
	if _future_save(save):
		return
	# Return the original recipe once per unspent bottle. Active runs already
	# paid for their copies and are handled separately by QualityBattle.
	var current := int(save.get_value("quality_skills","version",0)) >= QUALITY_SAVE_VERSION
	var key := "stock" if current else "levels"
	var inventory: Variant = save.get_value("quality_skills",key,{})
	if not inventory is Dictionary or not inventory.has(retired):
		return
	var units: int = inventory[retired] if inventory[retired] is int else 0
	if not current:
		units = mini(units,5)
	var clean: Dictionary = inventory.duplicate()
	clean.erase(retired)
	save.set_value("quality_skills",key,clean)
	if units > 0:
		for material in cost:
			material_inventory[material] = material_count(material) + int(cost[material]) * units
			save.set_value(SAVE_SECTION_MATERIAL,material,material_inventory[material])
	var loadout: Variant = save.get_value("quality_skills","loadout",[])
	if (loadout is Array or loadout is PackedStringArray) and retired in loadout:
		var keep := Array(loadout)
		keep.erase(retired)
		save.set_value("quality_skills","loadout",keep)

# Rename unspent bottles and the parallel talent ledgers exactly once. Keep
# unknown keys intact in case a newer build owns them. Never mint spent items.
func _migrate_formulas() -> void:
	if _future_save(save) or int(save.get_value("quality_skills","formula_version",0)) >= FORMULA_VERSION:
		return
	for key: String in ["stock","levels","pity","crafted"]:
		var raw: Variant = save.get_value("quality_skills",key,{})
		if raw is Dictionary and not raw.is_empty():
			save.set_value("quality_skills",key,_rekey_skills(raw,key))
	for pair: Array in [["quality_skills","loadout"], ["entry","skill_copies"]]:
		var bottles: Variant = save.get_value(pair[0],pair[1],[])
		if (bottles is Array or bottles is PackedStringArray) and not bottles.is_empty():
			var migrated := []
			for bottle in bottles:
				migrated.append(_formula_id(bottle) if bottle is String or bottle is StringName else bottle)
			save.set_value(pair[0],pair[1],migrated)
	var starter: Variant = save.get_value("trial","starter","")
	if starter is String and not starter.is_empty():
		save.set_value("trial","starter",_formula_id(starter))
	var ledger: Dictionary = save.get_value("star_workshop","state",{}).duplicate(true)
	if not ledger.is_empty():
		for key: String in ["personal","gifted","samples","incubated"]:
			if ledger.get(key) is Dictionary:
				ledger[key] = _rekey_skills(ledger[key],key)
		for pair: Array in [["incubator","skill"],["entry","bounty"]]:
			if ledger.get(pair[0],{}).get(pair[1]) is String:
				ledger[pair[0]][pair[1]] = _formula_id(ledger[pair[0]][pair[1]])
		for key: String in ["offers","boosted"]:
			var offers: Array = []
			for old in ledger.get(key,[]):
				var base := QUALITY_SKILLS.base_id(_formula_id(str(old)))
				if base != "" and base not in offers:
					offers.append(base)
			ledger[key] = offers
		save.set_value("star_workshop","state",ledger)
	var draft: Dictionary = save.get_value("star_workshop","draft",{}).duplicate(true)
	if draft.has("fixed_host"):
		draft.fixed_host = _formula_id(draft.fixed_host)
		save.set_value("star_workshop","draft",draft)
	var receipt: Dictionary = save.get_value("quality_skills","receipt",{}).duplicate(true)
	if receipt.get("skill") is String:
		receipt.skill = _formula_id(receipt.skill)
		save.set_value("quality_skills","receipt",receipt)
	save.set_value("quality_skills","formula_version",FORMULA_VERSION)

static func _formula_id(id: String) -> String:
	var current := QUALITY_SKILLS.migrate_id(id)
	return current if current != "" else id

static func _rekey_skills(raw: Dictionary, key: String) -> Dictionary:
	var result := {}
	for old in raw:
		var id := _formula_id(str(old))
		if key == "crafted":
			result[id] = raw[old] == true or result.get(id,false)
		elif raw[old] is int and raw[old] > 0:
			if key == "pity" and QUALITY_SKILLS.SKILLS.has(id):
				id = QUALITY_SKILLS.base_id(id)
				result[id] = mini(3,int(result.get(id,0)) + int(raw[old]))
			else:
				# Cap each legacy rank before combining aliases. Two former
				# level-five skills must keep all ten bottles after a merge.
				var units := mini(int(raw[old]),5) if key == "levels" else int(raw[old])
				result[id] = int(result.get(id,0)) + units
	return result

func _migrate_quality_skills() -> void:
	if _future_save(save) or int(save.get_value("quality_skills", "version", 0)) >= QUALITY_SAVE_VERSION:
		return
	# The old profile always granted a needle, including before the first brew.
	var levels := {"sk_soul_needle": 1}
	var old: Variant = save.get_value("quality_skills", "levels", {})
	if old is Dictionary:
		for id in QUALITY_SKILLS.ids():
			var rank: Variant = old.get(id, 0)
			if rank is int and rank > 0:
				levels[id] = rank
	if not save.has_section_key("quality_skills", "levels") and _legacy_salt_credit():
		levels["sk_fireball"] = 1
	if not save.has_section_key("quality_skills", "crafted"):
		_migrate_crafted_skills(levels)
	save.set_value("quality_skills", "stock", levels)
	if old is Dictionary and not old.has("sk_soul_needle"):
		var provenance: Dictionary = save.get_value("star_workshop","state",{}).duplicate(true)
		provenance.gifted = {"sk_soul_needle":1}
		save.set_value("star_workshop","state",provenance)
	if save.has_section_key("quality_skills", "levels"):
		save.erase_section_key("quality_skills", "levels")
	var stored: Variant = save.get_value("quality_skills", "loadout", ["sk_soul_needle"])
	if not save.has_section_key("quality_skills", "loadout"):
		save.set_value("quality_skills", "loadout", stored)
	var clean := quality_loadout()
	if not (stored is Array and stored == clean) and not save.has_section_key("quality_skills", "migration"):
		var notes := PackedStringArray()
		var accepted := []
		if stored is Array or stored is PackedStringArray:
			for raw in stored:
				var id := str(raw)
				if accepted.has(id):
					notes.append("重复 · " + QUALITY_SKILLS.title(id))
				elif not levels.has(id):
					notes.append("无库存 · " + id)
				elif accepted.size() >= QUALITY_SKILL_LIMIT:
					notes.append("保留在仓库 · " + QUALITY_SKILLS.title(id))
				else:
					accepted.append(id)
		save.set_value("quality_skills","migration",{"original":stored,"notes":notes})
	save.set_value("quality_skills", "loadout", clean)
	save.set_value("quality_skills", "version", QUALITY_SAVE_VERSION)

func _legacy_salt_credit() -> bool:
	if recipe_state("recipe_burst") != RECIPE_STATE_FOUND:
		return false
	var record: Dictionary = workshop.discoveries.get("recipe_burst", {})
	var note := String(record.get("last", ""))
	if note.ends_with("×1") or note == "旧档已发现":
		return true
	for key in ability_inventory:
		if String(key).get_slice("~", 0) == "burst" and ability_count(key) > 0:
			return true
	return false

func _migrate_crafted_skills(levels: Dictionary) -> void:
	var crafted := {}
	var receipt: Dictionary = save.get_value("quality_skills", "receipt", {})
	for id: String in levels:
		# These two level-one skills could be given to a player without a successful brew.
		var granted := id == "sk_soul_needle" or (id == "sk_fireball" and _legacy_salt_credit())
		var confirmed: bool = receipt.get("learned", false) and receipt.get("skill", "") == id
		if not granted or levels[id] > 1 or confirmed:
			crafted[id] = true
	save.set_value("quality_skills", "crafted", crafted)

static func _replacement_item(key: String) -> String:
	if key.get_slice("~", 0) == "collision":
		return "reversal" + key.trim_prefix("collision")
	return key

func _migrate_collision_items() -> void:
	if save.has_section(SAVE_SECTION_ABILITY):
		for key in save.get_section_keys(SAVE_SECTION_ABILITY):
			var replacement := _replacement_item(key)
			if replacement == key or CATALOG.item(replacement).is_empty():
				continue
			var stock := maxi(0, int(save.get_value(SAVE_SECTION_ABILITY, replacement, 0)))
			stock += maxi(0, int(save.get_value(SAVE_SECTION_ABILITY, key)))
			save.set_value(SAVE_SECTION_ABILITY, replacement, stock)
			save.erase_section_key(SAVE_SECTION_ABILITY, key)
	if save.has_section_key("entry", "ability_id"):
		var legacy := String(save.get_value("entry", "ability_id"))
		var replacement := _replacement_item(legacy)
		if legacy != replacement:
			save.set_value("entry", "ability_id", replacement)
	if save.has_section_key("entry", "items"):
		var items: Array = save.get_value("entry", "items").duplicate()
		for i in items.size():
			items[i] = _replacement_item(String(items[i]))
		if items != save.get_value("entry", "items"):
			save.set_value("entry", "items", items)

func _migrate_collision_recipe() -> void:
	var old_id := "recipe_collision"
	var new_id := "recipe_reversal"
	if workshop.discoveries.has(old_id):
		var record: Dictionary = workshop.discoveries[old_id]
		record.last = String(record.get("last", "")).replace("冲撞符文", "折返符文")
		if not workshop.discoveries.has(new_id):
			workshop.discoveries[new_id] = record
		workshop.discoveries.erase(old_id)
	if recipe_states.has(old_id):
		if not recipe_states.has(new_id) or recipe_state(old_id) == RECIPE_STATE_FOUND:
			recipe_states[new_id] = recipe_states[old_id]
		recipe_states.erase(old_id)
	for field in ["favorite", "tracked"]:
		if workshop[field] == old_id:
			workshop[field] = new_id
	var result: Dictionary = workshop.receipt.get("result", {})
	if result.get("recipe_id", "") == old_id:
		result.recipe_id = new_id
		result.ability_id = _replacement_item(String(result.get("ability_id", "")))
		result.message = String(result.get("message", "")).replace("冲撞符文", "折返符文")
	# This pair now has a dedicated recipe and no longer produces a general item.
	workshop.general.erase("spirit+water")

func _retire_homing_rune() -> void:
	# Update both halves in the same ConfigFile, even when a menu reloads it before writing to disk.
	var count := 0
	if save.has_section(SAVE_SECTION_ABILITY):
		for key in save.get_section_keys(SAVE_SECTION_ABILITY):
			if key.get_slice("~", 0) == "homing":
				count += maxi(0, int(save.get_value(SAVE_SECTION_ABILITY, key)))
				save.erase_section_key(SAVE_SECTION_ABILITY, key)
	if count > 0:
		for material in ["magic_shard", "wind_crystal"]:
			material_inventory[material] = material_count(material) + count
			save.set_value(SAVE_SECTION_MATERIAL, material, material_inventory[material])
	workshop.discoveries.erase("recipe_homing")
	for field in ["favorite", "tracked"]:
		if workshop[field] == "recipe_homing":
			workshop[field] = ""
	if workshop.receipt.get("result", {}).get("recipe_id", "") == "recipe_homing":
		workshop.receipt = {}
	for alias in ["recipe_homing", "homing", "dew+magic_shard+wind_crystal"]:
		recipe_states.erase(alias)

func _migrate_discoveries() -> void:
	for r in LEGACY_RECIPES.all():
		var aliases := [r.recipe_id, r.ability_id, LEGACY_RECIPES.combo_key(r.inputs)]
		if r.has("legacy_inputs"):
			aliases.append(LEGACY_RECIPES.combo_key(r.legacy_inputs))
		for alias in aliases:
			if recipe_state(alias) == RECIPE_STATE_FOUND:
				workshop.discoveries[r.recipe_id] = {"version":2, "last":"旧档已发现"}
				mark_recipe_found(r.recipe_id)
				break

# A prayer can also be managed outside a draft. Check the revision of the
# same slot before touching its attachments or making a new reservation.
static func prayer_disk_version(path: String) -> String:
	if path.is_empty():
		return "memory"
	if not FileAccess.file_exists(path):
		return "absent"
	return FileAccess.get_sha256(path)

func prayer_revision() -> String:
	if prayer_slot_changed:
		return ""
	var current := prayer_disk_version(save_path)
	if current.is_empty() or current != save.get_meta(PRAYER_REVISION,current):
		prayer_slot_changed = true
		return ""
	return current

func save_profile() -> bool:
	if save.has_section("prayer_skills") and prayer_revision().is_empty():
		last_error = ERR_BUSY
		return false
	for id in material_inventory:
		save.set_value(SAVE_SECTION_MATERIAL, String(id), int(material_inventory[id]))
	for id in ability_inventory:
		save.set_value(SAVE_SECTION_ABILITY, String(id), int(ability_inventory[id]))
	save.set_value(SAVE_SECTION_SETTLED, "ids", settled_runs)
	save.set_value(SAVE_SECTION_RECIPES, "states", recipe_states)
	save.set_value(SAVE_SECTION_RECIPES, "tier", current_tier)
	save.set_value("workshop", "state", workshop.duplicate(true))
	last_error = write_save(save, save_path)
	return last_error == OK

# 空路径用于内存测试；实际游戏统一经此写盘，避免切场景丢失工房产出。
static func write_save(data: ConfigFile, path: String) -> Error:
	if _future_save(data):
		return ERR_FILE_UNRECOGNIZED
	if not data.has_section_key("profile", "workshop_seed"):
		data.set_value("profile", "workshop_seed", randi())
	data.set_value("profile", "schema_version", 2)
	if path.is_empty():
		return OK
	# Static menu/field saves also share this ConfigFile. A fresh ordinary
	# New Game intentionally has neither this section nor an old revision.
	var attached := data.has_section("prayer_skills")
	if attached and data.has_meta(PRAYER_REVISION):
		var expected: String = data.get_meta(PRAYER_REVISION)
		if expected.is_empty() or expected != prayer_disk_version(path):
			return ERR_BUSY
	var temporary := path + ".tmp"
	var err := data.save(temporary)
	if err != OK:
		return err
	if FileAccess.file_exists(path):
		err = DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".bak"))
		if err != OK:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
			return err
	# Bind the digest of our own temporary, not a later writer's replacement.
	var observed := attached or data.has_meta(PRAYER_REVISION)
	var revision := FileAccess.get_sha256(temporary) if observed else ""
	err = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
	elif observed:
		data.set_meta(PRAYER_REVISION,revision)
	return err

static func load_save(data: ConfigFile, path: String) -> Error:
	var err := data.load(path)
	if err == OK:
		return _prepare_loaded_config(data,path)
	# 文件缺失但备份仍在时同样可恢复；不会把坏文件当作新档覆盖。
	var backup := ConfigFile.new()
	if backup.load(path + ".bak") == OK:
		if _future_save(backup):
			return ERR_FILE_UNRECOGNIZED
		var recovered := DirAccess.copy_absolute(ProjectSettings.globalize_path(path + ".bak"), ProjectSettings.globalize_path(path))
		if recovered != OK:
			return recovered
		data.clear()
		var parsed := data.parse(backup.encode_to_text())
		return _prepare_loaded_config(data,path) if parsed == OK else parsed
	return err

# An old file may be opened or closed many times before its first V2 write.
# Derive its first seed from the untouched file contents, before menus mutate it.
static func _future_save(data: ConfigFile) -> bool:
	var star_version: Variant = data.get_value("talents","star_version",0)
	var prayer_version: Variant = data.get_value("prayer_skills","v",0)
	if not prayer_version is int or prayer_version not in [0,1]:
		return true
	return int(data.get_value("quality_skills","formula_version",0)) > FORMULA_VERSION or not star_version is int or star_version not in [0,1] or int(data.get_value("profile","schema_version",0)) > 2 or int(data.get_value("quality_skills","version",0)) > QUALITY_SAVE_VERSION

static func _prepare_loaded_config(data: ConfigFile, path: String) -> Error:
	if _future_save(data):
		return ERR_FILE_UNRECOGNIZED
	var old_version := int(data.get_value("quality_skills", "version", 0))
	var digest := FileAccess.get_sha256(path)
	data.set_meta(PRAYER_REVISION,digest)
	if old_version < QUALITY_SAVE_VERSION:
		var source := ProjectSettings.globalize_path(path)
		if digest.is_empty():
			return ERR_CANT_OPEN
		var archive := "%s.before_quality_v%d.%s.bak" % [source, old_version + 1, digest.left(16)]
		if not FileAccess.file_exists(archive) or FileAccess.get_sha256(archive) != digest:
			var tmp := archive + ".tmp"
			var copied := DirAccess.copy_absolute(source,tmp)
			if copied != OK:
				return copied
			if FileAccess.get_sha256(tmp) != digest:
				return ERR_FILE_CORRUPT
			var moved := DirAccess.rename_absolute(tmp,archive)
			if moved != OK:
				return moved
	if not data.has_section_key("profile", "workshop_seed"):
		data.set_value("profile", "workshop_seed", data.encode_to_text().hash())
	return OK

func snapshot() -> Dictionary:
	return {
		"config": save.encode_to_text(),
		"materials": material_inventory.duplicate(true),
		"abilities": ability_inventory.duplicate(true),
		"settled": settled_runs.duplicate(),
		"recipes": recipe_states.duplicate(true),
		"tier": current_tier,
		"workshop": workshop.duplicate(true),
	}

func restore(state: Dictionary, bind_resources := true) -> void:
	save.clear()
	save.parse(String(state.config))
	material_inventory = state.materials.duplicate(true)
	ability_inventory = state.abilities.duplicate(true)
	settled_runs = state.settled.duplicate()
	recipe_states = state.recipes.duplicate(true)
	current_tier = int(state.tier)
	workshop = state.workshop.duplicate(true)
	if bind_resources:
		refresh_prayers()

# 调用方先验证并初始化目标场景，再提交。相同入场号重试不重复扣库存。
func commit_entry_ability(ability_id: String, level_id: String, entry_id: String) -> bool:
	return commit_entry_items([] if ability_id == ABILITIES.ABILITY_INITIAL else [ability_id], level_id, entry_id)

# A different destination cannot silently replace earned star-workshop benefits.
# The entry screen first settles this checkpoint through the real field scene.
func pending_star_return() -> Dictionary:
	var previous: Variant = save.get_value("quality_run","active",{})
	if not previous is Dictionary or previous.is_empty():
		return {}
	var old_id := str(previous.get("run_id",""))
	if old_id.is_empty() or old_id != str(save.get_value("entry","last_id","")) or has_settled(old_id):
		return {}
	var old_ranks: Variant = save.get_value("talents","ranks",{})
	var needs_migration: bool = int(save.get_value("talents","star_version",0)) == 0 and old_ranks is Dictionary and not old_ranks.is_empty()
	var receipt: Dictionary = save.get_value("talents","migration_receipt",{})
	if needs_migration or receipt.get("run_id","") == old_id:
		return previous
	var old_state: Dictionary = previous.get("state",{})
	var star: Dictionary = old_state.get("talent_run",{})
	var active_ranks: Dictionary = star.get("ranks",{})
	return previous if not active_ranks.is_empty() else {}

func commit_entry_items(items: Array, level_id: String, entry_id: String, quality_entry: Dictionary = {}) -> bool:
	if level_id.is_empty() or entry_id.is_empty() or items.size() > ENTRY_ITEM_LIMIT:
		last_error = ERR_INVALID_PARAMETER
		return false
	var counts := {}
	var item_keys: Array[String] = []
	for value in items:
		if not (value is String or value is StringName):
			last_error = ERR_INVALID_PARAMETER
			return false
		var key := String(value)
		if CATALOG.item(key).is_empty():
			last_error = ERR_INVALID_PARAMETER
			return false
		counts[key] = int(counts.get(key, 0)) + 1
		item_keys.append(key)
	var planned: Array = []
	if not quality_entry.is_empty():
		var state: Variant = quality_entry.get("state")
		if quality_entry.get("run_id") != entry_id or quality_entry.get("entry_level") != level_id \
				or quality_entry.get("scene_level") != level_id or not state is Dictionary \
				or state.get("run_id") != entry_id or not state.get("quality_battle") is Dictionary \
				or not state.quality_battle.get("planned") is Array:
			last_error = ERR_INVALID_PARAMETER
			return false
		planned = state.quality_battle.planned
	if String(save.get_value("entry", "last_id", "")) == entry_id:
		var legacy := String(save.get_value("entry", "ability_id", "initial"))
		var saved: Array = save.get_value("entry", "items", [] if legacy == "initial" else [legacy])
		var same := saved == item_keys and String(save.get_value("entry", "level_id", "")) == level_id
		if not quality_entry.is_empty():
			same = same and save.has_section_key("entry", "skill_copies") and save.get_value("entry", "skill_copies") == planned
		last_error = OK if same else ERR_INVALID_PARAMETER
		return same
	if not pending_star_return().is_empty():
		last_error = ERR_BUSY
		return false
	for key in counts:
		if ability_count(key) < counts[key]:
			last_error = ERR_UNAVAILABLE
			return false
	var before := snapshot()
	if not quality_entry.is_empty():
		var workshop_talents = preload("res://scripts/alchemy/workshop_talents.gd")
		var preparation: Dictionary = workshop_talents.prepare_entry(self,level_id,planned)
		var advertised: Dictionary = quality_entry.state.get("talent_run",{}).get("prep",preparation)
		if not preparation.ok or preparation != advertised or has_settled(entry_id) or not reserve_quality_skills(planned):
			last_error = ERR_UNAVAILABLE
			return false
		workshop_talents.accept_entry(self,entry_id,planned,preparation)
		save.set_value("entry", "skill_copies", planned.duplicate())
		save.set_value("quality_run", "active", quality_entry.duplicate(true))
	elif save.has_section_key("entry", "skill_copies"):
		save.erase_section_key("entry", "skill_copies")
	for key in counts:
		ability_inventory[key] = ability_count(key) - counts[key]
	save.set_value("entry", "last_id", entry_id)
	save.set_value("entry", "items", item_keys)
	save.set_value("entry", "level_id", level_id)
	var residue: Dictionary = workshop.residue
	if residue.get("state","") == "wall":
		residue.state = "bound"
		residue.run_id = entry_id
	else:
		workshop.residue = {}
	if save_profile():
		return true
	restore(before)
	return false

# ---- 素材库存 ----
func refresh_prayers() -> void:
	if save.has_section("prayer_skills"):
		missing_prayers = load("res://scripts/ai/prayer/archive.gd").refresh(self)
	else:
		QUALITY_SKILLS.bind_rows(self,{})
		missing_prayers.clear()

# Preserve the ordinary catalog order and append this profile's usable
# creations. Discovery and generation pools still enumerate native IDs.
func quality_inventory_ids() -> Array:
	var stock := quality_skill_stock()
	var result := QUALITY_SKILLS.ids().filter(func(id): return stock.has(id))
	for id in stock:
		if id is String and id.begins_with("pr1_") and QUALITY_SKILLS.available(id,self):
			result.append(id)
	return result

func has_crafted_skill(id: String) -> bool:
	if id.begins_with("pr1_"):
		return QUALITY_SKILLS.available(id,self)
	var crafted: Dictionary = save.get_value("quality_skills", "crafted", {})
	return crafted.get(id, false) == true

func record_crafted_skill(id: String) -> void:
	if id.begins_with("pr1_"):
		if not QUALITY_SKILLS.available(id,self):
			return
		# Discover the actual rolled formula once. No ordinary bottle is awarded.
		id = QUALITY_SKILLS.action_id(id)
	var crafted: Dictionary = save.get_value("quality_skills", "crafted", {}).duplicate()
	crafted[id] = true
	save.set_value("quality_skills", "crafted", crafted)

func quality_skill_stock() -> Dictionary:
	var stock := {}
	var stored: Variant = save.get_value("quality_skills", "stock", {})
	if stored is Dictionary:
		for id in QUALITY_SKILLS.ids():
			var units: Variant = stored.get(id, 0)
			if units is int and units > 0:
				stock[id] = units
	if save.has_section("prayer_skills"):
		load("res://scripts/ai/prayer/archive.gd").merge_stock(self,stock)
	return stock

func write_quality_stock(stock: Dictionary) -> void:
	if save.has_section("prayer_skills"):
		load("res://scripts/ai/prayer/archive.gd").write_stock(self,stock)
	else:
		save.set_value("quality_skills", "stock", stock)

# Compatibility view for older consumers of the combat API.
func quality_skill_levels() -> Dictionary:
	var base_ranks := {}
	for id in quality_skill_stock():
		base_ranks[id] = 1
	return base_ranks

func quality_loadout() -> Array:
	var stock := quality_skill_stock()
	var ordered := []
	var stored: Variant = save.get_value("quality_skills", "loadout", [])
	if stored is Array or stored is PackedStringArray:
		for key in stored:
			if (key is String or key is StringName) and stock.has(String(key)) and not QUALITY_SKILLS.in_roster(ordered,String(key)):
				ordered.append(String(key))
			if ordered.size() == QUALITY_SKILL_LIMIT:
				break
	return ordered

func missing_quality_skills() -> PackedStringArray:
	var missing := PackedStringArray()
	var stored: Variant = save.get_value("quality_skills", "loadout", [])
	if stored is Array or stored is PackedStringArray:
		var stock := quality_skill_stock()
		for key in stored:
			if key is String or key is StringName:
				var id := String(key)
				if not stock.has(id) and (id in QUALITY_SKILLS.SKILLS or id.begins_with("pr1_")) and not missing.has(id):
					missing.append(id)
	return missing

func _can_pack_skills(ordered: Array, stock: Dictionary) -> bool:
	if ordered.size() > QUALITY_SKILL_LIMIT:
		return false
	var seen := []
	for key in ordered:
		if not (key is String or key is StringName) or not stock.has(String(key)) or QUALITY_SKILLS.in_roster(seen,String(key)):
			return false
		seen.append(String(key))
	return true

func can_pack_skills(ordered: Array) -> bool:
	return _can_pack_skills(ordered, quality_skill_stock())

# 只供新建的候选战斗场景使用。commit_entry_items 同时落盘预设、库存和检查点。
func stage_gate_loadout(ordered: Array) -> bool:
	if save.has_section("prayer_skills") and prayer_revision().is_empty():
		return false
	if not can_pack_skills(ordered):
		return false
	save.set_value("quality_skills", "loadout", Array(PackedStringArray(ordered)))
	save.set_value("star_workshop", "draft", {})
	return true

func set_quality_loadout(ordered: Array) -> bool:
	if save.has_section("prayer_skills"):
		if prayer_revision().is_empty():
			return false
		refresh_prayers()
	if not can_pack_skills(ordered):
		return false
	if ordered == quality_loadout():
		return true
	var before := snapshot()
	save.set_value("quality_skills", "loadout", Array(PackedStringArray(ordered)))
	if save_profile():
		return true
	restore(before)
	return false

# The caller saves the copy deduction together with the new run checkpoint.
func reserve_quality_skills(ids: Array) -> bool:
	if save.has_section("prayer_skills"):
		if prayer_revision().is_empty():
			return false
		refresh_prayers()
	var stock := quality_skill_stock()
	if not _can_pack_skills(ids, stock):
		return false
	for key in ids:
		var id := String(key)
		stock[id] -= 1
		if stock[id] == 0:
			stock.erase(id)
	write_quality_stock(stock)
	save.set_value("quality_skills", "loadout", quality_loadout())
	return true

func tracked_quality_material() -> String:
	var id := String(save.get_value("quality_skills", "tracked_material", ""))
	return id if id in MATERIALS.ids() and id != "ember_core" else ""

func set_tracked_quality_material(id: String) -> bool:
	if id != "" and (id not in MATERIALS.ids() or id == "ember_core"):
		return false
	if id == tracked_quality_material():
		return true
	var before := snapshot()
	save.set_value("quality_skills", "tracked_material", id)
	if save_profile():
		return true
	restore(before)
	return false

func material_count(material_id: String) -> int:
	return int(material_inventory.get(material_id, 0))

func has_materials(inputs: Dictionary) -> bool:
	for id in inputs:
		if material_count(id) < int(inputs[id]):
			return false
	return true

# ---- 能力库存 ----
func ability_count(ability_id: String) -> int:
	return int(ability_inventory.get(ability_id, 0))

# ---- 配方发现状态（讨论版第7章）----
func recipe_state(recipe_id: String) -> String:
	return String(recipe_states.get(recipe_id, RECIPE_STATE_UNKNOWN))

func mark_recipe_found(recipe_id: String) -> void:
	recipe_states[recipe_id] = RECIPE_STATE_FOUND

func mark_recipe_failed(recipe_id: String) -> void:
	# 已发现的配方不会被覆盖为失败
	if recipe_state(recipe_id) != RECIPE_STATE_FOUND:
		recipe_states[recipe_id] = RECIPE_STATE_FAILED

# V1 调用仍能读取接口；阶段升级不再增加投料槽。
func tier_limit() -> int:
	return 2

func set_tier(_tier: int) -> void:
	current_tier = 2

# ---- 结算幂等 ----
func has_settled(run_id: String) -> bool:
	return settled_runs.has(run_id)

func mark_settled(run_id: String) -> void:
	if not settled_runs.has(run_id):
		settled_runs.append(run_id)
		if settled_runs.size() > 200:  # 防止无限增长
			settled_runs.pop_front()

# 合并结算数据到永久素材库存（幂等由调用方保证，本函数只做加法）
func commit_run_materials(run_id: String, summary: Dictionary) -> bool:
	if has_settled(run_id):
		return false
	for id in summary:
		material_inventory[id] = material_count(id) + int(summary[id])
	var residue: Dictionary = workshop.residue
	if residue.get("state","") == "bound" and residue.get("run_id","") == run_id:
		workshop.residue = {}
		for id in summary:
			if int(summary[id]) > 0 and MATERIALS.by_id(id).get("tag", "") == residue.tag:
				workshop.residue = {"state":"ready", "tag":residue.tag, "run_id":run_id}
				break
	mark_settled(run_id)
	return true

# 炼制事务：扣除输入材料 + 增加能力库存（原子，失败不扣料）
func commit_craft_transaction(inputs: Dictionary, ability_id: String, output_amount: int) -> bool:
	if CATALOG.item(ability_id).is_empty() or not has_materials(inputs):
		return false
	if output_amount <= 0:
		return false
	for id in inputs:
		material_inventory[id] = material_count(id) - int(inputs[id])
	ability_inventory[ability_id] = ability_count(ability_id) + output_amount
	return true

# 入场消耗能力（失败不扣）
func consume_ability(ability_id: String) -> bool:
	if ability_id == ABILITIES.ABILITY_INITIAL:
		return true
	if ability_count(ability_id) <= 0:
		return false
	ability_inventory[ability_id] = ability_count(ability_id) - 1
	return true
