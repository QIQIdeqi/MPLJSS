extends Node2D

const BINDINGS := preload("res://scripts/settings/controls.gd")

const FAMILY_HITS := preload("res://scripts/family_hit_traits.gd")
const FIELD_ENEMY := preload("res://scripts/field_enemy.gd")
const FAUNA := preload("res://scripts/field_fauna_art.gd")
const ENEMY_WAVES := preload("res://levels/enemy_wave_table.gd")
const ENEMY_ROW := preload("res://levels/enemy_spawn_row.gd")
const DROPS := [preload("res://art/coin.png"), preload("res://art/xp.png")]
const HD_BATTLE := preload("res://scripts/hd_battle_view.gd")
const HD_VILLAGE := preload("res://scripts/hd_village_view.gd")
const QUEST_HUD := preload("res://ui/story_ui/quest_hud.gd")
const DASH_STAMINA_HUD := preload("res://ui/story_ui/stamina_hud.gd")
const QUEST_DIRECTION := preload("res://ui/story_ui/quest_direction.gd")
const QUEST_GUIDE := preload("res://scripts/story_workbench/village_quest_guide.gd")
const COTTAGE := preload("res://scripts/cottage_interior.gd")
const TOWN_PANEL := preload("res://scripts/ui/story_dialogue.gd")
const VILLAGE_LAYOUT := preload("res://scripts/village_v2_gameplay_runtime.gd")
const STORY_PLAN_PATH := "res://stories/town_quest_plan.tres"
const STORY_ACTION_CATALOG := preload("res://scripts/story_workbench/action_catalog.gd")
const STORY_EXECUTOR := preload("res://scripts/story_workbench/action_executor.gd")
const STORY_QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const STORY_NPCS := preload("res://scripts/story_workbench/npc_runtime.gd")
const STORY_DIALOGUE := preload("res://data/dialogue/village_dialogue.gd")
const STORY_BOOK_PRESENTATION := preload("res://scripts/story_workbench/book_presentation.gd")
const STORY_BOOK_HANDOFF := preload("res://scripts/story_workbench/book_handoff.gd")
const STORY_QUEUE_PLAYBACK := preload("res://scripts/story_workbench/queue_playback.gd")
const TOWN_INTERACTION_PROMPT := preload("res://ui/story_ui/interaction_prompt.gd")
const SYSTEM_NOTICE := preload("res://ui/story_ui/system_notice_banner.gd")
const TOWN_SOLDIER_RADIUS := 36.0
const TOWN_GUARD_ID := &"npc_guard_stay"
const FOG_GATE_GUARD_WARNING := "外面危险，现在千万别出去。"
const BREW := preload("res://scenes/brew.tscn")
const BOSS := preload("res://scenes/boss_arena.tscn")
const CONTACT_FEEDBACK := preload("res://scripts/run/combat_contact_feedback.gd")
const FX := preload("res://scripts/battle_fx.gd")
const SKILL_FX := preload("res://scripts/skill_fx.gd")
const HAZARD_INK := preload("res://scripts/fx/hazard_ground_ink.gd")
const SKILL_AREA_CANVAS := preload("res://scripts/fx/skill_area_canvas.gd")
const V2_SKILL_FX := preload("res://scripts/v2_skill_fx.gd")
const EXPANSION_FX := preload("res://scripts/skill_expansion_fx.gd")
const NEW_SKILL_FX := preload("res://scripts/eleven_skill_fx.gd")
const SIMPLE_FAMILY_FX := preload("res://scripts/simple_family_fx.gd")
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
const WORLD_EVENTS := preload("res://scripts/world_events/runtime.gd")
const FLOAT_TEXT := preload("res://scripts/fx/combat_float_text.gd")
const CRITICAL_HITS := preload("res://scripts/run/critical_hits.gd")
const WORLD_EVENT_ARRIVAL := preload("res://scripts/world_events/enemy_arrival_fx.gd")
const BOSS_VICTORY := preload("res://scripts/run/boss_victory.gd")
const BATTLE_SUMMARY := preload("res://ui/battle_summary.gd")
const ENTRY_RESULTS := preload("res://scripts/hd2d/regions/entry_results.gd")
const LOOT_MOTION := preload("res://scripts/run/loot_motion.gd")
const LOOT_VISUAL := preload("res://scripts/run/loot_visual.gd")
const LEVEL_FEEDBACK := preload("res://scripts/fx/level_up_feedback.gd")
const LEVEL_ALCHEMY_AUTO_DELAY := 1.0
const QUALITY_BATTLE := preload("res://scripts/run/quality_battle.gd")
const QUALITY_PANEL := preload("res://scripts/upgrade/quality_rune_panel.gd")
const QUALITY_GATHERING := preload("res://scripts/alchemy/quality_gathering.gd")
const TALENT_EXPEDITION := preload("res://scripts/run/talent_expedition.gd")
const WORKSHOP_TALENTS := preload("res://scripts/alchemy/workshop_talents.gd")
const GATE_PROGRESS := preload("res://scripts/world_events/gate_progress.gd")
const ALCHEMY_SYSTEM := preload("res://scripts/alchemy/alchemy_system.gd")
const WORKSHOP_COMBAT := preload("res://scripts/alchemy/workshop_combat.gd")
const SKILL_ALCHEMY := preload("res://scripts/upgrade/skill_alchemy_panel.gd")
const ENTRY_SELECT := preload("res://scenes/entry_select_ui.tscn")
const WORKBENCH := preload("res://scenes/workbench_ui.tscn")
const TALENT_TREE := preload("res://scenes/talent_tree_ui.tscn")
const TALENT_SERVICE := preload("res://scripts/talents/talent_service.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const DROP_TABLE := preload("res://data/materials/drop_table.gd")
const RECIPES := preload("res://data/materials/recipe_data.gd")
const STORY_PROFILE_ACTIONS := preload("res://scripts/story_workbench/profile_actions.gd")
const NORMAL_LAYOUT := preload("res://levels/normal.tres")
const BOSS_LAYOUT := preload("res://levels/boss.tres")
var GATE := Vector2.ZERO
## An optional edited Greyford survey for a separate level or a layout preview.
@export_file("*.json") var village_survey_file: String
var village_layout: VILLAGE_LAYOUT
const PORTAL := LEVEL_PRESET.DEFAULT_PORTAL
const SPAWN := Vector2(640, 430)
const BOSS_SPAWN := Vector2(640, 450)
const MAP := LEVEL_PRESET.MAP_BOUNDS
const CAMERA_ZOOM := 1.45
const MAX_HP := 76.0
const ORDINARY_PRESSURE := preload("res://levels/ordinary_pressure.gd")
const BASIC_BOLT_REACH := 148.0
const BASIC_BOLT_SPEED := 620.0
const BASIC_BOLT_RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")

@export var combat := false
@export var enemy_config: ENEMY_WAVES
@export var field_seed: int = 0
@export_range(0.0, 1.0, 0.01) var crit_chance := CRITICAL_HITS.BASE_CHANCE
@export_range(1.0, 10.0, 0.01) var crit_multiplier := CRITICAL_HITS.BASE_MULTIPLIER
var critical_hits := CRITICAL_HITS.new()
var terrain_seed := 0
@export var save_path := "user://progress.cfg"
@export var level_id: StringName = &""
@export var layout_preset: LEVEL_PRESET
@export var spawn_position := SPAWN
@export var stage_is_boss := false
@export var story_plan: Resource

## Optional shop button handler. A commerce system can listen with its own UI.
signal story_shop_requested(npc_id: String, shop_id: String)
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
var _enemy_step: Array[Dictionary] = []
var _enemy_contacts := preload("res://scripts/field_enemy_contacts.gd").new()
const BATTLE_POOL := preload("res://scripts/run/combat_object_pool.gd")
var combat_pool := BATTLE_POOL.new()
var defeated_art: Dictionary[Node2D, Sprite2D] = {}
var pickups: Array[Dictionary] = []
var props: Array[Node2D] = []
var blocks: Array[StaticBody2D] = []
var run_time := 0.0
const ELITE_INTERVAL := 180.0
const ELITE_RETRY_SECONDS := 0.5
const TIMED_CALF_HP := 100.0
var _timed_elite_period := 0
var _timed_elite_retry := 0.0
var until_spawn := 0.0
var paced_kills := 0
var _pacing_level := -1
var _pacing_recovering := false
var _pacing_attacks_left := 0
var _pacing_ranged_left := 0
var until_attack := 0.0
var hurt_cooldown := 0.0
var hp := MAX_HP
var level_feedback: LEVEL_FEEDBACK
var _level_alchemy_pending := false
var _level_alchemy_remaining := 0.0
var quality_battle: QUALITY_BATTLE
var trial_battle
var quality_rune_panel: QUALITY_PANEL
var quality_checkpoint_pending := false
var talent_run := TALENT_EXPEDITION.new()
var quality_gathering: QUALITY_GATHERING
var skill_points := 0
var skill_draft: Array = []
var skill_alchemy_panel: Control
var _skill_alchemy_in_charge_of_pause := false
var level_sound: AudioStreamPlayer
var xp := 0
var coins := 0
var level := 1
var kills := 0
var kills_by_kind: Dictionary = {}
var boss_fight_seconds := 0.0
var boss_victory: BOSS_VICTORY
var battle_summary: BATTLE_SUMMARY
var victory_return_gate := false
var return_at_fog_gate := false
var enemy_death_sound: AudioStreamPlayer
var enemy_hit_sound: AudioStreamPlayer
var contact_feedback: CONTACT_FEEDBACK
var hit_sound_cooldown := 0.0
var _last_hit_sound_weight := 0
var _last_death_audio_msec := -1000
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
var entry_select_ui
var workbench_ui
var talent_tree_ui
var talent_service: TALENT_SERVICE
var cottage := COTTAGE.new()
var village_view: HD_VILLAGE
var quest_hud_view: Control
var quest_arrow_view: Control
var quest_guide := QUEST_GUIDE.new()
var _town_guide_render := {}
@onready var town_panel: TOWN_PANEL = get_node_or_null("Interface/TownDialogue")
var active_dialogue: Resource
var town_avg_playing := false
var _hidden_dialogue_controls: Array[CanvasItem] = []
var _battle_dialogue_prior_lock := false
var _town_dialogue_click_until := 0
var town_candidate: StringName = &""
var town_fog_gate_handle := &"gate"
var practice_yard := preload("res://scripts/village_practice_yard.gd").new()
var town_challenger: StringName = &""
var town_challenger_time := 0.0
var town_notice: SYSTEM_NOTICE
var town_soldier_near := false
var town_locked_notice := ""
var town_captain_post: StringName = &"V01"
var town_escape_guard := 0.0
var menu_confirm_dialog: ConfirmationDialog
var town_page := 0
var town_first_clear := false
var story_quest := STORY_QUEST.new()
var story_npcs := STORY_NPCS.new()
var story_dialogues: Dictionary = {}
var story_base_interaction_ids: Dictionary = {}
var story_progress_stamp := 0
var story_ui_intents: Array[Dictionary] = []
var story_committed_ui: Array[Dictionary] = []
var story_transaction_error := ""
var story_profile_effects := false
var town_interaction_menu: PopupMenu
var town_menu_npc_id := ""
var town_menu_choices: Array[Dictionary] = []
var town_menu_revision := 0
var town_prompt: TOWN_INTERACTION_PROMPT
var run_victory := false
var story_leave_busy := false
var story_post_snapshot: Array[Dictionary] = []
var story_post_frozen := false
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
const AUDIO_V0217 := preload("res://scripts/audio/candidate_audio_v0217.gd")
var _candidate_score: AUDIO_V0217
var _candidate_audio_edge: Dictionary = {}
var hd_view: HD_BATTLE
var portal: Node2D
var portal_position := PORTAL
var portal_dialog: ConfirmationDialog
var gate_brew_button: Button
var gate_mix_button: Button
var portal_ready := false
const BOSS_GATE_REVEAL_SECONDS := 2.10
var first_boss_tip := ""
var boss_gate_opened_at := 0.0
var boss_gate_reveal_age := BOSS_GATE_REVEAL_SECONDS
var boss_gate_progress: GATE_PROGRESS
var first_gate_prompt := false
var first_gate_confirm := false
var last_hp_loss_frame := -1
var upgrades_chosen := 0
const ROAD_REMATCH=preload("res://scripts/run/road_rematch.gd")
var road_choice:=false
var ended := false
var first_brew := false
var opening_supply_eligible := false
var save := ConfigFile.new()
var level_catalog: Resource
var stage_active := true
var startup_error := ""
var startup_complete := false
var _opening_fx
var incoming_run: Dictionary = {}
# null 表示保留旧入口的已保存预设。雾门传入 [] 时明确只用魔法弹。
var _gate_loadout: Variant = null
var entry_busy := false
var run_rewards_saved := false
var infinite_layout
var field_events: FIELD_EVENTS
var world_events: WORLD_EVENTS
var quick_alchemy: QUICK_ALCHEMY
var chunk_nodes: Dictionary = {}
var dormant_drops: Dictionary = {}
var last_stream_chunk := Vector2i(2147483647, 2147483647)

func is_infinite_field() -> bool:
	return combat and not stage_is_boss and layout_preset != null and layout_preset.infinite

func chunk_at(at: Vector2) -> Vector2i:
	var size := Vector2(layout_preset.chunk_size)
	return Vector2i(floori(at.x / size.x), floori(at.y / size.y))

## A finite map can extend beyond the fixed-sized effects capture.
func follows_player_combat_canvas() -> bool:
	return is_infinite_field()

## XZ remains the movement space. Flat levels return zero and never
## opt into height checks, keeping all existing adventure content intact.
func surface_height_px(_at: Vector2) -> float:
	return 0.0

func has_elevated_surface() -> bool:
	return false

func ground_contact_between(from: Vector2, to: Vector2, tolerance := 30.0) -> bool:
	return not has_elevated_surface() or absf(surface_height_px(from)-surface_height_px(to)) <= tolerance

func ground_effect_reaches(from: Vector2, to: Vector2) -> bool:
	return ground_contact_between(from,to)


## Optional shared navigation policy for authored layouts with real boundaries.
func _terrain_enemy_goal(_entry: Dictionary, _target: Vector2) -> Vector2:
	return Vector2.INF

func _step_enemy_motion(from: Vector2, to: Vector2, entry: Dictionary) -> Vector2:
	var start: Vector2 = actors.to_local(from)
	var limit := _limit_terrain_enemy_motion(start, actors.to_local(to))
	return actors.to_global(independent_field.stop_enemy_motion(entry, start, limit))

func _enemy_can_reach_player(body: FIELD_ENEMY) -> bool:
	return ground_contact_between(body.position, player.position)

func _limit_terrain_enemy_motion(_from: Vector2, to: Vector2) -> Vector2:
	return to

func _clip_terrain_bolt(_from: Vector2, to: Vector2) -> Vector2:
	return to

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
		var at := LOOT_MOTION.storage_position(drop)
		if chunk_at(at) == coord:
			stored.append({"position": at, "kind": drop.kind})
			drop.sprite.queue_free()
			pickups.remove_at(i)
	for i in range(material_drops.size() - 1, -1, -1):
		var drop := material_drops[i]
		var at := LOOT_MOTION.storage_position(drop)
		if chunk_at(at) == coord:
			stored.append({"position": at, "material_id": drop.material_id, "amount": drop.amount})
			drop.sprite.queue_free()
			material_drops.remove_at(i)
	if not stored.is_empty():
		dormant_drops[coord] = stored

func restore_chunk_drops(coord: Vector2i) -> void:
	for drop in dormant_drops.get(coord, []):
		if drop.has("kind"):
			add_pickup(drop.position, drop.kind)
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

func _refresh_bindings() -> void:
	if talent_button:
		talent_button.text = "炼金天赋 [%s]" % BINDINGS.label("talent_tree")
	var exit_hint := get_node_or_null("Interface/RunSettlement/Panel/Summary/Return")
	if exit_hint:
		exit_hint.text = BINDINGS.label("interact") + " 返回村庄"

# The optional tool lives under addons/ (excluded from exported packs).
# Never preload it, register it as an autoload, or use debug as a gate:
# standalone debug exports also run on the template binary.
var _play_tool: CanvasLayer

func _editor_play() -> bool:
	return OS.has_feature("editor") and not OS.has_feature("template") and not Engine.is_editor_hint()

func _enter_tree() -> void:
	if _editor_play() and OS.get_cmdline_user_args().has("--trial-gm"):
		ready.connect(_attach_play_tool, CONNECT_ONE_SHOT)

func _attach_play_tool() -> void:
	var path := "res://addons/editor_gm/panel.gd"
	if not _editor_play() or not startup_complete or is_instance_valid(_play_tool) or not ResourceLoader.exists(path):
		return
	_play_tool = load(path).new()
	add_child(_play_tool)
	player.play_tool = _play_tool

func _tool_active() -> bool:
	return is_instance_valid(_play_tool) and _editor_play()

func experience_award(amount: int) -> int:
	return _play_tool.experience(amount) if _tool_active() else amount

func _ready() -> void:
	BINDINGS.watch(self)
	add_child(preload("res://scripts/quest_journal.gd").new())
	if not OS.get_cmdline_user_args().has("--migration-test"):
		var load_error := ProfileStore.load_save(save, save_path)
		if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
			startup_error = "存档读取失败，请保留存档并检查文件。"
	level_catalog = load("res://levels/catalog.tres")
	if story_plan == null:
		story_plan = load(STORY_PLAN_PATH) if ResourceLoader.exists(STORY_PLAN_PATH) else null
	if story_plan == null and startup_error.is_empty():
		startup_error = "剧情配置未找到。"
	if not combat:
		var doc:Dictionary={}
		if not village_survey_file.is_empty():doc=JSON.parse_string(FileAccess.get_file_as_string(village_survey_file))
		village_layout=VILLAGE_LAYOUT.new(doc)
		if story_plan!=null and story_plan.resource_path==STORY_PLAN_PATH:
			story_plan=village_layout.place_story(story_plan)
	_setup_story_quest()
	if level_id == &"":
		level_id = &"greyford_01" if combat else &"village_greyford"
	var definition = level_catalog.find_level(level_id) if level_catalog else null
	if definition:
		layout_preset = definition.layout
		enemy_config = definition.enemy_config
		spawn_position = definition.spawn_position if combat else village_layout.to_pixel(village_layout.story_point("spawn"))
		stage_is_boss = definition.kind == 2

	if has_node("EntrySpawn"):
		$EntrySpawn.position = spawn_position
	player.position = spawn_position
	player.valid_dodge_destination = _valid_dodge_destination
	if not combat:
		# Sample the door after Lilita has moved on the same physics tick.
		player.process_physics_priority = process_physics_priority - 1
		village_layout.setup_targets(self)
		if return_at_fog_gate:
			spawn_position = village_layout.fog_gate_return_spawn()
			player.position = spawn_position
			if has_node("EntrySpawn"):
				$EntrySpawn.position = spawn_position
	$Interface.visible = stage_active
	setup_combat_canvas()
	if combat:
		var recover := QUICK_ALCHEMY.saved_receipt(save, RunConfig.entry_id)
		var settled: Array = save.get_value("settled_runs", "ids", [])
		if level_id == &"greyford_01" and incoming_run.is_empty() and recover.has("state") and not settled.has(RunConfig.entry_id):
			incoming_run = QUICK_ALCHEMY.resume_state(recover)
			field_seed = int(incoming_run.stage_seed)
		if field_seed == 0:
			rng.randomize()
		else:
			rng.seed = field_seed
		critical_hits.start(rng.seed)
		if not generate_field(stage_is_boss, rng.seed):
			startup_error = "关卡随机布局无法生成，请调整物件数量或密度。"
			stage_active = false
			return
		setup_enemy_hazards()
		enemy_death_sound = AudioStreamPlayer.new()
		enemy_death_sound.bus = &"SFX"
		enemy_death_sound.stream = preload("res://audio/S_EnemyDeath.wav")
		enemy_death_sound.volume_db = -16
		add_child(enemy_death_sound)
		enemy_hit_sound = AudioStreamPlayer.new()
		enemy_hit_sound.bus = &"SFX"
		enemy_hit_sound.stream = preload("res://audio/S_EnemyHit.wav")
		enemy_hit_sound.volume_db = -13.0
		add_child(enemy_hit_sound)
		contact_feedback = CONTACT_FEEDBACK.new()
		$Interface.add_child(contact_feedback)
		contact_feedback.attach(self)
		brew = BREW.instantiate()
		$Interface.add_child(brew)
		brew.attach(self)
		$Interface/CombatHUD.attach(self, MAP)
		level_feedback = LEVEL_FEEDBACK.new()
		$Interface.add_child(level_feedback)
		level_feedback.setup(self)
		level_sound = AudioStreamPlayer.new()
		level_sound.bus = &"SFX"
		level_sound.stream = preload("res://audio/S_BrewDone.wav")
		level_sound.volume_db = -12.0
		add_child(level_sound)
		brew.brew_settled.connect(on_brew_settled)
		var fallback: Array = [incoming_run.ability] if incoming_run.has("ability") else RunConfig.selected_items
		setup_combat_skills(incoming_run.get("items", fallback))
		# 本局素材账本 + 永久库存（V1.1 资源闭环）
		profile_store = ProfileStore.new()
		profile_store.setup(save, profile_path())
		if _gate_loadout is Array and incoming_run.is_empty():
			# 仅修改待发布场景自己的档案，失败时整份丢弃。新雾门不继承旧的定纹或罗盘选择。
			if not profile_store.stage_gate_loadout(_gate_loadout):
				startup_error = "技能库存已变动，请调整编成。"
				return
			_gate_loadout = null
		_refresh_story_after_loading()
		run_manager = RunManager.new()
		run_manager.setup(profile_store)
		var active_run_id := String(incoming_run.get("run_id", RunConfig.entry_id))
		run_manager.start_run(active_run_id if not active_run_id.is_empty() else RunConfig.new_run_id())
		run_manager.material_collected.connect(on_material_collected)
		var quality_state: Dictionary = incoming_run.get("quality_battle", {})
		if incoming_run.has("quality_battle") and int(quality_state.get("version", 0)) not in [1, QUALITY_BATTLE.VERSION]:
			startup_error = "此局使用其他版本的战斗规则，请保留原存档。"
			return
		if incoming_run.is_empty() or not quality_state.is_empty():
			_setup_quality_battle(quality_state)
		else:
			skill_alchemy_panel = SKILL_ALCHEMY.new()
			$Interface.add_child(skill_alchemy_panel)
			skill_alchemy_panel.call("setup", self)
			skill_alchemy_panel.closed.connect(_release_skill_alchemy_pause)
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
		portal_dialog.dialog_text = "进入废弃粮仓挑战庄园主？\n保留当前生命、材料和丹药，挑战结束后结算。"
		portal_dialog.ok_button_text = "进入挑战"
		portal_dialog.cancel_button_text = "继续探索"
		portal_dialog.exclusive = true
		portal_dialog.confirmed.connect(enter_boss)
		if level_id==&"greyford_01":
			gate_mix_button=portal_dialog.add_button("野外调和",true,"field_mix")
			gate_mix_button.hide()
			gate_brew_button=portal_dialog.add_button("取雾露调和",false,"distill")
			gate_brew_button.hide()
			portal_dialog.custom_action.connect(_offer_gate_brew)
		$Interface.add_child(portal_dialog)
		preload("res://scripts/hd2d/folio.gd").attach_dialog(portal_dialog)
		if not incoming_run.is_empty():
			restore_run(incoming_run)
			if not quality_battle and incoming_run.has("quick_alchemy_pick"):
				apply_upgrade(incoming_run.quick_alchemy_pick)
		if level_id == &"greyford_01" or not QUICK_ALCHEMY.saved_receipt(save, run_manager.run_id).is_empty():
			quick_alchemy = QUICK_ALCHEMY.new()
			quick_alchemy.setup(self)
		if stage_is_boss:
			start_boss_actor()
		elif enemy_config:
			var opening: Dictionary = enemy_config.plan(level, run_time)
			var count := mini(enemy_config.opening_count, int(opening.capacity))
			var phase := rng.randf()
			for i in count:
				var roll := (i + phase) / count
				add_enemy(enemy_config.pick_row(level, roll), true)
			until_spawn = float(opening.interval)
		if incoming_run.has("resume_position"):
			player.position = incoming_run.resume_position
		if stage_is_boss and incoming_run.has("resume_boss_hp"):
			_restore_boss_checkpoint()
		if stage_active:
			activate_stage()
	else:
		profile_store = ProfileStore.new()
		profile_store.setup(save, profile_path())
		_refresh_story_after_loading()
		talent_service = TALENT_SERVICE.new(profile_store)
		if startup_error.is_empty():
			talent_service.migrate_in_village()
		var last_level := StringName(save.get_value("entry", "level_id", "greyford_01"))
		if level_catalog and level_catalog.find_level(last_level):
			RunConfig.selected_level_id = last_level
		entry_select_ui = ENTRY_SELECT.instantiate()
		add_child(entry_select_ui)
		entry_select_ui.setup(self, profile_store, level_catalog)
		entry_select_ui.confirmed.connect(on_entry_confirmed.bind(true))
		entry_select_ui.cancelled.connect(RunConfig.cancel_entry)
		workbench_ui = WORKBENCH.instantiate()
		add_child(workbench_ui)
		workbench_ui.setup(self, profile_store)
		# Only the world should show through the workshop's translucent background.
		workbench_ui.visibility_changed.connect(func(): $Interface.visible = stage_active and not workbench_ui.visible)
		town_panel.skip_requested.connect(finish_town_dialogue.bind(true))
		town_panel.visibility_changed.connect(_sync_dialogue_controls)
		_setup_town_story()
		_setup_town_action_prompt()
		_setup_town_quest_ui()
		town_notice = SYSTEM_NOTICE.new()
		town_notice.name = "SystemNotice"
		$Interface.add_child(town_notice)
		village_view = HD_VILLAGE.new()
		add_child(village_view)
		village_view.attach(self)
		if talent_button:
			talent_tree_ui = TALENT_TREE.instantiate()
			add_child(talent_tree_ui)
			talent_tree_ui.setup(talent_service)
			talent_button.pressed.connect(_open_talent_tree)
			talent_tree_ui.closed.connect(_on_talent_tree_closed)
			talent_button.disabled = not _can_open_talent_tree()
		play_music(preload("res://audio/Music_Village.wav"))
		_start_candidate_audio(village_view.world_view)
	if is_infinite_field():
		if level_id == &"greyford_01":
			field_events = FIELD_EVENTS.new()
			field_events.setup(self)
			if incoming_run.has("quick_alchemy_position"):
				player.position = incoming_run.quick_alchemy_position
		world_events = WORLD_EVENTS.new()
		world_events.setup(self)
		world_events.restore_checkpoint(incoming_run.get("world_events", {}))
		boss_gate_progress = GATE_PROGRESS.new()
		boss_gate_progress.setup(infinite_layout.seed_value, level_id)
		boss_gate_progress.restore(incoming_run.get("event_gate", {}))
		if boss_gate_progress.gate_position.is_finite():
			_open_event_gate(boss_gate_progress.gate_position, false)
		if boss_gate_hud:
			boss_gate_hud.attach(self)
		record_greyford("run_start", {})
	_install_dash_stamina(get_node_or_null("Interface/CombatHUD/Foot") if combat else null)
	startup_complete = startup_error.is_empty()
	if startup_complete and quality_battle and (level_id in [&"greyford_01", &"greyford_01_boss"] or ((level_id==&"patrol_c02" or String(level_id).trim_suffix("_boss") in ROUTES) and save.has_section_key("trial","starter"))) and has_node("/root/TrialGuide"):
		# After the first clear keep the reaction clock, without replaying the tutorial.
		trial_battle = preload("res://scripts/trial_battle.gd").new(null if town_done(&"c01_cleared") or String(level_id).trim_suffix("_boss") in ROUTES else get_node("/root/TrialGuide"))
		if save.has_section_key("trial","starter"):
			alchemy_system.skills.mist_contact.connect(_on_trial_mist_contact)
	if stage_active and startup_complete:
		_flush_story_ui.call_deferred()
	if startup_complete and quality_battle:
		_opening_fx = V2_SKILL_FX.prepare_opener(quality_battle.active)

func _install_dash_stamina(foot: ProgressBar) -> void:
	var stamina_ui := DASH_STAMINA_HUD.new()
	stamina_ui.field = self
	stamina_ui.foot = foot
	$Interface.add_child(stamina_ui)
	if foot:
		$Interface.move_child(stamina_ui,0)

func project_dash_stamina_anchor() -> Vector2:
	if is_instance_valid(hd_view):
		return hd_view.screen_at(player.position)
	if is_instance_valid(village_view) and is_instance_valid(village_view.world_view):
		return village_view.world_view.project_story_player_feet()
	return get_global_transform_with_canvas() * player.position

func setup_combat_canvas() -> void:
	camera = Camera2D.new()
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	add_child(camera)
	update_camera(0)
	effects = Node2D.new()
	effects.y_sort_enabled = true
	actors.add_child(effects)
	if DisplayServer.get_name() == "headless":
		_prepare_popup_pool()


func _setup_quality_battle(state: Dictionary) -> void:
	state = QUALITY_BATTLE.compatible_roster(state)
	quality_battle = QUALITY_BATTLE.new()
	if level_id==&"trade_road_02_boss" and carrying_road_sample():
		quality_battle.reacted.connect(_coat_from_stone)
	quality_battle.setup(self, state.get("planned", profile_store.quality_loadout()))
	quality_battle.runes.introductory = not save.get_value("trial","rune_used",false) and level_id == &"greyford_01" and save.has_section_key("trial","starter") and not town_done(&"c01_cleared")
	quality_battle.fifth_changed.connect(_on_resonance_fifth_changed)
	quality_battle.checkpoint_requested.connect(_queue_quality_checkpoint)
	alchemy_system.skills.enable_quality_build()
	alchemy_system.max_skill_slots = 5
	alchemy_system.skills.set_quality_run_state(quality_battle)
	var actor_level := maxi(1, int(incoming_run.get("level", 1)))
	quality_battle.restore(state, actor_level)
	if incoming_run.is_empty() and level_id==&"greyford_01" and save.get_value("trial","seal",false) and not quality_battle.planned.is_empty():
		quality_battle.seal=18.0
	if incoming_run.is_empty():
		var service := TALENT_SERVICE.new(profile_store)
		talent_run.ranks = service.rank_snapshot()
		talent_run.stats = service.stat_counts()
		talent_run.prep = WORKSHOP_TALENTS.prepare_entry(profile_store, String(level_id), quality_battle.planned)
		quality_battle.configure_talents(talent_run.ranks, run_manager.run_id,
			String(talent_run.prep.get("fixed_rune", "")), bool(talent_run.prep.get("charged", false)))
		hp = max_health()
	else:
		talent_run.restore(incoming_run.get("talent_run", {}))
	player.talent_walk_scale = 1.0 + talent_run.stat_bonus("move")
	player.dash_recovery = player.DODGE_COOLDOWN + talent_run.stat_bonus("dodge")
	_sync_quality_skills(actor_level)
	quality_rune_panel = QUALITY_PANEL.new()
	add_child(quality_rune_panel)
	quality_rune_panel.closed.connect(_release_skill_alchemy_pause)
	if incoming_run.has("quality_quick_reward"):
		quality_battle.runes.enqueue(String(incoming_run.quality_quick_reward))
	quality_battle.runes.prioritize_earned_rewards(actor_level)
	quality_battle.runes.changed.connect(_queue_quality_checkpoint)
	if not stage_is_boss:
		quality_gathering = QUALITY_GATHERING.new()
		add_child(quality_gathering)
		quality_gathering.setup(self, incoming_run.get("gathering", {}))

func _sync_quality_skills(actor_level: int) -> void:
	quality_battle.sync_level(actor_level, run_manager.run_id)
	alchemy_system.skills.set_quality_skills(quality_battle.active)

func _on_resonance_fifth_changed(previous: String, _current: String) -> void:
	if skill_mobility:
		skill_mobility.cancel_preparation(previous)
	alchemy_system.skills.set_quality_skills(quality_battle.active)

func can_handle_resonance_catalyst() -> bool:
	return quality_battle != null and startup_complete and combat and stage_active and not ended \
		and hp > 0.0 and not boss_death and not skill_alchemy_open() and not _story_queue_overlay_open()

func use_resonance_catalyst() -> bool:
	return can_handle_resonance_catalyst() and quality_battle.use_catalyst()

func discard_resonance_catalyst() -> bool:
	return can_handle_resonance_catalyst() and quality_battle.discard_catalyst()

# Persist outside input handling, after a choice and the rest of its transaction have finished.
func _queue_quality_checkpoint() -> void:
	if not quality_checkpoint_pending and stage_active and startup_complete:
		quality_checkpoint_pending = true
		_save_quality_checkpoint.call_deferred()

func _save_quality_checkpoint() -> void:
	quality_checkpoint_pending = false
	if quality_battle == null or not is_inside_tree() or not stage_active or ended or run_rewards_saved or not run_manager:
		return
	# Defeat and its material payout commit together at the end of the ceremony.
	if boss_death or is_instance_valid(boss_victory):
		return
	if not save_path.is_empty() and run_manager.is_run_active() and not profile_store.has_settled(run_manager.run_id):
		var previous: Dictionary = save.get_value("quality_run", "active", {})
		save.set_value("quality_run", "active", quality_checkpoint_record(capture_run()))
		if not profile_store.save_profile():
			save.set_value("quality_run", "active", previous)
			if is_instance_valid(hint):
				hint.text = "战斗进度暂未写入，仍可继续游玩。"

func quality_checkpoint_record(state: Dictionary) -> Dictionary:
	state.stage_seed = terrain_seed if terrain_seed != 0 else state.stage_seed
	state.resume_position = player.position
	if level_id==&"trade_road_02_boss" and not ROAD_REMATCH.entry(incoming_run).is_empty():
		state.road_gate=ROAD_REMATCH.entry(incoming_run).duplicate(true)
		state.road_attempt=int(incoming_run.get("road_attempt",0))
	if level_id==&"greyford_01_boss" and is_instance_valid(boss) and boss.mist_hunt:
		var gate:=ROAD_REMATCH.entry(incoming_run,true)
		if not gate.is_empty():
			state.manor_gate=gate.duplicate(true)
			state.manor_attempt=int(incoming_run.get("manor_attempt",0))
	if is_instance_valid(boss) and enemies.has(boss.entry):
		state.resume_boss_hp = boss.entry.hp
		if boss.manor:
			state.manor = boss.manor.snapshot()
		state.boss_talent_hits = boss.entry.get("talent_skill_hits", {}).duplicate()
	return {"run_id":run_manager.run_id, "entry_level":String(RunConfig.selected_level_id),
		"scene_level":String(level_id), "state":state}

func _restore_boss_checkpoint() -> void:
	boss.entry.hp = clampf(float(incoming_run.get("resume_boss_hp", boss.max_hp)), 1.0, boss.max_hp)
	boss.entry.talent_skill_hits = incoming_run.get("boss_talent_hits", {}).duplicate()
	if boss.manor:
		boss.manor.restore(incoming_run.get("manor", {}))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and startup_complete and quality_battle != null:
		_save_quality_checkpoint()

func setup_combat_skills(loadout: Variant) -> void:
	combat_pool.warm(BATTLE_POOL.MOBS if enemy_config and not stage_is_boss and not has_method("test_skills") else 0)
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
	alchemy_system.skills.projectile_pool = combat_pool
	alchemy_system.skills.critical_factor = _critical_factor
	for equipped in workshop_loadout:
		alchemy_system.skills.basic_skill_cast.connect(equipped.on_basic_cast)
	alchemy_system.skills.basic_skill_hit.connect(_on_workshop_hit)
	_update_workshop_modifiers()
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

# Mist itself only slows. The additional hit belongs to the two-reagent reaction.
func _on_trial_mist_contact(enemy: Dictionary) -> void:
	if ended or boss_death or not trial_battle or not enemies.has(enemy):
		return
	var bonus: float = trial_battle.react(self, enemy, trial_battle.MIST)
	if bonus > 0.0:
		damage_enemy(enemy, bonus)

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
	return (is_instance_valid(brew) and brew.blocks_world()) or (is_instance_valid(portal_dialog) and portal_dialog.visible) or skill_alchemy_open()

func prepare_stage(id: StringName, handoff: Dictionary = {}, gate_loadout: Variant = null) -> Node2D:
	var definition = level_catalog.find_level(id) if level_catalog else null
	if not definition or not definition.enabled or definition.kind == 0 or not ResourceLoader.exists(definition.scene_path):
		return null
	# Saved coordinates refer to their generator. Finish older in-flight runs
	# on their original field; never place a saved player inside new collision.
	var path: String = definition.scene_path
	if not handoff.is_empty() and not handoff.has("campaign_generator") and preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd").REGIONS.has(id):
		path = "res://scenes/battle.tscn"
	var packed := load(path) as PackedScene
	if not packed:
		return null
	var next = packed.instantiate()
	if not next.get_script() or not next.has_method("activate_stage") or not next.has_node("Actors/Lilita") or not next.has_node("Interface/CombatHUD") or not next.has_node("Music"):
		next.free()
		return null
	next.level_id = id
	next.save_path = save_path
	next.story_plan = story_plan
	next.stage_active = false
	next.incoming_run = handoff.duplicate(true)
	next._gate_loadout = gate_loadout
	next.field_seed = int(handoff.get("stage_seed", 0))
	next.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().root.add_child(next)
	if not next.startup_complete or next.profile_store == null or not next.startup_error.is_empty():
		next.queue_free()
		return null
	return next

func quality_resume_record() -> Dictionary:
	var previous_id := String(save.get_value("entry", "last_id", ""))
	if previous_id.is_empty() or profile_store.has_settled(previous_id):
		return {}
	var checkpoint: Dictionary = save.get_value("quality_run", "active", {})
	if checkpoint.get("run_id", "") == previous_id:
		return checkpoint
	# 旧档可能只留有第一关快速炼金回执。选关和实际入场必须判断出同一份续局。
	var previous := QUICK_ALCHEMY.saved_receipt(save, previous_id)
	if previous.has("state"):
		return {"run_id":previous_id, "entry_level":"greyford_01", "scene_level":"greyford_01",
			"state":QUICK_ALCHEMY.resume_state(previous)}
	return {}

func settle_previous_departure(checkpoint: Dictionary) -> Dictionary:
	# 恢复原战斗场景结算，以保留途中获得的素材、金币、事件和未领取奖励。
	if combat or entry_busy or checkpoint.is_empty() or checkpoint != profile_store.pending_star_return():
		return {"ok":false, "message":"上次出战记录已变化，请重新打开雾门。"}
	var stage = prepare_stage(StringName(checkpoint.scene_level), checkpoint.state)
	if stage == null:
		return {"ok":false, "message":"上次出战暂时无法恢复，请选择原关卡续玩。"}
	var ended_ok: bool = stage.run_manager.run_id == checkpoint.run_id and stage.settle_run()
	if ended_ok:
		profile_store.restore(stage.profile_store.snapshot())
	stage.queue_free()
	if not ended_ok:
		return {"ok":false, "message":"结算失败，上次出战仍可继续。"}
	var migrated := talent_service.migrate_in_village()
	return {"ok":true, "message":"上次出战已结算，可准备下一局。" if migrated else talent_service.migration_status}

func route_available(id:StringName) -> bool:
	if id==&"patrol_c02":
		if town_done(&"c02_cleared"): return town_done(&"V05")
		return town_done(&"V04") and story_quest.active_step().get("id")=="town_c02_gate"
	if not save.has_section_key("trial","starter") or story_plan.find_task("town_c02_gate").is_empty(): return true
	if id==&"trade_road_02": return town_done(&"V05") or save.get_value("trial","road_visited",false)
	if id in [&"manor_03",&"pilgrimage_04",&"capital_05"]:
		return town_done(&"V05") or save.get_value("trial","road_visited",false)
	return true

func on_entry_confirmed(id: StringName, loadout: Variant, from_gate := false) -> void:
	if entry_busy:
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
	var checkpoint := quality_resume_record()
	if checkpoint.get("entry_level", "") == String(id):
		var state: Dictionary = checkpoint.get("state", {})
		var resumed = prepare_stage(StringName(checkpoint.get("scene_level", id)), state)
		if resumed != null and resumed._commit_prepared_story_profile():
			RunConfig.begin_entry(id, state.get("items", []))
			RunConfig.entry_id = checkpoint.run_id
			RunConfig.confirm_entry()
			publish_stage(resumed)
			return
		if resumed != null:
			resumed.queue_free()
		entry_select_ui.show_error("未能恢复上次出战，存档与库存已保留。")
		entry_busy = false
		return
	if not route_available(id):
		entry_select_ui.show_error("请先完成手记里的救援任务，再选择此行程。")
		entry_busy=false
		return
	var valid: bool = loadout.is_empty() if loadout is Array else loadout == &"initial"
	if from_gate:
		valid = loadout is Array and profile_store.can_pack_skills(loadout)
	if not valid:
		entry_select_ui.show_error("请选择有库存的技能，每种限带一份，最多五种。")
		entry_busy = false
		return
	var selected: Array = loadout.duplicate() if from_gate else profile_store.quality_loadout()
	RunConfig.begin_entry(id, [])
	var next = prepare_stage(id, {}, selected if from_gate else null)
	if next == null:
		entry_select_ui.show_error("出战准备失败，请检查技能库存和关卡配置后重试。")
	else:
		var quest: RefCounted = next.story_quest
		if id==&"patrol_c02" and not town_done(&"c02_cleared"):
			var intro:Dictionary=quest.execute_system_action({"kind":"enqueue_book","uid":"patrol_n02","id":"N02","boundary":"pre"})
			if intro.status!=STORY_EXECUTOR.DONE:
				next.queue_free()
				entry_select_ui.show_error("夜袭绘本加载失败，未消耗成药。")
				entry_busy=false
				return
		var batch: Array[Dictionary] = quest.queue_snapshot("pre")
		# Freeze the previous queue, then stage the departure event in the same
		# profile transaction as inventory. A rejected entry never advances story.
		quest.emit_event("departure", String(id))
		if quest.has_failed_action():
			next.queue_free()
			entry_select_ui.show_error(str(quest.last_action_result.get("message", "剧情动作失败，未扣库存。")))
		elif not next._commit_skill_departure(id, selected):
			next.queue_free()
			entry_select_ui.show_error("技能库存已变动或出战进度保存失败，请检查编成后重试。")
		else:
			next._accept_story_effects()
			RunConfig.confirm_entry()
			var after_book := false
			if not batch.is_empty():
				player.locked = true
				after_book = await STORY_QUEUE_PLAYBACK.play(self, quest, next.profile_store, "pre", batch)
			_candidate_cue_on(next, id, "departure")
			publish_stage(next, after_book)
			return
	RunConfig.cancel_entry()
	entry_busy = false

func _commit_skill_departure(id: StringName, selected: Array) -> bool:
	if not quality_battle or quality_battle.planned != selected:
		return false
	var checkpoint := quality_checkpoint_record(capture_run())
	return profile_store.commit_entry_items([], String(id), run_manager.run_id, checkpoint)

func _commit_prepared_story_profile() -> bool:
	if story_quest.has_failed_action():
		return false
	if not story_profile_effects and story_ui_intents.is_empty():
		return true
	if not profile_store.save_profile():
		return false
	_accept_story_effects()
	return true

func publish_stage(next: Node2D, after_book := false) -> void:
	var tree := get_tree()
	var handoff := STORY_BOOK_HANDOFF.cover(tree) if after_book else null
	# 旧 HD 视图先退出，恢复画布遮罩；新视图随后接管，避免场景叠加。
	tree.root.remove_child(self)
	tree.current_scene = next
	next.activate_stage()
	STORY_BOOK_HANDOFF.reveal(handoff, next)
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
			# Do the first atlas read during scene setup, before the first kill.
			for kind in DROPS.size():
				LOOT_VISUAL.pickup_sprite(kind, DROPS[kind])
			for id in LOOT_VISUAL.ALCHEMY_ART.MATERIALS:
				LOOT_VISUAL.material_sprite(id, LOOT_VISUAL.color(id))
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
		_start_candidate_audio(hd_view.world_view if is_instance_valid(hd_view) else null)
		player.locked = stage_is_boss
		if quality_battle:
			_queue_quality_checkpoint()
	_flush_story_ui.call_deferred()

func _start_candidate_audio(sky: Node) -> void:
	if DisplayServer.get_name()=="headless" or not AUDIO_V0217.enabled() or is_instance_valid(_candidate_score):
		return
	if AUDIO_V0217.parent_region(level_id,stage_is_boss)==&"":
		return
	_candidate_score=AUDIO_V0217.new()
	add_child(_candidate_score)
	if not _candidate_score.attach(level_id,stage_is_boss,music,sky,player):
		_candidate_score.queue_free()
		_candidate_score=null
		return
	if not _candidate_audio_edge.is_empty():
		_candidate_score.transition(_candidate_audio_edge.region,_candidate_audio_edge.role)
	_candidate_audio_edge.clear()

func _candidate_cue_on(next: Node, region: StringName, role: String) -> void:
	if AUDIO_V0217.enabled() and next is Node2D and region in AUDIO_V0217.KNOWN_FIELDS:
		next._candidate_audio_edge={"region": region, "role": role}
		if OS.get_cmdline_user_args().has(AUDIO_V0217.TRACE):
			print("CANDIDATE_AUDIO_V0217 committed_handoff ",region," ",role)

func candidate_audio_event(active: bool, success := false) -> void:
	if is_instance_valid(_candidate_score):
		_candidate_score.event_changed(active,success)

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
	terrain_seed = layout_seed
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
		and not get_tree().paused and not brew.is_open() and not skill_alchemy_open() \
		and (confirming or not portal_dialog.visible) \
		and player.position.distance_to(portal_position) < 60.0

func _gate_mix_available() -> bool:
	return quality_gathering and quality_gathering.errand and not quality_gathering.first_trip \
		and quality_battle.active.size()<2 and quality_gathering.mix_available()

func _offer_gate_brew(action:StringName) -> void:
	if not can_interact_with_boss_gate(true) or not portal_dialog.visible: return
	if action==&"field_mix":
		if not _gate_mix_available(): return
		portal_dialog.hide()
		quality_gathering.open_mix()
		return
	if action!=&"distill": return
	if not quality_gathering or not quality_gathering.errand or quality_battle.gate_brew!="": return
	portal_dialog.hide()
	var page=preload("res://scripts/novice_page.gd").new()
	get_node("Interface").add_child(page)
	page.gate_brew(quality_gathering)

func _granary_brief() -> String:
	var kit=quality_battle
	var paired:=preload("res://scripts/trial_battle.gd").can_react(kit.active)
	var lines:=PackedStringArray(["%d 级 · 生命 %d/%d    保留当前状态，地上掉落清除。"%[level,ceili(hp),ceili(max_health())]])
	if level<3 and quality_gathering.errand:
		lines.append("建议 3 级再进 · 再拾 %d 经验升一级，回满生命并选符文。"%maxi(1,xp_needed()-xp))
	elif hp<max_health()*0.75:
		lines.append("生命偏低 · 再拾 %d 经验可升级回满生命。"%maxi(1,xp_needed()-xp))
	if _gate_mix_available():
		lines.append("还没配成双药 · 先点「野外调和」，不扣库存。双药能让收租反伤庄园主。")
	elif kit.active.size()==5:
		lines.append("五槽共鸣染绿 3 份租粮，收租时反噬庄园主。")
	elif paired:
		lines.append("双药染绿 2 份租粮，收租时反噬。击破稻草人反伤更多。")
	else:
		lines.append("击破身边的稻草人能反伤庄园主。横杖扫来时闪出扇面。")
	var option:=""
	var suggestion:String=quality_gathering.ready_partner_hint()
	if suggestion!="":
		option="继续探索 · "+suggestion
	elif quality_gathering.mix_available():
		var mix:Array=quality_gathering.mix_options()
		var pick:String=kit.root_partner() if kit.root_partner() in mix else ""
		if pick.is_empty() and not paired:
			for candidate in mix:
				if preload("res://scripts/trial_battle.gd").can_react(kit.active+[candidate]):
					pick=candidate
					break
		var potion:="" if pick.is_empty() else preload("res://scripts/skills/quality_skill_catalog.gd").title(pick)
		option="继续探索 · %s 可调%s"%[BINDINGS.label("alchemy"),potion if potion!="" else "一招"]
		if kit.active.is_empty() and save.get_value("trial","retry",false) and quality_gathering.errand:
			option="继续探索 · %s 一键调两招，凝露回血或蒸爆增伤"%BINDINGS.label("alchemy")
		elif potion!="" and not paired:
			var pair:=preload("res://scripts/trial_battle.gd").pair_summary(kit.active+[pick])
			if pair!="": option+="，触发"+("凝露回血" if pair=="凝露" else pair+"增伤")
			elif pick==kit.root_partner(): option+="，试试搭配白根"
		elif potion!="" and pick==kit.root_partner():
			option+="，让白根再生效一批"
	if kit.root_tone!="":
		var echo:="" if not kit.root_primed() else (" · 共鸣可再触发一批" if kit.active.size()==5 else " · 双药可再触发一批")
		lines.append(kit.root_effect()+echo)
		if kit.root_area()!="": lines.append(kit.ground_tip())
	if kit.spring!="" and paired:
		lines.append("雾泉样本 · 双药反应可打断下次封垄。" if quality_gathering.revisit else "雾泉样本 · 双药反应可打断一次封垄。")
	if kit.gate_brew!="":
		lines.append({"dew":"已喝下回春露。","reserve":"回春露 · 缺 24 生命时自动回复 24。","ward":"凝甲露 · 双药反应后，下一击最多抵挡 14。","boil":"烈沸液 · 双药限时延长至 8 秒，间隔缩至 3 秒。"}[kit.gate_brew])
	if _gate_mix_available():
		if suggestion!="": lines.append(suggestion+"。")
	elif option!="": lines.append(option+"。")
	return "\n".join(lines)

func _gate_brew_caption() -> String:
	var pair=preload("res://scripts/trial_battle.gd")
	if pair.ward_at_gate(self): return "取雾露 · 可选凝甲露"
	if hp<max_health(): return "取雾露 · 疗伤调和"
	return "取雾露 · 封存或催化" if pair.can_react(quality_battle.active) else "取雾露 · 封存回血"

func request_boss_gate() -> bool:
	if not can_interact_with_boss_gate() or _story_queue_overlay_open():
		return false
	var definition = level_catalog.find_level(level_id)
	var target = level_catalog.find_level(definition.boss_level_id) if definition else null
	portal_dialog.dialog_text = "挑战%s？\n保留当前生命、已拾材料和能力；地面未拾物品离场清除。" % (target.boss_name if target else "Boss")
	if quality_gathering and (quality_gathering.errand or quality_gathering.revisit):
		portal_dialog.title="挑战庄园主"
		portal_dialog.cancel_button_text="先捡经验球" if level<3 and quality_gathering.errand else "继续探索"
		portal_dialog.dialog_text=_granary_brief()
	if gate_mix_button:
		gate_mix_button.visible=_gate_mix_available()
	if gate_brew_button:
		gate_brew_button.visible=quality_gathering!=null and quality_gathering.errand and quality_battle.gate_brew.is_empty()
		if gate_brew_button.visible:
			gate_brew_button.text=_gate_brew_caption()
	if quality_gathering and quality_gathering.road:
		portal_dialog.dialog_text+="\n生命 %d / %d"%[ceili(hp),ceili(max_health())]
		if road_entry_health()>hp:
			portal_dialog.dialog_text+="  ·  石粉调剂，进门补到 %d。"%ceili(road_entry_health())
		elif hp<max_health()*0.65:
			portal_dialog.dialog_text+="  ·  生命偏低，可先取石样，进门补至 65%。"
		if quality_battle.film_charges>0 and quality_gathering._road_sampled():
			portal_dialog.dialog_text+="\n%s ×%d · %s。%s。"%[quality_battle.film_label(),quality_battle.film_charges,quality_battle.film_effect(),quality_battle.film_trigger()]
		if road_goal()==1 and quality_gathering._road_sampled():
			portal_dialog.dialog_text+="\n再战 · 石粉护膜可减免 35% 首领伤害。避开扇面，提前走出落网圈。"
		if quality_gathering.mix_available(): portal_dialog.dialog_text+="\n可先按 %s 调和，再来挑战。"%BINDINGS.label("alchemy")
	if quality_gathering and quality_gathering.tracking and not quality_gathering.road:
		portal_dialog.dialog_text+="\n生命 %d / %d"%[ceili(hp),ceili(max_health())]
		if hp<max_health()*0.6: portal_dialog.dialog_text+="  ·  生命偏低。可先拾经验球，升级回满。"
	if trial_battle:
		trial_battle.gate_menu_opened()
	portal_dialog.popup_centered()
	if gate_mix_button and gate_mix_button.visible:
		gate_mix_button.grab_focus()
	elif quality_gathering and quality_gathering.errand and gate_brew_button and gate_brew_button.visible and (level<3 or hp<max_health()*0.75):
		gate_brew_button.grab_focus()
	if not first_gate_confirm and level_id == &"greyford_01":
		first_gate_confirm = true
		record_greyford("gate_f", {"search_seconds": run_time - boss_gate_opened_at})
	return true

func _talent_tree_open() -> bool:
	return is_instance_valid(talent_tree_ui) and talent_tree_ui.visible

func _can_open_talent_tree() -> bool:
	return stage_active and startup_error.is_empty() and not entry_busy and not _town_menu_open() \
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
	town_escape_guard = 0.2
	player.locked = active_dialogue != null or entry_busy or entry_select_ui.visible or workbench_ui.visible
	if talent_button:
		talent_button.disabled = not _can_open_talent_tree()
		if not talent_button.disabled:
			talent_button.grab_focus()

func _story_queue_overlay_open() -> bool:
	return has_node("StoryQueueOverlay")

func _input(event: InputEvent) -> void:
	if combat or _story_queue_overlay_open():
		return
	if _town_menu_open():
		if event.is_action_pressed("ui_cancel"):
			town_interaction_menu.hide()
			town_escape_guard = 0.2
			get_viewport().set_input_as_handled()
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
	var view_toggle: bool = BINDINGS.pressed(event, "view_angle")
	if view_toggle and (active_dialogue != null or not cottage.active_building_id.is_empty()):
		get_viewport().set_input_as_handled()
		return true
	if active_dialogue != null and (interact or cancel or alchemy or click):
		if click and town_panel.is_skip_at((event as InputEventMouseButton).position):
			# Leave this press to the GUI button. It must never also turn a page.
			return true
		get_viewport().set_input_as_handled()
		if not event.is_echo():
			if cancel:
				finish_town_dialogue(true)
			elif interact or click:
				advance_town_dialogue()
		return true
	if click and town_dialogue_click_guarded():
		get_viewport().set_input_as_handled()
		return true
	if (cottage.transitioning() and (interact or cancel or alchemy)) or (cancel and town_escape_guard > 0.0):
		get_viewport().set_input_as_handled()
		return true
	return false

func _setup_story_quest() -> void:
	story_quest.setup(story_plan, save, _story_action_ports(), {"defer_presentation":true})
	story_progress_stamp = _story_state_stamp()

func _refresh_story_after_loading() -> void:
	if not startup_error.is_empty():
		return
	var before: Dictionary = profile_store.snapshot()
	story_quest.refresh()
	if story_quest.has_failed_action():
		startup_error = str(story_quest.last_action_result.get("message", "剧情配置执行失败。"))
		_rollback_story(before)
		return
	# Building a candidate battle scene is not an accepted entry. Its journal
	# and any rewards remain in that candidate profile until commit_entry_items.
	if stage_active and (story_profile_effects or not story_ui_intents.is_empty()):
		if not profile_store.save_profile():
			startup_error = "剧情状态保存失败。"
			_rollback_story(before)
			return
		_accept_story_effects()
	story_progress_stamp = _story_state_stamp()

func _persist_story_boundary(kind: String, id: String) -> bool:
	var before: Dictionary = profile_store.snapshot()
	var changed := story_quest.emit_event(kind, id)
	return _commit_story_change(before, changed)

func _commit_story_change(before: Dictionary, changed: bool) -> bool:
	story_transaction_error = ""
	if story_quest.has_failed_action():
		story_transaction_error = str(story_quest.last_action_result.get("message", ""))
		_rollback_story(before)
		return false
	if changed and (not startup_error.is_empty() or not profile_store.save_profile()):
		_rollback_story(before)
		return false
	if changed:
		_accept_story_effects()
	story_progress_stamp = _story_state_stamp()
	return true

func _story_failure_text(fallback: String) -> String:
	return fallback if story_transaction_error.is_empty() else "剧情动作执行失败：" + story_transaction_error

func _rollback_story(before: Dictionary) -> void:
	profile_store.restore(before)
	story_quest.reload_from_save()
	story_progress_stamp = _story_state_stamp()
	story_profile_effects = false
	story_ui_intents.clear()

func _story_action_ports() -> Dictionary:
	var ports := story_npcs.action_ports()
	ports.merge({
		"notice": _story_port_notice,
		"shop": _story_port_shop,
		"workshop": _story_port_workshop,
		"submit_task": _story_port_submit_task,
		"grant_materials": _story_port_grant_materials,
		"unlock_recipe": _story_port_unlock_recipe,
		"play_dialogue": _story_port_play_dialogue,
		"play_book": STORY_BOOK_PRESENTATION.present,
	})
	return ports

func _apply_story_action(action: Dictionary, context: Dictionary) -> Dictionary:
	return STORY_EXECUTOR.execute(action, context, _story_action_ports())

func _stage_story_ui(action: Dictionary, context: Dictionary) -> bool:
	if not context.get("defer_presentation", false):
		return false
	var playback_context := context.duplicate()
	playback_context.erase("defer_presentation")
	story_ui_intents.append({"action":action.duplicate(true), "context":playback_context})
	return true

func _accept_story_effects() -> void:
	# A frame may contain multiple transactions. A later rollback only clears
	# this transaction's staging area, never effects already saved earlier.
	story_committed_ui.append_array(story_ui_intents)
	story_ui_intents.clear()
	story_profile_effects = false

func _flush_story_ui() -> void:
	# A spoken notice now owns input until the player closes it.
	while active_dialogue == null and not story_committed_ui.is_empty():
		var intent: Dictionary = story_committed_ui.pop_front()
		_apply_story_action(intent.action, intent.context)

func _story_state_stamp() -> int:
	return hash(save.get_value(STORY_QUEST.SAVE_SECTION, STORY_QUEST.STATE_KEY, {}))

func _setup_town_story() -> void:
	story_dialogues.clear()
	story_base_interaction_ids.clear()
	story_npcs.setup(story_plan, story_quest)
	if story_plan == null:
		return
	for step: Dictionary in story_npcs.ordered_steps:
		var spec: Dictionary = story_plan.find_npc(str(step.get("npc_id", "")))
		story_dialogues[StringName(step.get("id", ""))] = _dialogue_adapter(step, spec)
	for spec: Dictionary in story_plan.npcs:
		var npc_id := StringName(spec.get("id", ""))
		# NPC IDs, AVG step IDs, and the fog gate are independent namespaces.
		# The lightweight prompt adapter needs a collision-free local handle.
		var handle := npc_id
		while story_dialogues.has(handle) or handle == &"gate":
			handle = StringName("npc:" + String(handle))
		story_base_interaction_ids[npc_id] = handle
		story_dialogues[handle] = _dialogue_adapter({"id": handle}, spec)
	town_fog_gate_handle = &"gate"
	while story_dialogues.has(town_fog_gate_handle):
		town_fog_gate_handle = StringName("gate:" + String(town_fog_gate_handle))
	town_captain_post = _captain_story_post()

func _dialogue_adapter(step: Dictionary, spec: Dictionary) -> Resource:
	var dialogue := STORY_DIALOGUE.new()
	dialogue.id = StringName(step.get("id", ""))
	dialogue.npc_id = StringName(spec.get("id", ""))
	dialogue.location = step.get("position", spec.get("position", Vector2.ZERO))
	dialogue.target = str(step.get("target", spec.get("name", "")))
	dialogue.speakers = PackedStringArray(step.get("speakers", []))
	dialogue.lines = PackedStringArray(step.get("lines", []))
	dialogue.repeat_hint = str(step.get("repeat_hint", ""))
	# Runtime adapter only: ordinary button data is never copied into the NPC.
	if dialogue.npc_id == TOWN_GUARD_ID and dialogue.lines.is_empty():
		var button := _first_npc_notice(spec)
		dialogue.repeat_hint = str(button.get("text", ""))
	return dialogue

func _captain_story_post() -> StringName:
	var captain: Dictionary = story_npcs.rows.get("npc_captain", {})
	return StringName(captain.get("step_id", "")) if captain.get("visible", false) and not captain.get("departing", false) else &""

func _sync_town_story(delta: float) -> void:
	# Isolated tests and other save owners may restore the same ConfigFile instance.
	if story_progress_stamp != _story_state_stamp():
		_setup_story_quest()
		_refresh_story_after_loading()
		_setup_town_story()
		if not story_committed_ui.is_empty():
			_flush_story_ui.call_deferred()
	var area := "" if cottage.transitioning() else ("interior" if cottage.interior_t == 1.0 else "exterior")
	story_npcs.update(delta, area)
	town_captain_post = _captain_story_post()

func story_npc_views() -> Array[Dictionary]:
	return story_npcs.views()

func _guard_interaction_handle() -> StringName:
	return story_base_interaction_ids.get(TOWN_GUARD_ID, TOWN_GUARD_ID)

func _npc_interaction_id(row: Dictionary) -> StringName:
	var step_id := StringName(row.get("step_id", ""))
	var npc_id := StringName(row.get("id", ""))
	return step_id if not step_id.is_empty() else story_base_interaction_ids.get(npc_id, npc_id)

func town_done(id: StringName) -> bool:
	return story_quest.fact(String(id)) or story_quest.avg_step_done(String(id))

func town_next(indoor: bool) -> Resource:
	_sync_town_story(0.0)
	var step: Dictionary = story_quest.active_avg_step()
	if step.is_empty():
		return null
	var id := StringName(step.get("id", ""))
	return town_dialogue_at(id) if town_target_available(id, indoor) else null

func town_target_available(id: StringName, indoor: bool) -> bool:
	var dialogue := town_dialogue_at(id)
	if dialogue == null:
		return false
	var npc: Dictionary = story_npcs.rows.get(String(dialogue.npc_id), {})
	return not npc.is_empty() and npc.visible and not npc.departing and _npc_interaction_id(npc) == id and indoor == (npc.area == "interior") and (
		not story_npc_interaction_options(npc).is_empty() or _can_show_avg_fallback(dialogue)
	)

func town_dialogue_ready(id: StringName) -> bool:
	var step: Dictionary = story_quest.active_avg_step()
	return not id.is_empty() and str(step.get("id", "")) == String(id)

func _first_npc_notice(npc: Dictionary) -> Dictionary:
	if story_plan != null:
		for button_id: Variant in npc.get("interaction_button_ids", []):
			var button: Dictionary = story_plan.find_interaction_button(str(button_id))
			var action := STORY_ACTION_CATALOG.button_action(button)
			if str(action.get("kind", "")) == "notice":
				return action
	return {}

func town_soldier_hint(short := false) -> String:
	if save.get_value("trial","foraged",false):
		return town_objective()
	var npc: Dictionary = story_npcs.rows.get(String(TOWN_GUARD_ID), {})
	return _story_notice_choice(_first_npc_notice(npc), short)

func _story_notice_choice(button: Dictionary, short: bool) -> String:
	for entry: Dictionary in button.get("hints", []):
		var eligible := true
		for id: Variant in entry.get("requires", []):
			if not town_done(StringName(id)):
				eligible = false
				break
		var required_post := StringName(entry.get("requires_post", ""))
		if eligible and (required_post.is_empty() or required_post == town_captain_post):
			return _story_notice_text(entry, short)
	return _story_notice_text(button, short)

func _story_notice_text(row: Dictionary, short: bool) -> String:
	var brief := str(row.get("short", row.get("brief", "")))
	return BINDINGS.story_hint(brief if short and not brief.is_empty() else str(row.get("text", "")))

func show_town_locked_hint(id: StringName) -> void:
	if id in [&"V03",&"V04"] and save.get_value("trial","foraged",false):
		show_town_notice(town_objective())
		return
	var lines: PackedStringArray
	match id:
		&"V02":
			lines = ["队长在西北边的药屋，你先去找他。", "先去西北药屋。"]
		&"V03":
			if not town_done(&"V02"):
				lines = ["先去广场问村民，打听一下缺的草药。", "先去问村民。"]
			else:
				lines = ["从高台雾门出去，去格雷弗德外围补齐草药。", "先去近郊采草药。"]
		&"V04":
			if not town_done(&"V01"):
				lines = ["药台上放着一本旧书。先应付队长吧。", "先找队长。"]
			elif not town_done(&"c01_cleared"):
				lines = ["药台上的旧书一动不动。药柜还缺近郊草药。", "还缺近郊草药。"]
			else:
				lines = ["药台上的旧书一动不动。先去跟队长报告。", "先跟队长报告。"]
		TOWN_GUARD_ID:
			lines = [town_soldier_hint(), town_soldier_hint(true)]
		_:
			var words := town_objective()
			lines = [words, words]
	var repeated := town_locked_notice == lines[0]
	town_locked_notice = lines[0]
	var speaker := town_dialogue_at(id)
	# These authored locked V04 lines are Lilita commenting on the silent book.
	_show_town_reply(lines[1] if repeated else lines[0],
		String(speaker.npc_id) if speaker != null else "", id == &"V04")

func town_dialogue_at(id: StringName) -> Resource:
	return story_dialogues.get(id)

func update_town_candidate(delta: float) -> void:
	# Preserve the current target and its short follow-up while dialogue locks movement.
	if active_dialogue != null:
		return
	var previous := town_candidate
	var nearest: StringName = &""
	var prior_in_range := false
	if not cottage.transitioning() and not entry_select_ui.visible and not workbench_ui.visible and not _talent_tree_open():
		var indoor := cottage.interior_t == 1.0
		var gate_distance: float = player.position.distance_to(GATE)
		var nearest_distance := INF
		if not indoor and gate_distance <= 92.0:
			nearest = town_fog_gate_handle
			nearest_distance = gate_distance
			prior_in_range = town_candidate == nearest
		for row: Dictionary in story_npc_views():
			var id := _npc_interaction_id(row)
			if id == _guard_interaction_handle() or not town_target_available(id, indoor):
				continue
			var distance: float = player.position.distance_to(row.position)
			if distance <= (COTTAGE.INTERACTION_RADIUS if indoor else 60.0):
				prior_in_range = prior_in_range or town_candidate == id
				if distance < nearest_distance:
					nearest = id
					nearest_distance = distance
		if nearest.is_empty() and town_soldier_in_range(indoor):
			nearest = _guard_interaction_handle()
			prior_in_range = town_candidate == nearest
		if nearest.is_empty() and not indoor and practice_yard.available(village_layout, player.position, BASIC_BOLT_REACH):
			nearest = practice_yard.HANDLE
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
	if town_page >= 0 and town_panel.reveal_page():
		return
	town_page += 1
	if town_page >= active_dialogue.lines.size():
		finish_town_dialogue(false)
	else:
		town_panel.show_page(active_dialogue.speakers[town_page], active_dialogue.lines[town_page])

func _bundle_due() -> bool:
	return save.get_value("trial","bundle",false) and not town_done(&"c01_cleared")

func _water_due() -> bool:
	return save.has_section_key("trial","spring") and not save.get_value("trial","reported",false) and not _bundle_due() and (not town_done(&"c01_cleared") or town_done(&"V04"))

func _deliver_bundle() -> void:
	save.set_value("trial","bundle",false)
	save.set_value("trial","seal",true)

func town_dialogue_click_guarded() -> bool:
	# StarterChoice pauses the scene tree as soon as V02 is saved.
	return Time.get_ticks_msec() < _town_dialogue_click_until

func finish_town_dialogue(skipped: bool) -> void:
	if active_dialogue == null:
		return
	var dialogue := active_dialogue
	var was_avg := town_avg_playing
	town_avg_playing = false
	active_dialogue = null
	town_panel.hide()
	if combat:
		$Interface.show()
		player.locked = _battle_dialogue_prior_lock
		get_tree().paused = false
		if not story_committed_ui.is_empty():
			_flush_story_ui.call_deferred()
		return
	town_escape_guard = 0.2
	player.locked = entry_busy or entry_select_ui.visible or workbench_ui.visible or _talent_tree_open() or _town_menu_open()
	# Absorb the second press of a double-click before the next UI can act.
	_town_dialogue_click_until = Time.get_ticks_msec() + 200
	if not story_committed_ui.is_empty():
		_flush_story_ui.call_deferred()
	if was_avg:
		_finish_town_avg(dialogue, skipped)
		return
	if dialogue.id==&"road_report":
		if not _road_report_due(): return
		var prior_road:Dictionary=profile_store.snapshot()
		save.set_value("trial","road_report",true)
		if not _commit_story_change(prior_road,true):
			show_town_notice("保存失败，请重新对话。")
			return
		show_town_notice("已交代石样 · "+str(expedition_goal().title))
		return
	if dialogue.id==&"spring_report":
		if not _water_due(): return
		var backup:Dictionary=profile_store.snapshot()
		save.set_value("trial","reported",true)
		if not _commit_story_change(backup,true):
			show_town_notice("保存失败，请重新对话。")
			return
		if is_instance_valid(village_view) and is_instance_valid(village_view.world_view):
			village_view.world_view.sync_well_delivery(true)
		show_town_notice("广场井边挂起了绿旗 · 村民改喝井水了")
		print("WATER_REPORTED")
		return
	if dialogue.id==&"herb_delivery":
		if not _bundle_due(): return
		var prior:Dictionary=profile_store.snapshot()
		_deliver_bundle()
		if not _commit_story_change(prior,true):
			show_town_notice("药包还在，保存失败，请再试一次。")
			return
		show_town_notice("拿到封签 · 带工房成药进外围，可挡 18 点伤害",3.5)
		print("BUNDLE_DELIVERED villager")

func _finish_town_avg(dialogue: Resource, skipped: bool) -> void:
	if town_done(dialogue.id):
		return
	var before: Dictionary = profile_store.snapshot()
	var step: Dictionary = story_quest.active_avg_step()
	var completed := story_quest.complete_avg_step(String(dialogue.id), "skip" if skipped else "natural")
	if completed and dialogue.id==&"V03" and save.get_value("trial","bundle",false):
		_deliver_bundle()
	if not _commit_story_change(before, completed):
		show_town_notice(_story_failure_text("保存失败，请重新对话。"))
		return
	if not completed:
		return
	story_npcs.complete(step)
	_flush_story_ui.call_deferred()


func open_town_workbench(guard_escape := false) -> void:
	if not is_inside_tree() or combat or not startup_error.is_empty() or entry_busy or _story_queue_overlay_open():
		return
	if cottage.transitioning() or active_dialogue != null or entry_select_ui.visible or workbench_ui.visible or _talent_tree_open():
		return
	workbench_ui.open()
	player.locked = true
	if guard_escape:
		town_escape_guard = 0.2

func show_town_notice(message: String, duration := 2.2) -> void:
	if is_instance_valid(town_notice):
		town_notice.present(message, duration)

func _show_town_reply(message: String, npc_id: String, from_player := false) -> void:
	var npc: Dictionary = story_npcs.rows.get(npc_id, {})
	var who := "莉莉塔" if from_player else str(npc.get("name", ""))
	if not from_player and npc_id == "npc_raziel_bench" and town_done(&"V03"):
		who = "拉结尔"
	# A reply carries the actor for the camera and costume, never a quest or receipt ID.
	var reply := _dialogue_adapter({"speakers":[who], "lines":[message]}, npc)
	_begin_town_lines(reply)


func _ask_return_to_menu() -> void:
	if menu_confirm_dialog == null:
		menu_confirm_dialog = ConfirmationDialog.new()
		menu_confirm_dialog.title = "返回主菜单"
		menu_confirm_dialog.dialog_text = "返回主菜单？"
		menu_confirm_dialog.ok_button_text = "返回主菜单"
		menu_confirm_dialog.cancel_button_text = "留在这里"
		menu_confirm_dialog.exclusive = true
		menu_confirm_dialog.confirmed.connect(_leave_to_menu)
		menu_confirm_dialog.add_button("设置", true, &"settings")
		menu_confirm_dialog.custom_action.connect(func(action: StringName):
			if action == &"settings":
				menu_confirm_dialog.hide()
				GameSettings.open_panel())
		$Interface.add_child(menu_confirm_dialog)
		preload("res://scripts/hd2d/folio.gd").attach_dialog(menu_confirm_dialog)
	if not menu_confirm_dialog.visible:
		menu_confirm_dialog.popup_centered()

func _leave_to_menu() -> void:
	var packed := load("res://scenes/menu.tscn") as PackedScene
	if packed == null:
		show_town_notice("开始界面加载失败，请重试返回。")
		return
	RunConfig.reset()
	_replace_scene(packed.instantiate())

func town_input(event: InputEvent) -> void:
	if _talent_tree_open() or _town_menu_open():
		return
	if entry_select_ui.visible:
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("ui_cancel"):
			entry_select_ui._cancel()
		return
	cottage.update(player.position, 0.0, town_night(), active_dialogue != null)
	_sync_town_story(0.0)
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
		_activate_town_candidate()

	elif event.is_action_pressed("alchemy"):
		get_viewport().set_input_as_handled()
		if not workbench_ui.visible:
			_apply_story_action({"kind":"workshop"}, {"source":"system"})
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if workbench_ui.visible:
			workbench_ui.close()
		else:
			_ask_return_to_menu()

func _activate_town_candidate() -> void:
	if town_candidate == practice_yard.HANDLE:
		practice_yard.toggle(self)
	elif town_candidate == town_fog_gate_handle:
		if town_done(&"V02"):
			entry_select_ui.open()
			player.locked = true
		else:
			_show_town_reply(FOG_GATE_GUARD_WARNING, String(TOWN_GUARD_ID))
	elif not town_candidate.is_empty():
		var dialogue := town_dialogue_at(town_candidate)
		if dialogue != null:
			_press_story_npc(story_npcs.rows.get(String(dialogue.npc_id), {}), dialogue)
	refresh_town_interaction_prompt()

func _click_town_interaction_prompt() -> void:
	if not town_prompt.visible or quest_ui_suppressed():
		return
	var pressed_id := town_prompt.target_id
	cottage.update(player.position, 0.0, town_night(), active_dialogue != null)
	_sync_town_story(0.0)
	update_town_candidate(0.0)
	if town_candidate != pressed_id or quest_ui_suppressed():
		refresh_town_interaction_prompt()
		return
	_activate_town_candidate()

func _can_show_avg_fallback(dialogue: Resource) -> bool:
	return (
		dialogue.id in [&"V01", &"V02", &"V03", &"V04"]
		or (town_done(dialogue.id) and not dialogue.repeat_hint.is_empty())
	)

func _talk_to_town_npc(dialogue: Resource) -> void:
	if town_dialogue_ready(dialogue.id) and not dialogue.lines.is_empty():
		_apply_story_action({"kind":"play_dialogue", "id":String(dialogue.id)}, {"source":"system"})
	elif town_done(dialogue.id):
		if not dialogue.repeat_hint.is_empty():
			_show_town_reply(BINDINGS.story_hint(dialogue.repeat_hint), String(dialogue.npc_id))
		else:
			show_town_notice(town_objective())
	elif _can_show_avg_fallback(dialogue):
		show_town_locked_hint(dialogue.id)

func story_npc_interaction_options(npc: Dictionary) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if npc.is_empty() or not npc.visible or npc.departing or story_plan == null:
		return options
	var beat := _npc_interaction_id(npc)
	var dialogue := town_dialogue_at(beat)
	if town_dialogue_ready(beat) and dialogue != null and not dialogue.lines.is_empty():
		# Dynamic AVG choice is not a default button and is offered only while
		# this unique, currently visible NPC is actually hosting that story step.
		options.append({"id":String(beat), "label":"剧情对话", "action":{"kind":"play_dialogue", "id":String(beat)}})
	var seen := {}
	for button_id: Variant in npc.get("interaction_button_ids", []):
		var id := str(button_id)
		if seen.has(id):
			continue
		seen[id] = true
		var button: Dictionary = story_plan.find_interaction_button(id)
		var kind := str(STORY_ACTION_CATALOG.button_action(button).get("kind", ""))
		if STORY_ACTION_CATALOG.supports(kind, "button") and (kind != "submit_task" or story_quest.can_use_interaction_button(id)):
			options.append(button)
	return options

func _press_story_npc(npc: Dictionary, dialogue: Resource) -> void:
	if npc.get("id","")=="npc_villager_01" and _water_due():
		var finding:String={"pure":"我蒸了一瓶水。看看瓶底，这些黑渣原来都在水里。","clear":"黑斑全贴在了苔膜上。水看着清了，石缝里还在冒黑泡。","spark":"药锅差点炸了！那水碰到两种药，就会突然沸起来。"}.get(save.get_value("trial","spring",""),"泉里还有黑斑。")
		_begin_town_lines(_dialogue_adapter({"id":"spring_report","speakers":["莉莉塔","村民"],"lines":[finding,"我这就封好那桶泉水，在井边挂面绿旗。大伙儿看见旗子，就知道该去哪儿打水了。"]},npc))
		return
	if npc.get("id","")=="npc_villager_01" and _road_report_due():
		var tip := "你已经替我们打通了路！再出门时，去雾门看看下一站吧。" if save.get_value("trial","clear_trade_road_02",false) else "石缝里还透着热气！下回带着新鲜石样，去两个不同的区域试试。"
		if road_goal()==1: tip="石屑还在发热！这次取一份新样本，再查一处异变就能找到它了。"
		_begin_town_lines(_dialogue_adapter({"id":"road_report","speakers":["莉莉塔","村民"],"lines":["您认得这块石头吗？我在旧商路的断层旁找到的。",tip]},npc))
		return
	if npc.get("id","")=="npc_villager_01" and _bundle_due():
		var report:=_dialogue_adapter({"id":"herb_delivery","speakers":["莉莉塔","村民","莉莉塔","村民"],
			"lines":["药包配齐了。帮我给村东那几家捎过去，好吗？",
			"总算等到了！药屋的封签还给你。出门带上封好的成药，能替你挡伤。",
			"难怪我在路上调的那锅，回村就散了……咦，您袖口怎么也有黑斑？",
			"这黑斑是打水时沾上的。你再去格雷弗德外围，能帮我看看那口雾泉吗？"]},npc)
		_begin_town_lines(report)
		return
	var options := story_npc_interaction_options(npc)
	if not options.is_empty() and options[0].id == "V04" and not town_done(&"V04"):
		_dispatch_story_interaction(npc, options[0])
		return
	match options.size():
		0: _talk_to_town_npc(dialogue)
		1: _dispatch_story_interaction(npc, options[0])
		_: _open_story_interaction_menu(npc, options)

func _town_menu_open() -> bool:
	return is_instance_valid(town_interaction_menu) and town_interaction_menu.visible

func _open_story_interaction_menu(npc: Dictionary, options: Array[Dictionary]) -> void:
	if town_interaction_menu == null:
		town_interaction_menu = PopupMenu.new()
		town_interaction_menu.name = "TownInteractionMenu"
		town_interaction_menu.id_pressed.connect(_on_story_interaction_selected)
		town_interaction_menu.popup_hide.connect(_on_story_interaction_menu_hidden)
		add_child(town_interaction_menu)
	town_menu_revision += 1
	town_menu_npc_id = str(npc.id)
	town_menu_choices = options
	town_interaction_menu.clear()
	for option: Dictionary in options:
		var index := town_interaction_menu.item_count
		var icon := _story_interaction_icon(option)
		var label := TOWN_INTERACTION_PROMPT.registered_caption(option)
		if icon != null:
			town_interaction_menu.add_icon_item(icon, label, index)
			town_interaction_menu.set_item_icon_max_width(index, 24)
		else:
			town_interaction_menu.add_item(label, index)
	var extent := Vector2i(get_viewport().get_visible_rect().size)
	var anchor: Vector2 = _town_interaction_anchor(StringName(npc.id)).get("point", Vector2(extent) * 0.5)
	if not anchor.is_finite():
		anchor = Vector2(extent) * 0.5
	var at := Vector2i(anchor + Vector2(35, 12)).clamp(Vector2i(12, 12), (extent - Vector2i(190, 130)).max(Vector2i(12, 12)))
	town_interaction_menu.popup(Rect2i(at, Vector2i(176, 0)))
	player.locked = true

func _on_story_interaction_menu_hidden() -> void:
	# PopupMenu can emit selection and hide in the same input dispatch. Wait
	# until that dispatch ends, and never clear a newer popup's choices.
	_clear_closed_story_menu.call_deferred(town_menu_revision)

func _clear_closed_story_menu(revision: int) -> void:
	if revision != town_menu_revision or _town_menu_open():
		return
	town_escape_guard = 0.2
	town_menu_npc_id = ""
	town_menu_choices = []

func _on_story_interaction_selected(index: int) -> void:
	var npc: Dictionary = story_npcs.rows.get(town_menu_npc_id, {})
	var previous := town_menu_choices
	town_menu_npc_id = ""
	town_menu_choices = []
	if npc.is_empty() or index < 0 or index >= previous.size() or not _town_can_reach_npc(npc):
		return
	var clicked: Dictionary = previous[index]
	for current: Dictionary in story_npc_interaction_options(npc):
		if current.get("id") == clicked.get("id") and STORY_ACTION_CATALOG.button_action(current).get("kind") == STORY_ACTION_CATALOG.button_action(clicked).get("kind"):
			_dispatch_story_interaction(npc, current)
			return

func _town_can_reach_npc(npc: Dictionary) -> bool:
	var indoor := cottage.interior_t == 1.0
	var id := _npc_interaction_id(npc)
	var radius := COTTAGE.INTERACTION_RADIUS if indoor else TOWN_SOLDIER_RADIUS if id == _guard_interaction_handle() else 60.0
	return not cottage.transitioning() and town_target_available(id, indoor) and player.position.distance_to(npc.position) <= radius

func _dispatch_story_interaction(npc: Dictionary, button: Dictionary) -> void:
	var action := STORY_ACTION_CATALOG.button_action(button)
	var context := {
		"source":"system" if str(action.get("kind", "")) == "play_dialogue" else "button",
		"npc_id":str(npc.id), "button_id":str(button.get("id", "")),
	}
	_apply_story_action(action, context)

func _story_port_play_dialogue(action: Dictionary, context: Dictionary) -> Dictionary:
	var id := StringName(action.id)
	var dialogue := town_dialogue_at(id)
	if combat or active_dialogue != null or dialogue == null or dialogue.lines.is_empty() or not town_dialogue_ready(id):
		return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED, "这个对话当前不可用。")
	var npc: Dictionary = story_npcs.rows.get(String(dialogue.npc_id), {})
	if npc.is_empty() or not _town_can_reach_npc(npc) or str(context.get("npc_id", npc.id)) != str(npc.id):
		return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED, "请先靠近对话角色。")
	if id==&"V03" and save.get_value("trial","bundle",false):
		dialogue=dialogue.duplicate()
		dialogue.speakers=PackedStringArray(["莉莉塔","队长"])+dialogue.speakers
		dialogue.lines=PackedStringArray(["这包药请捎给村东那几家。泉水也有些古怪。","交给我。拿好药屋封签，带上工房成药就能挡伤。说说路上的事。"])+dialogue.lines
	_begin_town_lines(dialogue, true)
	return STORY_EXECUTOR.result(STORY_EXECUTOR.WAITING)

