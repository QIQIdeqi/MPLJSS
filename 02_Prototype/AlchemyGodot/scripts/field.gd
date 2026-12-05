extends Node2D

const FIELD_ENEMY := preload("res://scripts/field_enemy.gd")
const ENEMY_WAVES := preload("res://levels/enemy_wave_table.gd")
const ENEMY_ROW := preload("res://levels/enemy_spawn_row.gd")
const DROPS := [preload("res://art/coin.png"), preload("res://art/xp.png")]
const HD_BATTLE := preload("res://scripts/hd_battle_view.gd")
const HD_VILLAGE := preload("res://scripts/hd_village_view.gd")
const COTTAGE := preload("res://scripts/cottage_interior.gd")
const TOWN_PANEL := preload("res://scripts/village_dialogue_panel.gd")
const VILLAGE_LAYOUT := preload("res://scripts/village_v2_gameplay_runtime.gd")
var TOWN_DIALOGUES := [
	preload("res://data/dialogue/v01.tres"), preload("res://data/dialogue/v02.tres"),
	preload("res://data/dialogue/v03.tres"), preload("res://data/dialogue/v04.tres"),
]
var TOWN_SOLDIER := preload("res://data/dialogue/soldier.tres")
const TOWN_SOLDIER_RADIUS := 36.0
const BREW := preload("res://scenes/brew.tscn")
const BOSS := preload("res://scenes/boss_arena.tscn")
const FX := preload("res://scripts/battle_fx.gd")
const SKILL_FX := preload("res://scripts/skill_fx.gd")
const HAZARD_INK := preload("res://scripts/fx/hazard_ground_ink.gd")
const SKILL_AREA_CANVAS := preload("res://scripts/fx/skill_area_canvas.gd")
const V2_SKILL_FX := preload("res://scripts/v2_skill_fx.gd")
const EXPANSION_FX := preload("res://scripts/skill_expansion_fx.gd")
const NEW_SKILL_FX := preload("res://scripts/eleven_skill_fx.gd")
const COMBO_FX_CANVAS := preload("res://scripts/combo_fx_canvas.gd")
const SKILLS := preload("res://data/skills/skill_data.gd")
const SKILL_MOBILITY := preload("res://scripts/skills/skill_mobility.gd")
const INDEPENDENT_MOVEMENT := preload("res://scripts/skills/skill_independent_movement.gd")
const INDEPENDENT_FIELD := preload("res://scripts/skills/skill_independent_field.gd")
const INDEPENDENT_GUARD := preload("res://scripts/skills/skill_independent_guard.gd")
const STAR_RECIPES := preload("res://scripts/skills/star_recipe_combat.gd")
const CRYSTAL_RECIPES := preload("res://scripts/skills/crystal_recipe_combat.gd")
const AETHER_RECIPES := preload("res://scripts/skills/aether_recipe_combat.gd")
const LEVEL_LAYOUT := preload("res://scripts/level_layout.gd")
const LEVEL_PRESET := preload("res://levels/preset.gd")
const INFINITE_LAYOUT := preload("res://scripts/infinite_field_layout.gd")
const QUICK_ALCHEMY := preload("res://scripts/run/quick_alchemy.gd")
const FIELD_EVENTS := preload("res://scripts/field_event_runtime.gd")
const ALCHEMY_SYSTEM := preload("res://scripts/alchemy/alchemy_system.gd")
const WORKSHOP_COMBAT := preload("res://scripts/alchemy/workshop_combat.gd")
const ALCHEMY_MANAGER := preload("res://scripts/alchemy/alchemy_manager.gd")
const UPGRADE_UI := preload("res://scenes/upgrade_ui.tscn")
const ENTRY_SELECT := preload("res://scenes/entry_select_ui.tscn")
const WORKBENCH := preload("res://scenes/workbench_ui.tscn")
const TALENT_TREE := preload("res://scenes/talent_tree_ui.tscn")
const TALENT_SERVICE := preload("res://scripts/talents/talent_service.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const DROP_TABLE := preload("res://data/materials/drop_table.gd")
const RECIPES := preload("res://data/materials/recipe_data.gd")
const NORMAL_LAYOUT := preload("res://levels/normal.tres")
const BOSS_LAYOUT := preload("res://levels/boss.tres")
var GATE := Vector2.ZERO
var village_layout: VILLAGE_LAYOUT
const PORTAL := LEVEL_PRESET.DEFAULT_PORTAL
const SPAWN := Vector2(640, 430)
const BOSS_SPAWN := Vector2(640, 450)
const MAP := LEVEL_PRESET.MAP_BOUNDS
const CAMERA_ZOOM := 1.45
const MAX_HP := 120.0

@export var combat := false
@export var enemy_config: ENEMY_WAVES
@export var field_seed: int = 0
@export_range(0, 600) var portal_open_seconds := 300.0
@export var save_path := "user://progress.cfg"
@export var level_id: StringName = &""
@export var layout_preset: LEVEL_PRESET
@export var spawn_position := SPAWN
@export var stage_is_boss := false
@onready var actors: Node2D = $Actors
@onready var player = $Actors/Lilita
@onready var status: Label = get_node_or_null("Interface/Status")
@onready var hint: Label = $Interface/Hint
@onready var boss_gate_hud: Control = get_node_or_null("Interface/BossGateHUD")
@onready var talent_button: Button = get_node_or_null("Interface/TalentButton")
@onready var music: AudioStreamPlayer = $Music

var rng := RandomNumberGenerator.new()
var tiles: Array = []
var enemies: Array[Dictionary] = []
var defeated_art: Dictionary[Node2D, Sprite2D] = {}
var pickups: Array[Dictionary] = []
var props: Array[Node2D] = []
var blocks: Array[StaticBody2D] = []
var run_time := 0.0
var until_spawn := 0.0
var spawn_wave := 0
var until_attack := 0.0
var hurt_cooldown := 0.0
var hp := MAX_HP
var xp := 0
var coins := 0
var level := 1
var kills := 0
var enemy_death_sound: AudioStreamPlayer
var enemy_hit_sound: AudioStreamPlayer
var hit_sound_cooldown := 0.0
var basic_projectiles: Array[Dictionary] = []
var fallback_skill_visuals: Array[Dictionary] = []
var inventory := [0, 0, 0, 0, 0, 0]
var brew
var alchemy_system: ALCHEMY_SYSTEM
var workshop_combat: WORKSHOP_COMBAT
var workshop_loadout: Array[WORKSHOP_COMBAT] = []
var skill_mobility: SKILL_MOBILITY
var independent_field: INDEPENDENT_FIELD
var independent_guard: INDEPENDENT_GUARD
var star_recipes := STAR_RECIPES.new()
var crystal_recipes := CRYSTAL_RECIPES.new()
var aether_recipes := AETHER_RECIPES.new()
var combo_fx_canvas: COMBO_FX_CANVAS
var village_alchemy  # 村庄场景的炼金管理器（入场选择用）
var upgrade_ui
var entry_select_ui
var workbench_ui
var talent_tree_ui
var talent_service: TALENT_SERVICE
var cottage := COTTAGE.new()
var village_view: HD_VILLAGE
@onready var town_panel: TOWN_PANEL = get_node_or_null("Interface/TownDialogue")
var active_dialogue: Resource
var town_candidate: StringName = &""
var town_challenger: StringName = &""
var town_challenger_time := 0.0
@onready var town_notice_label: Label = get_node_or_null("Interface/TownNotice")
var town_notice_time := 0.0
var town_soldier_near := false
var town_locked_notice := ""
var town_captain_post: StringName = &"V01"
var town_escape_guard := 0.0
var town_page := 0
var town_first_clear := false
var boss
var boss_death: Tween
var run_manager  # RunManager 本局素材账本 + 统一结算
var profile_store  # ProfileStore 永久库存
var material_drops: Array[Dictionary] = []  # 素材掉落实体 {"sprite", "material_id", "amount"}
var material_drop_float := 0.0
var pickup_notice := ""       # 短暂获得提示
var pickup_notice_time := 0.0
var effects: Node2D
var web_layer: Node2D
var web_shots: Array[Dictionary] = []
var spore_patches: Array[Dictionary] = []
var _next_hazard_id := 1
var camera: Camera2D
var hd_view: HD_BATTLE
var portal: Node2D
var portal_position := PORTAL
var portal_dialog: ConfirmationDialog
var portal_ready := false
var boss_gate_cut_seconds := 0.0
var boss_gate_cut_limit := 0
var boss_gate_cuts := 0
var boss_gate_opened_at := 0.0
var first_gate_prompt := false
var first_gate_confirm := false
var last_hp_loss_frame := -1
var upgrades_chosen := 0
var ended := false
var first_brew := false
var opening_supply_eligible := false
var save := ConfigFile.new()
var level_catalog: Resource
var stage_active := true
var startup_error := ""
var startup_complete := false
var incoming_run: Dictionary = {}
var entry_busy := false
var run_rewards_saved := false
var infinite_layout
var field_events: FIELD_EVENTS
var quick_alchemy: QUICK_ALCHEMY
var chunk_nodes: Dictionary = {}
var dormant_drops: Dictionary = {}
var last_stream_chunk := Vector2i(2147483647, 2147483647)

func is_infinite_field() -> bool:
	return combat and not stage_is_boss and layout_preset != null and layout_preset.infinite

func chunk_at(at: Vector2) -> Vector2i:
	var size := Vector2(layout_preset.chunk_size)
	return Vector2i(floori(at.x / size.x), floori(at.y / size.y))

func active_map_bounds() -> Rect2:
	return player.movement_bounds if is_infinite_field() else MAP

func stream_field(force := false) -> bool:
	if not is_infinite_field() or infinite_layout == null:
		return true
	var coordinate := chunk_at(player.position)
	if not force and coordinate == last_stream_chunk:
		return true
	var change: Dictionary = infinite_layout.update(player.position)
	if not String(change.error).is_empty():
		push_warning(change.error)
		return false
	last_stream_chunk = coordinate
	for coord: Vector2i in change.removed:
		store_chunk_drops(coord)
		if not chunk_nodes.has(coord):
			continue
		for node in chunk_nodes[coord].props + chunk_nodes[coord].blocks:
			node.get_parent().remove_child(node)
			node.queue_free()
		chunk_nodes.erase(coord)
	for coord: Vector2i in change.added:
		var nodes := {"props": [], "blocks": []}
		for item in change.added[coord].props:
			nodes.props.append(make_sprite(item.texture, item.position, item.size, item.foot_fraction))
			if item.collision != Vector2.ZERO:
				add_block(item.position, item.collision, item.texture.resource_path.get_file() == "crates.png")
				nodes.blocks.append(blocks.back())
		chunk_nodes[coord] = nodes
		restore_chunk_drops(coord)
	tiles.clear()
	props.clear()
	blocks.clear()
	for coord in change.chunks:
		tiles.append_array(change.chunks[coord].tiles)
		props.append_array(chunk_nodes[coord].props)
		blocks.append_array(chunk_nodes[coord].blocks)
	player.movement_bounds = change.bounds
	for entry in enemies:
		if not entry.boss:
			entry.body.travel_bounds = change.bounds.grow(-14.0)
	if is_instance_valid(hd_view):
		hd_view.rebuild()
	if field_events:
		field_events.sync()
	queue_redraw()
	return true

func store_chunk_drops(coord: Vector2i) -> void:
	var stored: Array = dormant_drops.get(coord, [])
	for i in range(pickups.size() - 1, -1, -1):
		var drop := pickups[i]
		if chunk_at(drop.sprite.position) == coord:
			stored.append({"position": drop.sprite.position, "kind": drop.kind, "origin_xp": drop.origin_xp})
			drop.sprite.queue_free()
			pickups.remove_at(i)
	for i in range(material_drops.size() - 1, -1, -1):
		var drop := material_drops[i]
		if chunk_at(drop.sprite.position) == coord:
			stored.append({"position": drop.sprite.position, "material_id": drop.material_id, "amount": drop.amount})
			drop.sprite.queue_free()
			material_drops.remove_at(i)
	if not stored.is_empty():
		dormant_drops[coord] = stored

func restore_chunk_drops(coord: Vector2i) -> void:
	for drop in dormant_drops.get(coord, []):
		if drop.has("kind"):
			add_pickup(drop.position, drop.kind, drop.origin_xp)
		else:
			spawn_material_drop(drop.position, drop.material_id, drop.amount, false)
	dormant_drops.erase(coord)

func props_by_chunk() -> Dictionary:
	var result := {}
	for coord in chunk_nodes:
		result[coord] = chunk_nodes[coord].props
	return result

func profile_path() -> String:
	return "" if OS.get_cmdline_user_args().has("--migration-test") else save_path

func _ready() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		var load_error := ProfileStore.load_save(save, save_path)
		if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
			startup_error = "存档读取失败，请保留存档并检查文件。"
	level_catalog = load("res://levels/catalog.tres")
	if level_id == &"":
		level_id = &"greyford_01" if combat else &"village_greyford"
	var definition = level_catalog.find_level(level_id) if level_catalog else null
	if definition:
		layout_preset = definition.layout
		enemy_config = definition.enemy_config
		spawn_position = definition.spawn_position
		stage_is_boss = definition.kind == 2
		if level_id == &"greyford_01":
			if definition.boss_gate_base_seconds >= 0.0:
				portal_open_seconds = definition.boss_gate_base_seconds
			boss_gate_cut_seconds = definition.boss_gate_event_cut_seconds
			boss_gate_cut_limit = definition.boss_gate_event_cut_limit
			if OS.get_cmdline_user_args().has("--greyford-gate-a"):
				portal_open_seconds = 135.0
				boss_gate_cut_seconds = 0.0
				boss_gate_cut_limit = 0
	if has_node("EntrySpawn"):
		$EntrySpawn.position = spawn_position
	player.position = spawn_position
	if not combat:
		# Sample the door after Lilita has moved on the same physics tick.
		player.process_physics_priority = process_physics_priority - 1
		village_layout = VILLAGE_LAYOUT.new()
		village_layout.setup_targets(self)
	$Interface.visible = stage_active
	setup_combat_canvas()
	if combat:
		var recover := QUICK_ALCHEMY.saved_receipt(save, RunConfig.entry_id)
		var settled: Array = save.get_value("settled_runs", "ids", [])
		if level_id == &"greyford_01" and incoming_run.is_empty() and recover.has("state") and not settled.has(RunConfig.entry_id):
			incoming_run = recover.state.duplicate(true)
			if not recover.selected.is_empty():
				incoming_run.quick_alchemy_pick = recover.selected
			field_seed = int(incoming_run.stage_seed)
		if field_seed == 0:
			rng.randomize()
		else:
			rng.seed = field_seed
		if not generate_field(stage_is_boss, rng.seed):
			startup_error = "关卡随机布局无法生成，请调整物件数量或密度。"
			stage_active = false
			return
		setup_enemy_hazards()
		enemy_death_sound = AudioStreamPlayer.new()
		enemy_death_sound.stream = preload("res://audio/S_EnemyDeath.wav")
		enemy_death_sound.volume_db = -16
		add_child(enemy_death_sound)
		enemy_hit_sound = AudioStreamPlayer.new()
		enemy_hit_sound.stream = preload("res://audio/S_EnemyHit.wav")
		enemy_hit_sound.volume_db = -13.0
		add_child(enemy_hit_sound)
		brew = BREW.instantiate()
		$Interface.add_child(brew)
		brew.attach(self)
		$Interface/CombatHUD.attach(self, MAP)
		brew.brew_settled.connect(on_brew_settled)
		var fallback: Array = [incoming_run.ability] if incoming_run.has("ability") else RunConfig.selected_items
		setup_combat_skills(incoming_run.get("items", fallback))
		# 本局素材账本 + 永久库存（V1.1 资源闭环）
		profile_store = ProfileStore.new()
		profile_store.setup(save, profile_path())
		run_manager = RunManager.new()
		run_manager.setup(profile_store)
		var active_run_id := String(incoming_run.get("run_id", RunConfig.entry_id))
		run_manager.start_run(active_run_id if not active_run_id.is_empty() else RunConfig.new_run_id())
		run_manager.material_collected.connect(on_material_collected)
		upgrade_ui = UPGRADE_UI.instantiate()
		add_child(upgrade_ui)
		upgrade_ui.setup(self)
		upgrade_ui.chosen.connect(apply_upgrade)
		first_brew = not bool(save.get_value("tutorial", "brew_introduced", false))
		opening_supply_eligible = not first_brew
		if first_brew and incoming_run.is_empty():
			for i in 3:
				inventory[i] = 1
			save.set_value("tutorial", "brew_introduced", true)
			# 入口准备时不写盘；成功确认的库存事务会一并保存教学标记。
			if stage_active:
				persist()
		portal_dialog = ConfirmationDialog.new()
		portal_dialog.title = "Boss 挑战"
		portal_dialog.dialog_text = "进入雾界草甸挑战腐化之源？\n保留当前生命、材料和丹药，挑战结束后结算。"
		portal_dialog.ok_button_text = "进入挑战"
		portal_dialog.cancel_button_text = "继续探索"
		portal_dialog.exclusive = true
		portal_dialog.confirmed.connect(enter_boss)
		$Interface.add_child(portal_dialog)
		if not incoming_run.is_empty():
			restore_run(incoming_run)
			if incoming_run.has("quick_alchemy_pick"):
				apply_upgrade(incoming_run.quick_alchemy_pick)
		if level_id == &"greyford_01" or not QUICK_ALCHEMY.saved_receipt(save, run_manager.run_id).is_empty():
			quick_alchemy = QUICK_ALCHEMY.new()
			quick_alchemy.setup(self)
		if stage_is_boss:
			start_boss_actor()
		elif enemy_config:
			var count := mini(enemy_config.opening_count, enemy_config.alive_cap(0))
			var phase := rng.randf()
			for i in count:
				add_enemy(enemy_config.pick_row(0, (i + phase) / count))
			until_spawn = enemy_config.interval(0)
		if stage_active:
			activate_stage()
	else:
		profile_store = ProfileStore.new()
		profile_store.setup(save, profile_path())
		village_alchemy = ALCHEMY_MANAGER.new()
		village_alchemy.setup(save)
		var last_level := StringName(save.get_value("entry", "level_id", "greyford_01"))
		if level_catalog and level_catalog.find_level(last_level):
			RunConfig.selected_level_id = last_level
		entry_select_ui = ENTRY_SELECT.instantiate()
		add_child(entry_select_ui)
		entry_select_ui.setup(self, profile_store, level_catalog)
		entry_select_ui.confirmed.connect(on_entry_confirmed)
		entry_select_ui.cancelled.connect(RunConfig.cancel_entry)
		var alchemy_service := AlchemyService.new()
		alchemy_service.setup(profile_store)
		workbench_ui = WORKBENCH.instantiate()
		add_child(workbench_ui)
		workbench_ui.setup(self, alchemy_service, profile_store)
		if town_done(&"V01"):
			town_captain_post = &"" if town_done(&"V03") else &"V03"
		if town_notice_label:
			town_notice_label.hide()
		village_view = HD_VILLAGE.new()
		add_child(village_view)
		village_view.attach(self)
		if talent_button:
			talent_service = TALENT_SERVICE.new(profile_store)
			talent_tree_ui = TALENT_TREE.instantiate()
			add_child(talent_tree_ui)
			talent_tree_ui.setup(talent_service)
			talent_button.pressed.connect(_open_talent_tree)
			talent_tree_ui.closed.connect(_on_talent_tree_closed)
			talent_button.disabled = not _can_open_talent_tree()
		play_music(preload("res://audio/Music_Village.wav"))
	if is_infinite_field():
		field_events = FIELD_EVENTS.new()
		field_events.setup(self)
		if incoming_run.has("quick_alchemy_position"):
			player.position = incoming_run.quick_alchemy_position
			field_events.completed = incoming_run.quick_alchemy_branches.duplicate(true)
			boss_gate_cuts = int(incoming_run.quick_alchemy_gate_cuts)
			if incoming_run.quick_alchemy_gate_ready:
				update_boss_gate()
	if boss_gate_hud and level_id == &"greyford_01":
		boss_gate_hud.attach(self)
		record_greyford("run_start", {"base": portal_open_seconds,
			"cut_seconds": boss_gate_cut_seconds, "cut_limit": boss_gate_cut_limit})
	startup_complete = startup_error.is_empty()

func setup_combat_canvas() -> void:
	camera = Camera2D.new()
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	add_child(camera)
	update_camera(0)
	effects = Node2D.new()
	effects.y_sort_enabled = true
	actors.add_child(effects)

func setup_combat_skills(loadout: Variant) -> void:
	# 新炼金能力与技能联动系统
	alchemy_system = ALCHEMY_SYSTEM.new()
	alchemy_system.name = "AlchemySystem"
	add_child(alchemy_system)
	var keys: Array = loadout if loadout is Array else [loadout]
	workshop_loadout.clear()
	for key in keys:
		if String(key) == "initial":
			continue
		var equipped := WORKSHOP_COMBAT.new()
		equipped.equip(String(key))
		workshop_loadout.append(equipped)
	if workshop_loadout.is_empty():
		workshop_loadout.append(WORKSHOP_COMBAT.new())
	workshop_combat = workshop_loadout[0]
	alchemy_system.ability_id = workshop_combat.active_ability()
	alchemy_system.setup(self, save)
	for equipped in workshop_loadout:
		alchemy_system.skills.basic_skill_cast.connect(equipped.on_basic_cast)
	alchemy_system.skills.basic_skill_hit.connect(_on_workshop_hit)
	_update_workshop_modifiers()
	alchemy_system.upgrade_offered.connect(on_upgrade_offered)
	skill_mobility = SKILL_MOBILITY.new()
	skill_mobility.setup(alchemy_system.skills, player, play_skill_fx)
	var combo_rules := alchemy_system.skills.combo_rules
	skill_mobility.independent = INDEPENDENT_MOVEMENT.new()
	skill_mobility.independent.setup(combo_rules)
	independent_field = INDEPENDENT_FIELD.new()
	independent_field.setup(combo_rules)
	independent_guard = INDEPENDENT_GUARD.new()
	independent_guard.setup(combo_rules)
	for recipes in [star_recipes, crystal_recipes, aether_recipes]:
		recipes.setup(combo_rules)
	player.resolve_dodge = skill_mobility.choose_dodge
	player.dodge_finished.connect(skill_mobility.on_dodge_finished)

func _on_workshop_hit(entry: Dictionary, at: Vector2) -> void:
	for equipped in workshop_loadout:
		if ended or boss_death:
			return
		equipped.on_basic_hit(entry, at, self)

func _update_workshop_modifiers() -> void:
	var skills: SkillManager = alchemy_system.skills
	if workshop_loadout.size() == 1:
		workshop_combat.update_modifiers(skills)
	else:
		skills.active_runes.clear()
		skills.ability_id = &"initial"
		skills.rune_effects = {}
		skills.cooldown_scale = 1.0
		skills.damage_scale = 1.0
		var grades := {}
		for equipped in workshop_loadout:
			var rune := StringName(equipped.active_ability())
			var grade := WORKSHOP_COMBAT.CATALOG.GRADES.find(equipped.item.get("grade", "common"))
			if rune != &"initial" and grade > int(grades.get(rune, -1)):
				grades[rune] = grade
				skills.active_runes[rune] = equipped.item.get("effects", {})
			skills.cooldown_scale *= equipped.cooldown_multiplier()
			skills.damage_scale *= equipped.damage_multiplier()
	alchemy_system.ability_id = String(skills.ability_id)

func setup_enemy_hazards() -> void:
	web_layer = Node2D.new()
	actors.add_child(web_layer)
	web_layer.draw.connect(draw_webs)

func world_controls_blocked() -> bool:
	return (is_instance_valid(brew) and brew.blocks_world()) or (is_instance_valid(portal_dialog) and portal_dialog.visible)

func prepare_stage(id: StringName, handoff: Dictionary = {}) -> Node2D:
	var definition = level_catalog.find_level(id) if level_catalog else null
	if not definition or not definition.enabled or definition.kind == 0 or not ResourceLoader.exists(definition.scene_path):
		return null
	var packed := load(definition.scene_path) as PackedScene
	if not packed:
		return null
	var next = packed.instantiate()
	if not next.get_script() or not next.has_method("activate_stage") or not next.has_node("Actors/Lilita") or not next.has_node("Interface/CombatHUD") or not next.has_node("Music"):
		next.free()
		return null
	next.level_id = id
	next.save_path = save_path
	next.stage_active = false
	next.incoming_run = handoff.duplicate(true)
	next.field_seed = int(handoff.get("stage_seed", 0))
	next.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().root.add_child(next)
	if not next.startup_complete or next.profile_store == null or not next.startup_error.is_empty():
		next.queue_free()
		return null
	return next

func on_entry_confirmed(id: StringName, loadout: Variant) -> void:
	if entry_busy:
		return
	if loadout is Array and loadout.size() > ProfileStore.ENTRY_ITEM_LIMIT:
		entry_select_ui.show_error("每局最多携带 %d 件道具。" % ProfileStore.ENTRY_ITEM_LIMIT)
		return
	var definition = level_catalog.find_level(id) if level_catalog else null
	if not definition or not definition.enabled or not definition.selectable or definition.kind != 1:
		entry_select_ui.show_error("这个关卡当前不能从村庄出发。")
		return
	if not startup_error.is_empty():
		entry_select_ui.show_error(startup_error)
		return
	if not level_catalog.validation_errors().is_empty():
		entry_select_ui.show_error("关卡总表存在配置错误，请先在编辑器里校验并修正。")
		return
	entry_busy = true
	entry_select_ui.set_busy(true)
	# The village reuses the active Greyford entry if a reveal was saved before interruption.
	var previous_id := String(save.get_value("entry", "last_id", ""))
	var previous := QUICK_ALCHEMY.saved_receipt(save, previous_id)
	if id == &"greyford_01" and previous.has("state") and not profile_store.has_settled(previous_id):
		var resume: Dictionary = previous.state.duplicate(true)
		if not previous.selected.is_empty():
			resume.quick_alchemy_pick = previous.selected
		var resumed = prepare_stage(id, resume)
		if resumed != null:
			RunConfig.begin_entry(id, resume.items)
			RunConfig.entry_id = previous_id
			RunConfig.confirm_entry()
			publish_stage(resumed)
			return
		entry_select_ui.show_error("本局炼金回执恢复失败，请检查关卡配置。")
		entry_busy = false
		entry_select_ui.set_busy(false)
		return
	RunConfig.begin_entry(id, loadout)
	var next = prepare_stage(id)
	if next == null:
		entry_select_ui.show_error("关卡加载或布局生成失败，未扣库存。请检查关卡配置。")
	elif not next.profile_store.commit_entry_items(RunConfig.selected_items, String(id), RunConfig.entry_id):
		next.queue_free()
		entry_select_ui.show_error("库存不足或保存失败，未扣库存，请重新选择。")
	else:
		RunConfig.confirm_entry()
		publish_stage(next)
		return
	RunConfig.cancel_entry()
	entry_busy = false
	entry_select_ui.set_busy(false)

func publish_stage(next: Node2D) -> void:
	var tree := get_tree()
	# 旧 HD 视图先退出，恢复画布遮罩；新视图随后接管，避免场景叠加。
	tree.root.remove_child(self)
	tree.current_scene = next
	next.activate_stage()
	queue_free()

func activate_stage() -> void:
	stage_active = true
	process_mode = Node.PROCESS_MODE_INHERIT
	$Interface.show()
	if combat:
		if incoming_run.is_empty():
			workshop_combat.begin_tracking(profile_store)
		workshop_combat.refresh_tracking(profile_store, run_manager.ledger)
		if DisplayServer.get_name() != "headless" and not is_instance_valid(hd_view):
			hd_view = HD_BATTLE.new()
			add_child(hd_view)
			hd_view.attach(self)
			if not incoming_run.get("outdoor", {}).is_empty():
				for key in incoming_run.outdoor:
					if key == "weather_state":
						for weather_key in incoming_run.outdoor.weather_state:
							hd_view.world_view.weather.set(weather_key, incoming_run.outdoor.weather_state[weather_key])
					else:
						hd_view.world_view.set(key, incoming_run.outdoor[key])
		queue_redraw()
		play_music(preload("res://audio/Music_Boss.wav") if stage_is_boss else preload("res://audio/Music_Field.wav"))
		player.locked = stage_is_boss

func _play_audio(player_node: AudioStreamPlayer) -> void:
	if DisplayServer.get_name() != "headless" and is_instance_valid(player_node):
		player_node.play()

func play_music(stream: AudioStreamWAV) -> void:
	var loop := stream.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	music.stream = loop
	_play_audio(music)

func generate_field(boss_stage: bool, layout_seed: int) -> bool:
	var preset: LEVEL_PRESET = layout_preset if layout_preset else (BOSS_LAYOUT if boss_stage else NORMAL_LAYOUT)
	if is_infinite_field():
		infinite_layout = INFINITE_LAYOUT.new()
		infinite_layout.setup(preset, layout_seed, level_id, spawn_position)
		player.clamp_to_battle_bounds = false
		return stream_field(true)
	player.clamp_to_battle_bounds = true
	var layout: Dictionary = LEVEL_LAYOUT.build(preset, layout_seed, MAP, spawn_position)
	if not layout.error.is_empty():
		push_warning(layout.error)
		return false
	player.movement_bounds = preset.playable_bounds()
	portal_position = preset.portal_position()
	if has_node("BossPortal"):
		$BossPortal.position = portal_position
	for prop in props:
		prop.queue_free()
	for block in blocks:
		remove_child(block)
		block.queue_free()
	props.clear()
	blocks.clear()
	tiles = layout.tiles
	for prop in layout.props:
		props.append(make_sprite(prop.texture, prop.position, prop.size, prop.foot_fraction))
		if prop.collision != Vector2.ZERO:
			add_block(prop.position, prop.collision, prop.texture.resource_path.get_file() == "crates.png")
	if is_instance_valid(hd_view):
		hd_view.rebuild()
	queue_redraw()
	return true

func add_block(at: Vector2, size: Vector2, gate_crossable := false) -> void:
	var block := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = size
	shape.shape = rectangle
	block.add_child(shape)
	add_child(block)
	block.position = at
	if gate_crossable:
		block.set_meta("gate_crossable", true)
	blocks.append(block)

func _draw() -> void:
	if combat and not is_instance_valid(hd_view):
		for tile in tiles:
			draw_texture_rect(tile.texture, tile.rect, false)
		if not is_infinite_field():
			draw_rect(player.movement_bounds, Color(1.0, 0.55, 0.58, 0.60), false, 2.0, true)

func make_sprite(texture: Texture2D, at: Vector2, size: Vector2, foot_fraction := 0.38) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.scale = size / texture.get_size()
	sprite.offset.y = -texture.get_height() * foot_fraction
	actors.add_child(sprite)
	sprite.position = at
	return sprite

func can_interact_with_boss_gate(confirming := false) -> bool:
	return stage_active and combat and not stage_is_boss and not ended and portal_ready \
		and not get_tree().paused and not brew.is_open() \
		and (confirming or not portal_dialog.visible) \
		and player.position.distance_to(portal_position) < 60.0

func _talent_tree_open() -> bool:
	return is_instance_valid(talent_tree_ui) and talent_tree_ui.visible

func _can_open_talent_tree() -> bool:
	return stage_active and startup_error.is_empty() and not entry_busy \
		and active_dialogue == null and not cottage.transitioning() \
		and is_instance_valid(talent_tree_ui) and not talent_tree_ui.visible \
		and not entry_select_ui.visible and not workbench_ui.visible

func _open_talent_tree() -> void:
	if _can_open_talent_tree():
		player.locked = true
		if talent_button:
			talent_button.disabled = true
		talent_tree_ui.open()

func _on_talent_tree_closed() -> void:
	player.locked = active_dialogue != null or entry_busy or entry_select_ui.visible or workbench_ui.visible
	if talent_button:
		talent_button.disabled = not _can_open_talent_tree()
		if not talent_button.disabled:
			talent_button.grab_focus()

func _input(event: InputEvent) -> void:
	if combat:
		return
	if _talent_tree_open():
		if event.is_action_pressed("talent_tree", true) or event.is_action_pressed("ui_cancel", true):
			get_viewport().set_input_as_handled()
			if not event.is_echo():
				talent_tree_ui.close()
		elif event.is_action_pressed("alchemy", true) or event.is_action_pressed("interact", true):
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(talent_button) and talent_button.has_focus() and event.is_action("dodge"):
		get_viewport().set_input_as_handled()
	if town_panel == null or town_priority_input(event):
		return
	if workbench_ui.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		workbench_ui.close()
		player.locked = workbench_ui.visible

func town_priority_input(event: InputEvent) -> bool:
	var interact := event.is_action_pressed("interact", true)
	var cancel := event.is_action_pressed("ui_cancel", true)
	var alchemy := event.is_action_pressed("alchemy", true)
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	var view_toggle: bool = event is InputEventKey and event.physical_keycode == KEY_V and event.pressed
	if view_toggle and not cottage.active_building_id.is_empty():
		get_viewport().set_input_as_handled()
		return true
	if active_dialogue != null and (interact or cancel or alchemy or click):
		get_viewport().set_input_as_handled()
		if not event.is_echo():
			if cancel:
				finish_town_dialogue(true)
			elif interact or click:
				advance_town_dialogue()
		return true
	if (cottage.transitioning() and (interact or cancel or alchemy)) or (cancel and town_escape_guard > 0.0):
		get_viewport().set_input_as_handled()
		return true
	return false

func town_done(id: StringName) -> bool:
	return bool(save.get_value("town_story", String(id), false))

func town_next(indoor: bool) -> Resource:
	if indoor:
		if not town_done(&"V01"):
			return TOWN_DIALOGUES[0]
		if town_done(&"V03") and not town_done(&"V04"):
			return TOWN_DIALOGUES[3]
	elif town_done(&"V01"):
		if not town_done(&"V02"):
			return TOWN_DIALOGUES[1]
		if town_done(&"c01_cleared") and not town_done(&"V03"):
			return TOWN_DIALOGUES[2]
	return null

func update_town_captain_post() -> void:
	if town_captain_post == &"V01" and town_done(&"V01") and cottage.interior_t == 0.0:
		town_captain_post = &"V03"
	if town_captain_post == &"V03" and town_done(&"V03") and cottage.interior_t == 1.0:
		town_captain_post = &""


func town_target_available(id: StringName, indoor: bool) -> bool:
	match id:
		&"V01", &"V03":
			return id == town_captain_post and indoor == (id == &"V01")
		&"V02", &"soldier":
			return not indoor
		&"V04":
			return indoor
	return false


func town_dialogue_ready(id: StringName) -> bool:
	# Compare against the next beat in the NPC's own area so nameplates also
	# know which beat is available while the player is outside the radius.
	var next := town_next(id == &"V01" or id == &"V04")
	return next != null and next.id == id


func town_soldier_hint(short := false) -> String:
	if town_done(&"V03"):
		if town_captain_post == &"V03":
			return "队长马上带人出村，村口我来守。"
		return TOWN_SOLDIER.repeat_hint
	if town_done(&"c01_cleared"):
		return "先去报告。" if short else "队长就在东路，先去跟他报告。"
	if town_done(&"V02"):
		return "备齐了再走。" if short else "雾门外路不好走，备齐东西再去采药。"
	return "先问问乡亲。" if short else "东边先别去，有事先问村里的乡亲。"


func show_town_locked_hint(id: StringName) -> void:
	var lines: PackedStringArray
	match id:
		&"V02":
			lines = ["队长在西北边的药屋，你先去找他。", "先去西北药屋。"]
		&"V03":
			if not town_done(&"V02"):
				lines = ["先去广场问村民，打听一下缺的草药。", "先去问村民。"]
			else:
				lines = ["从东边雾门出去，去近郊补齐草药再回来。", "先去近郊采草药。"]
		&"V04":
			if not town_done(&"V01"):
				lines = ["药台上放着一本旧书。先应付队长吧。", "先找队长。"]
			elif not town_done(&"c01_cleared"):
				lines = ["药台上的旧书一动不动。药柜还缺近郊草药。", "还缺近郊草药。"]
			else:
				lines = ["药台上的旧书一动不动。先去跟队长报告。", "先跟队长报告。"]
		&"soldier":
			lines = [town_soldier_hint(), town_soldier_hint(true)]
	var repeated := town_locked_notice == lines[0]
	town_locked_notice = lines[0]
	show_town_notice(lines[1] if repeated else lines[0], 1.2 if repeated else 2.2)


func town_dialogue_at(id: StringName) -> Resource:
	if id == TOWN_SOLDIER.id:
		return TOWN_SOLDIER
	for dialogue: Resource in TOWN_DIALOGUES:
		if dialogue.id == id:
			return dialogue
	return null

func update_town_candidate(delta: float) -> void:
	var previous := town_candidate
	var nearest: StringName = &""
	var prior_in_range := false
	if not cottage.transitioning() and active_dialogue == null and not entry_select_ui.visible and not workbench_ui.visible and not _talent_tree_open():
		var indoor := cottage.interior_t == 1.0
		var gate_distance: float = player.position.distance_to(GATE)
		var nearest_distance := INF
		if not indoor and gate_distance <= 92.0:
			nearest = &"gate"
			nearest_distance = gate_distance
			prior_in_range = town_candidate == nearest
		for dialogue: Resource in TOWN_DIALOGUES:
			if not town_target_available(dialogue.id, indoor):
				continue
			var distance: float = player.position.distance_to(dialogue.location)
			if distance <= (COTTAGE.INTERACTION_RADIUS if indoor else 60.0):
				prior_in_range = prior_in_range or town_candidate == dialogue.id
				if distance < nearest_distance:
					nearest = dialogue.id
					nearest_distance = distance
		if nearest.is_empty() and town_soldier_in_range(indoor):
			nearest = TOWN_SOLDIER.id
			prior_in_range = town_candidate == nearest
	if not prior_in_range:
		town_candidate = &""
	if nearest != town_challenger:
		town_challenger = nearest
		town_challenger_time = delta
	elif nearest != town_candidate:
		town_challenger_time += delta
	if town_challenger_time >= 0.12:
		town_candidate = nearest
	if town_candidate != previous:
		town_locked_notice = ""

func advance_town_dialogue() -> void:
	if active_dialogue == null:
		return
	town_page += 1
	if town_page >= active_dialogue.lines.size():
		finish_town_dialogue(false)
	else:
		town_panel.show_page(active_dialogue.speakers[town_page], active_dialogue.lines[town_page])

func finish_town_dialogue(skipped: bool) -> void:
	if active_dialogue == null:
		return
	var dialogue := active_dialogue
	active_dialogue = null
	town_panel.hide()
	town_escape_guard = 0.2
	player.locked = false
	if town_done(dialogue.id):
		return
	var before: Dictionary = profile_store.snapshot()
	save.set_value("town_story", String(dialogue.id), true)
	if not dialogue.reveal_recipe.is_empty():
		profile_store.mark_recipe_found(dialogue.reveal_recipe)
		if not profile_store.workshop.discoveries.has(dialogue.reveal_recipe):
			profile_store.workshop.discoveries[dialogue.reveal_recipe] = {"version": AlchemyService.VERSION, "tried": false, "last": "药屋教学"}
	if not startup_error.is_empty() or not profile_store.save_profile():
		profile_store.restore(before)
		show_town_notice("保存失败，请重新对话。")
		return
	if dialogue.id == &"V04":
		if skipped:
			show_town_notice("已学会配方。按 Q 打开炼金工房。")
		else:
			open_town_workbench.call_deferred(true)

func open_town_workbench(guard_escape := false) -> void:
	if not is_inside_tree() or cottage.transitioning() or active_dialogue != null or entry_select_ui.visible or workbench_ui.visible or _talent_tree_open():
		return
	workbench_ui.open()
	player.locked = true
	if guard_escape:
		town_escape_guard = 0.2

func show_town_notice(message: String, duration := 2.2) -> void:
	town_notice_time = duration
	town_notice_label.text = message
	town_notice_label.show()

func town_input(event: InputEvent) -> void:
	if _talent_tree_open():
		return
	cottage.update(player.position, 0.0, town_night(), active_dialogue != null)
	update_town_candidate(0.0)
	if town_priority_input(event):
		return
	if event.is_action_pressed("talent_tree", true):
		get_viewport().set_input_as_handled()
		if not event.is_echo():
			_open_talent_tree()
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		if town_candidate == &"gate":
			if town_done(&"V02"):
				entry_select_ui.open()
				player.locked = true
			else:
				show_town_notice(town_objective())
		elif not town_candidate.is_empty():
			var dialogue := town_dialogue_at(town_candidate)
			if dialogue == TOWN_SOLDIER and town_done(&"V03"):
				show_town_notice(town_soldier_hint())
			elif town_done(dialogue.id):
				show_town_notice(dialogue.repeat_hint if not dialogue.repeat_hint.is_empty() else town_objective())
			elif not town_dialogue_ready(dialogue.id):
				show_town_locked_hint(dialogue.id)
			else:
				active_dialogue = dialogue
				player.locked = true
				town_page = -1
				advance_town_dialogue()
	elif event.is_action_pressed("alchemy"):
		get_viewport().set_input_as_handled()
		if not entry_select_ui.visible and not workbench_ui.visible:
			if not town_done(&"V04"):
				show_town_notice("工房要等到药屋的药台教学后开放。")
			elif startup_error.is_empty():
				open_town_workbench()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if workbench_ui.visible:
			workbench_ui.close()
		elif entry_select_ui.visible:
			entry_select_ui.close()
		else:
			var packed := load("res://scenes/menu.tscn") as PackedScene
			if packed == null:
				show_town_notice("开始界面加载失败，请重试返回。")
				return
			RunConfig.reset()
			_replace_scene(packed.instantiate())

func town_night() -> float:
	return village_view.world_view.night_amount if is_instance_valid(village_view) else 0.0

func town_soldier_in_range(indoor: bool) -> bool:
	return town_target_available(TOWN_SOLDIER.id, indoor) and player.position.distance_to(TOWN_SOLDIER.location) <= TOWN_SOLDIER_RADIUS

func update_town(delta: float) -> void:
	cottage.update(player.position, delta, town_night(), active_dialogue != null)
	update_town_captain_post()
	town_escape_guard = move_toward(town_escape_guard, 0.0, delta)
	town_notice_time = move_toward(town_notice_time, 0.0, delta)
	town_notice_label.visible = town_notice_time > 0.0 and active_dialogue == null
	player.locked = active_dialogue != null or entry_busy or entry_select_ui.visible or workbench_ui.visible or _talent_tree_open()
	if talent_button:
		talent_button.disabled = not _can_open_talent_tree()
	var soldier_near: bool = (
		not player.locked and not cottage.transitioning()
		and town_soldier_in_range(cottage.interior_t > 0.0)
	)
	if soldier_near and not town_soldier_near:
		show_town_notice(town_soldier_hint())
	town_soldier_near = soldier_near
	status.text = "格雷弗德村庄   ·   金币 %d" % int(save.get_value("village", "coins", 0))
	update_town_candidate(delta)
	if active_dialogue != null:
		hint.text = ""
	elif town_candidate == &"gate":
		hint.text = "F  出战准备" if town_done(&"V02") else "F  雾门"
	elif not town_candidate.is_empty():
		hint.text = "F  " + town_dialogue_at(town_candidate).target
	else:
		hint.text = "WASD 移动   ·   " + town_objective()
	hint.visible = not hint.text.is_empty()

func town_objective() -> String:
	if not town_done(&"V01"):
		return "去西北侧的药屋找队长"
	if not town_done(&"V02"):
		return "找村民打听草药"
	if not town_done(&"c01_cleared"):
		return "从东侧雾门出发，去近郊补齐草药"
	if not town_done(&"V03"):
		return "向东路队长报告"
	if not town_done(&"V04"):
		return "回药屋检查药台"
	return "Q 炼金工房   ·   前往东侧雾门"

func _unhandled_input(event: InputEvent) -> void:
	if not combat:
		town_input(event)
		return
	if event.is_action_pressed("interact"):
		if ended:
			leave_run(false)
		elif can_interact_with_boss_gate():
			var definition = level_catalog.find_level(level_id)
			var target = level_catalog.find_level(definition.boss_level_id) if definition else null
			portal_dialog.dialog_text = "挑战%s？\n保留当前生命、已拾材料和能力；地面未拾物品离场清除。" % (target.boss_name if target else "Boss")
			portal_dialog.popup_centered()
			if not first_gate_confirm and level_id == &"greyford_01":
				first_gate_confirm = true
				record_greyford("gate_f", {"search_seconds": run_time - boss_gate_opened_at})
			get_viewport().set_input_as_handled()

func update_camera(delta: float) -> void:
	var target: Vector2 = player.position + Vector2(0, -16)
	var zoom := CAMERA_ZOOM
	if is_instance_valid(boss) and is_instance_valid(boss.body) and (boss.preparation > 0.0 or player.position.distance_to(boss.body.position) < 320.0):
		var player_art: Vector2 = player.position - Vector2(0, 38)
		var boss_art: Vector2 = boss.body.position - Vector2(0, 42)
		target = (player_art + boss_art) * 0.5
		var spacing := (player_art - boss_art).abs() + Vector2(165, 175)
		zoom = minf(zoom, minf(1050.0 / spacing.x, 535.0 / spacing.y))
	var canvas := get_viewport_rect().size
	zoom = maxf(zoom, maxf(canvas.x / MAP.size.x, canvas.y / MAP.size.y))
	var weight := 1.0 if delta <= 0 else 1.0 - exp(-10.0 * delta)
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom, weight)
	var half_view := canvas / camera.zoom * 0.5
	var motion := target - camera.position
	var deadzone := 0.0 if delta <= 0 else 6.0
	var desired := camera.position + motion.sign() * (motion.abs() - Vector2.ONE * deadzone).max(Vector2.ZERO)
	camera.position = camera.position.lerp(desired, weight)
	if not is_infinite_field():
		camera.position = camera.position.clamp(MAP.position + half_view, MAP.end - half_view)

