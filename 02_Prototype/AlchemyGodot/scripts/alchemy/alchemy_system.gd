extends Node
# 村庄和战斗共用的技能施放入口。

signal ability_selected(ability_id: StringName)

const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")

# 可视化可调参数（@export，挂在本节点 Inspector 可直接调）
@export var max_skill_slots := 5
@export var starting_skills: Array[String] = []  # 普攻独立，技能由出战编成与野外调和提供。
@export var ability_id: String = ABILITIES.ABILITY_INITIAL    # 本局能力
@export var debug_verbose := false                  # 调试日志

var field
var skills: SkillManager

var save: ConfigFile


func setup(p_field, p_save: ConfigFile) -> void:
	field = p_field
	save = p_save
	skills = SkillManager.new()
	skills.max_skill_slots = max_skill_slots
	skills.setup(ability_id, self)  # skills.field 指向本系统，用于联动回调
	# 开局送技能
	for sid in starting_skills:
		skills.add_skill(StringName(sid))

# 主循环：tick 技能、联动
func tick(delta: float, player_pos: Vector2, enemies: Array, apply_hit: Callable) -> void:
	var action_context: Dictionary = {}
	if is_instance_valid(field) and field.has_method("skill_action_context"):
		action_context = field.skill_action_context()
	skills.cast_equipped(delta, player_pos, enemies, apply_hit, action_context)

# 技能特效转发（SkillManager 回调 → field 层渲染）
func play_skill_fx(info: Dictionary) -> void:
	if field != null and field.has_method("play_skill_fx"):
		field.play_skill_fx(info)

func clear_run() -> void:
	skills.clear()