func show_battle_reply(who: String, text: String, step_id := "") -> bool:
	if not combat or not stage_active or ended or active_dialogue != null or get_tree().paused \
			or not $Interface.visible or world_controls_blocked() or _story_queue_overlay_open():
		return false
	if town_panel == null:
		town_panel = preload("res://scenes/story/town_dialogue.tscn").instantiate()
		town_panel.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
		town_panel.skip_requested.connect(finish_town_dialogue.bind(true))
		town_panel.paused_input.connect(town_priority_input)
		add_child(town_panel)
	_battle_dialogue_prior_lock = player.locked
	$Interface.hide()
	get_tree().paused = true
	_begin_town_lines(_dialogue_adapter({"id":step_id, "speakers":[who], "lines":[text]}, {}))
	return true

func _sync_dialogue_controls() -> void:
	# A monologue has no camera return animation. Restore the wheel on the
	# same input frame as the close, without advancing the camera or zoom.
	village_view.world_view.sync_dialogue_zoom()
	if not town_panel.visible:
		for item in _hidden_dialogue_controls:
			item.show()
		_hidden_dialogue_controls.clear()
		return
	for item: CanvasItem in [status, talent_button, village_view.coordinates, hint]:
		if is_instance_valid(item) and item.visible:
			_hidden_dialogue_controls.append(item)
			item.hide()