func _physics_process(delta: float) -> void:
	if not stage_active:
		return
	update_camera(delta)
	if not combat:
		update_town(delta)
		return
	if ended or boss_death:
		player.locked = true
		return
	var paused := world_controls_blocked()
	player.locked = paused or (is_instance_valid(boss) and boss.preparation > 0.0)
	if paused:
		return
	if is_infinite_field():
		stream_field()
		if field_events and not field_events.timed:
			field_events.tick()
		for i in range(enemies.size() - 1, -1, -1):
			var entry := enemies[i]
			if player.position.distance_to(entry.body.position) > 1800.0:
				entry.body.queue_free()
				enemies.remove_at(i)
	hit_sound_cooldown = maxf(0.0, hit_sound_cooldown - delta)
	advance_basic_projectiles(delta)
	advance_fallback_skill_visuals(delta)
	if ended or boss_death:
		return
	if pickup_notice_time > 0.0:
		pickup_notice_time = maxf(0.0, pickup_notice_time - delta)
	hurt_cooldown = maxf(0.0, hurt_cooldown - delta)
	for entry in enemies:
		if float(entry.get("freeze_left", 0.0)) > 0.0:
			entry.windup = {}
	var actor_context := skill_action_context()
	actor_context.frame_delta = delta
	independent_field.pre_actor_tick(player.position, enemies, actor_context)
	if ended or boss_death:
		return
	if boss:
		hint.text = "%s   ·   %s" % [boss.display_name, "准备 %d" % ceili(boss.preparation) if boss.preparation > 0 else "生命 %d%%   ·   先读地面预警，再横向移动   ·   Space 闪避" % ceili(float(boss.entry.hp) * 100.0 / boss.max_hp)]
		boss.advance(delta, player, hurt.bind(boss.body), burst, _reflect_enemy_shots, independent_field.boss_sweep)
		boss.entry.windup = boss.windup_snapshot()
		if ended or boss_death or boss.preparation > 0:
			return
	else:
		run_time += delta
		if level_id != &"greyford_01":
			update_boss_gate()
			update_field_hint()
		if enemy_config:
			var wave := enemy_config.wave_index(run_time)
			if wave != spawn_wave:
				spawn_wave = wave
				until_spawn = minf(until_spawn, enemy_config.interval(wave))
			until_spawn -= delta
			if until_spawn <= 0.0 and enemies.size() < enemy_config.alive_cap(wave):
				spawn_enemy()
				until_spawn = enemy_config.interval(wave)
		advance_webs(delta)
		if ended:
			return
		for entry in enemies.duplicate():
			var body: FIELD_ENEMY = entry.body
			if not is_instance_valid(body) or not enemies.has(entry):
				continue
			var slow_left := maxf(0, float(entry.get("slow_left", 0.0)) - delta)
			entry.slow_left = slow_left
			var rooted := float(entry.get("root_left", 0.0)) > 0.0
			if rooted:
				entry.root_left = maxf(0.0, float(entry.root_left) - delta)
			var freeze_left := float(entry.get("freeze_left", 0.0))
			if freeze_left > 0.0:
				entry.freeze_left = maxf(0.0, freeze_left - delta)
				entry.windup = {}
				continue
			if independent_field.is_rewinding(entry):
				entry.windup = {}
				continue
			var slow := float(entry.get("slow_factor", 1.0)) if slow_left > 0.0 else 1.0
			if skill_mobility:
				slow = minf(slow, skill_mobility.independent.enemy_walk_scale(body.position))
			if rooted or crystal_recipes.holds(entry):
				slow = 0.0
			var goal: Vector2 = independent_field.enemy_steering(entry, player.position)
			var motion_limit := func(from: Vector2, to: Vector2) -> Vector2:
				return actors.to_global(independent_field.stop_enemy_motion(entry, actors.to_local(from), actors.to_local(to)))
			body.advance(delta, player.global_position, hurt.bind(body), fire_web.bind(body), slow,
				actors.to_global(goal) if goal.is_finite() else goal, motion_limit)
			entry.windup = body.windup_snapshot()
			if ended:
				return
	advance_combat_skills(delta)
	if ended or boss_death:
		return
	if field_events and field_events.timed:
		field_events.tick_charge(delta, last_hp_loss_frame == Engine.get_physics_frames())
	var picked_origin_xp := false
	for i in range(pickups.size() - 1, -1, -1):
		var pickup := pickups[i]
		var art: Sprite2D = pickup.sprite
		art.offset.y = -art.texture.get_height() * (0.35 + 0.13 * sin(run_time * 7 + i))
		if is_instance_valid(pickup.motes):
			FX.update_xp_motes(art, pickup.motes)
		if art.position.distance_to(player.position) <= 46:
			if pickup.kind == 0:
				coins += 1
			else:
				xp += 1
				if pickup.origin_xp:
					picked_origin_xp = true
					field_events.origin_xp_pickups += 1
					record_greyford("origin_xp_picked", {"count": field_events.origin_xp_pickups,
						"xp": xp, "level": level})
			art.queue_free()
			pickups.remove_at(i)
	# 素材掉落吸附拾取（V1.1 第3.2节）：玩家进入范围自动入账
	material_drop_float += delta
	for i in range(material_drops.size() - 1, -1, -1):
		var drop := material_drops[i]
		var dsprite: Sprite2D = drop.sprite
		if not is_instance_valid(dsprite):
			material_drops.remove_at(i)
			continue
		# 轻微漂浮动画
		dsprite.position.y += sin(material_drop_float * 6.0 + i) * 0.15
		if dsprite.position.distance_to(player.position) <= 40:
			if run_manager:
				run_manager.collect_material(String(drop.material_id), int(drop.amount))
			dsprite.queue_free()
			material_drops.remove_at(i)

	if quick_alchemy:
		quick_alchemy.tick(delta)
	if xp >= level * 6 and not upgrade_ui.visible and (not quick_alchemy or not quick_alchemy.pending()):
		xp -= level * 6
		level += 1
		offer_upgrade()
		record_greyford("level_up", {"level": level, "origin_xp": picked_origin_xp})
	if level_id == &"greyford_01":
		update_boss_gate()
		update_field_hint()