func _begin_town_lines(dialogue: Resource, is_avg := false) -> void:
	if active_dialogue != null:
		return
	active_dialogue = dialogue
	town_avg_playing = is_avg
	player.locked = true
	town_page = -1
	if not combat:
		town_notice.dismiss()
		refresh_town_interaction_prompt()
		_update_town_quest_ui(0.0)
		quest_hud_view.hide()
	var npc: Dictionary = story_npcs.rows.get(String(dialogue.npc_id), {})
	var step_id := str(dialogue.id) if not dialogue.id.is_empty() else str(npc.get("step_id", ""))
	town_panel.begin_story(dialogue.speakers, step_id)
	advance_town_dialogue()

func _finished_lightning_lesson(action:Dictionary,context:Dictionary) -> bool:
	return context.get("step_id")=="V04" and action.get("uid") in ["v04_workshop","v04_skip_notice"] and profile_store.has_crafted_skill("sk_thunder_salt")

func _story_port_notice(action: Dictionary, context: Dictionary) -> Dictionary:
	if _finished_lightning_lesson(action,context):
		return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE)
	if _stage_story_ui(action, context):
		return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE)
	var words := _story_notice_choice(action, false)
	if words.is_empty():
		return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED, "没有可显示的提示。")
	var npc_id := str(context.get("npc_id", ""))
	var speaker := str(action.get("speaker", "auto"))
	if speaker == "npc" and npc_id.is_empty() and story_plan != null:
		var step: Dictionary = story_plan.find_avg_step(str(context.get("step_id", "")))
		npc_id = str(step.get("npc_id", ""))
	if combat:
		var who := "莉莉塔" if speaker == "player" else ""
		if speaker in ["auto", "npc"] and not npc_id.is_empty() and story_plan != null:
			who = str(story_plan.find_npc(npc_id).get("name", ""))
		if not who.is_empty():
			if not show_battle_reply(who, words):
				return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED)
		elif is_instance_valid(hint):
			hint.text = words
	else:
		var proximity := bool(context.get("proximity", false))
		var brief := _story_notice_choice(action, true)
		var repeated := not proximity and town_locked_notice == words and not brief.is_empty() and brief != words
		if not proximity:
			town_locked_notice = words
		var line := brief if repeated else words
		var duration := 1.2 if repeated else 2.2
		if speaker == "player":
			_show_town_reply(line, "", true)
		elif speaker in ["auto", "npc"] and not npc_id.is_empty():
			_show_town_reply(line, npc_id)
		else:
			show_town_notice(line, duration)
	return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE)