func boss_gate_threshold() -> float:
	return portal_open_seconds - boss_gate_cut_seconds * boss_gate_cuts

func apply_boss_gate_cut() -> bool:
	if portal_ready or boss_gate_cuts >= boss_gate_cut_limit or boss_gate_cut_seconds <= 0.0:
		return false
	boss_gate_cuts += 1
	return true

func gate_cut_capped() -> bool:
	return boss_gate_cut_limit > 0 and boss_gate_cuts >= boss_gate_cut_limit

func update_boss_gate() -> void:
	var threshold := boss_gate_threshold()
	# Repeated physics deltas can land a few trillionths below 105 seconds.
	var clock_epsilon := 0.000000001 if level_id == &"greyford_01" else 0.0
	if portal_ready or run_time + clock_epsilon < threshold:
		return
	portal_ready = true
	boss_gate_opened_at = run_time
	if is_infinite_field():
		portal_position = (Vector2(chunk_at(player.position)) + Vector2(0.5, 0.5)) * Vector2(layout_preset.chunk_size)
	portal = FX.portal(effects, portal_position)
	record_greyford("gate_open", {"position": portal_position, "level": level,
		"upgrades_chosen": upgrades_chosen, "cuts": boss_gate_cuts})

func record_greyford(event: String, data: Dictionary) -> void:
	if level_id == &"greyford_01":
		print("GREYFORD ", JSON.stringify({"event": event, "time": run_time,
			"run_id": run_manager.ledger.run_id, "data": data}))

func advance_combat_skills(delta: float, basic_attack_enabled := true) -> void:
	for equipped in workshop_loadout:
		if not equipped.item.is_empty():
			equipped.advance(delta, self, alchemy_system.skills, false)
		if ended or boss_death:
			return
	_update_workshop_modifiers()
	if basic_attack_enabled:
		until_attack -= delta
		if until_attack <= 0:
			var nearest: Dictionary = {}
			var reach := 148.0
			for entry in enemies:
				var dist: float = player.position.distance_to(entry.body.position)
				if dist < reach:
					reach = dist
					nearest = entry
			if not nearest.is_empty():
				until_attack = 0.47
				launch_basic_projectile(nearest)
	if ended or boss_death:
		return
	# 新技能系统：炼金能力改造 + 元素联动（替换旧 brew.cast_equipped）
	if alchemy_system:
		alchemy_system.tick(delta, player.position, enemies, damage_brew_enemy)
	if ended or boss_death:
		return
	if skill_mobility:
		skill_mobility.tick(delta, player.position, enemies, skill_action_context())
		player.walk_speed_scale = skill_mobility.walk_speed_scale
	if independent_field:
		independent_field.tick(delta, player.position, enemies, skill_action_context())
	if not ended and not boss_death and independent_guard:
		independent_guard.tick(delta, player.position, enemies, skill_action_context())
	if not ended and not boss_death and alchemy_system:
		var context := skill_action_context()
		for recipes in [star_recipes, crystal_recipes, aether_recipes]:
			if ended or boss_death:
				return
			recipes.tick(delta, player.position, enemies, context)