func _story_port_workshop(action: Dictionary, context: Dictionary) -> Dictionary:
	if _finished_lightning_lesson(action,context):
		return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE)
	if _stage_story_ui(action, context):
		return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE)
	if combat or workbench_ui == null:
		return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED, "只能在村内打开炼金工房。")
	if not startup_error.is_empty():
		return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED, startup_error)
	open_town_workbench(str(context.get("completion", "")) == "natural")
	return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE) if workbench_ui.visible else STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED)

func _story_port_shop(action: Dictionary, context: Dictionary) -> Dictionary:
	var npc_id := str(context.get("npc_id", ""))
	if npc_id.is_empty() and story_plan != null and context.get("source", "") == "avg":
		var step: Dictionary = story_plan.find_avg_step(str(context.get("step_id", "")))
		npc_id = str(step.get("npc_id", ""))
	var details := context.duplicate()
	details["npc_id"] = npc_id
	if _stage_story_ui(action, details):
		return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE)
	if combat or get_signal_connection_list("story_shop_requested").is_empty():
		if not combat:
			show_town_notice("商店尚未开放。")
		return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED, "商店尚未开放。")
	story_shop_requested.emit(npc_id, str(action.id))
	return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE)

func _story_port_submit_task(action: Dictionary, context: Dictionary) -> Dictionary:
	var button_id := str(context.get("button_id", ""))
	if str(story_quest.active_step().get("id", "")) != str(action.id) or not story_quest.can_use_interaction_button(button_id):
		return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED, "任务已变化，请重新交互。")
	var before: Dictionary = profile_store.snapshot()
	var changed := story_quest.use_interaction_button(button_id)
	if not _commit_story_change(before, changed):
		show_town_notice(_story_failure_text("任务进度保存失败，请重试。"))
		return STORY_EXECUTOR.result(STORY_EXECUTOR.FAILED)
	if not changed:
		return STORY_EXECUTOR.result(STORY_EXECUTOR.BLOCKED)
	_sync_town_story(0.0)
	_flush_story_ui.call_deferred()
	return STORY_EXECUTOR.result(STORY_EXECUTOR.DONE)

func _story_port_grant_materials(action: Dictionary, context: Dictionary) -> Dictionary:
	var profile_context := context.duplicate()
	profile_context["profile_store"] = profile_store
	var receipt := STORY_PROFILE_ACTIONS.grant_materials(action, profile_context)
	story_profile_effects = story_profile_effects or receipt.status == STORY_EXECUTOR.DONE
	return receipt

func _story_port_unlock_recipe(action: Dictionary, context: Dictionary) -> Dictionary:
	var profile_context := context.duplicate()
	profile_context["profile_store"] = profile_store
	if str(context.get("step_id", "")) == "V04":
		profile_context["recipe_source_label"] = "药屋教学"
	var receipt := STORY_PROFILE_ACTIONS.unlock_recipe(action, profile_context)
	story_profile_effects = story_profile_effects or receipt.status == STORY_EXECUTOR.DONE
	return receipt

func _story_interaction_icon(button: Dictionary) -> Texture2D:
	return TOWN_INTERACTION_PROMPT.load_icon(str(button.get("icon", "")))

func _setup_town_action_prompt() -> void:
	town_prompt = TOWN_INTERACTION_PROMPT.new()
	$Interface.add_child(town_prompt)
	town_prompt.pressed.connect(_click_town_interaction_prompt)

func _town_interaction_anchor(id: StringName, gate := false) -> Dictionary:
	if is_instance_valid(village_view) and is_instance_valid(village_view.world_view):
		return village_view.world_view.project_town_action_anchor(String(id), GATE if gate else Vector2.INF)
	var row: Dictionary = story_npcs.rows.get(String(id), {})
	if row.is_empty() and not gate:
		return {}
	var at: Vector2 = GATE if gate else row.position
	return {"point": get_global_transform_with_canvas() * at - Vector2(0, 20), "clearance": 30.0}

func refresh_town_interaction_prompt() -> void:
	if not is_instance_valid(town_prompt):
		return
	if quest_ui_suppressed() or town_candidate.is_empty():
		town_prompt.dismiss()
		return
	if town_candidate == practice_yard.HANDLE:
		practice_yard.present(self)
		return
	var gate := town_candidate == town_fog_gate_handle
	var caption := "出战准备" if town_done(&"V02") else "雾门"
	var icon: Texture2D
	var npc_id := StringName()
	if not gate:
		var dialogue := town_dialogue_at(town_candidate)
		if dialogue == null:
			town_prompt.dismiss()
			return
		npc_id = dialogue.npc_id
		caption = "对话"
		var options := story_npc_interaction_options(story_npcs.rows.get(String(npc_id), {}))
		if options.size() > 1:
			caption = "互动"
		elif options.size() == 1 and str(STORY_ACTION_CATALOG.button_action(options[0]).get("kind", "")) != "play_dialogue":
			caption = TOWN_INTERACTION_PROMPT.registered_caption(options[0])
			icon = _story_interaction_icon(options[0])
	if npc_id==&"npc_villager_01" and _bundle_due(): caption="交药包"
	if npc_id==&"npc_villager_01" and _water_due(): caption="告知水情"
	elif npc_id=="npc_villager_01" and _road_report_due(): caption="出示石样"
	var geometry := _town_interaction_anchor(npc_id, gate)
	town_prompt.present(town_candidate, geometry.get("point", Vector2.INF), caption, icon, float(geometry.get("clearance", 24.0)))

func town_night() -> float:
	return village_view.world_view.night_amount if is_instance_valid(village_view) else 0.0

func town_soldier_in_range(indoor: bool) -> bool:
	var id := _guard_interaction_handle()
	var soldier := town_dialogue_at(id)
	return soldier != null and town_target_available(id, indoor) and player.position.distance_to(soldier.location) <= TOWN_SOLDIER_RADIUS

func update_town(delta: float) -> void:
	cottage.update(player.position, delta, town_night(), active_dialogue != null)
	_sync_town_story(delta)
	town_escape_guard = move_toward(town_escape_guard, 0.0, delta)
	if quest_ui_suppressed():
		town_notice.dismiss()
	else:
		town_notice.advance(delta)
	player.locked = active_dialogue != null or entry_busy or entry_select_ui.visible or workbench_ui.visible or _talent_tree_open() or _town_menu_open()
	if talent_button:
		talent_button.disabled = not _can_open_talent_tree()
	update_town_candidate(delta)
	var soldier_near := not cottage.transitioning() and town_soldier_in_range(cottage.interior_t > 0.0)
	if soldier_near and not town_soldier_near and not player.locked and not _story_queue_overlay_open():
		var guard: Dictionary = story_npcs.rows.get(String(TOWN_GUARD_ID), {})
		if not guard.is_empty():
			var action := _first_npc_notice(guard)
			if not action.is_empty():
				_apply_story_action(action, {"source":"system", "proximity":true, "npc_id":String(TOWN_GUARD_ID)})
	town_soldier_near = soldier_near
	status.text = "格雷弗德村庄   ·   金币 %d" % int(save.get_value("village", "coins", 0))
	if practice_yard.stage:
		if town_candidate != practice_yard.HANDLE or quest_ui_suppressed():
			practice_yard.stop()
		else:
			practice_yard.stage.tick_yard(delta, player.position)
	refresh_town_interaction_prompt()
	# Keep only general controls in the persistent hint. The contextual F lives
	# beside the object and is never duplicated in the corner.
	hint.text = "" if quest_ui_suppressed() else BINDINGS.movement() + " 移动   ·   " + BINDINGS.label("alchemy") + " 工房   ·   " + BINDINGS.label("journal") + " 手记"
	hint.visible = not hint.text.is_empty()
	_update_town_quest_ui(delta)

func _setup_town_quest_ui() -> void:
	if combat:
		return
	quest_hud_view = QUEST_HUD.new()
	quest_hud_view.name = "VillageQuestHUD"
	quest_arrow_view = QUEST_DIRECTION.new()
	quest_arrow_view.name = "VillageQuestDirection"
	$Interface.add_child(quest_hud_view)
	$Interface.add_child(quest_arrow_view)

func quest_ui_suppressed() -> bool:
	return combat or not stage_active or not startup_error.is_empty() or _story_queue_overlay_open() 		or active_dialogue != null or cottage.transitioning() or entry_busy or _town_menu_open() or _talent_tree_open() 		or (is_instance_valid(workbench_ui) and workbench_ui.visible) 		or (is_instance_valid(entry_select_ui) and entry_select_ui.visible)

func _town_task_definition() -> Dictionary:
	if combat:
		return {}
	var task := story_quest.active_step().duplicate()
	if _bundle_due():
		return {"id":"herb_delivery","title":"药包已备好","description":"去广场找村民交药包。炼金材料留给自己。","target_id":"npc_villager_01"}
	if _water_due() and (task.is_empty() or task.get("id")=="town_c01_gate"):
		return {"id":"spring_report","title":"雾泉里的黑斑","description":"去广场告诉村民，别再喝雾泉的水。","target_id":"npc_villager_01"}
	match task.get("id",""):
		"V05": task.description="回西北药屋门前，找队长商量伤员用药。"
		"town_c02_gate":
			if not profile_store.has_crafted_skill("sk_thunder_salt") and profile_store.material_count("fire_powder")>0 and profile_store.material_count("dew")>0:
				return {"id":"salt","title":"旧书的配方","description":"按 %s 进工房，用火粉和露水炼闪电瓶，准备去找队长。"%BINDINGS.label("alchemy"),"target_id":"npc_raziel_bench"}
			task.level="patrol_c02"
			task.description="高台雾门 → 巡逻小路。寻找一夜未归的队长和小队。"
		"V02": task.description="到屋外广场问问等药的村民。"
		"V03": task.description="去高台雾门旁，向队长报告异变。"
		"V04": task.description="进西北药屋，靠近药台按 %s 听旧书说话。"%BINDINGS.label("interact")
		"town_c01_gate":
			task.description="高台雾门 → 格雷弗德外围，采齐三份药材。"
			if preload("res://scripts/trial_battle.gd").herb_count(save)>0:
				task.description="高台雾门 → 格雷弗德外围。"+preload("res://scripts/trial_battle.gd").missing_herbs(save)+"。"
			if save.get_value("trial","foraged",false):
				task.title="追查异变 · 庄园主"
				task.description="高台雾门 → 格雷弗德外围，击败庄园主。"
				if save.get_value("trial","retry",false):
					task.title="再战庄园主"
					task.description="高台雾门 → 格雷弗德外围。约 8 秒后首领门自动出现。"
				elif save.get_value("trial","seal",false):
					task.next="雾门选格雷弗德外围，调查黑雾里的白根。"
					if not save.has_section_key("trial","spring"):
						task.next+="也可先查雾泉，回村报信。"
					var plan:Array=profile_store.quality_loadout()
					if not plan.is_empty():
						task.detail="已预选 %d 瓶 · 雾门可换药，出发才消耗。"%plan.size()
					elif first_mist_available():
						task.detail="%s 工房可炼迷雾瓶 · 也可直接出发。"%BINDINGS.label("alchemy")
					elif not profile_store.quality_skill_stock().is_empty():
						task.detail="雾门选带成药 · 封签可挡 18 点伤害。"
	if not task.is_empty() or not town_done(&"V04") or not save.has_section_key("trial","starter"):
		return task
	if town_done(&"V05"):
		if _road_report_due():
			return {"id":"road_report","title":"断层里的石屑","description":"去广场给村民看石样。","target_id":"npc_villager_01"}
		return expedition_goal()
	if not profile_store.has_crafted_skill("sk_thunder_salt"):
		if profile_store.material_count("fire_powder")>0 and profile_store.material_count("dew")>0:
			return {"id":"salt","title":"旧书的配方","description":"按 %s 打开工房，投入火粉和露水炼闪电瓶。"%BINDINGS.label("alchemy"),"target_id":"npc_raziel_bench"}
		return {"id":"salt_supply","title":"旧书的配方","description":"工房追踪缺料，再从雾门去格雷弗德外围。","target_id":"gate"}
	if not save.has_section_key("trial","spring"):
		return {"id":"spring","title":"可选 · 雾泉的黑斑","description":"高台雾门 → 格雷弗德外围，循方位查验雾泉。","target_id":"gate"}
	if _road_report_due():
		return {"id":"road_report","title":"断层里的石屑","description":"去广场找村民，给他看旧商路的石样。","target_id":"npc_villager_01"}
	return expedition_goal()

const ROUTES := ["trade_road_02","manor_03","pilgrimage_04","capital_05"]

func _road_report_due() -> bool:
	return town_done(&"V04") and (town_done(&"V05") or save.get_value("trial","reported",false)) and save.get_value("trial","road_sample",false) and not save.get_value("trial","road_report",false)

func expedition_goal() -> Dictionary:
	for route in ROUTES:
		if save.get_value("trial","clear_"+route,false): continue
		var area:String = level_catalog.find_level(StringName(route)).display_name.get_slice(" · ",1)
		if route=="trade_road_02" and road_goal()==1:
			return {"id":"road_retry","level":route,"title":"再战 · 旧商路","description":"雾门 → 旧商路。取新石样，完成一处事件，带护膜进门。","target_id":"gate"}
		if route=="trade_road_02" and not save.get_value("trial","road_sample",false):
			return {"id":"road_lead","level":route,"title":"清通旧商路","description":"雾门 → 旧商路。打通商路，去集镇打听格蕾丝的消息。","target_id":"gate"}
		if route=="trade_road_02":
			return {"id":"hunt_"+route,"level":route,"title":"追踪 · 旧商路首领","description":"雾门 → 旧商路。取石样，在两个区域各完成一次事件。","target_id":"gate"}
		return {"id":"hunt_"+route,"level":route,"title":"追踪 · "+area,"description":"雾门出发，按 %s 找不同区域的事件，开启首领门。"%BINDINGS.label("world_map"),"target_id":"gate"}
	return {"id":"free_roam","title":"自由探索","description":"五地首领已击败。可从雾门再出发，试试不同的五槽组合。","target_id":"gate"}


func _town_quest_target(task: Dictionary) -> Dictionary:
	if task.is_empty() or combat:
		return {}
	var interaction := story_quest.active_avg_step()
	var avg_id := str(interaction.get("id", ""))
	var target_id := str(interaction.get("npc_id", task.get("target_id", "")))
	if target_id.is_empty():
		return {}
	# An authored AVG can use an NPC literally named "gate". Only the task's
	# fixed gate hang point, not an AVG actor ID, means the fog gate.
	if target_id == "gate" and avg_id.is_empty():
		return {"kind":"gate", "id":target_id, "point":GATE, "area":"exterior"}
	var npc: Dictionary = story_npcs.rows.get(target_id, {})
	if npc.is_empty():
		return {}
	return {"kind":"npc", "id":target_id, "point":npc.position, "area":npc.area,
		"avg_step_id":avg_id, "npc":npc}

func town_task_target() -> String:
	return str(_town_quest_target(_town_task_definition()).get("id", ""))

func town_task_tracks_npc(id: String) -> bool:
	var target := _town_quest_target(_town_task_definition())
	return target.get("kind", "") == "npc" and target.get("id", "") == id

func town_task_tracks_fog_gate() -> bool:
	return _town_quest_target(_town_task_definition()).get("kind", "") == "gate"

func first_mist_available() -> bool:
	return not profile_store.has_crafted_skill("sk_mist_flask") and not profile_store.quality_skill_stock().has("sk_mist_flask") \
		and profile_store.material_count("dew")>0 and profile_store.material_count("mist_moss")>0

func _update_town_quest_ui(delta: float) -> void:
	if not is_instance_valid(quest_hud_view) or not is_instance_valid(quest_arrow_view):
		return
	var task := _town_task_definition()
	var suppressed := quest_ui_suppressed()
	quest_hud_view.call("present", "" if suppressed else str(task.get("title", "")),
		"" if suppressed else str(task.get("description", "")), "" if suppressed else str(task.get("id", "")),
		true, "" if suppressed else str(task.get("detail","")))
	var hero_area := "interior" if cottage.interior_t == 1.0 else "exterior"
	var target := _town_quest_target(task)
	var target_area := str(target.get("area", ""))
	var target_point: Vector2 = target.get("point", Vector2.INF)
	var npc: Dictionary = target.get("npc", {})
	var route_target_still_valid: bool = target.get("kind", "") == "gate" or (
		not npc.is_empty() and not bool(npc.get("departing", false)) and bool(npc.get("visible", false))
	)
	var entry := Vector2(COTTAGE.DOOR.x, COTTAGE.DOOR.y - COTTAGE.DOOR_HYSTERESIS - 6.0)
	var exit := Vector2(COTTAGE.DOOR.x, COTTAGE.EXIT_Y + 8.0)
	# A direction indicator points to the actual local objective, not an intermediate
	# obstacle-avoidance waypoint. A different room makes its doorway the local objective.
	_town_guide_render = quest_guide.update(delta, {
		"task_id":task.get("id", ""), "avg_step_id":target.get("avg_step_id", ""),
		"target_id":target.get("id", ""), "hero_area":hero_area, "target_area":target_area,
		"hero_position":player.position, "target_position":target_point if route_target_still_valid else Vector2.INF,
		"entry_anchor":entry if route_target_still_valid else Vector2.INF,
		"exit_anchor":exit if route_target_still_valid else Vector2.INF,
		"suppressed":suppressed,
	})
	refresh_town_quest_direction()

func refresh_town_quest_direction() -> void:
	if not is_instance_valid(quest_arrow_view):
		return
	var alpha := float(_town_guide_render.get("alpha", 0.0))
	if alpha <= 0.0 or quest_ui_suppressed():
		quest_arrow_view.call("present", Vector2.ZERO, Vector2.ZERO, 0.0)
		return
	var foot: Vector2 = get_global_transform_with_canvas() * Vector2(player.position)
	var point: Vector2 = _town_guide_render.get("point", Vector2.INF)
	var goal := get_global_transform_with_canvas() * point
	var in_front := true
	var center := foot + Vector2(0, -24)
	var radius := 58.0
	if is_instance_valid(village_view) and is_instance_valid(village_view.world_view):
		var nav: Dictionary = village_view.world_view.call("project_story_player_navigation")
		foot = nav.feet
		center = nav.center
		radius = nav.radius
		var projected: Dictionary = village_view.world_view.project_story_guide_target(point)
		goal = projected.point
		in_front = projected.in_front
	var centered := QUEST_GUIDE.hides_projected_target(get_viewport_rect(), goal, in_front)
	quest_arrow_view.call("present", center, center + (goal - foot),
		alpha if not centered and foot.is_finite() and goal.is_finite() and center.is_finite() else 0.0, radius)



func town_objective() -> String:
	var step := _town_task_definition()
	if not step.is_empty():
		var description := str(step.get("description", ""))
		return description if not description.is_empty() else str(step.get("title", ""))
	return BINDINGS.label("alchemy") + " 炼金工房   ·   前往高台雾门"