func update_field_hint() -> void:
	# 获得提示优先显示（短暂）
	if pickup_notice_time > 0.0:
		hint.text = pickup_notice if pickup_notice.begins_with("发现") else "获得  %s   ·   本局素材 %d" % [pickup_notice, _run_mat_total()]
		return
	if portal_ready and level_id != &"greyford_01":
		var difference: Vector2 = portal_position - player.position
		if difference.length() < 60:
			hint.text = "F  进入 Boss 传送阵   ·   可继续探索"
		else:
			var direction: String = ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"][posmod(roundi(difference.angle() / (PI / 4)), 8)]
			hint.text = "%s Boss 传送阵已开放   ·   靠近按 F" % direction
	else:
		hint.text = "WASD 移动   ·   Space 闪避   ·   自动攻击   ·   素材 %d" % _run_mat_total()

func _run_mat_total() -> int:
	return run_manager.ledger.total() if (run_manager and run_manager.ledger) else 0

func launch_basic_projectile(target: Dictionary) -> void:
	if ended or boss_death or not enemies.has(target) or not is_instance_valid(target.get("body")):
		return
	var state := {"kind":"projectile", "skill_id":"magic_bolt", "pos":player.position,
		"target":target, "left":2.0, "finished":false, "damage":1.0 + float((level - 1) / 3),
		"pierce":alchemy_system.skills.combo_rules.rune(&"magic_bolt", &"pierce")}
	basic_projectiles.append(state)
	play_skill_fx({"skill_id":"magic_bolt", "event":"cast", "from":player.position,
		"target":target.body.position, "color":Color(0.65, 0.30, 1.00), "speed":620.0, "state":state})

func advance_basic_projectiles(delta: float) -> void:
	for index in range(basic_projectiles.size() - 1, -1, -1):
		if index >= basic_projectiles.size():
			continue
		var state := basic_projectiles[index]
		var target: Dictionary = state.target
		state.left = float(state.left) - delta
		if ended or boss_death:
			state.finished = true
		elif state.has("onward"):
			_advance_piercing_bolt(state, delta)
		elif state.left <= 0.0 or not enemies.has(target) or not is_instance_valid(target.get("body")) or float(target.get("hp", 0.0)) <= 0.0:
			state.finished = true
		else:
			var start: Vector2 = state.pos
			var direction := start.direction_to(target.body.position)
			var goal := start.move_toward(target.body.position, 620.0 * delta)
			state.pos = _clip_combo_segment(start, goal) if state.pierce else goal
			var distance_to_target := (state.pos as Vector2).distance_to(target.body.position)
			if not (state.pos as Vector2).is_equal_approx(goal):
				state.finished = true
			elif distance_to_target <= (0.001 if state.pierce else 18.0):
				state.finished = not bool(state.get("pierce", false)) or direction.is_zero_approx()
				if not state.finished:
					state.pos = target.body.position
					state.onward = direction
					state.left = 144.0 / 620.0
				play_skill_fx({"skill_id":"magic_bolt", "event":"impact", "from":state.pos,
					"target":target.body.position, "color":Color(0.65, 0.30, 1.00), "state":state})
				damage_enemy(target, float(state.damage))
		if state.finished and index < basic_projectiles.size() and is_same(basic_projectiles[index], state):
			basic_projectiles.remove_at(index)

func _advance_piercing_bolt(state: Dictionary, delta: float) -> void:
	var start: Vector2 = state.pos
	var direction: Vector2 = state.onward
	var goal: Vector2 = start + direction * minf(delta, maxf(0.0, float(state.left) + delta)) * 620.0
	var end := _clip_combo_segment(start, goal)
	state.pos = end
	state.finished = not end.is_equal_approx(goal) or state.left <= 0.0
	if state.get("rear_hit", false):
		return
	var distance := start.distance_to(end)
	var best := INF
	var next := {}
	for enemy: Dictionary in enemies:
		if is_same(enemy, state.target) or not is_instance_valid(enemy.get("body")) or float(enemy.get("hp", 0)) <= 0:
			continue
		var offset: Vector2 = enemy.body.position - start
		var along := offset.dot(direction)
		if along < 0 or along > distance or absf(offset.cross(direction)) > 12.0 or along >= best:
			continue
		var impact := start + direction * along
		if not _clip_combo_segment(impact, enemy.body.position).is_equal_approx(enemy.body.position):
			continue
		next = enemy
		best = along
	if not next.is_empty():
		state.rear_hit = true
		play_skill_fx({"skill_id":"magic_bolt", "event":"impact", "from":start + direction * best,
			"target":next.body.position, "color":Color(0.65, 0.30, 1.00), "state":state})
		damage_enemy(next, float(state.damage) * 0.70)

func clear_combat_effects() -> void:
	for recipes in [star_recipes, crystal_recipes, aether_recipes]:
		recipes.clear()
	for state in basic_projectiles:
		state.finished = true
	basic_projectiles.clear()
	if is_instance_valid(alchemy_system) and alchemy_system.skills:
		alchemy_system.skills.clear_active()
	if skill_mobility:
		skill_mobility.clear()
		if is_instance_valid(player):
			player.walk_speed_scale = skill_mobility.walk_speed_scale
	if independent_field:
		independent_field.clear()
	if independent_guard:
		independent_guard.clear()
	for visual in fallback_skill_visuals:
		if is_instance_valid(visual.node):
			visual.node.queue_free()
	fallback_skill_visuals.clear()
	if is_instance_valid(combo_fx_canvas):
		combo_fx_canvas.clear_effects()
	if is_instance_valid(effects):
		for effect in effects.get_children():
			if effect.has_meta("skill_expansion_fx"):
				effect.queue_free()
	if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
		hd_view.world_view.clear_skill_fx()

func _exit_tree() -> void:
	for player_node: AudioStreamPlayer in [music, enemy_death_sound, enemy_hit_sound]:
		if is_instance_valid(player_node):
			player_node.stop()
			player_node.stream = null
	clear_combat_effects()

func enter_boss() -> void:
	if not can_interact_with_boss_gate(true):
		return
	var definition = level_catalog.find_level(level_id) if level_catalog else null
	var target_id: StringName = definition.boss_level_id if definition else &""
	var target = level_catalog.find_level(target_id) if level_catalog else null
	if target == null or target.kind != 2:
		hint.text = "尚未配置 Boss 场景，可继续探索"
		return
	portal_dialog.hide()
	var state := capture_run()
	# 场地种子只由开局种子和稳定关卡 ID 派生，不受击杀/掉落随机数影响。
	state.stage_seed = int((str(rng.seed) + ":" + String(target_id)).hash()) + 1
	var next = prepare_stage(target_id, state)
	if next == null:
		hint.text = "Boss 场景或布局加载失败，可继续探索；本局状态未改变"
		return
	record_greyford("boss_enter", {"target": target_id})
	RunConfig.set_handoff(state)
	publish_stage(next)
	RunConfig.take_handoff()

func start_boss_actor() -> void:
	player.locked = true
	boss = BOSS.instantiate()
	add_child(boss)
	var definition = level_catalog.find_level(level_id) if level_catalog else null
	boss.setup(actors, rng.randf() < 0.5, player.movement_bounds, definition.boss_style if definition else 0, definition.boss_name if definition else "腐化之源")
	enemies.append(boss.entry)
	update_camera(0.0)

func capture_run() -> Dictionary:
	var state := {"run_id": run_manager.run_id, "ability": workshop_combat.item_key,
		"workshop_combat": workshop_combat.snapshot(),
		"items": workshop_loadout.map(func(equipped): return equipped.item_key),
		"workshop_items": workshop_loadout.map(func(equipped): return equipped.snapshot()),
		"stage_seed": rng.seed, "rng_seed": rng.seed, "rng_state": rng.state, "run_rewards_saved": run_rewards_saved,
		"materials": run_manager.ledger.materials.duplicate(true),
		"settlement_status": run_manager.ledger.settlement_status, "skills": [],
		"chain_cooldowns": alchemy_system.skills.chain_cooldowns.duplicate(true),
		"synergy_cooldowns": alchemy_system.synergies.cooldowns.duplicate(true),
		"upgrade_rng_seed": alchemy_system.upgrades.rng.seed,
		"upgrade_rng_state": alchemy_system.upgrades.rng.state,
		"player_cooldown": player.cooldown, "legacy_brew": {}, "outdoor": {}}
	for key in ["hp", "xp", "level", "coins", "kills", "run_time", "until_attack", "hurt_cooldown", "inventory", "first_brew", "opening_supply_eligible"]:
		state[key] = get(key).duplicate(true) if get(key) is Array else get(key)
	for runtime in alchemy_system.skills.runtimes:
		state.skills.append({"id":runtime.skill_id, "level":runtime.level, "cooldown":runtime.cooldown_left,
			"cooldown_total":runtime.cooldown_total, "config":runtime.config.duplicate(true)})
	for key in ["pills", "equipped", "bag", "cooldowns"]:
		state.legacy_brew[key] = brew.get(key).duplicate(true)
	if is_instance_valid(hd_view):
		for key in ["view_angle", "cycle_time", "clock", "camera_offset"]:
			state.outdoor[key] = hd_view.world_view.get(key)
		state.outdoor.weather_state = {}
		for key in ["current", "elapsed", "cloud_cover", "snow_cover", "upcoming", "flash_timer"]:
			var value = hd_view.world_view.weather.get(key)
			state.outdoor.weather_state[key] = value.duplicate() if value is Array else value
	return state

func restore_run(state: Dictionary) -> void:
	var item_states: Array = state.get("workshop_items", [state.get("workshop_combat", {})])
	for index in mini(item_states.size(), workshop_loadout.size()):
		workshop_loadout[index].restore(item_states[index])
	_update_workshop_modifiers()
	for key in ["hp", "xp", "level", "coins", "kills", "run_time", "until_attack", "hurt_cooldown", "inventory", "first_brew", "opening_supply_eligible", "run_rewards_saved"]:
		if state.has(key):
			set(key, state[key])
	rng.seed = int(state.get("rng_seed", rng.seed))
	rng.state = int(state.get("rng_state", rng.state))
	run_manager.ledger.materials = state.materials.duplicate(true)
	run_manager.ledger.settlement_status = state.settlement_status
	for item in state.skills:
		if alchemy_system.skills.add_skill(item.id):
			var runtime: SkillRuntime = alchemy_system.skills.runtime_for(item.id)
			runtime.level = int(item.level)
			runtime.config = item.config.duplicate(true)
			runtime.cooldown_left = float(item.cooldown)
			runtime.cooldown_total = maxf(runtime.cooldown_left, float(item.get("cooldown_total", runtime.cooldown())))
	alchemy_system.skills.chain_cooldowns.clear()
	var previous_chain_cooldowns: Dictionary = state.get("chain_cooldowns", {})
	for chain: Dictionary in alchemy_system.skills.unlocked_chains():
		var chain_id := StringName(chain.id)
		if previous_chain_cooldowns.has(chain_id):
			alchemy_system.skills.chain_cooldowns[chain_id] = previous_chain_cooldowns[chain_id]
	alchemy_system.synergies.cooldowns = state.synergy_cooldowns.duplicate(true)
	alchemy_system.upgrades.rng.seed = int(state.upgrade_rng_seed)
	alchemy_system.upgrades.rng.state = int(state.upgrade_rng_state)
	player.cooldown = state.player_cooldown
	for key in state.legacy_brew:
		brew.set(key, state.legacy_brew[key].duplicate(true))

func on_brew_settled(accepted: bool, result: Dictionary) -> void:
	if not accepted:
		return
	first_brew = false
	var discoveries: Array = save.get_value("tutorial", "recipes", [])
	if not discoveries.has(result.skill):
		discoveries.append(result.skill)
		save.set_value("tutorial", "recipes", discoveries)
		persist()

# 升级三选一触发（由经验升级时调用）
func offer_upgrade() -> void:
	if not alchemy_system:
		return
	var candidates: Array = alchemy_system.roll_upgrades()
	if candidates.is_empty():
		return
	if is_instance_valid(upgrade_ui):
		upgrade_ui.offer(candidates)

func apply_upgrade(pick: Dictionary) -> void:
	if quick_alchemy and quick_alchemy.choosing and not quick_alchemy.choose(pick):
		show_pickup_notice("发现升级选择保存失败 · 请重试")
		return
	if alchemy_system:
		alchemy_system.apply_upgrade(pick)
		upgrades_chosen += 1

func on_upgrade_offered(candidates: Array) -> void:
	pass

# 元素联动效果回调（由 AlchemySystem 触发）
func on_synergy_effect(syn: Dictionary, at: Vector2) -> void:
	# 联动视觉 + 伤害（对范围内敌人结算一次）
	var radius: float = float(syn.get("radius", 100.0)) * 0.2
	var dmg: float = float(syn.get("damage", 20.0))
	var color: Color = syn.get("color", Color.WHITE)
	for entry in enemies:
		if entry.get("hp", 0.0) > 0.0 and is_instance_valid(entry.body):
			if entry.body.position.distance_to(at) <= radius:
				damage_brew_enemy(entry, dmg, 0.0, 1.0, color)
	SKILL_FX.explosion(effects, at, color, radius * 2.0)

# 技能释放视觉表现（由 SkillManager 通过 alchemy_system 回调触发）
# info: {"skill_id", "event", "from", "target", "color", "radius", "speed", "split_side", "state"}
func play_skill_fx(info: Dictionary) -> void:
	var skill_id: String = String(info.get("skill_id", ""))
	var combo := SKILLS.combo_by_id(StringName(skill_id))
	if not combo.is_empty():
		if ended or boss_death:
			return
		if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
			hd_view.world_view.show_skill_fx(info)
		elif NEW_SKILL_FX.supports(skill_id):
			NEW_SKILL_FX.start_canvas(effects, info)
		elif is_instance_valid(effects):
			if not is_instance_valid(combo_fx_canvas):
				combo_fx_canvas = COMBO_FX_CANVAS.new()
				effects.add_child(combo_fx_canvas)
			combo_fx_canvas.show_effect(info)
		return
	var event_name: String = String(info.get("event", "cast"))
	var behavior: String = String(info.get("behavior", ""))
	var from: Vector2 = info.get("from", Vector2.ZERO)
	var target: Vector2 = info.get("target", Vector2.ZERO)
	var color: Color = info.get("color", Color.WHITE)
	var radius: float = float(info.get("radius", 0.0))
	var speed: float = float(info.get("speed", 620.0))
	# HD 战斗视图不会直接显示 Actors 下的普通 2D 节点；同一施法事件
	# 只交给其 3D 呈现层，避免与下方 2D 特效双播；非 HD 才继续走 2D。
	if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
		hd_view.world_view.show_skill_fx(info)
		return
	if NEW_SKILL_FX.supports(skill_id):
		NEW_SKILL_FX.start_canvas(effects, info)
		return
	if EXPANSION_FX.supports(skill_id):
		EXPANSION_FX.start_fallback(effects, info)
		return
	var split_side := int(info.get("split_side", 0))
	if event_name == "split_cast":
		var sideways := from.direction_to(target).orthogonal()
		if sideways.is_zero_approx():
			sideways = Vector2.DOWN
		var center := from + Vector2(0, -24)
		SKILL_FX.explosion(effects, center - sideways * 14.0, Color("#78ebcf"), 12.0)
		SKILL_FX.explosion(effects, center + sideways * 14.0, Color("#d198ff"), 12.0)
		return
	if skill_id == "sk_alchemy_collision" and event_name == "impact":
		SKILL_FX.explosion(effects, target + Vector2(0, -10), Color("#f3ac64"), 22.0)
		return
	var state: Dictionary = info.get("state", {})
	if skill_id == "sk_brittle_mark" or (skill_id == "sk_alchemy_echo" and event_name == "mark_start"):
		if event_name == "impact" and radius > 0.0:
			SKILL_AREA_CANVAS.show_at(effects, target, radius, Color("#ffc77d"), 0.35)
		var visual := V2_SKILL_FX.start_fallback(effects, info)
		if visual:
			fallback_skill_visuals.append({"state":state, "node":visual, "follow_v2":true})
		return
	if split_side != 0:
		var accent := Color("#78ebcf") if split_side < 0 else Color("#d198ff")
		color = color.lerp(accent, 0.44)
	# 回退视图与 3D 共用逻辑状态，在真实发射、落地和区域开始时各播一次。
	var state_kind := String(state.get("kind", ""))
	if event_name == "impact" and skill_id in ["sk_blast_flask", "sk_gravity_stone", "sk_crystal_growth", "sk_alchemy_burst", "sk_alchemy_echo"]:
		var impact_radius := float(info.get("impact_radius", radius))
		if impact_radius > 0.0:
			SKILL_AREA_CANVAS.show_at(effects, target, impact_radius, color, 0.32, skill_id)
	if state_kind in ["projectile", "blast_flask"]:
		if event_name in ["cast", "flight"]:
			var ball: Node2D
			if skill_id in ["sk_soul_needle", "sk_spirit_gel"]:
				ball = V2_SKILL_FX.fallback_projectile(skill_id, state)
				if skill_id == "sk_soul_needle":
					ball.rotation = (state.get("direction", Vector2.RIGHT) as Vector2).angle()
			else:
				var sprite := Sprite2D.new()
				var glow := GradientTexture2D.new()
				glow.gradient = _material_gradient(color)
				glow.width = 20
				glow.height = 20
				glow.fill = GradientTexture2D.FILL_RADIAL
				glow.fill_from = Vector2(.5, .5)
				glow.fill_to = Vector2.ZERO
				sprite.texture = glow
				ball = sprite
			effects.add_child(ball)
			ball.position = (state.pos as Vector2) + Vector2(0, -24)
			fallback_skill_visuals.append({"state":state, "node":ball, "fade":0.0})
			return
		if event_name == "impact" and state_kind == "projectile":
			if split_side == 0:
				FX.hit(effects, target + Vector2(0, -24), .46)
			else:
				SKILL_FX.explosion(effects, target + Vector2(0, -24), color, 16.0)
			return
	if event_name == "zone_start" and state_kind in ["zone", "pull"]:
		var footprint = SKILL_AREA_CANVAS.show_at(effects, target, radius, color, 0.0, skill_id)
		if skill_id == "sk_corrosive_flask":
			footprint.use_acid_atlas(split_side, Color("#68dfd1") if split_side < 0 else Color("#d499fa"))
		fallback_skill_visuals.append({"state":state, "node":footprint, "fade":0.45, "opacity":1.0})
		return
	if skill_id.begins_with("sk_"):
		match event_name:
			"cast", "flight":
				if skill_id == "sk_soul_needle":
					SKILL_FX.line(effects, from, target, color)
				else:
					SKILL_FX.projectile(effects, from, target, color, speed)
			"zone_start":
				SKILL_FX.zone(effects, target, color, radius)
			"hop":
				SKILL_FX.line(effects, from, target, color)
			"impact":
				if skill_id == "sk_crystal_growth":
					SKILL_FX.ice_spike(effects, from, target, color)
				else:
					SKILL_FX.explosion(effects, target, color, clampf(radius, 16.0, 84.0))
		return
	match skill_id:
		"magic_bolt":
			SKILL_FX.magic_bolt(effects, from, target, color, speed)
			return
		"fireball":
			SKILL_FX.fireball(effects, from, target, color, maxf(radius, 30.0), speed)
			return
		"ice_spike":
			SKILL_FX.ice_spike(effects, from, target, color)
			return
		"thunder":
			SKILL_FX.thunder(effects, target, color)
			return
		"wind_blade":
			SKILL_FX.wind_blade(effects, from, target, color)
			return
		"cyclone":
			SKILL_FX.cyclone(effects, from, color, maxf(radius, 40.0))
			return
		"poison_fog":
			SKILL_FX.zone(effects, target, color, maxf(radius, 60.0))
			return
		"rockfall":
			SKILL_FX.rockfall(effects, target, color, maxf(radius, 50.0))
			return
		"beam":
			SKILL_FX.beam_strike(effects, from, target, color)
			return
		"earth_spike":
			SKILL_FX.earth_spike(effects, target, color)
			return
	match behavior:
		"projectile":
			SKILL_FX.projectile(effects, from, target, color, speed)
		"blast":
			SKILL_FX.blast(effects, from, target, color, maxf(radius, 30.0), speed)
		"line":
			SKILL_FX.line(effects, from, target, color)
		"instant":
			SKILL_FX.lightning(effects, target, color)
		"boomerang":
			SKILL_FX.line(effects, from, target, color)
		"orbit":
			SKILL_FX.orbit(effects, from, color, maxf(radius, 40.0))
		"zone":
			SKILL_FX.zone(effects, target, color, maxf(radius, 60.0))
		"aoe":
			SKILL_FX.aoe(effects, target, color, maxf(radius, 50.0))
		"beam":
			SKILL_FX.beam(effects, from, target, color)
		"spike":
			SKILL_FX.spike(effects, target, color)
		_:
			SKILL_FX.projectile(effects, from, target, color, speed)

func persist() -> bool:
	return ProfileStore.write_save(save, profile_path()) == OK

func advance_fallback_skill_visuals(delta: float) -> void:
	for index in range(fallback_skill_visuals.size() - 1, -1, -1):
		var visual := fallback_skill_visuals[index]
		var state: Dictionary = visual.state
		var node: Node2D = visual.node
		if not is_instance_valid(node):
			fallback_skill_visuals.remove_at(index)
			continue
		var finished := bool(state.get("finished", false))
		if visual.get("follow_v2", false):
			if finished:
				node.queue_free()
				fallback_skill_visuals.remove_at(index)
			else:
				V2_SKILL_FX.update_fallback(node, state)
		elif String(state.get("kind", "")) in ["projectile", "blast_flask"]:
			node.position = (state.pos as Vector2) + Vector2(0, -24)
			if finished:
				node.queue_free()
				fallback_skill_visuals.remove_at(index)
		elif finished:
			visual.fade = maxf(0.0, float(visual.fade) - delta)
			node.modulate.a = float(visual.get("opacity", 0.48)) * float(visual.fade) / .45
			if visual.fade <= 0.0:
				node.queue_free()
				fallback_skill_visuals.remove_at(index)