func _route_world_camera_wheel(event: InputEvent) -> bool:
	if not event is InputEventMouseButton or not event.pressed or event.button_index not in [
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return false
	if combat:
		return stage_active and not ended and not boss_death and not is_instance_valid(boss_victory) \
				and not world_controls_blocked() and is_instance_valid(hd_view) \
				and is_instance_valid(hd_view.world_view) and hd_view.world_view.request_world_zoom(event)
	return not quest_ui_suppressed() and is_instance_valid(village_view) \
			and is_instance_valid(village_view.world_view) and village_view.world_view.dialogue_camera_amount == 0.0 \
			and village_view.world_view.request_world_zoom(event)


func _unhandled_input(event: InputEvent) -> void:
	# The fullscreen story player handles its own skip/pause/retry controls.
	# Any other key/mouse action must not fall into the covered game scene.
	if _story_queue_overlay_open():
		get_viewport().set_input_as_handled()
		return
	# GUI receives scroll first; world zoom sees only unhandled wheel events.
	if _route_world_camera_wheel(event):
		get_viewport().set_input_as_handled()
		return
	if not combat:
		town_input(event)
		return
	if event.is_action_pressed("interact") and not event.is_echo():
		if boss_death or is_instance_valid(boss_victory):
			get_viewport().set_input_as_handled()
		elif victory_return_gate:
			request_victory_return()
			get_viewport().set_input_as_handled()
		elif ended:
			leave_run(false)
		elif request_boss_gate():
			get_viewport().set_input_as_handled()
		elif world_events and not event.is_echo() and stage_active and not world_controls_blocked() and world_events.interact():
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
	camera.offset = -level_camera_shake() / camera.zoom.max(Vector2(0.01, 0.01))
	if not is_infinite_field():
		camera.position = camera.position.clamp(MAP.position + half_view, MAP.end - half_view)

func _physics_process(delta: float) -> void:
	if _opening_fx and not _opening_fx.pending.is_empty():
		_opening_fx.collect_opening()
	if not combat and stage_active and profile_store != null and not profile_store.save.has_section_key("trial","starter") and not quest_ui_suppressed() and town_done(&"V02") and not town_done(&"c01_cleared") and not has_node("StarterChoice") and not get_tree().paused:
		add_child(preload("res://scripts/starter_choice.gd").new())
		return
	if not stage_active:
		return
	update_camera(delta)
	if not combat:
		update_town(delta)
		return
	if is_instance_valid(boss_victory):
		player.locked = true
		_advance_boss_victory(delta)
		return
	if ended or boss_death:
		player.locked = not victory_return_gate or story_leave_busy or victory_summary_open()
		return
	var paused := world_controls_blocked()
	player.locked = paused or (is_instance_valid(boss) and boss.preparation > 0.0)
	if paused:
		return
	combat_pool.advance(delta)
	if is_instance_valid(boss) and boss.preparation <= 0.0:
		boss_fight_seconds += delta
	boss_gate_reveal_age = minf(BOSS_GATE_REVEAL_SECONDS, boss_gate_reveal_age + delta)
	if is_instance_valid(level_feedback):
		level_feedback.advance(delta)
	if _maybe_open_level_alchemy(delta):
		player.locked = true
		return
	if level_id == &"greyford_01" and preload("res://scripts/run/greyford_timeout.gd").settle_if_due(self, delta):
		return
	if trial_battle:
		trial_battle.tick(self, delta)
	if is_infinite_field():
		stream_field()
		if world_events:
			world_events.tick(delta)
			if ended: return
			if patrol_safe():
				player.locked=true
				# The ambush has ended. Let the witness speak without more waves,
				# damage, kill credit or a level-up modal during the hand-off.
				for survivor in enemies:
					if is_instance_valid(survivor.body):
						survivor.body.art.modulate.a=move_toward(survivor.body.art.modulate.a,0.0,delta*1.5)
				return
		for i in range(enemies.size() - 1, -1, -1):
			var entry := enemies[i]
			if player.position.distance_to(entry.body.position) > 1800.0:
				retire_enemy(entry)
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
		FAMILY_HITS.advance(entry, delta)
		if float(entry.get("freeze_left", 0.0)) > 0.0:
			entry.windup = {}
	var actor_context := skill_action_context()
	actor_context.frame_delta = delta
	independent_field.pre_actor_tick(player.position, enemies, actor_context)
	if ended or boss_death:
		return
	if boss:
		hint.text = "准备 %d" % ceili(boss.preparation) if boss.preparation > 0 else boss.attack_hint() + "   ·   " + BINDINGS.label("dodge") + " 闪避"
		var was_charged:bool=boss.spring_charge
		var was_dash:bool=boss.first_encounter and boss.phase==boss.Phase.DASH
		boss.advance(delta, player, _arena_hurt, burst, _reflect_enemy_shots, independent_field.boss_sweep)
		if ended or boss_death or not is_instance_valid(boss):
			return
		var evaded: bool = was_dash and boss.phase == boss.Phase.RECOVER and boss.dash_threat and not boss.dash_hit
		if boss.manor:
			evaded = boss.first_encounter and boss.manor.dodged_sweep
		if evaded and quality_battle and not boss.quenched and preload("res://scripts/trial_battle.gd").can_react(quality_battle.active):
			boss.quenched=true
			_hero_receipt("闪过横杖 · 药剂淬火" if boss.manor else "闪过冲锋 · 药剂淬火",Color("#ffde83"),player.position)
			print("QUENCH_READY ",boss_fight_seconds)
		if was_charged and quality_battle and not boss.spring_charge:
			quality_battle.sealed_waves+=1
			_hero_receipt("雾泉打断封垄" if boss.manor else "雾泉封住第二击",Color("#93ffe5"),player.position)
		boss.entry.windup = boss.windup_snapshot()
		if ended or boss_death or boss.preparation > 0:
			return
	else:
		run_time += delta
		if enemy_config:
			_advance_ordinary_spawns(delta)
		advance_webs(delta)
		if ended:
			return
		if world_events:
			world_events.refresh_attack_budget()
		# Damage callbacks can remove later entries while this pass is running.
		_enemy_step.assign(enemies)
		var elevated := has_elevated_surface()
		var limits := active_map_bounds()
		var bounds := Rect2(actors.to_global(limits.position), limits.size)
		for entry in _enemy_step:
			var body: FIELD_ENEMY = entry.body
			if not is_instance_valid(body) or body.parked or body.dying or entry.hp <= 0.0 or body.is_queued_for_deletion():
				continue
			if entry.has("spawn_grace_left"):
				WORLD_EVENT_ARRIVAL.hold(entry, delta)
				# The final grace tick cannot also start AI with an extra dt.
				continue
			if world_events and not world_events.assay.is_empty():
				world_events.root_contact(entry,body.position)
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
			var slow := FAMILY_HITS.walk_scale(entry)
			if skill_mobility:
				slow = minf(slow, skill_mobility.independent.enemy_walk_scale(body.position))
			if rooted or crystal_recipes.holds(entry):
				slow = 0.0
			if quality_battle:
				slow = minf(slow, quality_battle.runes.enemy_speed_scale(entry, slow))
			var raid := world_events != null and world_events.raid_target(entry)
			var target: Vector2 = actors.to_global(world_events.center) if raid else player.global_position
			var goal := Vector2.INF
			if not raid:
				goal = independent_field.enemy_steering(entry, player.position)
				# Without a temporary wall, legacy steering returns the player's
				# exact position. Let authored terrain route the chasing enemy.
				if not goal.is_finite() or goal.is_equal_approx(player.position):
					var terrain_goal := _terrain_enemy_goal(entry, player.position)
					if terrain_goal.is_finite():
						goal = terrain_goal
			if not body.contact_receiver.is_valid():
				body.contact_receiver = hurt.bind(body)
				body.stone_receiver = fire_stone.bind(body)
				body.terrain_limiter = _step_enemy_motion.bind(entry)
				body.surface_check = _enemy_can_reach_player.bind(body)
				if entry.get("ordinary_spawn", false):
					body.attack_budget = _reserve_paced_attack.bind(body.kind if body.is_ranged() else -1)
			var on_contact: Callable = world_events.hit_objective if raid else body.contact_receiver
			var aimed_decoy := false
			if quality_battle and not raid:
				var decoy_goal: Vector2 = quality_battle.runes.enemy_goal(entry, goal)
				if decoy_goal.is_finite() and decoy_goal != goal:
					goal = decoy_goal
					aimed_decoy = true
					target = actors.to_global(decoy_goal)
					on_contact = func(_damage: float, _direction: Vector2) -> void: pass
			var reserve := body.attack_budget
			if not reserve.is_valid() and world_events and entry.has("world_event") and entry.event_role != "elite":
				reserve = world_events.reserve_attack
			if body.is_ranged():
				body.warning_shot_bounds = bounds
			# Ranged attacks keep their own projectile/ground rules. Contact
			# attacks re-check height at windup and at the actual strike.
			var ground_check := Callable()
			if elevated and not body.is_ranged():
				ground_check = body.surface_check
				if raid or aimed_decoy:
					var point: Vector2 = actors.to_local(target)
					ground_check = func() -> bool: return ground_contact_between(body.position, point)
			body.advance(delta, target, on_contact, body.stone_receiver, slow,
				actors.to_global(goal) if goal.is_finite() else goal, body.terrain_limiter,
				reserve, ground_check)
			entry.windup = body.windup_snapshot()
			if ended:
				return
	_enemy_contacts.solve(self, delta)
	advance_combat_skills(delta)
	if ended or boss_death:
		return
	if field_events:
		field_events.tick_charge(delta, last_hp_loss_frame == Engine.get_physics_frames())
	_update_loot(delta)

	if quick_alchemy:
		quick_alchemy.tick(delta)
	var required_xp := xp_needed()
	if xp >= required_xp and not _level_alchemy_pending \
			and (not is_instance_valid(level_feedback) or not level_feedback.is_ceremony_active()):
		xp -= required_xp
		level += 1
		heal_player(max_health())
		if quality_battle:
			_sync_quality_skills(level)
		else:
			skill_points += 1
		present_level_gain()
		record_greyford("level_up", {"level": level})
	# In-place Wilds encounters also own the hint under the boss gauge.
	if not stage_is_boss and not is_instance_valid(boss):
		update_field_hint()

var _loot_ray := PhysicsRayQueryParameters2D.new()

func _loot_path_clear(from: Vector2, to: Vector2) -> bool:
	if not ground_contact_between(from,to,24.0):
		return false
	if from.is_equal_approx(to):
		return true
	_loot_ray.from = actors.to_global(from)
	_loot_ray.to = actors.to_global(to)
	_loot_ray.collision_mask = 1
	# Ignore a ray's starting overlap: edge drops can spawn partially inside a prop.
	return get_world_2d().direct_space_state.intersect_ray(_loot_ray).is_empty()

func _ordinary_orb_pull() -> float:
	return 0.0

func _update_loot(delta: float) -> void:
	var attract: Callable = _loot_path_clear
	var extra_reach := talent_run.stat_bonus("pickup")
	var draw_orbs:bool=world_events!=null and world_events.gathers_orbs()
	var normal_pull := maxf(232.0 if draw_orbs else 0.0, _ordinary_orb_pull())
	var hero: Vector2 = player.position
	# The HD view animates bob only for rendered cards. Keep identical 2D
	# presentation when no HD view is attached (including headless fixtures).
	var mirror_loot := is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view)
	material_drop_float += delta
	for i in range(pickups.size() - 1, -1, -1):
		var drop := pickups[i]
		var art: Sprite2D = drop.sprite
		var pull := normal_pull if drop.kind == 1 and not drop.has("_qr_reward") else 0.0
		var claimed := LOOT_MOTION.advance_magnet(drop, hero, delta, attract, extra_reach+pull)
		if claimed:
			if drop.kind == 0:
				coins += 1
			else:
				xp += int(drop._qr_reward) if drop.has("_qr_reward") else experience_award(talent_run.orb_experience())
				if quality_battle and not drop.has("_qr_reward"):
					quality_battle.runes.on_xp_pickup()
			if quality_battle:
				quality_battle.runes.on_loot_collected(drop)
			art.queue_free()
			pickups.remove_at(i)
		elif not mirror_loot:
			var lift := float(drop.get("height", 0.0))
			art.offset.y = -(5.0 + 2.5 * sin(run_time * 7 + i) + lift) / maxf(0.01, art.scale.y)
			if is_instance_valid(drop.motes):
				FX.update_xp_motes(art, drop.motes)
	for i in range(material_drops.size() - 1, -1, -1):
		var drop := material_drops[i]
		var art: Sprite2D = drop.sprite
		if not is_instance_valid(art):
			material_drops.remove_at(i)
			continue
		var flying := drop.has("landing") and LOOT_MOTION.advance_flight(drop, delta)
		if not flying and LOOT_MOTION.advance_magnet(drop, hero, delta, attract, extra_reach):
			if run_manager:
				run_manager.collect_material(String(drop.material_id), int(drop.amount))
				if quality_battle:
					quality_battle.runes.on_loot_collected(drop)
			art.queue_free()
			material_drops.remove_at(i)
			continue
		if not mirror_loot:
			# Keep bob in visuals, never drift the logical point or shift its chunk.
			var bob := 2.0 + sin(material_drop_float * 6.0 + i) * 1.4 if not flying else 0.0
			art.offset.y = -(float(drop.get("height", 0.0)) + bob) / maxf(0.01, art.scale.y)


func patrol_safe() -> bool:
	return level_id==&"patrol_c02" and boss_gate_progress!=null and boss_gate_progress.completed.size()>=2

func on_world_event_completed(chunk: Vector2i, at: Vector2) -> bool:
	return campaign_event_completed(chunk, at, infinite_layout != null and infinite_layout.active_chunks.has(chunk))

func campaign_event_completed(chunk: Vector2i, at: Vector2, resident: bool) -> bool:
	if ended or not boss_gate_progress or chunk_at(at) != chunk or not resident:
		return false
	if level_id==&"patrol_c02":
		boss_gate_progress.completed[chunk]=true
		_queue_quality_checkpoint()
		return false
	if quality_gathering and quality_gathering.errand:
		# The first investigation uses the same event ledger, with no random gate roll.
		boss_gate_progress.completed[chunk] = true
		return false
	var before := boss_gate_progress.completed.size()
	if not boss_gate_progress.complete(chunk, at):
		if not quality_gathering or boss_gate_progress.completed.size()==before: return false
		if quality_gathering.road: return locate_road_gate(at)
		if not quality_gathering.revisit or before!=1: return false
		boss_gate_progress.gate_position=at
	_open_event_gate(at)
	return true

func _coat_from_stone():
	if ended or boss_death or not quality_battle.coat_from_stone(): return
	_hero_receipt("冰镀 · 护膜 +12" if quality_battle.film_tone==0 else ("焰镀 · 护膜 +8" if quality_battle.film_tone==1 else "石粉回镀 · 护膜 +8"),Color("75ffe0"),player.position)
	print("ROAD_COAT left=",quality_battle.film_charges," ward=",quality_battle.assay_ward)

func carrying_road_sample() -> bool:
	if level_id==&"trade_road_02_boss":
		return QUALITY_GATHERING.stone_collected(incoming_run.get("gathering",{}).get("sites",[]))
	return quality_gathering!=null and quality_gathering.road and quality_gathering._road_sampled()

func road_shielded() -> bool:
	return level_id==&"trade_road_02_boss" and (road_goal()==1 or incoming_run.get("road_attempt",0)>0) and carrying_road_sample()

func road_goal() -> int:
	return 1 if save.get_value("trial","road_retry",false) else 2

func road_entry_health() -> float:
	if not quality_gathering or not quality_gathering.road or not quality_gathering._road_sampled(): return hp
	return maxf(hp,ceilf(max_health()*0.65))

func locate_road_gate(at:Vector2) -> bool:
	if ended or portal_ready or not at.is_finite() or not boss_gate_progress or boss_gate_progress.completed.size()<road_goal(): return false
	if not quality_gathering or not quality_gathering.road or not quality_gathering._road_sampled(): return false
	boss_gate_progress.gate_position=at
	boss_gate_progress.herb_gate=true
	_open_event_gate(at)
	show_pickup_notice("石样发烫，指向首领门。")
	return true

func _open_event_gate(at: Vector2, celebrate := true) -> void:
	if portal_ready:
		return
	portal_ready = true
	boss_gate_opened_at = run_time
	portal_position = at
	boss_gate_reveal_age = 0.0 if celebrate else BOSS_GATE_REVEAL_SECONDS
	portal = FX.portal(effects, portal_position, 1.48)
	record_greyford("gate_open", {"position": portal_position, "level": level,
		"upgrades_chosen": quality_battle.runes.receipts.values().filter(func(receipt):return receipt is Dictionary and (receipt.has("rune") or receipt.has("refined"))).size() if quality_battle else upgrades_chosen})

func record_greyford(event: String, data: Dictionary) -> void:
	if level_id == &"greyford_01":
		print("GREYFORD ", JSON.stringify({"event": event, "time": run_time,
			"run_id": run_manager.ledger.run_id, "data": data}))

func _quality_encounter_active() -> bool:
	if is_instance_valid(boss):
		return boss.preparation <= 0.0 and enemies.has(boss.entry)
	# Sleeping enemies in distant streamed chunks cannot start a reaction.
	var reach := 384.0
	for runtime: SkillRuntime in alchemy_system.skills.runtimes:
		reach = maxf(reach, runtime.range_px())
	for enemy: Dictionary in enemies:
		var body: Node2D = enemy.get("body")
		if is_instance_valid(body) and float(enemy.get("hp", 0.0)) > 0.0 and player.position.distance_squared_to(body.position) <= reach * reach:
			return true
	return false

func advance_combat_skills(delta: float, basic_attack_enabled := true) -> void:
	if _tool_active() and alchemy_system:
		_play_tool.before_casts(alchemy_system.skills)
	if quality_battle:
		talent_run.battle_clock += delta
		quality_battle.advance(delta, _quality_encounter_active())
		if ended or boss_death:
			return
	for equipped in workshop_loadout:
		if not equipped.item.is_empty():
			equipped.advance(delta, self, alchemy_system.skills, false)
		if ended or boss_death:
			return
	_update_workshop_modifiers()
	if basic_attack_enabled:
		until_attack -= delta * (quality_battle.runes.time_tick_factor("magic_bolt") if quality_battle else 1.0)
		if until_attack <= 0:
			_try_basic_bolt()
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
		if world_events and world_events.root_rush():
			player.walk_speed_scale *= 1.3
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
		hint.text = pickup_notice if pickup_notice.begins_with("发现") or pickup_notice.begins_with("白霜") or pickup_notice.begins_with("按 ") or pickup_notice.begins_with("委托") else "获得  %s   ·   本局素材 %d" % [pickup_notice, _run_mat_total()]
		return
	hint.text = "" if quality_battle else BINDINGS.movement() + " 移动   ·   " + BINDINGS.label("dodge") + " 闪避   ·   自动攻击   ·   素材 %d" % _run_mat_total()

func _run_mat_total() -> int:
	return run_manager.ledger.total() if (run_manager and run_manager.ledger) else 0

func _try_basic_bolt(parent_serial := 0) -> void:
	var nearest: Dictionary = {}
	var reach := BASIC_BOLT_REACH
	if quality_battle:
		reach *= 1.0 + BASIC_BOLT_RUNES.stat_bonus("cast_range", quality_battle.runes.rank("magic_bolt", "cast_range"))
	for entry in enemies:
		if not is_instance_valid(entry.get("body")) or entry.body.is_queued_for_deletion() or float(entry.get("hp",0)) <= 0.0:
			continue
		var dist: float = player.position.distance_to(entry.body.position)
		if dist < reach and _clip_terrain_bolt(player.position, entry.body.position).distance_squared_to(entry.body.position) < 0.20:
			reach = dist
			nearest = entry
	if nearest.is_empty():
		return
	if not quality_battle:
		until_attack = ORDINARY_PRESSURE.BOLT_INTERVAL
		launch_basic_projectile(nearest)
		return
	var q = quality_battle.runes
	var serial := 0
	if parent_serial>0:
		serial = q.start_serial("magic_bolt")
		q.record_repeat("magic_bolt",parent_serial,serial,true)
	else:
		until_attack = q.natural_cooldown("magic_bolt",ORDINARY_PRESSURE.BOLT_INTERVAL)
		serial = q.cast_started("magic_bolt")
	var copies: int = q.split_count("magic_bolt",serial)
	var primary_index := basic_projectiles.size()
	launch_basic_projectile(nearest,serial,-1 if copies>0 else 0)
	if copies>0:
		var targets: Array = q._near(player.position,BASIC_BOLT_REACH*(1.0+BASIC_BOLT_RUNES.stat_bonus("cast_range",q.rank("magic_bolt","cast_range"))),[nearest])
		var index := 0
		for next in targets:
			if _clip_terrain_bolt(player.position,next.body.position).distance_squared_to(next.body.position)>.20:
				continue
			var child: int = q.start_serial("magic_bolt")
			q.record_repeat("magic_bolt",serial,child,false)
			index+=1
			launch_basic_projectile(next,child,index)
			if index==copies:
				break
		if index<copies:
			var child: int = q.start_serial("magic_bolt")
			q.record_repeat("magic_bolt",serial,child,false)
			launch_basic_projectile(nearest,child,index+1)
		# The flight loop runs backwards. Give the main hit priority on a tie.
		if basic_projectiles.size() > primary_index + 1:
			basic_projectiles.append(basic_projectiles.pop_at(primary_index))

func launch_basic_projectile(target: Dictionary, serial := 0, visual_branch := 0) -> void:
	if ended or boss_death or not enemies.has(target) or not is_instance_valid(target.get("body")):
		return
	var state := _bolt_state(target, basic_bolt_damage() * talent_run.attack_scale())
	state.speed = BASIC_BOLT_SPEED
	state.pierce = alchemy_system.skills.combo_rules.rune(&"magic_bolt", &"pierce")
	if quality_battle:
		state.serial = serial
		state.visual_branch = visual_branch
		state.origin = player.position
		state.direction = player.position.direction_to(target.body.position)
		state.attribute = SKILLS.ATTRIBUTE_AETHER
		state.damage *= quality_battle.runes.power_factor("magic_bolt") + BASIC_BOLT_RUNES.stat_bonus("damage_up", quality_battle.runes.rank("magic_bolt", "damage_up", serial))
		var speed_factor := 1.0 + BASIC_BOLT_RUNES.stat_bonus("shot_speed", quality_battle.runes.rank("magic_bolt", "shot_speed", serial))
		state.speed *= speed_factor
		state.left /= speed_factor
		state.reach = BASIC_BOLT_REACH*(1.0+BASIC_BOLT_RUNES.stat_bonus("cast_range",quality_battle.runes.rank("magic_bolt","cast_range",serial)))
		state.pierce = false
		quality_battle.runes.paths.arm(quality_battle.runes,state,true)
		state.damage *= quality_battle.runes.focus_factor("magic_bolt",serial)
		state.hit_ids = [target.body.get_instance_id()]
	basic_projectiles.append(state)
	play_skill_fx({"skill_id":"magic_bolt", "event":"cast", "from":player.position,
		"target":target.body.position, "color":Color(0.65, 0.30, 1.00), "speed":state.speed, "state":state})

func advance_basic_projectiles(delta: float) -> void:
	for index in range(basic_projectiles.size() - 1, -1, -1):
		if index >= basic_projectiles.size():
			continue
		var state := basic_projectiles[index]
		if quality_battle and quality_battle.runes.paths.waiting(quality_battle.runes,state):
			continue
		var target: Dictionary = state.target
		state.left = float(state.left) - delta
		if ended or boss_death:
			state.finished = true
		elif state.has("orbit_contact"):
			state.finished = true
			if not state.orbit_contact.is_empty():
				_apply_bolt_hit(state.orbit_contact,float(state.damage),state,false)
		elif state.has("onward"):
			_advance_piercing_bolt(state, delta)
		elif state.left <= 0.0 or not enemies.has(target) or not is_instance_valid(target.get("body")) or float(target.get("hp", 0.0)) <= 0.0:
			state.finished = true
		else:
			var start: Vector2 = state.pos
			var direction := start.direction_to(target.body.position)
			state.direction = direction
			var speed := float(state.get("speed", BASIC_BOLT_SPEED))
			var goal := start.move_toward(target.body.position, speed * delta)
			state.pos = _clip_combo_segment(start, goal) if state.pierce else _clip_terrain_bolt(start, goal)
			var distance_to_target := (state.pos as Vector2).distance_to(target.body.position)
			if not (state.pos as Vector2).is_equal_approx(goal):
				state.finished = true
			elif distance_to_target <= (0.001 if state.pierce else float(target.get("event_hit_radius",18.0))):
				state.finished = not bool(state.get("pierce", false)) or direction.is_zero_approx()
				if not state.finished:
					state.pos = target.body.position
					state.onward = direction
					state.left = (144.0 + 64.0 * maxi(0, int(state.get("rear_limit", 1)) - 1)) / speed
				play_skill_fx({"skill_id":"magic_bolt", "event":"impact", "from":state.pos,
					"target":target.body.position, "color":Color(0.65, 0.30, 1.00), "state":state})
				_apply_bolt_hit(target, float(state.damage), state, false)
		if state.finished and index < basic_projectiles.size() and is_same(basic_projectiles[index], state):
			basic_projectiles.remove_at(index)
			combat_pool.release_shot(state)

func _apply_bolt_hit(entry: Dictionary, raw: float, state: Dictionary, rear: bool) -> void:
	if state.get("talent_joint", false) or not quality_battle:
		entry._qr_source = "magic_bolt"
		strike_enemy(entry, raw)
		entry.erase("_qr_source")
		return
	var serial := int(state.get("serial", 0))
	var before := float(entry.get("hp", 0.0))
	var contact: Vector2 = entry.body.position
	raw = quality_battle.runes.direct_amount("magic_bolt",serial,entry,raw)
	if raw<=0:
		return
	var copied := quality_battle.runes.is_copy(serial)
	if copied:
		entry._qr_side = true
	var factor := 0.0 if copied else _critical_factor(raw,"magic_bolt",serial)
	# Banked damage already contains its original hit's multiplier.
	var amount := quality_battle.runes.before_hit("magic_bolt", entry, raw * maxf(1.0, factor), serial)
	var effective := damage_with_vulnerability(entry, amount)
	entry._qr_source = "magic_bolt"
	var actual := damage_enemy(entry, amount, factor > 0.0)
	entry.erase("_qr_side")
	entry.erase("_qr_source")
	quality_battle.runes.after_hit("magic_bolt",entry,before,effective,actual,serial,raw,factor>0.0)
	if actual > 0.0:
		play_skill_fx({"skill_id":"quality_contact_fx", "event":"bolt_hit", "from":contact, "target":contact,
			"state":{"attribute":SKILLS.ATTRIBUTE_AETHER, "direction":state.get("direction", Vector2.RIGHT), "rear":rear}})
		quality_battle.runes.on_primary_effect("magic_bolt", serial)
		if rear:
			quality_battle.runes.trigger("magic_bolt", "pierce", serial)

func _advance_piercing_bolt(state: Dictionary, delta: float) -> void:
	var start: Vector2 = state.pos
	var direction: Vector2 = state.onward
	var goal: Vector2 = start + direction * minf(delta, maxf(0.0, float(state.left) + delta)) * float(state.get("speed", BASIC_BOLT_SPEED))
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
		if quality_battle and state.hit_ids.has(enemy.body.get_instance_id()):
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
		if quality_battle:
			state.hit_ids.append(next.body.get_instance_id())
			state.rear_hit = state.hit_ids.size() - 1 >= int(state.rear_limit)
		else:
			state.rear_hit = true
		play_skill_fx({"skill_id":"magic_bolt", "event":"impact", "from":start + direction * best,
			"target":next.body.position, "color":Color(0.65, 0.30, 1.00), "state":state})
		_apply_bolt_hit(next, float(state.damage) * 0.70, state, true)

func clear_combat_effects() -> void:
	_enemy_step.clear()
	if is_instance_valid(player) and player.get("dodge_trail"):
		player.dodge_trail.clear()
	for recipes in [star_recipes, crystal_recipes, aether_recipes]:
		recipes.clear()
	for state in basic_projectiles:
		state.finished = true
		combat_pool.release_shot(state)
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
	if is_instance_valid(_popup_pool):
		_popup_pool.clear()
	if is_instance_valid(combo_fx_canvas):
		combo_fx_canvas.clear_effects()
	if is_instance_valid(effects):
		for effect in effects.get_children():
			if effect.has_meta("skill_expansion_fx"):
				effect.queue_free()
	if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
		hd_view.world_view.clear_skill_fx()

func _exit_tree() -> void:
	if _opening_fx and not _opening_fx.pending.is_empty():
		_opening_fx.collect_opening(true)
	_opening_fx = null
	if combat and active_dialogue != null:
		get_tree().paused = false
	if trial_battle:
		trial_battle.hide()
	_release_skill_alchemy_pause()
	for player_node: AudioStreamPlayer in [music, enemy_death_sound, enemy_hit_sound]:
		if is_instance_valid(player_node):
			player_node.stop()
			player_node.stream = null
	clear_combat_effects()
	combat_pool.close()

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
	state.hp=road_entry_health()
	# 场地种子只由开局种子和稳定关卡 ID 派生，不受击杀/掉落随机数影响。
	state.stage_seed = int((str(rng.seed) + ":" + String(target_id)).hash()) + 1
	var next = prepare_stage(target_id, state)
	if next == null:
		hint.text = "Boss 场景或布局加载失败，可继续探索；本局状态未改变"
		return
	if not next._commit_prepared_story_profile():
		next.queue_free()
		hint.text = "剧情进度保存失败，可继续探索或重新进入 Boss 场。"
		return
	record_greyford("boss_enter", {"target": target_id})
	_candidate_cue_on(next,level_id,"entry")
	RunConfig.set_handoff(state)
	publish_stage(next)
	RunConfig.take_handoff()

func start_boss_actor() -> void:
	player.locked = true
	boss = BOSS.instantiate()
	add_child(boss)
	var definition = level_catalog.find_level(level_id) if level_catalog else null
	boss.setup(actors, rng.randf() < 0.5, player.movement_bounds, definition.boss_style if definition else 0, definition.boss_name if definition else "腐化之源")
	boss.mist_hunt = level_id == &"greyford_01_boss" and save.has_section_key("trial","starter")
	boss.first_encounter = boss.mist_hunt and not town_done(&"c01_cleared")
	if boss.mist_hunt and boss.manor and quality_battle and quality_battle.active.size()==5:
		quality_battle.reacted.connect(boss.manor.on_resonance)
	enemies.append(boss.entry)
	update_camera(0.0)

func capture_run() -> Dictionary:
	var state := {"run_id": run_manager.run_id, "ability": workshop_combat.item_key,
		"workshop_combat": workshop_combat.snapshot(),
		"items": workshop_loadout.map(func(equipped): return equipped.item_key),
		"workshop_items": workshop_loadout.map(func(equipped): return equipped.snapshot()),
		"stage_seed": rng.seed, "rng_seed": rng.seed, "rng_state": rng.state, "run_rewards_saved": run_rewards_saved,
		"critical_rng": critical_hits.capture(),
		"materials": run_manager.ledger.materials.duplicate(true),
		"settlement_status": run_manager.ledger.settlement_status, "skills": [],
		"chain_cooldowns": alchemy_system.skills.chain_cooldowns.duplicate(true),
		"synergy_cooldowns": alchemy_system.synergies.cooldowns.duplicate(true),
		"upgrade_rng_seed": alchemy_system.upgrades.rng.seed,
		"upgrade_rng_state": alchemy_system.upgrades.rng.state,
		"player_cooldown": player.cooldown, "player_dash_slots": player.dash_recharge_slots(), "legacy_brew": {}, "outdoor": {}}
	for key in ["hp", "xp", "level", "coins", "kills", "run_time", "until_attack", "hurt_cooldown", "inventory", "first_brew", "opening_supply_eligible"]:
		state[key] = get(key).duplicate(true) if get(key) is Array else get(key)
	if quality_battle:
		state.quality_battle = quality_battle.snapshot()
		state.talent_run = talent_run.capture()
	if quality_gathering:
		state.gathering = quality_gathering.snapshot()
	if stage_is_boss and incoming_run.has("gathering"):
		state.gathering=incoming_run.gathering.duplicate(true)
	state.skill_points = skill_points
	# A checkpoint can be taken while a revealed reward is already on screen.
	state.level_alchemy_pending = _rune_reward_due() if quality_battle else _level_alchemy_pending
	state.level_alchemy_remaining = _level_alchemy_remaining
	state.skill_draft = skill_draft.duplicate(true)
	state.paced_kills = paced_kills
	state.timed_elite_period = _timed_elite_period
	state.kills_by_kind = kills_by_kind.duplicate()
	for runtime in alchemy_system.skills.runtimes:
		var saved_skill := {"id":runtime.skill_id, "cooldown":runtime.cooldown_left,
			"cooldown_total":runtime.cooldown_total, "config":runtime.config.duplicate(true)}
		if not quality_battle:
			saved_skill.level = runtime.level
		state.skills.append(saved_skill)
	for key in ["pills", "equipped", "bag", "cooldowns"]:
		state.legacy_brew[key] = brew.get(key).duplicate(true)
	if is_instance_valid(hd_view):
		for key in ["view_angle", "cycle_time", "clock", "camera_offset"]:
			state.outdoor[key] = hd_view.world_view.get(key)
		state.outdoor.weather_state = {}
		for key in ["current", "elapsed", "cloud_cover", "snow_cover", "upcoming", "flash_timer"]:
			var value = hd_view.world_view.weather.get(key)
			state.outdoor.weather_state[key] = value.duplicate() if value is Array else value
	if boss_gate_progress:
		state.event_gate = boss_gate_progress.snapshot()
	if world_events:
		state.world_events = world_events.checkpoint()
	if _tool_active():
		_play_tool.sanitize_loadout(state)
	return state

func restore_run(state: Dictionary) -> void:
	var item_states: Array = state.get("workshop_items", [state.get("workshop_combat", {})])
	for index in mini(item_states.size(), workshop_loadout.size()):
		workshop_loadout[index].restore(item_states[index])
	_update_workshop_modifiers()
	for key in ["hp", "xp", "level", "coins", "kills", "run_time", "until_attack", "hurt_cooldown", "inventory", "first_brew", "opening_supply_eligible", "run_rewards_saved"]:
		if state.has(key):
			set(key, state[key])
	# Old checkpoints may carry more life than the current playtest cap. Keep
	# the amount below the cap verbatim; staging into a Boss never heals.
	hp = clampf(hp, 0.0, max_health())
	skill_points = maxi(0, int(state.get("skill_points", 0)))
	paced_kills = maxi(0, int(state.get("paced_kills", 0)))
	# Older saves already played all elapsed intervals. Never replay their spawns.
	_timed_elite_period = int(state.get("timed_elite_period", _elapsed_elite_periods()))
	_timed_elite_retry = 0.0
	kills_by_kind = state.get("kills_by_kind", {}).duplicate()
	# Older saves clear the popup flag as soon as the panel opens, before a claim.
	_level_alchemy_pending = _rune_reward_due() if quality_battle else bool(state.get("level_alchemy_pending", false))
	_level_alchemy_remaining = clampf(float(state.get("level_alchemy_remaining", 0.0)), 0.0, LEVEL_ALCHEMY_AUTO_DELAY) if _level_alchemy_pending else 0.0
	skill_draft.assign(Array(state.get("skill_draft", [])).filter(func(card: Variant) -> bool:
		return card is Dictionary and card.has("skill_id")))
	rng.seed = int(state.get("rng_seed", rng.seed))
	rng.state = int(state.get("rng_state", rng.state))
	critical_hits.restore(state.get("critical_rng"))
	run_manager.ledger.materials = state.materials.duplicate(true)
	run_manager.ledger.settlement_status = state.settlement_status
	for item in state.skills:
		if (quality_battle and alchemy_system.skills.runtime_for(item.id) != null) or (not quality_battle and alchemy_system.skills.add_skill(item.id)):
			var runtime: SkillRuntime = alchemy_system.skills.runtime_for(item.id)
			if quality_battle:
				alchemy_system.skills.restore_quality_progress(runtime, item.get("config", {}))
			else:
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
	player.restore_dash_stamina(float(state.player_cooldown), state.get("player_dash_slots", []))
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

func level_two_rune_preclaimed() -> bool:
	return quality_battle != null and quality_battle.runes.receipts.has("%s:level:2" % run_manager.run_id)

func present_level_gain(points_gained: int = 1) -> void:
	if not stage_active or ended:
		return
	_level_alchemy_pending = _rune_reward_due() if quality_battle else skill_points > 0 and has_free_skill_slot()
	_level_alchemy_remaining = LEVEL_ALCHEMY_AUTO_DELAY if _level_alchemy_pending else 0.0
	if level == 2 and level_two_rune_preclaimed():
		points_gained = 0
	if is_instance_valid(level_feedback):
		level_feedback.play(level, points_gained)
		if points_gained > 0:
			$Interface/CombatHUD.show_skill_point_gain()
		_play_audio(level_sound)

func level_camera_shake() -> Vector2:
	if is_instance_valid(boss_victory):
		return boss_victory.shake_offset()
	if not stage_active or ended or world_controls_blocked() or get_tree().paused:
		return Vector2.ZERO
	var offset: Vector2 = level_feedback.shake_offset() if is_instance_valid(level_feedback) else Vector2.ZERO
	if quality_battle and quality_battle.impact_time_left > 0.0:
		var progress: float = 1.0 - quality_battle.impact_time_left / 0.26
		var weight := float({"star":6.0, "tide":3.5, "crystal":6.5, "aether":2.5}.get(quality_battle.last.get("family"), 0))
		offset += Vector2(sin(progress * 19.0), cos(progress * 24.0)) * weight * pow(1.0 - progress, 2.0)
	if portal_ready and boss_gate_reveal_age < 0.76:
		# A single heavy kick with a quickly dying tail, independent of level-up shake.
		var t := boss_gate_reveal_age
		var amp := 24.0 * pow(1.0 - t / 0.76, 2.0)
		offset += Vector2(cos(t * 38.0) * 0.74, cos(t * 51.0) * 0.82) * amp
	return offset.limit_length(28.0)

func skill_alchemy_open() -> bool:
	if quality_battle:
		return is_instance_valid(quality_rune_panel) and quality_rune_panel.visible
	return is_instance_valid(skill_alchemy_panel) and skill_alchemy_panel.visible

func _skill_economy_available() -> bool:
	return combat and stage_active and not ended and not boss_death and not is_instance_valid(boss_victory) and startup_error.is_empty() \
		and is_instance_valid(alchemy_system) and (not is_instance_valid(boss) or boss.preparation <= 0.0) \
		and not (is_instance_valid(brew) and brew.is_open()) \
		and not (is_instance_valid(portal_dialog) and portal_dialog.visible)

func can_open_skill_alchemy() -> bool:
	if quality_battle:
		return startup_complete and hp > 0.0 and _skill_economy_available() and is_instance_valid(quality_rune_panel) \
			and not _story_queue_overlay_open() and not GameSettings.panel_open() \
			and (skill_alchemy_open() or (not get_tree().paused and not world_controls_blocked()))
	return _skill_economy_available() and is_instance_valid(skill_alchemy_panel) \
		and not _story_queue_overlay_open() and (not get_tree().paused or skill_alchemy_open()) and (skill_points > 0 or not skill_draft.is_empty())

func has_free_skill_slot() -> bool:
	return is_instance_valid(alchemy_system) and is_instance_valid(alchemy_system.skills) \
		and alchemy_system.skills.runtimes.size() < alchemy_system.skills.max_skill_slots

func _cancel_level_alchemy_open() -> void:
	_level_alchemy_pending = false
	_level_alchemy_remaining = 0.0

func _rune_reward_due() -> bool:
	return quality_battle.runes.has_pending() and not quality_battle.runes.is_early_choice(level)

func _maybe_open_level_alchemy(delta: float) -> bool:
	# A queued reward always takes precedence over editing, except optional Lv.1 pre-claim.
	if quality_battle:
		if skill_alchemy_open():
			return false
		_level_alchemy_pending = _rune_reward_due()
	if not _level_alchemy_pending:
		return false
	if not quality_battle and (skill_points <= 0 or not has_free_skill_slot()):
		_cancel_level_alchemy_open()
		return false
	_level_alchemy_remaining = move_toward(_level_alchemy_remaining, 0.0, maxf(0.0, delta))
	# The caption has its own duration and must not gate the panel.
	if not is_zero_approx(_level_alchemy_remaining):
		return false
	if trial_battle and trial_battle.elapsed < trial_battle.sample_until:
		return false
	return open_rune_editor("") if quality_battle else toggle_skill_alchemy()

func open_rune_editor(host: String) -> bool:
	if not quality_battle or skill_alchemy_open() or not can_open_skill_alchemy():
		return false
	var runes := quality_battle.runes
	if not host.is_empty() and host not in runes.hosts and host != runes.borrowed_skill:
		return false
	# An independent furnace award must not force a Lv.2 pre-claim at Lv.1.
	runes.prioritize_earned_rewards(level)
	if not quality_rune_panel.open_for(runes, host, level):
		return false
	if trial_battle and _rune_reward_due():
		trial_battle.reward_open(quality_rune_panel)
	_cancel_level_alchemy_open()
	if is_instance_valid(level_feedback):
		level_feedback.advance(LEVEL_FEEDBACK.DURATION)
	_skill_alchemy_in_charge_of_pause = true
	get_tree().paused = true
	return true

func toggle_skill_alchemy() -> bool:
	if quality_battle:
		if skill_alchemy_open():
			if _rune_reward_due():
				return false
			quality_rune_panel.close()
			return true
		return open_rune_editor("")
	if skill_alchemy_open():
		if skill_alchemy_panel.is_closing():
			skill_alchemy_panel.reverse_close()
		else:
			skill_alchemy_panel.close()
		return true
	if not can_open_skill_alchemy():
		return false
	if not skill_alchemy_panel.open():
		return false
	_cancel_level_alchemy_open()
	_skill_alchemy_in_charge_of_pause = true
	get_tree().paused = true
	return true

func _release_skill_alchemy_pause() -> void:
	if _skill_alchemy_in_charge_of_pause:
		_skill_alchemy_in_charge_of_pause = false
		var tree := get_tree()
		if tree != null:
			tree.paused = false

func can_skill_point_upgrade(skill_id: StringName) -> bool:
	if quality_battle or skill_points <= 0 or not _skill_economy_available() or (get_tree().paused and not skill_alchemy_open()):
		return false
	var runtime: SkillRuntime = alchemy_system.skills.runtime_for(skill_id)
	return runtime != null and runtime.level < UpgradeManager.MAX_SKILL_LEVEL

func spend_skill_point_upgrade(skill_id: StringName) -> bool:
	if not can_skill_point_upgrade(skill_id):
		return false
	alchemy_system.skills.runtime_for(skill_id).level += 1
	skill_points -= 1
	upgrades_chosen += 1
	return true

func can_roll_skill_draft() -> bool:
	return not quality_battle and _skill_economy_available() and skill_alchemy_open() and skill_points > 0 \
		and alchemy_system.upgrades.can_roll_new()

func roll_skill_draft() -> bool:
	if not can_roll_skill_draft():
		return false
	var exclude := skill_draft.map(func(entry: Dictionary) -> StringName: return StringName(entry.skill_id))
	# The Greyford trial keeps one viable clear option until the first skill
	# is learned, including paid rerolls. Other maps and later drafting are unchanged.
	var needs_starter := level_id == &"greyford_01" and not stage_is_boss and alchemy_system.skills.runtimes.is_empty()
	var issued: Array = alchemy_system.upgrades.roll_new(exclude, needs_starter)
	if issued.is_empty():
		return false
	skill_points -= 1
	skill_draft = issued
	return true

func learn_draft_skill(skill_id: StringName, replace_id: StringName = &"") -> bool:
	if quality_battle or not _skill_economy_available() or not skill_alchemy_open() \
		or not skill_draft.any(func(entry: Dictionary) -> bool: return StringName(entry.skill_id) == skill_id):
		return false
	var skills: SkillManager = alchemy_system.skills
	var success := false
	if skills.runtimes.size() < skills.max_skill_slots:
		if replace_id == &"":
			success = skills.add_skill(skill_id)
	elif replace_id != &"":
		success = skills.replace_skill(replace_id, skill_id)
	if success:
		skill_draft.clear()
		upgrades_chosen += 1
	return success

# Only legacy saved Quick Alchemy choices use this former route.
func apply_upgrade(pick: Dictionary) -> void:
	if alchemy_system and not quality_battle:
		alchemy_system.apply_upgrade(pick)
		upgrades_chosen += 1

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
# A comparison belongs to the next new cast, never to a projectile that
# was in flight when the draft paused. Drop pending comparisons on remount.
var _area_gains:Dictionary={}

func show_area_gain(host:String,old_level:int) -> void:
	if not quality_battle: return
	var updated:int=quality_battle.runes.rank(host,"area_up")
	if updated<=old_level: return
	var old_scale:float=1.0+quality_battle.runes.stat_bonus("area_up",old_level)
	var new_scale:float=1.0+quality_battle.runes.stat_bonus("area_up",updated)
	_area_gains[host]={"tier":updated,"ratio":old_scale/new_scale,"after":quality_battle.runes.cast_sequence}

func _area_receipt(host:String,info:Dictionary) -> void:
	if not _area_gains.has(host) or info.get("split_side",0)!=0: return
	var gain:Dictionary=_area_gains[host]
	var runes=quality_battle.runes
	if runes.rank(host,"area_up")!=gain.tier:
		_area_gains.erase(host)
		return
	var state:Dictionary=info.get("state",{})
	var kind:String=state.get("kind","")
	var zone:bool=info.event=="zone_start" and kind in ["zone","oil_patch","renewal_pool","pull","mercury_ring"]
	var hit:bool=info.event=="impact" and (kind=="blast_flask" or state.get("impact")=="blast_on_hit")
	if not zone and not hit: return
	var serial:=int(state.get("family_cast",{}).get("serial",0))
	if serial<=gain.after or runes.rank(host,"area_up",serial)!=gain.tier: return
	var radius:=float(state.get("radius",0.0))
	if radius<=0.0: return
	var hud=get_node_or_null("Interface/CombatHUD")
	if hud and hud.has_method("show_area_comparison"):
		hud.show_area_comparison(info.target,radius*float(gain.ratio),radius)
		_area_gains.erase(host)

func play_skill_fx(info: Dictionary) -> void:
	if has_elevated_surface():
		info = info.duplicate()
		info.surface_y = surface_height_px
	var skill_id: String = String(info.get("skill_id", ""))
	if not _area_gains.is_empty() and not ended and not boss_death:
		_area_receipt(skill_id,info)
	if skill_id == "sk_fire_oil" and info.event == "zone_start" and EXPANSION_FX.extend_oil(info.state):
		return
	# The combat state may already have moved to the next bounce. Freeze each leg
	# in its own coordinates and let HD and canvas use the same PixelFX path.
	if info.get("event") == "hop" and skill_id == "sk_mithril_drop":
		info = {"skill_id":"quality_contact_fx", "event":"ricochet", "from":info.from,
			"target":info.target, "state":{"attribute":SKILLS.ATTRIBUTE_TIDE}}
		skill_id = "quality_contact_fx"
	if skill_id == "magic_bolt" and info.get("state", {}).has("serial"):
		if info.event != "cast":
			return # The real damage receipt owns the impact art.
		info = info.duplicate()
		skill_id = "quality_contact_fx"
		info.skill_id = skill_id
		info.event = "bolt_flight"
	if SIMPLE_FAMILY_FX.supports(skill_id):
		if not ended and not boss_death:
			if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
				hd_view.world_view.show_skill_fx(info)
			else:
				SIMPLE_FAMILY_FX.start_canvas(effects, info)
		return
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
	V2_SKILL_FX.start_motion_canvas(effects, info)
	if NEW_SKILL_FX.supports(skill_id):
		NEW_SKILL_FX.start_canvas(effects, info)
		return
	var lightning_flight := skill_id == "sk_thunder_salt" and event_name == "cast"
	if EXPANSION_FX.supports(skill_id) and not lightning_flight:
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
	var state: Dictionary = info.get("state", {})
	var blast_flight := skill_id == "sk_blast_flask" and event_name == "cast"
	var echo_mark := skill_id == "sk_alchemy_echo" and event_name == "mark_start"
	var tide_flight := skill_id in ["sk_corrosive_flask","sk_mist_flask"] and event_name == "flight"
	if skill_id == "sk_brittle_mark" or blast_flight or lightning_flight or tide_flight or echo_mark:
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
	if event_name == "impact" and V2_SKILL_FX.show_canvas_impact(effects, skill_id, target, radius, split_side):
		return
	if state_kind in ["projectile", "blast_flask"]:
		if event_name in ["cast", "flight"]:
			var ball: Node2D
			if skill_id in ["sk_soul_needle", "sk_spirit_gel", "sk_mithril_drop", "sk_gravity_stone"]:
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
			var hit_at := target + Vector2(0, -24)
			if skill_id == "sk_soul_needle":
				var incoming: Vector2 = state.get("direction", Vector2.RIGHT)
				SKILL_FX.line(effects, hit_at, target + incoming * 17.0, color)
			SKILL_FX.explosion(effects, hit_at, color, 16.0)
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
		"ice_spike":
			SKILL_FX.ice_spike(effects, from, target, color)
			return
		"poison_fog":
			SKILL_FX.zone(effects, target, color, maxf(radius, 60.0))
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
	return {"player":player, "moving":player.walked_this_frame and not player.locked,
		"walk_from":player.walk_from, "move_from":player.ordinary_from, "move_to":player.ordinary_to,
		"ordinary_motion":player.ordinary_motion and not player.locked, "forced_motion":player.forced_motion,
		"walk_speed":player.WALK_SPEED * player.walk_speed_scale * player.talent_walk_scale, "dodge_ready":player.has_dash_charge(),
		"facing":player.direction, "missing_health":maxf(0.0, max_health() - hp),
		"heal":heal_player, "bounds":Rect2() if is_infinite_field() else player.movement_bounds,
		"ground_effect_reaches":ground_effect_reaches,
		"clip_segment":_clip_combo_segment, "clip_walk":_clip_combo_walk,
		"clip_skill_width":_clip_skill_width,
		"valid_dew_ground":_combo_ground_clear, "valid_combo_ground":_combo_ground_clear,
		"gate_walk_clear":_gate_walk_clear, "gate_exit_valid":_gate_exit_valid,
		"hazards":_active_combo_hazards(), "interrupt_attack":_interrupt_combo_attack,
		"combo_damage":_damage_combo_enemy}

# Field-local scratch used only by synchronous direct_space_state calls.
# No results are shared: walls, active chunks and exclusion RIDs may change
# between successive casts in the same physics tick.
var _combo_ray: PhysicsRayQueryParameters2D
var _width_query: PhysicsShapeQueryParameters2D
var _width_shape: RectangleShape2D
var _feet_query: PhysicsShapeQueryParameters2D

func _bounded_combo_target(from: Vector2, target: Vector2) -> Vector2:
	var bounds: Rect2 = active_map_bounds() if is_infinite_field() else player.movement_bounds
	if bounds.has_point(target):
		return target
	return alchemy_system.skills.combo_rules.clip({"bounds": bounds}, from, target)

## Movement-only colliders never block a projectile (e.g. a gorge).
func _shot_exclusions() -> Array[RID]:
	return []

func _clip_combo_segment(from: Vector2, target: Vector2) -> Vector2:
	var end := _bounded_combo_target(from, target)
	if from.is_equal_approx(end):
		return end
	if _combo_ray == null:
		_combo_ray = PhysicsRayQueryParameters2D.new()
		_combo_ray.collision_mask = 1
		_combo_ray.hit_from_inside = true
	_combo_ray.from = actors.to_global(from)
	_combo_ray.to = actors.to_global(end)
	_combo_ray.exclude = _shot_exclusions()
	var hit := get_world_2d().direct_space_state.intersect_ray(_combo_ray)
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
	var end: Vector2 = target if usable.has_point(target) else alchemy_system.skills.combo_rules.clip({"bounds": usable}, from, target)
	if _width_query == null:
		_width_shape = RectangleShape2D.new()
		_width_query = PhysicsShapeQueryParameters2D.new()
		_width_query.shape = _width_shape
		_width_query.collision_mask = 1
	var size := Vector2(0.1, width)
	if _width_shape.size != size:
		_width_shape.size = size
	var query := _width_query
	query.motion = Vector2.ZERO
	query.exclude = _shot_exclusions()
	query.transform = actors.global_transform * Transform2D(dir.angle(), from)
	var space := get_world_2d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return from
	query.motion = actors.to_global(end) - actors.to_global(from)
	var fractions := space.cast_motion(query)
	return from.lerp(end, fractions[0]) if not fractions.is_empty() else from

## A clear pixel across a closed map edge isn't a gameplay destination.
## Crossing the pharmacy threshold stays physical so its door/room state is
## entered through the authored opening, never through a side wall.
func _valid_dodge_destination(from: Vector2, at: Vector2) -> bool:
	if not at.is_finite():
		return false
	if combat:
		return player.movement_bounds.has_point(at) and (not is_infinite_field() or chunk_nodes.has(chunk_at(at)))
	if village_layout == null or not village_layout.is_in_walk_area(at):
		return false
	var entrance_zone := Rect2(214, 114, 237, 154)
	var crosses_pharmacy := entrance_zone.has_point(from) or entrance_zone.has_point(at)
	if not crosses_pharmacy:
		var corners := [entrance_zone.position, Vector2(entrance_zone.end.x, entrance_zone.position.y),
			entrance_zone.end, Vector2(entrance_zone.position.x, entrance_zone.end.y)]
		for i in corners.size():
			if Geometry2D.segment_intersects_segment(from, at, corners[i], corners[(i + 1) % corners.size()]) != null:
				crosses_pharmacy = true
				break
	if crosses_pharmacy and not (cottage.interior_t == 1.0 and cottage.in_footprint(at) and at.y <= COTTAGE.DOOR.y):
		return false
	return true

func _combo_feet_query(at: Vector2) -> PhysicsShapeQueryParameters2D:
	var feet: CollisionShape2D = player.get_node("Feet")
	if _feet_query == null:
		_feet_query = PhysicsShapeQueryParameters2D.new()
		_feet_query.collision_mask = 1
	var query := _feet_query
	query.motion = Vector2.ZERO
	query.shape = feet.shape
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

func max_health() -> float:
	return campaign_health_cap()

func campaign_health_cap() -> float:
	return MAX_HP + talent_run.extra_health()

func skill_damage_multiplier() -> float:
	return talent_run.attack_scale()

func critical_chance() -> float:
	var chance: float = _play_tool.critical_chance(crit_chance) if _tool_active() else crit_chance
	return clampf(chance, 0.0, 1.0) if is_finite(chance) else CRITICAL_HITS.BASE_CHANCE

func critical_multiplier() -> float:
	var multiplier: float = _play_tool.critical_multiplier(crit_multiplier) if _tool_active() else crit_multiplier
	return clampf(multiplier, 1.0, 10.0) if is_finite(multiplier) else CRITICAL_HITS.BASE_MULTIPLIER

func roll_critical(damage: float) -> bool:
	return damage > 0.0 and critical_hits.roll(critical_chance())

# Zero denotes an ordinary hit, so even a 100% total damage override can crit.
func _critical_factor(damage: float, host := "", serial := 0) -> float:
	if host.is_empty() or not quality_battle or serial<=0:
		return critical_multiplier() if roll_critical(damage) else 0.0
	var q = quality_battle.runes
	if damage<=0.0 or q.is_copy(serial):
		return 0.0
	var chance := critical_chance()+BASIC_BOLT_RUNES.stat_bonus("crit_chance",q.rank(host,"crit_chance",serial))
	if not q.guaranteed_critical(host,serial) and not critical_hits.roll(minf(1.0,chance)):
		return 0.0
	return minf(10.0,critical_multiplier()+BASIC_BOLT_RUNES.stat_bonus("crit_damage",q.rank(host,"crit_damage",serial)))

func strike_enemy(entry: Dictionary, damage: float) -> float:
	if damage <= 0.0 or entry.get("hp",0.0) <= 0.0 or not enemies.has(entry) or ended or boss_death:
		return 0.0
	var factor := _critical_factor(damage)
	return damage_enemy(entry, damage * maxf(1.0, factor), factor > 0.0)

func damage_combat_action(entry: Dictionary, amount: float) -> float:
	return strike_enemy(entry,amount*skill_damage_multiplier())

func heal_player(amount: float) -> float:
	if not stage_active or not combat or ended or boss_death or hp <= 0.0 or amount <= 0.0:
		return 0.0
	var restored := minf(amount, maxf(0.0, max_health() - hp))
	hp += restored
	if restored > 0.0:
		_show_restored_health(restored,player.position)
	return restored

func _show_restored_health(amount: float, at: Vector2) -> void:
	if amount > 0.0:
		_show_player_feedback(at,FLOAT_TEXT.player_health(amount))

# Each hit keeps its damage number and burst. Repeated captions can hide
# the sample point and the player's feet when a crowd crosses at once.
var _ground_caption_at:=-1.0
func ground_receipt(message:String, tint:Color, at:Vector2) -> void:
	var now:=boss_fight_seconds if stage_is_boss else run_time
	if now<_ground_caption_at: return
	_ground_caption_at=now+0.9
	_hero_receipt(message,tint,at)

func _hero_receipt(message: String, tint: Color, at: Vector2) -> void:
	_show_player_feedback(at, {"text":message, "ink":tint})

func _show_player_feedback(at: Vector2, look: Dictionary) -> void:
	if look.is_empty():
		return
	if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
		hd_view.world_view.show_combat_text(at,look.text,look.ink,look)
	else:
		show_combat_text(at,look.text,look.ink,look)

func _arena_hurt(amount: float, direction: Vector2) -> bool:
	var source: Node2D = boss.manor.strike_source if boss.manor else boss.body
	return hurt(amount,direction,source)

func hurt(amount: float, knock_direction := Vector2.ZERO, source: Node2D = null) -> bool:
	if ended or boss_death or patrol_safe() or hurt_cooldown > 0 or player.dodge > 0 or amount <= 0.0:
		return false
	if _tool_active() and _play_tool.protected_player():
		return false
	hurt_cooldown = 0.55
	if is_instance_valid(boss) and source==boss.body and road_shielded():
		amount*=0.65
		_hero_receipt("石粉护膜  −35%",Color("9cf1db"),player.position)
	var coat := independent_guard.mitigate(amount, player.position) if independent_guard else {}
	var after_coat := float(coat.get("amount", amount))
	if quality_battle:
		var toward_attacker: Vector2 = player.position.direction_to(source.position) if is_instance_valid(source) else -knock_direction.normalized()
		quality_battle.runes.support.source = source
		after_coat = quality_battle.runes.absorb_damage(after_coat, toward_attacker)
	var mica := 0.0
	if after_coat > 0.0 and alchemy_system and alchemy_system.skills:
		mica = alchemy_system.skills.absorb_mica(after_coat, player.position)
	var received := after_coat - mica
	if received > 0.0 and aether_recipes.is_guarding():
		received = aether_recipes.intercept_damage(received, player.position, enemies, skill_action_context())
	if quality_battle:
		received = quality_battle.effects.incoming(received)
	if world_events and received>0 and world_events.sampling_cold():
		received*=0.5
		_hero_receipt("冷滴减伤 50%",Color("9af8f1"),player.position)
	if quality_battle and quality_battle.assay_ward>0 and received>0:
		var ward:=minf(quality_battle.assay_ward,received)
		quality_battle.assay_ward-=ward
		received-=ward
		_hero_receipt("滴试护膜 挡下 %s"%String.num(ward,1).trim_suffix(".0"),Color("81ffe0"),player.position)
	if quality_battle and quality_battle.seal>0 and received>0:
		var blocked:=minf(quality_battle.seal,received)
		received-=blocked
		quality_battle.seal-=blocked
		quality_battle.absorbed+=blocked
		var protection:="封签" if quality_battle.spring!="clear" else ("苔膜" if quality_battle.planned.is_empty() else "封签与苔膜")
		_hero_receipt("%s 挡下 %s"%[protection,String.num(blocked,1).trim_suffix(".0")],Color("#ffdc89"),player.position)
		print("SEAL_BLOCK ",blocked," left ",quality_battle.seal)
	if received>0 and is_instance_valid(boss) and boss.ward_ready and quality_battle and quality_battle.gate_brew=="ward":
		boss.ward_ready=false
		var guard:=minf(received,14.0)
		quality_battle.ward_block+=guard
		received-=guard
		_hero_receipt("凝甲挡下 %s"%String.num(guard,1).trim_suffix(".0"),Color("#a2eafa"),player.position)
		print("WARD_BLOCK ",guard)
	var previous_hp := hp
	hp = maxf(0.0, hp - received)
	# A stored heal may refill HP during on_player_hurt. It cannot turn the hit into a block.
	var lost := previous_hp - hp
	var incoming: Vector2 = player.position.direction_to(source.position) if is_instance_valid(source) else -knock_direction.normalized()
	if lost > 0.0:
		_present_damage_taken(lost,incoming)
		last_hp_loss_frame = Engine.get_physics_frames()
		if quality_battle:
			quality_battle.runes.on_player_hurt(lost)
		if not coat.is_empty():
			_show_player_feedback(player.position,{"text":"雷衣 减伤 %.1f" % (amount - float(coat.get("amount", amount))),"ink":Color("#ffde87")})
	if quality_battle:
		quality_battle.runes.support.source = null
	if skill_mobility:
		skill_mobility.interrupt_dew()
	if lost > 0.0:
		player.show_hurt()
	elif received <= 0.0:
		_show_player_feedback(player.position,FLOAT_TEXT.player_block())
		if is_instance_valid(contact_feedback):
			contact_feedback.blocked(incoming)
	if hp>0 and hp<previous_hp and stage_is_boss and quality_battle and quality_battle.gate_brew=="reserve" and max_health()-hp>=24.0:
		quality_battle.gate_brew="dew"
		var restored:=heal_player(24.0)
		_hero_receipt("回春露 +%s"%String.num(restored,1).trim_suffix(".0"),Color("#a1ffd6"),player.position)
		record_greyford("reserve_used",{"gain":restored})
		print("RESERVE_USED ",restored)
	if hp <= 0 and _talent_revive():
		return true
	if hp <= 0:
		if is_instance_valid(boss) and boss.first_encounter and (source == boss.body or boss.manor != null):
			first_boss_tip=_manor_tip() if boss.manor else "地上扇面亮起时，向侧面闪避。"
		player.show_death()
		finish(false)
	else:
		if not knock_direction.is_zero_approx():
			player.knockback = knock_direction * 133.333
			player.knockback_time = 0.15
		if not coat.is_empty():
			independent_guard.counter(player.position, source, enemies, float(coat.counter_damage), skill_action_context())
	return true