func skill_action_context() -> Dictionary:
	return {"moving":player.walked_this_frame and not player.locked,
		"walk_from":player.walk_from, "move_from":player.ordinary_from, "move_to":player.ordinary_to,
		"ordinary_motion":player.ordinary_motion and not player.locked, "forced_motion":player.forced_motion,
		"walk_speed":player.WALK_SPEED * player.walk_speed_scale, "dodge_ready":player.cooldown <= 0.0,
		"facing":player.direction, "missing_health":maxf(0.0, MAX_HP - hp),
		"heal":heal_player, "bounds":Rect2() if is_infinite_field() else player.movement_bounds,
		"heal_feedback":_show_restored_health,
		"clip_segment":_clip_combo_segment, "clip_walk":_clip_combo_walk,
		"clip_skill_width":_clip_skill_width,
		"valid_dew_ground":_combo_ground_clear, "valid_combo_ground":_combo_ground_clear,
		"gate_walk_clear":_gate_walk_clear, "gate_exit_valid":_gate_exit_valid,
		"hazards":_active_combo_hazards(), "interrupt_attack":_interrupt_combo_attack,
		"combo_damage":_damage_combo_enemy}

func _bounded_combo_target(from: Vector2, target: Vector2) -> Vector2:
	var bounds: Rect2 = active_map_bounds() if is_infinite_field() else player.movement_bounds
	return alchemy_system.skills.combo_rules.clip({"bounds": bounds}, from, target)

func _clip_combo_segment(from: Vector2, target: Vector2) -> Vector2:
	var end := _bounded_combo_target(from, target)
	if from.is_equal_approx(end):
		return end
	var query := PhysicsRayQueryParameters2D.create(actors.to_global(from), actors.to_global(end), 1)
	query.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return end
	var contact: Vector2 = actors.to_local(hit.position)
	return contact.move_toward(from, 0.5)

func _clip_combo_walk(from: Vector2, target: Vector2) -> Vector2:
	var end := _bounded_combo_target(from, target)
	var query := _combo_feet_query(from)
	var space := get_world_2d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return from
	if from.is_equal_approx(end):
		return end
	query.motion = actors.to_global(end) - actors.to_global(from)
	var fractions := space.cast_motion(query)
	return from.lerp(end, fractions[0]) if not fractions.is_empty() else from

func _clip_skill_width(from: Vector2, target: Vector2, width: float) -> Vector2:
	var dir := from.direction_to(target)
	if dir.is_zero_approx():
		return from
	var side := dir.orthogonal() * width * 0.5
	var bounds: Rect2 = active_map_bounds() if is_infinite_field() else player.movement_bounds
	var usable := bounds.grow_individual(-absf(side.x), -absf(side.y), -absf(side.x), -absf(side.y))
	if not usable.has_point(from):
		return from
	var end: Vector2 = alchemy_system.skills.combo_rules.clip({"bounds": usable}, from, target)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(0.1, width)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = 1
	query.transform = actors.global_transform * Transform2D(dir.angle(), from)
	var space := get_world_2d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return from
	query.motion = actors.to_global(end) - actors.to_global(from)
	var fractions := space.cast_motion(query)
	return from.lerp(end, fractions[0]) if not fractions.is_empty() else from

func _combo_feet_query(at: Vector2) -> PhysicsShapeQueryParameters2D:
	var feet: CollisionShape2D = player.get_node("Feet")
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet.shape
	query.collision_mask = 1
	query.transform = feet.global_transform
	query.transform.origin = actors.to_global(at) + feet.global_position - player.global_position
	return query

func _combo_ground_clear(at: Vector2) -> bool:
	var bounds: Rect2 = active_map_bounds() if is_infinite_field() else player.movement_bounds
	if not bounds.has_point(at) or (is_infinite_field() and not chunk_nodes.has(chunk_at(at))):
		return false
	return get_world_2d().direct_space_state.intersect_shape(_combo_feet_query(at), 1).is_empty()

func _gate_walk_clear(from: Vector2, target: Vector2) -> bool:
	return _combo_ground_clear(target) and _clip_combo_walk(from, target).distance_squared_to(target) <= 0.04

func _gate_exit_valid(from: Vector2, target: Vector2) -> bool:
	if not _combo_ground_clear(target) or (portal_ready and target.distance_to(portal_position) < 65.0):
		return false
	var query := PhysicsRayQueryParameters2D.create(actors.to_global(from), actors.to_global(target), 1)
	query.hit_from_inside = true
	var excluded: Array[RID] = []
	for block in blocks:
		if is_instance_valid(block) and block.has_meta("gate_crossable"):
			excluded.append(block.get_rid())
	query.exclude = excluded
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()

func _interrupt_combo_attack(entry: Dictionary, token: int, recovery: float) -> bool:
	var body := entry.get("body") as FIELD_ENEMY
	if not is_instance_valid(body) or int(body.windup_snapshot().get("token", -1)) != token:
		return false
	body.interrupt_windup(token, recovery)
	entry.windup = body.windup_snapshot()
	return true

func heal_player(amount: float) -> float:
	if not stage_active or not combat or ended or boss_death or hp <= 0.0 or amount <= 0.0:
		return 0.0
	var restored := minf(amount, maxf(0.0, MAX_HP - hp))
	hp += restored
	return restored

func _show_restored_health(amount: float, at: Vector2) -> void:
	var message := "+%s" % String.num(amount, 1).trim_suffix(".0")
	var tint := Color("#b3efad")
	if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
		hd_view.world_view.show_combat_text(at, message, tint)
	else:
		show_combat_text(at, message, tint)

func hurt(amount: float, knock_direction := Vector2.ZERO, source: Node2D = null) -> bool:
	if ended or boss_death or hurt_cooldown > 0 or player.dodge > 0 or amount <= 0.0:
		return false
	hurt_cooldown = 0.55
	var coat := independent_guard.mitigate(amount, player.position) if independent_guard else {}
	var after_coat := float(coat.get("amount", amount))
	var mica := 0.0
	if alchemy_system and alchemy_system.skills:
		mica = alchemy_system.skills.absorb_mica(after_coat, player.position)
	var received := after_coat - mica
	if received > 0.0 and aether_recipes.is_guarding():
		received = aether_recipes.intercept_damage(received, player.position, enemies, skill_action_context())
	var previous_hp := hp
	hp = maxf(0.0, hp - received)
	if hp < previous_hp:
		last_hp_loss_frame = Engine.get_physics_frames()
	if not coat.is_empty():
		var text := "雷衣 减伤 %.1f" % (amount - after_coat)
		var gold := Color("#ffde87")
		if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
			hd_view.world_view.show_combat_text(player.position, text, gold)
		else:
			show_combat_text(player.position, text, gold)
	if skill_mobility:
		skill_mobility.interrupt_dew()
	player.show_hurt()
	if hp <= 0:
		player.show_death()
		finish(false)
	else:
		if not knock_direction.is_zero_approx():
			player.knockback = knock_direction * 133.333
			player.knockback_time = 0.15
		if not coat.is_empty():
			independent_guard.counter(player.position, source, enemies, float(coat.counter_damage), skill_action_context())
	return true

func spawn_enemy(kind: int = -1) -> void:
	if not enemy_config:
		return
	var row := enemy_config.row_for_kind(kind) if kind >= 0 else enemy_config.pick_row(enemy_config.wave_index(run_time), rng.randf())
	add_enemy(row)

func add_enemy(row: ENEMY_ROW) -> void:
	if not row or row.kind < 0 or row.kind >= FIELD_ENEMY.Kind.size():
		return
	var area: Rect2 = player.movement_bounds
	var at := Vector2(rng.randf_range(area.position.x + 14.0, area.end.x - 14.0),
		area.position.y + 5.0 if player.position.y > area.get_center().y else area.end.y - 5.0)
	if is_infinite_field():
		for attempt in 24:
			at = player.position + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(640.0, 820.0)
			var blocked := false
			for block in blocks:
				var shape := block.get_child(0).shape as RectangleShape2D
				if Rect2(block.position - shape.size * 0.5, shape.size).grow(18.0).has_point(at):
					blocked = true
					break
			if not blocked:
				break
			if attempt == 23:
				return
	var body := FIELD_ENEMY.new()
	body.setup(row.kind, area, row.atlas)
	var stats: Dictionary = enemy_config.stats_for(row, run_time)
	body.configure_difficulty(stats.damage_multiplier, stats.speed_multiplier)
	actors.add_child(body)
	body.position = at
	enemies.append({"body": body, "hp": stats.hp, "max_hp": stats.hp, "boss": false,
		"flying": row.kind == FIELD_ENEMY.Kind.BAT})

func fire_web(at: Vector2, direction: Vector2, kind: int = FIELD_ENEMY.Kind.SPIDER,
		damage_multiplier := 1.0, source: Node2D = null) -> void:
	if kind == FIELD_ENEMY.Kind.MUSHROOM:
		spore_patches.append({"id": _next_hazard_id, "position": at, "remaining": 2.8,
			"next_hit": 0.32, "damage_multiplier": damage_multiplier, "source": source})
		_next_hazard_id += 1
	else:
		var water := kind == FIELD_ENEMY.Kind.WATER_SPIRIT
		web_shots.append({"position": at, "direction": direction, "remaining": 1.0 if water else 1.15,
			"water": water, "damage_multiplier": damage_multiplier, "source": source})
	web_layer.queue_redraw()

func advance_webs(delta: float) -> void:
	_reflect_enemy_shots(delta)
	if web_shots.is_empty() and spore_patches.is_empty():
		return
	advance_spores(delta)
	if ended:
		return
	for i in range(web_shots.size() - 1, -1, -1):
		var shot := web_shots[i]
		var at: Vector2 = shot.position
		var speed := 330.0 if shot.water else 280.0
		var step: Vector2 = shot.direction * speed * minf(delta, shot.remaining)
		var goal := at + step
		var ray := PhysicsRayQueryParameters2D.create(at, goal, 1)
		ray.hit_from_inside = true
		var obstacle := get_world_2d().direct_space_state.intersect_ray(ray)
		var player_at: Vector2 = player.global_position
		var end: Vector2 = obstacle.get("position", goal)
		var nearest := Geometry2D.get_closest_point_to_segment(player_at, at, end)
		var hit_player := nearest.distance_squared_to(player_at) <= 15.0 * 15.0
		if hit_player and not obstacle.is_empty():
			hit_player = (player_at - at).dot(shot.direction) < at.distance_to(end)
		shot.remaining -= delta
		if hit_player or not obstacle.is_empty() or shot.remaining <= 0.0 or not active_map_bounds().has_point(to_local(goal)):
			web_shots.remove_at(i)
		else:
			shot.position = goal
		if hit_player:
			hurt(FIELD_ENEMY.DAMAGE * float(shot.get("damage_multiplier", 1.0)), Vector2.ZERO,
				_living_damage_source(shot))
			if ended:
				return
	web_layer.queue_redraw()

func advance_spores(delta: float) -> void:
	for i in range(spore_patches.size() - 1, -1, -1):
		var patch := spore_patches[i]
		patch.remaining -= delta
		if patch.remaining <= 0.0:
			spore_patches.remove_at(i)
			continue
		patch.next_hit -= delta
		if patch.next_hit <= 0.0 and player.global_position.distance_squared_to(patch.position) <= FIELD_ENEMY.SPORE_RADIUS ** 2:
			patch.next_hit = 0.68
			if skill_mobility and skill_mobility.independent.hazard_safe(int(patch.get("id", -1)), player.position):
				continue
			hurt(FIELD_ENEMY.DAMAGE * float(patch.get("damage_multiplier", 1.0)), Vector2.ZERO,
				_living_damage_source(patch))
			if ended:
				return

func clear_webs() -> void:
	web_shots.clear()
	spore_patches.clear()
	if is_instance_valid(web_layer):
		web_layer.queue_redraw()

func _active_combo_hazards() -> Array[Dictionary]:
	var hazards: Array[Dictionary] = []
	for patch in spore_patches:
		var left := float(patch.remaining)
		if left > 0.0 and left <= 2.48 and patch.has("id"):
			hazards.append({"id":patch.id, "pos":actors.to_local(patch.position),
				"radius":FIELD_ENEMY.SPORE_RADIUS, "remaining":left})
	return hazards

func _living_damage_source(event: Dictionary) -> Node2D:
	var source: Variant = event.get("source")
	return source if is_instance_valid(source) else null

func _reflect_enemy_shots(delta: float) -> void:
	if independent_guard == null or ended or boss_death:
		return
	var flying: Array[Dictionary] = []
	for shot in web_shots:
		flying.append({"owner":web_shots, "shot":shot, "pos":actors.to_local(shot.position),
			"direction":shot.direction, "speed":330.0 if shot.water else 280.0, "left":shot.remaining})
	if is_instance_valid(boss):
		for shot: Dictionary in boss.shots:
			if float(shot.fade) < 0.0:
				flying.append({"owner":boss.shots, "shot":shot, "pos":shot.point,
					"direction":shot.direction, "speed":boss.SHOT_SPEED, "left":shot.life,
					"clip":_clip_boss_combo_shot})
	independent_guard.intercept(delta, player.position, flying, skill_action_context())

func _clip_boss_combo_shot(from: Vector2, target: Vector2) -> Vector2:
	var end: Vector2 = alchemy_system.skills.combo_rules.clip({"bounds":boss.travel_bounds}, from, target)
	return boss.wall_hit(from, end)