func resonance_settle_debt(amount: float) -> void:
	if amount <= 0.0 or ended or hp <= 0.0 or boss_death:
		return
	if _tool_active() and _play_tool.protected_player():
		return
	var lost := minf(hp, amount)
	hp -= lost
	_present_damage_taken(lost,Vector2.ZERO)
	last_hp_loss_frame = Engine.get_physics_frames()
	quality_battle.runes.on_player_hurt(lost)
	player.show_hurt()
	if hp <= 0.0 and not _talent_revive():
		player.show_death()
		finish(false)

func _present_damage_taken(amount:float, toward_source:Vector2) -> void:
	_show_player_feedback(player.position,FLOAT_TEXT.player_health(-amount))
	if is_instance_valid(contact_feedback):
		contact_feedback.received(amount,max_health(),toward_source)


func resonance_hit_receipt(entry: Dictionary, cast: Dictionary, before: float, uncapped: float, actual: float) -> void:
	if quality_battle and actual > 0.0 and not cast.is_empty() and not cast.get("resonance_derived", false):
		quality_battle.effects.hit(String(cast.get("skill_id", "")), cast, entry, before, uncapped, actual)

func _bolt_state(target: Dictionary, amount: float) -> Dictionary:
	var state := combat_pool.acquire_shot()
	state.kind = "projectile"
	state.skill_id = "magic_bolt"
	state.pos = player.position
	state.target = target
	state.left = 2.0
	state.finished = false
	state.pierce = false
	state.damage = amount
	return state

func _talent_skill_hit(entry: Dictionary, cast: Dictionary, dealt: float) -> void:
	if not quality_battle or dealt <= 0.0 or not talent_run.joint_hit(entry, String(cast.get("skill_id", "")), quality_battle.active):
		return
	var state := _bolt_state(entry, float(talent_run.params("c4").scale) * basic_bolt_damage() * talent_run.attack_scale())
	state.talent_joint = true
	basic_projectiles.append(state)
	play_skill_fx({"skill_id":"magic_bolt", "event":"cast", "from":player.position,
		"target":entry.body.position, "color":Color("#edbd82"), "speed":620.0, "state":state})
	_queue_quality_checkpoint()

func _talent_enemy_defeated(entry: Dictionary, at: Vector2) -> void:
	if not quality_battle:
		return
	var material := talent_run.record_defeat(entry, quality_battle.active)
	if not material.is_empty():
		var drop := spawn_material_drop(at, material, 1)
		drop.quality_source = "%s:elite:%d" % [run_manager.run_id, talent_run.elite_drops]
	if not material.is_empty() or talent_run.prep.get("has_incubator", false) or talent_run.prep.get("bounty_skill", "") != "":
		_queue_quality_checkpoint()

func _talent_revive() -> bool:
	if not quality_battle or not talent_run.ranks.get("c5", 0) or talent_run.revived:
		return false
	talent_run.revived = true
	var rescue: Dictionary = talent_run.params("c5")
	hp = ceilf(max_health() * rescue.heal)
	hurt_cooldown = rescue.immune
	player.knockback_time = 0.0
	for enemy in enemies:
		var body: Node2D = enemy.get("body")
		if not is_instance_valid(body) or talent_run.strong_enemy(enemy) or enemy.get("anchored", false) or enemy.get("rewinding", false):
			continue
		var offset: Vector2 = body.position - player.position
		if offset.length() > rescue.reach * SKILLS.UNIT:
			continue
		var away: Vector2 = offset.normalized() if not offset.is_zero_approx() else Vector2.RIGHT
		var destination := _clip_combo_walk(body.position, body.position + away * float(rescue.push) * SKILLS.UNIT)
		if body is CharacterBody2D:
			body.move_and_collide(destination - body.position)
		else:
			body.position = destination
	burst(player.position, Color("#e4bd8e"))
	_show_restored_health(hp, player.position)
	_queue_quality_checkpoint()
	return true

func talent_discover_site(site: String) -> void:
	if quality_battle and talent_run.discover(site, run_manager.run_id, quality_battle.runes):
		_queue_quality_checkpoint()

func talent_site_caption(site: String) -> String:
	var name_text := talent_run.compass_name(site)
	return " · 罗盘：" + name_text if not name_text.is_empty() else ""

func talent_complete_site(site: String, combat_encounter := true) -> void:
	if quality_battle and combat_encounter:
		quality_battle.offer_catalyst(false)
	if quality_battle and talent_run.complete(site, run_manager.run_id, quality_battle.runes):
		_queue_quality_checkpoint()

func xp_needed() -> int:
	return ORDINARY_PRESSURE.xp_needed(level)

func basic_bolt_damage() -> float:
	return ORDINARY_PRESSURE.bolt_damage(level)

func combat_phase_name() -> String:
	if stage_is_boss:
		return "独立 Boss 战"
	return "回收与整备" if ORDINARY_PRESSURE.is_recovery(run_time) else "战斗 · Lv.%d" % level

func _elapsed_elite_periods() -> int:
	# Allow for rounding after 10,800 ticks at 60 Hz.
	return floori((run_time + 0.000001) / ELITE_INTERVAL)

func _advance_timed_elite(delta: float) -> void:
	var period := _elapsed_elite_periods()
	if delta <= 0.0 or period <= _timed_elite_period:
		return
	_timed_elite_retry = maxf(0.0, _timed_elite_retry - delta)
	if _timed_elite_retry > 0.0:
		return
	# Use an independent placement roll so the extra spawn cannot reroll loot.
	var roller := RandomNumberGenerator.new()
	roller.seed = hash([field_seed, period, floori(run_time / ELITE_RETRY_SECONDS), "timed_calf"])
	var entry := _spawn_timed_elite(roller)
	if entry.is_empty():
		_timed_elite_retry = ELITE_RETRY_SECONDS
		return
	_set_timed_elite_health(entry)
	entry.timed_elite_period = period
	_timed_elite_period = period
	$Interface/CombatHUD.track_timed_calf(entry)

func _set_timed_elite_health(entry: Dictionary) -> void:
	# Override level and terrain modifiers before the overhead bar binds.
	entry.max_hp = TIMED_CALF_HP
	entry.hp = TIMED_CALF_HP

func _spawn_timed_elite(roller: RandomNumberGenerator) -> Dictionary:
	# The patrol still uses the original infinite map and its obstacle checks.
	var occupied: Array[Vector2] = []
	for enemy: Dictionary in enemies:
		if is_instance_valid(enemy.body):
			occupied.append(enemy.body.position)
	var points := WORLD_EVENTS.Placement.group_points(self, player.position, 1, false, roller.randf() * TAU, occupied)
	if points.is_empty():
		return {}
	var row := enemy_config.row_for_kind(FIELD_ENEMY.Kind.SKELETON)
	var entry := add_enemy_at(row, points[0], FIELD_ENEMY.ROAMING_ELITE_HP_SCALE, true)
	if not entry.is_empty():
		entry.elite = true
		entry.expedition_elite = true
		entry.body.set_farm_elite()
		WORLD_EVENT_ARRIVAL.begin(entry)
	return entry

func _advance_ordinary_spawns(delta: float) -> void:
	if is_infinite_field():
		_advance_timed_elite(delta)
	var plan: Dictionary = enemy_config.plan(level, run_time)
	var recovery := bool(plan.recovering)
	if _pacing_level != level or _pacing_recovering != recovery:
		until_spawn = maxf(until_spawn, float(plan.interval)) if recovery and not _pacing_recovering \
			else minf(until_spawn, float(plan.interval))
		_pacing_level = level
		_pacing_recovering = recovery
		record_greyford("pacing", {"level":level, "alive":enemies.size(), "plan":plan})
	until_spawn -= delta
	if until_spawn <= 0.0:
		var batch := mini(int(plan.batch), maxi(0, int(plan.capacity) - enemies.size()))
		var bearing := rng.randf() * TAU if batch > 1 else INF
		for i in batch:
			add_enemy(enemy_config.pick_row(level, rng.randf()), false, bearing)
		# A full field does not accrue spawn debt or burst during the lull.
		until_spawn = float(plan.interval)
	_refresh_ordinary_attack_budget(int(plan.attack_slots), int(plan.ranged_slots))

func _refresh_ordinary_attack_budget(slots: int, ranged_slots: int) -> void:
	var committed := 0
	var ranged := 0
	for entry: Dictionary in enemies:
		if entry.get("ordinary_spawn", false) and is_instance_valid(entry.body) and entry.body.committing_attack():
			committed += 1
			if entry.body.is_ranged():
				ranged += 1
	_pacing_attacks_left = maxi(0, slots - committed)
	_pacing_ranged_left = maxi(0, ranged_slots - ranged)


func _reserve_paced_attack(kind := -1) -> bool:
	var ranged := ENEMY_ROW.is_ranged(kind)
	if _pacing_attacks_left <= 0 or (ranged and _pacing_ranged_left <= 0):
		return false
	_pacing_attacks_left -= 1
	if ranged:
		_pacing_ranged_left -= 1
	return true


func spawn_enemy(kind: int = -1) -> void:
	if not enemy_config:
		return
	var row := enemy_config.row_for_kind(kind) if kind >= 0 else enemy_config.pick_row(level, rng.randf())
	add_enemy(row)

func add_enemy(row: ENEMY_ROW, opening := false, pack_bearing := INF) -> void:
	if not row or row.kind < 0 or row.kind >= FIELD_ENEMY.Kind.size():
		return
	var area: Rect2 = player.movement_bounds
	var at := Vector2(rng.randf_range(area.position.x + 14.0, area.end.x - 14.0),
		area.position.y + 5.0 if player.position.y > area.get_center().y else area.end.y - 5.0)
	if is_infinite_field():
		var radius := enemy_config.opening_radius if opening else enemy_config.normal_radius
		for attempt in 24:
			var direction := pack_bearing + rng.randf_range(-0.40, 0.40) if is_finite(pack_bearing) and attempt < 12 else rng.randf() * TAU
			at = player.position + Vector2.from_angle(direction) * rng.randf_range(radius.x, radius.y)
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
	add_enemy_at(row, at, 1.0, true)

func add_enemy_at(row: ENEMY_ROW, at: Vector2, hp_scale := 1.0, ordinary_spawn := false, event_spawn := false) -> Dictionary:
	if not row or not enemy_config or row.kind < 0 or row.kind >= FIELD_ENEMY.Kind.size():
		return {}
	var body := combat_pool.acquire_enemy(actors, row.kind, player.movement_bounds, row.atlas, at)
	var stats: Dictionary = enemy_config.ordinary_stats_for(row, level)
	if event_spawn:
		stats = enemy_config.event_stats_for(row, level)
	body.configure_difficulty(stats.damage_multiplier, stats.speed_multiplier)
	var entry := {"body": body, "hp": stats.hp * hp_scale, "max_hp": stats.hp * hp_scale, "boss": false,
		"flying": false}
	if ordinary_spawn:
		entry.ordinary_spawn = true
	enemies.append(entry)
	return entry

func fire_stone(at: Vector2, direction: Vector2, kind: int, damage_multiplier: float, source: FIELD_ENEMY) -> void:
	var shot := _enemy_shot(at, direction, kind, damage_multiplier, source)
	shot.stone = true
	shot.age = 0.0
	shot.height = FAUNA.STONE_RELEASE_HEIGHT
	web_layer.queue_redraw()

func _enemy_shot(at: Vector2, direction: Vector2, kind: int, multiplier: float, source: Node2D) -> Dictionary:
	var shot := combat_pool.acquire_shot()
	shot.position = at
	shot.direction = direction
	shot.water = kind == FIELD_ENEMY.Kind.WATER_SPIRIT
	shot.remaining = FIELD_ENEMY.WATER_SHOT_SECONDS if shot.water else FIELD_ENEMY.SPIDER_SHOT_SECONDS
	shot.damage_multiplier = multiplier
	shot.source = source
	if source is FIELD_ENEMY:
		shot.source_life = source.life_id
	web_shots.append(shot)
	return shot

func fire_web(at: Vector2, direction: Vector2, kind: int = FIELD_ENEMY.Kind.SPIDER,
		damage_multiplier := 1.0, source: Node2D = null) -> void:
	if kind == FIELD_ENEMY.Kind.MUSHROOM:
		var patch := {"id": _next_hazard_id, "position": at, "remaining": 2.8,
			"next_hit": 0.32, "damage_multiplier": damage_multiplier, "source": source}
		spore_patches.append(patch)
		if is_instance_valid(hd_view):
			var ground_point := actors.to_local(at)
			play_skill_fx({"skill_id":HAZARD_INK.SPORE_FX, "event":"deposit", "from":ground_point, "target":ground_point,
				"state":{"patch":patch, "radius":FIELD_ENEMY.SPORE_RADIUS, "cleanser":skill_mobility.independent if skill_mobility else null}})
		_next_hazard_id += 1
	else:
		_enemy_shot(at, direction, kind, damage_multiplier, source)
	web_layer.queue_redraw()

var _shot_ray := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, 1)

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
		if shot.get("stone", false):
			shot.age += delta
			shot.height = lerpf(FAUNA.STONE_RELEASE_HEIGHT, 16.0, smoothstep(0.0, 0.16, shot.age))
		var speed := FIELD_ENEMY.WATER_SHOT_SPEED if shot.water else FIELD_ENEMY.SPIDER_SHOT_SPEED
		if quality_battle:
			speed *= quality_battle.runes.projectile_speed_scale(actors.to_local(at))
		var step: Vector2 = shot.direction * speed * minf(delta, shot.remaining)
		var goal := at + step
		_shot_ray.from = at
		_shot_ray.to = goal
		_shot_ray.hit_from_inside = true
		var obstacle := get_world_2d().direct_space_state.intersect_ray(_shot_ray)
		var player_at: Vector2 = player.global_position
		var end: Vector2 = obstacle.get("position", goal)
		var nearest := Geometry2D.get_closest_point_to_segment(player_at, at, end)
		var hit_player := nearest.distance_squared_to(player_at) <= FIELD_ENEMY.PROJECTILE_CONTACT_RADIUS ** 2
		if hit_player and not obstacle.is_empty():
			hit_player = (player_at - at).dot(shot.direction) < at.distance_to(end)
		shot.remaining -= delta
		if hit_player or not obstacle.is_empty() or shot.remaining <= 0.0 or not active_map_bounds().has_point(to_local(goal)):
			web_shots.remove_at(i)
			combat_pool.release_shot(shot)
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
			if not ground_contact_between(actors.to_local(patch.position),player.position,28.0):
				continue
			if skill_mobility and skill_mobility.independent.hazard_safe(int(patch.get("id", -1)), player.position):
				continue
			hurt(FIELD_ENEMY.DAMAGE * float(patch.get("damage_multiplier", 1.0)), Vector2.ZERO,
				_living_damage_source(patch))
			if ended:
				return

func clear_webs() -> void:
	for shot in web_shots:
		combat_pool.release_shot(shot)
	web_shots.clear()
	for patch in spore_patches:
		patch.remaining = 0.0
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
	if is_instance_valid(source) and source is FIELD_ENEMY and (source.parked or source.life_id != event.get("source_life", source.life_id)):
		return null
	return source if is_instance_valid(source) else null

func _reflect_enemy_shots(delta: float) -> void:
	if independent_guard == null or ended or boss_death:
		return
	var dash_block: bool = player.dodge > 0.0 and bool(talent_run.ranks.get("c3", 0)) and not player.forced_motion
	if not dash_block and not independent_guard.checks_projectiles() and not (quality_battle and quality_battle.runes.support.has_interceptor()):
		return
	var flying: Array[Dictionary] = []
	for shot in web_shots:
		flying.append({"owner":web_shots, "shot":shot, "pool":combat_pool, "pos":actors.to_local(shot.position),
			"direction":shot.direction, "speed":330.0 if shot.water else 280.0, "left":shot.remaining})
	if is_instance_valid(boss):
		for shot: Dictionary in boss.shots:
			if float(shot.fade) < 0.0:
				flying.append({"owner":boss.shots, "shot":shot, "pos":shot.point,
					"direction":shot.direction, "speed":boss.SHOT_SPEED, "left":shot.life,
					"clip":_clip_boss_combo_shot})
	if dash_block:
		for index in range(flying.size() - 1, -1, -1):
			var flight := flying[index]
			if flight.shot.get("uncancellable", false):
				continue
			var start: Vector2 = flight.pos
			var pace := float(quality_battle.runes.projectile_speed_scale(start)) if quality_battle else 1.0
			var end: Vector2 = start + flight.direction * float(flight.speed) * minf(delta, float(flight.left)) * pace
			end = flight.clip.call(start, end) if flight.has("clip") else _clip_terrain_bolt(start, end)
			var before: Vector2 = player.ordinary_from if player.ordinary_motion else player.position
			var relative_start := start - before
			var relative_end: Vector2 = end - player.position
			var nearest := relative_start if relative_start.is_equal_approx(relative_end) else Geometry2D.get_closest_point_to_segment(Vector2.ZERO, relative_start, relative_end)
			if nearest.length_squared() <= 225.0:
				flight.owner.erase(flight.shot)
				combat_pool.release_shot(flight.shot)
				flying.remove_at(index)
				burst(end, Color("#cfad81"))
	if quality_battle:
		quality_battle.runes.support.intercept(quality_battle.runes, flying, delta)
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
		if shot.get("stone", false):
			web_layer.draw_circle(at, 4.0, Color(0.12, 0.09, 0.07, 0.4))
			if not is_instance_valid(hd_view):
				var frame := int(shot.age * FAUNA.FPS) % FAUNA.frame_count(&"stone")
				var grid: Vector2i = FAUNA.GRIDS[&"stone"]
				var cell := FAUNA.STONE.get_size() / Vector2(grid)
				var region := Rect2(Vector2(frame % grid.x, floori(float(frame) / grid.x)) * cell, cell)
				var center := at - Vector2(0, shot.height) - FAUNA.STONE_OFFSET * FAUNA.STONE_SCALE
				var size := cell * FAUNA.STONE_SCALE
				web_layer.draw_texture_rect_region(FAUNA.STONE, Rect2(center - size * 0.5, size), region)
		elif shot.water:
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
	var prepared: Variant = entry.get("_skill_critical")
	entry.erase("_skill_critical")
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
	if prepared is bool:
		return damage_enemy(entry, damage * skill_damage_multiplier(), prepared)
	return damage_combat_action(entry, damage)

func _damage_combo_enemy(_combo_id: StringName, entry: Dictionary, amount: float) -> bool:
	if ended or boss_death or not enemies.has(entry) or amount <= 0.0 or float(entry.get("hp", 0.0)) <= 0.0:
		return false
	return damage_combat_action(entry, amount) > 0.0

func _sample_ambient_hit(_entry: Dictionary, _damage: float) -> void:
	pass

func _record_ambient_kill() -> void:
	pass

# Already calculated receipts, scripted HP changes and reflected damage never roll again.
func damage_pure_resonance(entry: Dictionary, damage: float) -> float:
	# Keep the normal boss, practice target and kill paths. A successful
	# five-of-a-kind hit spends the opening guard even when the enemy survives.
	var guard: Variant = entry.get("_first_hit_cap")
	entry.erase("_first_hit_cap")
	var dealt := damage_enemy(entry, damage)
	if dealt <= 0.0 and guard != null:
		entry._first_hit_cap = guard
	return dealt

func damage_enemy(entry: Dictionary, damage: float, critical := false) -> float:
	var cast: Dictionary = entry.get("_family_cast", {})
	entry.erase("_family_cast")
	if ended or boss_death or not enemies.has(entry) or damage <= 0.0 or float(entry.get("hp", 0.0)) <= 0.0:
		return 0.0
	var recoil := entry.erase("_manor_recoil")
	var side := recoil or bool(entry.get("_qr_side",false))
	if not recoil and not entry.get("_qr_settled",false):
		damage = apply_skill_vulnerability(entry, damage)
	var heat:=0
	if not side and trial_battle and save.has_section_key("trial","starter"):
		var charges_before:int=quality_battle.film_charges if quality_battle else 0
		damage += trial_battle.react(self,entry,String(cast.get("skill_id","")))
		if level_id==&"trade_road_02_boss" and entry.get("boss",false) and quality_battle and charges_before==quality_battle.film_charges:
			heat=quality_battle.film_hit()
			if heat>0:
				damage+=heat
		if entry.get("boss",false) and is_instance_valid(boss) and boss.manor and boss.manor.exposed():
			damage*=1.5
			if not trial_battle.shown.has("opening"):
				trial_battle.shown.opening=true
				_hero_receipt("喘息反击 +50%",Color("#ffdf87"),player.position)
				print("MIST_OPENING ",boss_fight_seconds)
	var body: Node2D = entry.body
	if not recoil and entry.get("boss",false) and is_instance_valid(boss) and boss.manor:
		damage = boss.manor.absorb(damage)
		if damage <= 0:
			boss.show_hurt()
			return 0.0
	var before := float(entry.hp)
	var ember:=0.0
	if entry.has("root_ember") and not side and damage>0 and not entry.has("_first_hit_cap"):
		ember=minf(entry.root_ember,maxf(0.0,before-damage))
		entry.erase("root_ember")
		if ember>0.0:
			quality_battle.root_fire_damage+=ember
			ground_receipt("火线 +%s"%String.num(ember,1).trim_suffix(".0"),Color("ffbc62"),body.position)
	var dealt := minf(damage + ember, before)
	if dealt > 0.0 and entry.has("_first_hit_cap"):
		# Consume before nested rune/resonance hits. All rewards, damage
		# numbers and kill checks below receive only the HP actually lost.
		dealt = minf(dealt, float(entry._first_hit_cap))
		entry.erase("_first_hit_cap")
	elif entry.has("ambient_batch"):
		_sample_ambient_hit(entry, damage)
	entry.hp -= dealt
	if heat>0:
		var prior:float=quality_battle.film_damage
		quality_battle.record_heat(heat,damage,dealt)
		var bonus:float=quality_battle.film_damage-prior
		if bonus>0:
			_hero_receipt("焰镀 +%s"%String.num(bonus,1).trim_suffix(".0"),Color("ffbe78"),entry.body.position)
			print("ROAD_HEAT ",bonus)
	if dealt>0.0 and is_instance_valid(_candidate_score):
		_candidate_score.contact()
	# Secondary effects can remove this enemy during the call below. The
	# originating hit must be visible first, even in that case.
	show_enemy_hit_feedback(entry, dealt, critical)
	if not side:
		_talent_skill_hit(entry, cast, dealt)
		FAMILY_HITS.resolve(self, entry, cast, dealt)
		resonance_hit_receipt(entry, cast, before, damage, dealt-ember)
	if not enemies.has(entry):
		return dealt
	if entry.hp > 0:
		return dealt
	var at := body.position
	if quality_battle:
		if entry.has("_qr_gild") and not entry.get("_qr_paid",false):
			var bonus: Dictionary = entry._qr_gild
			if bonus.uid==quality_battle.runes._uid(bonus.host,"gild"):
				quality_battle.runes._pay_reward(bonus.host,bonus.tier,entry,0)
		if entry.get("elite",false) and not entry.get("boss", false):
			quality_battle.offer_catalyst(true)
	enemies.erase(entry)
	if entry.has("ambient_batch") and not entry.get("elite", false) and not entry.has("world_event"):
		_record_ambient_kill()
	_talent_enemy_defeated(entry, at)
	if quality_gathering:
		quality_gathering.defeated(entry, at)
	FAMILY_HITS.on_death(self, entry)
	if world_events and not entry.has("manor_role"):
		world_events.enemy_defeated(entry, at)
	if alchemy_system and alchemy_system.skills:
		alchemy_system.skills.discard_brittle_mark(entry)
	kills += 1
	var label: String = boss.display_name if entry.boss else entry.get("manor_name",FAUNA.display_name(body.species))
	kills_by_kind[label] = int(kills_by_kind.get(label, 0)) + 1
	_play_enemy_death_sound(entry.get("boss",false) or entry.get("elite",false))
	burst(at, Color(0.4, 0.8, 0.6))
	if entry.boss:
		defeated_art[body] = boss.art
		player.locked = true
		hint.text = "%s正在崩解" % boss.display_name
		boss_death = boss.play_death()
		if is_instance_valid(level_feedback):
			level_feedback.advance(LEVEL_FEEDBACK.DURATION)
		boss_death.finished.connect(func() -> void:
			remove_defeated(body)
			boss_death = null
			_begin_boss_victory(at), CONNECT_ONE_SHOT)
		return dealt
	if independent_field:
		independent_field.notify_kill(at, skill_action_context())
	defeated_art[body] = body.art
	if entry.has("spawn_grace_left"):
		WORLD_EVENT_ARRIVAL.retire(entry)
	var death: Tween = body.play_death()
	death.finished.connect(remove_defeated.bind(body), CONNECT_ONE_SHOT)
	if entry.has("manor_role"):
		if is_instance_valid(boss) and boss.manor and not boss.attacks_stopped:
			boss.manor.defeated(entry,at)
		return dealt
	var ordinary_spawn: bool = entry.get("ordinary_spawn", false)
	if ordinary_spawn:
		paced_kills += 1
	if DROP_TABLE.TEST_ALL_MATERIALS or entry.get("expedition_elite", false) or not ordinary_spawn or paced_kills % enemy_config.normal_material_every == 0:
		drop_materials(at, entry.get("elite", false), body.kind == FIELD_ENEMY.Kind.MUSHROOM)
	if kills == 8 and opening_supply_eligible:
		for i in 3:
			if inventory[i] == 0:
				inventory[i] = 1
	if kills % 24 == 0:
		inventory[4] += 1
	# Event waves also pay on the level cadence. Elite rewards stay guaranteed.
	var coin_step:int=paced_kills if ordinary_spawn else kills-paced_kills
	if entry.get("elite",false) or entry.get("expedition_elite",false) or coin_step % enemy_config.normal_coin_every == 0:
		add_pickup(at + Vector2(-9, 0), 0)
	add_pickup(at + Vector2(9, 0), 1)
	return dealt

func _play_enemy_death_sound(priority:bool=false) -> void:
	if not is_instance_valid(enemy_death_sound):
		return
	var now := Time.get_ticks_msec()
	if now - _last_death_audio_msec < (85 if priority else 175):
		return
	_last_death_audio_msec = now
	enemy_death_sound.volume_db = -13.0 if priority else -17.0
	_play_audio(enemy_death_sound)

func _play_contact_sound(grade:int) -> void:
	if not is_instance_valid(enemy_hit_sound) or grade >= CONTACT_FEEDBACK.Weight.FINISHER:
		return
	var heavy := grade == CONTACT_FEEDBACK.Weight.HEAVY
	if hit_sound_cooldown > 0.0 and grade <= _last_hit_sound_weight:
		return
	_last_hit_sound_weight = grade
	var variation := float(posmod(Engine.get_physics_frames(),7)-3)*.016
	enemy_hit_sound.pitch_scale = (.83 if heavy else 1.04) + variation
	enemy_hit_sound.volume_db = -9.5 if heavy else -15.0
	hit_sound_cooldown = .108 if heavy else .075
	_play_audio(enemy_hit_sound)

func show_enemy_hit_feedback(entry: Dictionary, damage: float, critical := false) -> void:
	var body: Node2D = entry.body
	var basic := basic_bolt_damage()
	var dead := float(entry.get("hp",0.0)) <= 0.0
	if damage > 0.0:
		_play_contact_sound(CONTACT_FEEDBACK.weight_of(damage,basic,dead))
	if is_instance_valid(contact_feedback):
		contact_feedback.opponent(body.position,player.position,damage,basic,dead)
	var source := str(entry.get("_qr_source",""))
	var key := ""
	var now := 0.0
	if entry.get("_qr_side",false) and not source.is_empty() and not critical:
		key = "%d/%s" % [body.get_instance_id(),source]
		now = quality_battle.runes.clock if quality_battle else Time.get_ticks_msec() * .001
	# Use the same stable top edge as the calf gauge, including during a charge.
	var popup_height := 0.0
	if body is FIELD_ENEMY and body.species == FAUNA.Species.CALF:
		var has_meter: bool = entry.has("timed_elite_period") or entry.get("event_role", "") == "elite"
		popup_height = -body.art.get_rect().position.y * body.art.scale.y + (38.0 if has_meter and not dead else 8.0)
	if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view):
		hd_view.world_view.show_damage_feedback(body.position, damage, basic, critical, key, now, popup_height)
	else:
		show_damage_number(body.position, damage, critical, key, now, popup_height)
	if entry.boss and is_instance_valid(boss) and body == boss.body:
		boss.show_hurt()
	elif body.has_method("show_hurt"):
		body.show_hurt()

func remove_defeated(body: Node2D) -> void:
	defeated_art.erase(body)
	if body.has_method("return_to_manor"):
		body.return_to_manor()
	elif body is FIELD_ENEMY:
		combat_pool.release_enemy(body)
	else:
		body.queue_free()

func retire_enemy(entry: Dictionary) -> void:
	# The caller owns encounter bookkeeping. Expire outstanding skill targets
	# even though the pooled body itself will still be a valid Godot object.
	var body: Node2D = entry.body
	if entry.has("spawn_grace_left"):
		WORLD_EVENT_ARRIVAL.retire(entry)
	entry.hp = 0.0
	remove_defeated(body)

func apply_skill_vulnerability(entry: Dictionary, damage: float) -> float:
	var resolved: float = alchemy_system.skills.quality_vulnerable_damage(entry, damage) if quality_battle else damage_with_vulnerability(entry, damage)
	return _play_tool.outgoing(resolved, float(entry.hp)) if _tool_active() and resolved > 0.0 else resolved

func damage_with_vulnerability(entry: Dictionary, damage: float) -> float:
	if alchemy_system and alchemy_system.skills:
		return damage * alchemy_system.skills.brittle_damage_multiplier(entry)
	return damage

var _combat_popups: Array[Label] = []
var _combat_popup_serial := 0
var _popup_pool: FLOAT_TEXT

func _prepare_popup_pool() -> void:
	if not is_instance_valid(_popup_pool):
		_popup_pool = FLOAT_TEXT.new()
		_popup_pool.setup(effects, _combat_popups, false)

func show_damage_number(at: Vector2, damage: float, critical := false, key := "", now := 0.0, popup_height := 0.0) -> void:
	if damage <= 0.0:
		return
	var look := FLOAT_TEXT.damage_look(_combat_popups,damage,basic_bolt_damage(),critical,key,now)
	if not look.is_empty():
		if popup_height > 0.0:
			look.popup_height = popup_height
		show_combat_text(at,look.text,look.ink,look)

func show_combat_text(at: Vector2, message: String, color: Color, look := {}) -> void:
	var tier := int(look.get("tier",FLOAT_TEXT.Tier.STATUS))
	_prepare_popup_pool()
	var label := _popup_pool.acquire(tier) as Label
	if not label:
		return
	label.z_index = FLOAT_TEXT.FIRST_LAYER + tier * 2
	label.text = message
	var pixel := FLOAT_TEXT.pixel_text(message)
	var font_px := roundi((18.0 if pixel else 16.0) * float(look.get("size",1.0)))
	# Batch the style, but let Godot apply the font face separately.
	# Combining a font change can shift a recycled label by one pixel.
	label.begin_bulk_theme_override()
	label.add_theme_font_size_override("font_size",font_px)
	label.add_theme_color_override("font_color",color)
	label.add_theme_constant_override("outline_size",0 if pixel else 3)
	label.end_bulk_theme_override()
	if pixel:
		label.add_theme_font_override("font",FLOAT_TEXT.PIXEL_FONT.face())
		label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	else:
		label.remove_theme_font_override("font")
		label.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	if look.has("rune_receipt"):
		label.set_meta(&"rune_receipt",look.rune_receipt)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size.x = font_px * 1.8
	else:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.custom_minimum_size = Vector2.ZERO
	label.reset_size()
	label.pivot_offset = label.get_combined_minimum_size() * .5
	var offset := FLOAT_TEXT.drift(_combat_popup_serial) if tier != FLOAT_TEXT.Tier.STATUS else 0.0
	_combat_popup_serial += 1
	var anchor: Vector2 = look.get("offset",Vector2.ZERO)
	label.position = (at + Vector2(offset,-float(look.get("popup_height", 66.0))) + anchor - label.pivot_offset).round()
	var center := label.position + label.pivot_offset
	var occupied := _popup_pool.occupied
	for previous in _combat_popups:
		occupied.append(Rect2(previous.position - center, previous.pivot_offset * 2.0))
	label.position += FLOAT_TEXT.clear_lane(label.pivot_offset * 2.0, occupied)
	var rise: float = 22.0 if tier == FLOAT_TEXT.Tier.STATUS else FLOAT_TEXT.RISE[tier]
	var side := Vector2(offset*0.44,0)
	var travel: Vector2 = look.get("travel",side + Vector2.UP*rise)
	_popup_pool.animate(label,label.position + travel,tier,float(look.get("lifetime",.52)),side,float(look.get("punch",1.0)))

func _roll_material_drops(enemy_type: String, mushroom := false) -> Dictionary:
	return DROP_TABLE.roll_enemy(rng, enemy_type, mushroom)

func drop_materials(at: Vector2, elite: bool, mushroom := false) -> void:
	spawn_material_rewards(at, _roll_material_drops("elite" if elite else "common", mushroom))

func spawn_material_rewards(at: Vector2, amounts: Dictionary) -> void:
	if not run_manager:
		return
	for id: String in amounts:
		spawn_material_drop(at, id, int(amounts[id]))

func _begin_boss_victory(at: Vector2) -> void:
	if ended or is_instance_valid(boss_victory):
		return
	hint.text = "%s已击败" % boss.display_name
	clear_combat_effects()
	clear_webs()
	boss_victory = BOSS_VICTORY.new()
	add_child(boss_victory)
	boss_victory.setup(self, at, _roll_material_drops("boss"), str(run_manager.run_id).hash())

func _advance_boss_victory(delta: float) -> void:
	if not boss_victory.advance(delta):
		return
	var ceremony := boss_victory
	boss_victory = null
	for id: String in ceremony.payout:
		run_manager.collect_material(id, int(ceremony.payout[id]))
	ceremony.queue_free()
	finish(true)

# 生成素材掉落实体（地面掉落物，等待玩家吸附拾取）
func spawn_material_drop(at: Vector2, material_id: String, amount: int, scatter := true) -> Dictionary:
	var color := _material_color(material_id)
	var sprite := Sprite2D.new()
	sprite.texture = LOOT_VISUAL.material_sprite(material_id, color)
	sprite.scale = Vector2.ONE * 0.73
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	actors.add_child(sprite)
	sprite.position = at + (Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0)) if scatter else Vector2.ZERO)
	var drop := {"sprite": sprite, "material_id": material_id, "amount": amount, "tier": LOOT_VISUAL.tier(material_id)}
	material_drops.append(drop)
	return drop

func spawn_event_reward(origin: Vector2, landing: Vector2, material_id: String, delay: float, airtime: float, peak_height: float) -> void:
	var drop := spawn_material_drop(landing, material_id, 1, false)
	drop.sprite.scale *= 1.18
	LOOT_MOTION.launch(drop, origin, landing, delay, airtime, peak_height)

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
	var result := Gradient.new()
	result.colors = PackedColorArray([Color(color, 0.95), Color(color, 0.0)])
	result.offsets = PackedFloat32Array([0.0, 1.0])
	return result

func loot_color(material_id: String) -> Color:
	return LOOT_VISUAL.color(material_id)

func on_material_collected(run_id: String, material_id: String, amount: int) -> void:
	if workshop_combat:
		workshop_combat.refresh_tracking(profile_store, run_manager.ledger)
	# HUD 获得提示（V1.1 第3.3节）：短暂显示最近获得的素材
	var name := MATERIALS.name_of(material_id)
	var quality: String = MATERIALS.QUALITY_NAMES.get(MATERIALS.quality_of(material_id), "")
	show_pickup_notice("%s ×%d　%s" % [name, amount, quality])

# 短暂获得提示（覆盖 hint 约 1.2 秒）
func show_pickup_notice(text: String) -> void:
	pickup_notice = text
	pickup_notice_time = 1.2

# 统一素材结算（V1.1 第4章）：所有返回入口调用
func _reclaim_note() -> String:
	var data:=WORKSHOP_TALENTS.state(profile_store)
	return str(data.get("reclaim","")) if run_manager and data.get("last_settled","")==run_manager.run_id else ""

func settle_run() -> bool:
	if boss_death or is_instance_valid(boss_victory):
		return false
	if run_rewards_saved:
		return true
	if not run_manager:
		return false
	if profile_store.has_settled(run_manager.run_id):
		run_rewards_saved = true
		return true
	var before: Dictionary = profile_store.snapshot()
	story_transaction_error = ""
	var patrol_replay:=level_id==&"patrol_c02" and town_done(&"c02_cleared")
	if level_id==&"patrol_c02" and run_victory and not patrol_replay:
		var rescue:Dictionary=story_quest.execute_system_action({"kind":"enqueue_book","uid":"patrol_n03","id":"N03","boundary":"post"})
		if rescue.status!=STORY_EXECUTOR.DONE or not story_quest.set_fact("c02_cleared"):
			story_transaction_error="队长获救记录保存失败。"
			_rollback_story(before)
			return false
	if not story_post_frozen:
		story_post_snapshot = story_quest.queue_snapshot("post")
		story_post_frozen = true
	if run_victory and not patrol_replay:
		story_quest.emit_event("level_clear", String(level_id))
		if story_quest.has_failed_action():
			story_transaction_error = str(story_quest.last_action_result.get("message", ""))
			_rollback_story(before)
			return false
	if town_first_clear and not town_done(&"c01_cleared"):
		var receipt: Dictionary = story_quest.execute_system_action({"kind":"set_fact", "id":"c01_cleared"})
		if receipt.status != STORY_EXECUTOR.DONE:
			story_transaction_error = str(receipt.get("message", ""))
			_rollback_story(before)
			return false
		story_quest.refresh()
		if story_quest.has_failed_action():
			story_transaction_error = str(story_quest.last_action_result.get("message", ""))
			_rollback_story(before)
			return false
	if quality_battle and not talent_run.prep.is_empty():
		var report:Dictionary=talent_run.settlement(run_victory or hp > 0.0, quality_battle.runes.furnace_pending)
		report.reached_boss=stage_is_boss
		WORKSHOP_TALENTS.settle(profile_store,run_manager.run_id,report)
	_record_expedition()
	if quality_gathering and quality_gathering.first_trip: quality_gathering.keep_herb_progress()
	save.set_value("village", "coins", int(save.get_value("village", "coins", 0)) + coins)
	var checkpoint: Dictionary = save.get_value("quality_run", "active", {})
	if checkpoint.get("run_id", "") == run_manager.run_id:
		save.erase_section_key("quality_run", "active")
	if quick_alchemy and not quick_alchemy.receipt.is_empty():
		var settled_receipt: Dictionary = quick_alchemy.receipt.duplicate(true)
		settled_receipt.erase("state")
		save.set_value(QUICK_ALCHEMY.SECTION, run_manager.run_id + ":" + QUICK_ALCHEMY.POINT_ID, settled_receipt)
	if not run_manager.settle_run_materials("exit"):
		_rollback_story(before)
		return false
	story_progress_stamp = _story_state_stamp()
	_accept_story_effects()
	_flush_story_ui.call_deferred()
	run_rewards_saved = true
	return true

func leave_run(to_menu := false) -> void:
	if story_leave_busy or boss_death or is_instance_valid(boss_victory):
		return
	if not ended:
		finish(false)
	if not settle_run():
		_set_run_settlement_status(_story_failure_text("保存失败，本局收益已保留。"))
		return
	RunConfig.reset()
	var village = level_catalog.find_level(&"village_greyford") if level_catalog else null
	var village_path: String = village.scene_path if village else "res://scenes/levels/village_greyford.tscn"
	var packed := load("res://scenes/menu.tscn" if to_menu else village_path) as PackedScene
	if packed == null:
		_set_run_settlement_status("返回场景加载失败，本局已保存。")
		return
	story_leave_busy = true
	var after_book := false
	if not to_menu:
		if not _persist_story_boundary("return", String(level_id)):
			story_leave_busy = false
			_set_run_settlement_status(_story_failure_text("剧情保存失败，请重试返回。"))
			return
		_flush_story_ui()
		if not story_post_snapshot.is_empty():
			if is_instance_valid(battle_summary):
				battle_summary.hide()
			after_book = await STORY_QUEUE_PLAYBACK.play(self, story_quest, profile_store, "post", story_post_snapshot)
	var next = packed.instantiate()
	if not to_menu and "return_at_fog_gate" in next:
		next.return_at_fog_gate = true
		_candidate_cue_on(next,AUDIO_V0217.parent_region(level_id,stage_is_boss),"returning")
	_replace_scene(next, after_book)

func _replace_scene(next: Node, after_book := false) -> void:
	# All field exits preserve the active profile path before the new scene's _ready().
	next.save_path = save_path
	if "story_plan" in next:
		next.story_plan = story_plan
	var tree := get_tree()
	var handoff := STORY_BOOK_HANDOFF.cover(tree) if after_book else null
	tree.root.remove_child(self)
	tree.root.add_child(next)
	tree.current_scene = next
	STORY_BOOK_HANDOFF.reveal(handoff, next)
	queue_free()

func add_pickup(at: Vector2, kind: int) -> void:
	var sprite := make_sprite(LOOT_VISUAL.pickup_sprite(kind, DROPS[kind]), at, Vector2(43, 43), 0.1)
	var motes: CPUParticles2D
	if kind == 1:
		var active := 0
		for drop: Dictionary in pickups:
			if drop.motes != null:
				active += 1
				if active == 24:
					break
		if active < 24:
			motes = FX.xp_motes(sprite)
	pickups.append({"sprite": sprite, "kind": kind, "motes": motes, "tier": LOOT_VISUAL.COMMON})

# This field only reuses its own unmodified contact bursts. Other FX may
# override the spread and keep ownership of their individual particles.
const BURST_RESERVE := 64
var _resting_bursts: Array[CPUParticles2D] = []


func _park_burst(particles: CPUParticles2D) -> void:
	if _resting_bursts.size() >= BURST_RESERVE:
		particles.queue_free()
		return
	particles.hide()
	_resting_bursts.append(particles)


func burst(at: Vector2, color: Color) -> void:
	var particles: CPUParticles2D
	while not _resting_bursts.is_empty():
		particles = _resting_bursts.pop_back()
		if is_instance_valid(particles) and not particles.is_queued_for_deletion():
			break
		particles = null
	if particles == null:
		FX.burst(effects, at, color, _park_burst)
		return
	particles.get_parent().move_child(particles, -1)
	particles.color = color
	particles.global_position = at
	# 4.7.2 picks a seed on construction and one on one-shot emission. Keep
	# both draws in sequence. restart() fully resets the completed cycle.
	particles.seed = randi()
	particles.show()
	particles.restart()

func attack_feedback(at: Vector2) -> void:
	var impact := FX.hit(effects, at)
	var tint := Color(1.0, 0.32, 0.55)
	if is_instance_valid(hd_view):
		hd_view.world_view.raise_attack(impact, player.position, at, tint)
	else:
		FX.trail(effects, player.position - Vector2(0, 30), at, tint)

func finish(victory: bool) -> void:
	_finish_combat_run(victory)

## Shared campaign return flow, also used by independently streamed Boss arenas.
func _record_expedition() -> void:
	if not save.has_section_key("trial","starter"): return
	var route := String(level_id).trim_suffix("_boss")
	if route not in ROUTES: return
	if run_victory and stage_is_boss:
		save.set_value("trial","clear_"+route,true)
	if route!="trade_road_02": return
	save.set_value("trial","road_visited",true)
	if stage_is_boss and (run_victory or hp<=0):
		save.set_value("trial","road_retry",not run_victory)
	if carrying_road_sample():
		save.set_value("trial","road_sample",true)

func _return_objective() -> String:
	if not save.has_section_key("trial","starter"): return ""
	if not town_done(&"V03") and (town_done(&"c01_cleared") or town_first_clear):
		return " · 回村找高台雾门旁的队长报告"
	if level_id==&"patrol_c02" and not town_done(&"V05"):
		return " · 回西北药屋门前找队长" if run_victory else " · 回村整备，再走巡逻小路找队长"
	if _bundle_due(): return " · 回村找广场村民交药包"
	if _water_due(): return " · 回村向广场村民报告水情"
	if town_done(&"V03") and not town_done(&"V04"): return " · 回西北药屋检查药台"
	if town_done(&"V04"):
		if town_done(&"V05"):
			return " · 回村给广场村民看石样" if _road_report_due() else " · "+str(expedition_goal().title)
		if town_done(&"c02_cleared"): return " · 到药屋门前找队长"
		if not profile_store.has_crafted_skill("sk_thunder_salt") and profile_store.material_count("fire_powder")>0 and profile_store.material_count("dew")>0: return " · 回村在工房炼闪电瓶"
		if story_quest.active_step().get("id")=="town_c02_gate": return " · 到雾门选巡逻小路找队长"
		if not save.has_section_key("trial","spring"): return " · 可去格雷弗德外围查验雾泉"
		if _road_report_due(): return " · 回村给广场村民看石样"
		return " · "+str(expedition_goal().title)
	return ""

func _manor_tip() -> String:
	match boss.manor.hit_by:
		"sweep": return "横杖打中了你。扇面亮起就往两侧闪。"
		"seal": return "麦墙封住了路。看准缺口再穿过。"
		"glean": return "踩中了麦种。圆圈亮起时继续走，别折返。"
		"whip": return "监工的长鞭命中了你。横穿鞭痕躲开它。"
		"claw","hoe": return "被稻草人近身了。绕到它背后，先清掉它。"
	return "先打身边的稻草人，趁喘息靠近庄园主。"

func _save_manor_replay(next) -> bool:
	if next.story_quest.has_failed_action() or next.profile_store.has_settled(run_manager.run_id): return false
	if next.run_manager.run_id!=run_manager.run_id or not is_instance_valid(next.boss) or not next.boss.mist_hunt: return false
	# The prepared scene re-reads the profile. A second launch may have since
	# settled, abandoned, or replaced this expedition.
	if not save_path.is_empty():
		var current:Variant=next.save.get_value("quality_run","active",{})
		if not current is Dictionary or current.get("run_id","")!=run_manager.run_id or next.save.get_value("entry","last_id","")!=run_manager.run_id: return false
	if boss.first_encounter:
		for key in ["mist_losses","last_boss_left","retry"]:
			next.save.set_value("trial",key,save.get_value("trial",key))
	next.save.set_value("quality_run","active",next.quality_checkpoint_record(next.capture_run()))
	if not next.profile_store.save_profile(): return false
	next._accept_story_effects()
	return true

func choose_road_retry(brew:String) -> void:
	if not road_choice or not ended or not stage_active or story_leave_busy: return
	var page=get_node_or_null("Interface/NovicePage")
	if not page or page.mode!="retry": return
	road_choice=false
	if brew=="home":
		get_tree().paused=false
		page.hide()
		page.queue_free()
		_finish_settlement(false)
		if run_rewards_saved: leave_run(false)
		return
	var manor:=level_id==&"greyford_01_boss"
	if manor and brew not in ROAD_REMATCH.manor_options(self):
		road_choice=true
		return
	var state:=ROAD_REMATCH.manor_replay(incoming_run,brew,max_health()) if manor else ROAD_REMATCH.prepare(incoming_run,brew,max_health())
	var next=prepare_stage(level_id,state) if not state.is_empty() and not profile_store.has_settled(run_manager.run_id) else null
	if next==null or not (_save_manor_replay(next) if manor else next._commit_prepared_story_profile()):
		if next: next.queue_free()
		road_choice=true
		page.tip.text="再战加载失败，仍可重试或结算回村。"
		return
	get_tree().paused=false
	print("MANOR_REPLAY " if manor else "ROAD_REPLAY ",state.manor_attempt if manor else state.road_attempt," ",brew," run=",state.run_id," hp=",state.hp," boss=",next.boss.entry.hp," coins=",state.coins," mats=",next.run_manager.ledger.total())
	publish_stage(next)

func _finish_combat_run(victory: bool) -> void:
	if ended:
		return
	run_victory = victory
	if is_instance_valid(_candidate_score):
		_candidate_score.rundown()
	if not victory and is_instance_valid(boss) and boss.first_encounter and hp<=0:
		save.set_value("trial","retry",true)
		save.set_value("trial","mist_losses",int(save.get_value("trial","mist_losses",0))+1)
		save.set_value("trial","last_boss_left",boss.health_percent())
	town_first_clear = victory and level_id == &"greyford_01_boss" and town_done(&"V02")
	ended = true
	if is_instance_valid(level_feedback):
		level_feedback.advance(LEVEL_FEEDBACK.DURATION)
	_cancel_level_alchemy_open()
	if skill_alchemy_open():
		if quality_battle:
			quality_rune_panel.close()
		else:
			skill_alchemy_panel.close_immediately()
	if field_events:
		field_events.reset_charge("hp_loss" if hp <= 0.0 and last_hp_loss_frame == Engine.get_physics_frames() else "run_ended")
	clear_combat_effects()
	clear_webs()
	player.locked = true
	if brew:
		brew.cancel_run()
	if is_instance_valid(boss):
		boss.stop_attacks()
	if not victory and hp<=0 and is_instance_valid(boss) and quality_battle and save.has_section_key("trial","starter") and not run_rewards_saved and not $Interface.has_node("NovicePage"):
		var manor:bool=level_id==&"greyford_01_boss" and boss.mist_hunt
		var gate:=ROAD_REMATCH.entry(incoming_run,manor)
		if (manor or level_id==&"trade_road_02_boss") and gate.get("run_id","")==run_manager.run_id and not gate.is_empty() and not profile_store.has_settled(run_manager.run_id):
			road_choice=true
			var page=preload("res://scripts/novice_page.gd").new()
			$Interface.add_child(page)
			if manor: page.manor_rematch(self,gate)
			else: page.rematch(self,gate)
			return
	_finish_settlement(victory)

func _finish_settlement(victory:bool) -> void:
	# 统一素材结算：本局已拾取素材全部带出（V1.1 第4章）
	var saved := settle_run()
	if saved and victory and stage_is_boss and is_instance_valid(boss) and is_instance_valid(_candidate_score):
		_candidate_score.transition(AUDIO_V0217.parent_region(level_id,true),"win")
	# 未拾取的地面素材掉落不带出（V1.1 第4.1节），清理
	for drop in material_drops:
		if is_instance_valid(drop.sprite):
			drop.sprite.queue_free()
	material_drops.clear()
	var ledger: RunMaterialLedger = run_manager.ledger
	if victory and is_instance_valid(boss):
		victory_return_gate = true
		_open_event_gate(portal_position, false)
		if boss_gate_hud:
			boss_gate_hud.attach(self)
		player.locked = false
		return
	var lines := PackedStringArray(["素材 +%d" % ledger.total()])
	for id in MATERIALS.ids():
		var count := ledger.count(id)
		if count > 0:
			lines.append("%s ×%d" % [MATERIALS.name_of(id), count])
	var material_kinds := lines.size() - 1
	if saved and _reclaim_note()!="": lines.insert(0,_reclaim_note())
	var report_water:=saved and _water_due() and "水情" in _return_objective()
	if report_water: lines.insert(0,"水样已带回 · 去广场告诉村民")
	if quality_battle:
		lines.append_array(_reaction_report())
	var summary := $Interface/RunSettlement/Panel/Summary
	summary.get_node("Title").text = ("巡逻小路已打通" if level_id==&"patrol_c02" else "%s已击败" % boss.display_name) if victory else "试炼结束"
	if level_id==&"patrol_c02" and town_done(&"V05"):
		summary.get_node("Title").text="巡防完成" if victory else "巡防结束"
	summary.get_node("Materials").text = "\n".join(lines)
	summary.get_node("Status").text = "已结算 %d 金币" % coins if saved else _story_failure_text("保存失败，本局收益已保留。")
	if saved and quality_gathering and quality_gathering.first_trip:
		var samples:=preload("res://scripts/trial_battle.gd").herb_count(save)
		summary.get_node("Title").text="采药手记 · %d / 3"%samples
		summary.get_node("Status").text+="\n再去格雷弗德外围 · "+preload("res://scripts/trial_battle.gd").missing_herbs(save)
	if saved and level_id == &"greyford_01_boss" and not town_done(&"c01_cleared") and is_instance_valid(boss):
		summary.get_node("Title").text = "庄园主还剩 %s 生命" % boss.health_label()
		var plan:="空手出门按 %s，可直接选两招。门前能封存回春露。"%BINDINGS.label("alchemy")
		if boss.entry.hp<=boss.max_hp*0.1:
			plan="只差一点！再战前封存回春露，受伤时自动喝。"
		elif boss.counters>0:
			plan="已淬火反击 %d 次。再试试魂针配迷雾，边打边回血。"%boss.counters if "sk_soul_needle" not in quality_battle.active else "已淬火反击 %d 次。门前还能封存回春露。"%boss.counters
		elif "sk_soul_needle" not in quality_battle.active:
			plan="再出门按 %s 选魂针＋迷雾，触发凝露回血。"%BINDINGS.label("alchemy")
		if quality_battle.active.size()==5:
			plan="五槽共鸣能让租粮反噬。满血到门前，还能封存回春露。"
		elif int(save.get_value("trial","mist_losses",0))>=2 and quality_battle.gate_brew!="ward" and preload("res://scripts/trial_battle.gd").can_react(quality_battle.active):
			plan="再战可在门前选凝甲露，双药反应能抵挡伤害。"
		summary.get_node("Status").text += "\n"+first_boss_tip+"\n"+plan
		print("FIRST_BOSS_RETRY ",first_boss_tip," ",plan)
	if saved and level_id==&"trade_road_02_boss" and hp<=0:
		summary.get_node("Status").text+="\n再战捷径 · 新石样 + 一处事件开门，石粉护膜减免 35% 首领伤害。"
	if saved and not report_water:
		summary.get_node("Status").text += _return_objective()
	ENTRY_RESULTS.close_run(summary, level_id, material_kinds)
	$Interface/RunSettlement.show()

func _reaction_report() -> PackedStringArray:
	var report:=quality_battle.report_lines() if quality_battle else PackedStringArray()
	if is_instance_valid(boss) and boss.manor and boss.manor.rent_turned>0:
		report.insert(0,"染绿 %d 份租粮 · 反噬 %d 伤害"%[boss.manor.rent_turned,roundi(boss.manor.returned_damage)])
	return report

func victory_summary_open() -> bool:
	return is_instance_valid(battle_summary) and battle_summary.visible

func can_interact_with_victory_gate() -> bool:
	return victory_return_gate and ended and portal_ready and stage_active and not story_leave_busy \
		and not victory_summary_open() and not get_tree().paused and player.position.distance_to(portal_position) < 60.0

func _set_run_settlement_status(text: String) -> void:
	if is_instance_valid(battle_summary):
		battle_summary.set_status(text)
	else:
		$Interface/RunSettlement/Panel/Summary/Status.text = text

func _cancel_victory_return() -> void:
	if victory_summary_open() and not story_leave_busy:
		battle_summary.hide()
		player.locked = false

func request_victory_return() -> void:
	if not can_interact_with_victory_gate():
		return
	player.locked = true
	var ledger: RunMaterialLedger = run_manager.ledger
	var materials := {}
	for id in MATERIALS.ids():
		if ledger.count(id) > 0:
			materials[MATERIALS.name_of(id)] = ledger.count(id)
	var rows := kills_by_kind.duplicate()
	var accounted := 0
	for count: int in rows.values():
		accounted += count
	if kills > accounted:
		rows["未分类"] = kills - accounted
	if not is_instance_valid(battle_summary):
		battle_summary = BATTLE_SUMMARY.new()
		battle_summary.return_requested.connect(leave_run)
		battle_summary.cancel_requested.connect(_cancel_victory_return)
		add_child(battle_summary)
	var follow_up:=_return_objective()
	if _reclaim_note()!="": follow_up=" · "+_reclaim_note()+follow_up
	battle_summary.present({"boss_name":boss.display_name, "kills":rows, "total_kills":kills,
		"reactions":_reaction_report(),
		"boss_seconds":boss_fight_seconds, "materials":materials, "total_materials":ledger.total(),
		"status":("已结算 %d 金币" % coins)+follow_up if run_rewards_saved else _story_failure_text("保存失败，本局收益已保留。")})
	ENTRY_RESULTS.victory(battle_summary, level_id)