func draw_webs() -> void:
	for patch in spore_patches:
		var at := web_layer.to_local(patch.position)
		var radius := FIELD_ENEMY.SPORE_RADIUS
		var age: float = 2.8 - patch.remaining
		var visibility := minf(patch.remaining / 0.45, 1.0)
		var armed := age >= 0.32
		var id := int(patch.get("id", -1))
		var movement = skill_mobility.independent if skill_mobility else null
		var cuts: Array = movement.hazard_mask(id) if movement != null else []
		HAZARD_INK.paint(web_layer, at, radius, Color("#aa59ce"), age, armed, visibility, cuts)
	for shot in web_shots:
		var at := web_layer.to_local(shot.position)
		var direction: Vector2 = shot.direction
		if shot.water:
			web_layer.draw_line(at - direction * 18.0, at, Color("#319bcf"), 5.0, true)
			web_layer.draw_circle(at, 6.0, Color("#48c2fb"))
			web_layer.draw_circle(at + Vector2(-1, -2), 2.5, Color("#d0f8ff"))
		else:
			var lateral := direction.orthogonal()
			var tint := Color("#e1f2f7")
			web_layer.draw_line(at - direction * 16.0 + lateral * 3.0, at, tint, 1.6, true)
			web_layer.draw_line(at - direction * 16.0 - lateral * 3.0, at, tint, 1.6, true)
			web_layer.draw_circle(at, 4.0, tint)

func damage_brew_enemy(entry: Dictionary, damage: float, slow_seconds: float, slow_factor: float, color: Color) -> float:
	if ended or not enemies.has(entry):
		return 0.0
	if slow_seconds > 0.0 and slow_factor < 1.0:
		entry.slow_left = maxf(slow_seconds, float(entry.get("slow_left", 0.0)))
		entry.slow_factor = slow_factor
	# HD 技能已有专属 3D 表现，跳过通用 2D 命中爆点，防止同次命中重复显示。
	if not is_instance_valid(hd_view):
		if color.g > 0.62 and color.r < 0.5 and color.b < 0.55:
			var cloud: Node2D = FX.poison(effects, entry.body.position)
			get_tree().create_timer(2.0).timeout.connect(func() -> void:
				if is_instance_valid(cloud):
					cloud.queue_free())
		else:
			burst(entry.body.position, color)
	return damage_enemy(entry, damage)

func _damage_combo_enemy(_combo_id: StringName, entry: Dictionary, amount: float) -> bool:
	if ended or boss_death or not enemies.has(entry) or amount <= 0.0 or float(entry.get("hp", 0.0)) <= 0.0:
		return false
	return damage_enemy(entry, amount) > 0.0

func damage_enemy(entry: Dictionary, damage: float) -> float:
	if ended or boss_death or not enemies.has(entry) or damage <= 0.0 or float(entry.get("hp", 0.0)) <= 0.0:
		return 0.0
	damage = damage_with_vulnerability(entry, damage)
	var body: Node2D = entry.body
	var dealt := minf(damage, float(entry.hp))
	entry.hp -= dealt
	show_enemy_hit_feedback(entry, dealt)
	if entry.hp > 0:
		if hit_sound_cooldown <= 0.0:
			_play_audio(enemy_hit_sound)
			hit_sound_cooldown = .07
		return dealt
	var at := body.position
	enemies.erase(entry)
	if alchemy_system and alchemy_system.skills:
		alchemy_system.skills.discard_brittle_mark(entry)
	kills += 1
	_play_audio(enemy_death_sound)
	burst(at, Color(0.4, 0.8, 0.6))
	if entry.boss:
		defeated_art[body] = boss.art
		player.locked = true
		hint.text = "%s正在崩解" % boss.display_name
		boss_death = boss.play_death()
		boss_death.finished.connect(func() -> void:
			remove_defeated(body)
			boss_death = null
			drop_materials(at, false, true)
			finish(true), CONNECT_ONE_SHOT)
		return dealt
	if independent_field:
		independent_field.notify_kill(at, skill_action_context())
	defeated_art[body] = body.art
	var death: Tween = body.play_death()
	death.finished.connect(remove_defeated.bind(body), CONNECT_ONE_SHOT)
	# 素材掉落（V1.1 第3章）：按掉落表生成，自动拾取写入本局账本
	drop_materials(at, entry.get("elite", false), false, body.kind == FIELD_ENEMY.Kind.MUSHROOM)
	if kills == 8 and opening_supply_eligible:
		for i in 3:
			if inventory[i] == 0:
				inventory[i] = 1
	if kills % 24 == 0:
		inventory[4] += 1
	add_pickup(at + Vector2(-9, 0), 0)
	add_pickup(at + Vector2(9, 0), 1)
	return dealt

func show_enemy_hit_feedback(entry: Dictionary, damage: float) -> void:
	var body: Node2D = entry.body
	if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
		hd_view.world_view.show_damage_feedback(body.position, damage)
	else:
		show_damage_number(body.position, damage)
	if entry.boss:
		boss.show_hurt()
	else:
		body.show_hurt()

func remove_defeated(body: Node2D) -> void:
	defeated_art.erase(body)
	body.queue_free()

func damage_with_vulnerability(entry: Dictionary, damage: float) -> float:
	if alchemy_system and alchemy_system.skills:
		return damage * alchemy_system.skills.brittle_damage_multiplier(entry)
	return damage

func show_damage_number(at: Vector2, damage: float) -> void:
	show_combat_text(at, "−%d" % ceili(damage), Color(0.91, 1.0, .77))

func show_combat_text(at: Vector2, message: String, color: Color) -> void:
	var label := Label.new()
	label.text = message
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(.06, .09, .06, .85))
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effects.add_child(label)
	label.position = at - Vector2(label.get_combined_minimum_size().x * 0.5, 76.0)
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 22.0, .52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, .52)
	tween.chain().tween_callback(label.queue_free)

# 普通与精英掉落留在地面，Boss 掉落在胜利结算前直接入本局账本。
func drop_materials(at: Vector2, elite: bool, boss_entity: bool, mushroom := false) -> void:
	if not run_manager:
		return
	var enemy_type := "boss" if boss_entity else ("elite" if elite else "common")
	var drops: Array = DROP_TABLE.for_enemy_type(enemy_type)
	if mushroom and not boss_entity:
		drops = drops + DROP_TABLE.MUSHROOM_BONUS
	for entry in drops:
		if rng.randf() > float(entry.chance):
			continue
		var amount := rng.randi_range(int(entry.min), int(entry.max))
		if amount <= 0:
			continue
		if boss_entity:
			run_manager.collect_material(String(entry.material_id), amount)
		else:
			spawn_material_drop(at, String(entry.material_id), amount)

# 生成素材掉落实体（地面掉落物，等待玩家吸附拾取）
func spawn_material_drop(at: Vector2, material_id: String, amount: int, scatter := true) -> void:
	var color := _material_color(material_id)
	var sprite := Sprite2D.new()
	var tex := GradientTexture2D.new()
	tex.gradient = _material_gradient(color)
	tex.width = 16
	tex.height = 16
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.0, 0.0)
	sprite.texture = tex
	sprite.scale = Vector2.ONE * 0.9
	actors.add_child(sprite)
	sprite.position = at + (Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0)) if scatter else Vector2.ZERO)
	material_drops.append({"sprite": sprite, "material_id": material_id, "amount": amount})

func _material_color(material_id: String) -> Color:
	match material_id:
		"fire_powder": return Color(1.00, 0.55, 0.20)   # 火粉 橙红
		"dew": return Color(0.35, 0.75, 1.00)           # 露水 浅蓝
		"magic_shard": return Color(0.65, 0.45, 1.00)   # 魔法碎片 紫
		"wind_crystal": return Color(0.45, 0.90, 0.60)  # 风晶 翠绿
		"earth_core": return Color(0.70, 0.55, 0.35)    # 土髓 土棕
		"poison_sac": return Color("#b5e85e")
		"ember_core": return Color("#ff7438")
		_: return Color(0.9, 0.9, 0.9)

func _material_gradient(color: Color) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(color.r, color.g, color.b, 0.95), Color(color.r, color.g, color.b, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	return g

func on_material_collected(run_id: String, material_id: String, amount: int) -> void:
	if workshop_combat:
		workshop_combat.refresh_tracking(profile_store, run_manager.ledger)
	# HUD 获得提示（V1.1 第3.3节）：短暂显示最近获得的素材
	var name := MATERIALS.name_of(material_id)
	show_pickup_notice("%s ×%d" % [name, amount])

# 短暂获得提示（覆盖 hint 约 1.2 秒）
func show_pickup_notice(text: String) -> void:
	pickup_notice = text
	pickup_notice_time = 1.2

# 统一素材结算（V1.1 第4章）：所有返回入口调用
func settle_run() -> bool:
	if run_rewards_saved:
		return true
	if not run_manager:
		return false
	if profile_store.has_settled(run_manager.run_id):
		run_rewards_saved = true
		return true
	var before: Dictionary = profile_store.snapshot()
	if town_first_clear and not town_done(&"c01_cleared"):
		save.set_value("town_story", "c01_cleared", true)
		for id: String in TOWN_DIALOGUES[3].first_clear_materials:
			profile_store.material_inventory[id] = profile_store.material_count(id) + TOWN_DIALOGUES[3].first_clear_materials[id]
	save.set_value("village", "coins", int(save.get_value("village", "coins", 0)) + coins)
	if quick_alchemy and not quick_alchemy.receipt.is_empty():
		var settled_receipt: Dictionary = quick_alchemy.receipt.duplicate(true)
		settled_receipt.erase("state")
		save.set_value(QUICK_ALCHEMY.SECTION, run_manager.run_id + ":" + QUICK_ALCHEMY.POINT_ID, settled_receipt)
	if not run_manager.settle_run_materials("exit"):
		profile_store.restore(before)
		return false
	run_rewards_saved = true
	return true

func leave_run(to_menu := false) -> void:
	if not ended:
		finish(false)
	if not settle_run():
		$Interface/RunSettlement/Panel/Summary/Status.text = "保存失败，本局收益已保留。"
		return
	RunConfig.reset()
	var village = level_catalog.find_level(&"village_greyford") if level_catalog else null
	var village_path: String = village.scene_path if village else "res://scenes/levels/village_greyford.tscn"
	var packed := load("res://scenes/menu.tscn" if to_menu else village_path) as PackedScene
	if packed == null:
		$Interface/RunSettlement/Panel/Summary/Status.text = "返回场景加载失败，本局已保存。"
		return
	var next = packed.instantiate()
	_replace_scene(next)

func _replace_scene(next: Node) -> void:
	# All field exits preserve the active profile path before the new scene's _ready().
	next.save_path = save_path
	var tree := get_tree()
	tree.root.remove_child(self)
	tree.root.add_child(next)
	tree.current_scene = next
	queue_free()

func add_pickup(at: Vector2, kind: int, origin_xp := false) -> void:
	var sprite := make_sprite(DROPS[kind], at, Vector2(21, 21))
	var motes: CPUParticles2D
	if kind == 1 and pickups.filter(func(drop: Dictionary) -> bool: return drop.motes != null).size() < 24:
		motes = FX.xp_motes(sprite)
	pickups.append({"sprite": sprite, "kind": kind, "motes": motes, "origin_xp": origin_xp})
	if kind == 0:
		FX.coin_shine(sprite)

func burst(at: Vector2, color: Color) -> void:
	FX.burst(effects, at, color)

func attack_feedback(at: Vector2) -> void:
	var impact := FX.hit(effects, at)
	var tint := Color(1.0, 0.32, 0.55)
	if is_instance_valid(hd_view):
		hd_view.world_view.raise_attack(impact, player.position, at, tint)
	else:
		FX.trail(effects, player.position - Vector2(0, 30), at, tint)

func finish(victory: bool) -> void:
	if ended:
		return
	town_first_clear = victory and level_id == &"greyford_01_boss" and town_done(&"V02")
	ended = true
	if field_events and field_events.timed:
		field_events.reset_charge("hp_loss" if hp <= 0.0 and last_hp_loss_frame == Engine.get_physics_frames() else "run_ended")
	clear_combat_effects()
	clear_webs()
	player.locked = true
	if brew:
		brew.cancel_run()
	if is_instance_valid(boss):
		boss.stop_attacks()
	# 统一素材结算：本局已拾取素材全部带出（V1.1 第4章）
	var saved := settle_run()
	# 未拾取的地面素材掉落不带出（V1.1 第4.1节），清理
	for drop in material_drops:
		if is_instance_valid(drop.sprite):
			drop.sprite.queue_free()
	material_drops.clear()
	var ledger: RunMaterialLedger = run_manager.ledger
	var lines := PackedStringArray(["素材 +%d" % ledger.total()])
	for id in MATERIALS.ids():
		var count := ledger.count(id)
		if count > 0:
			lines.append("%s ×%d" % [MATERIALS.name_of(id), count])
	var summary := $Interface/RunSettlement/Panel/Summary
	summary.get_node("Title").text = "%s已击败" % boss.display_name if victory else "试炼结束"
	summary.get_node("Materials").text = "\n".join(lines)
	summary.get_node("Status").text = "已结算 %d 金币" % coins if saved else "保存失败，本局收益已保留。"
	$Interface/RunSettlement.show()
