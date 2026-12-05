class_name UpgradeManager
extends RefCounted
# 局内技能成长：新技能候选及已装备技能的强化信息。

const SKILLS := preload("res://data/skills/skill_data.gd")
var skill_manager: SkillManager
var rng := RandomNumberGenerator.new()

# 候选类别
## Starter damage dealers that can connect with several nearby enemies on
## their first unmodified activation. At least one is offered, never auto-learned.
const OPENING_SWEEP_SKILLS := [&"sk_blast_flask", &"sk_corrosive_flask", &"sk_obsidian_blade",
	&"sk_fire_oil", &"sk_iceland_prism", &"sk_geode_jaws"]

const CAT_NEW_SKILL := "new_skill"
const CAT_SKILL_UPGRADE := "skill_upgrade"

# 每技能等级上限
const MAX_SKILL_LEVEL := 5
const EXPANSION_UPGRADE_STATS := {
	&"mica_armor": ["absorb", "每片抵消", 1.0, ""],
	&"vital_scales": ["heal", "回流回复", 1.0, ""],
	&"magnesium_ribbon": ["power", "单次伤害", 1.0, ""],
	&"cinder_moths": ["power", "单次伤害", 1.0, ""],
	&"copper_stamp": ["power", "单次伤害", 1.0, ""],
	&"ember_flail": ["power", "单次伤害", 1.0, ""],
	&"iceland_prism": ["power", "单次伤害", 1.0, ""],
	&"geode_jaws": ["power", "单次伤害", 1.0, ""],
	&"sandcrystal_die": ["power", "单次伤害", 1.0, ""],
	&"shadow_shuttle": ["power", "单次伤害", 1.0, ""],
	&"wraith_whale": ["power", "单次伤害", 1.0, ""],
	SKILLS.BEHAVIOR_MARK: ["vulnerability", "脆弱增伤", 100.0, "%"],
	SKILLS.BEHAVIOR_THUNDER_SALT: ["power", "基础伤害", 1.0, ""],
	SKILLS.BEHAVIOR_FIRE_OIL: ["power", "每跳伤害", 1.0, ""],
	SKILLS.BEHAVIOR_MERCURY_RING: ["power", "每环伤害", 1.0, ""],
	SKILLS.BEHAVIOR_FROST_POWDER: ["duration", "冻结", 1.0, " 秒"],
	SKILLS.BEHAVIOR_WIND_FLASK: ["push_units", "推距", SKILLS.UNIT, " 像素"],
	SKILLS.BEHAVIOR_FEATHER_DRAUGHT: ["speed_bonus", "跑速提升", 100.0, "%"],
	SKILLS.BEHAVIOR_WIND_BOOTS: ["dodge_bonus", "闪避距离提升", 100.0, "%"],
	SKILLS.BEHAVIOR_RETURN_WIND_POWDER: ["window", "追加闪避窗口", 1.0, " 秒"],
	SKILLS.BEHAVIOR_RENEWAL_FLASK: ["heal", "每跳回复", 1.0, ""],
	SKILLS.BEHAVIOR_DEW_TONIC: ["heal", "每次回复", 1.0, ""],
}

func setup(skills: SkillManager) -> void:
	skill_manager = skills
	rng.randomize()

# 生成三选一候选
func roll_candidates() -> Array:
	var pool := _build_pool()
	if pool.is_empty():
		return []
	var picks: Array = []
	var used: Array = []
	for i in mini(3, pool.size()):
		var idx := _weighted_pick(pool, used)
		if idx < 0:
			break
		used.append(idx)
		picks.append(pool[idx])
	return picks

## The paid draft rolls only skills not currently equipped, even with a full belt.
func can_roll_new() -> bool:
	return SKILLS.ROWS.any(func(row: Dictionary) -> bool: return not skill_manager.has_skill(StringName(row.id)))

func roll_new(exclude := [], guarantee_opening_sweep := false) -> Array:
	var pool: Array = []
	for s: Dictionary in SKILLS.ROWS:
		if skill_manager.has_skill(StringName(s.id)):
			continue
		pool.append(new_skill_card(s))
	var unused := pool.filter(func(item: Dictionary) -> bool: return not exclude.has(StringName(item.skill_id)))
	var opening := unused.filter(func(item: Dictionary) -> bool: return OPENING_SWEEP_SKILLS.has(StringName(item.skill_id)))
	if unused.size() >= 3 and (not guarantee_opening_sweep or not opening.is_empty()):
		pool = unused
	var picks: Array = []
	var used: Array = []
	if guarantee_opening_sweep:
		var indices: Array[int] = []
		for i in pool.size():
			if OPENING_SWEEP_SKILLS.has(StringName(pool[i].skill_id)):
				indices.append(i)
		if not indices.is_empty():
			var index := indices[rng.randi_range(0, indices.size() - 1)]
			picks.append(pool[index])
			used.append(index)
	while picks.size() < mini(3, pool.size()):
		var index := _weighted_pick(pool, used)
		if index < 0:
			break
		used.append(index)
		picks.append(pool[index])
	# Position is not a visual recommendation: any of the three is selectable.
	if guarantee_opening_sweep and picks.size() > 1:
		var final_index := rng.randi_range(0, picks.size() - 1)
		var first: Dictionary = picks[0]
		picks[0] = picks[final_index]
		picks[final_index] = first
	return picks

func _weighted_pick(pool: Array, used: Array) -> int:
	var total := 0.0
	for i in pool.size():
		if not used.has(i):
			total += float(pool[i].get("weight", 1.0))
	if total <= 0.0:
		return -1
	var roll := rng.randf() * total
	for i in pool.size():
		if used.has(i):
			continue
		roll -= float(pool[i].get("weight", 1.0))
		if roll <= 0.0:
			return i
	return -1

func _build_pool() -> Array:
	var pool: Array = []
	if skill_manager.runtimes.size() < skill_manager.max_skill_slots:
		for s: Dictionary in SKILLS.ROWS:
			if not skill_manager.has_skill(StringName(s.id)):
				pool.append({"type": CAT_NEW_SKILL, "skill_id": s.id, "weight": 1.0,
					"label": "获得技能「%s」" % s.name, "desc": _new_skill_desc(s),
					"attribute": s.attribute, "category": _category(s)})
	for rt in skill_manager.runtimes:
		var lv := rt.level
		if lv < MAX_SKILL_LEVEL:
			pool.append({"type": CAT_SKILL_UPGRADE, "skill_id": rt.skill_id, "weight": 1.0,
				"label": "强化「%s」 Lv.%d→%d" % [rt.base.name, lv, lv + 1],
				"attribute": rt.base.attribute,
				"desc": _upgrade_desc(rt.base, lv + 1), "category": _category(rt.base)})
	return pool

func apply(pick: Dictionary) -> void:
	var skill_id := StringName(pick.get("skill_id", ""))
	match pick.get("type", ""):
		CAT_NEW_SKILL:
			skill_manager.add_skill(skill_id)
		CAT_SKILL_UPGRADE:
			var runtime := skill_manager.runtime_for(skill_id)
			if runtime != null and runtime.level < MAX_SKILL_LEVEL:
				runtime.level += 1

## Candidate UI keeps comparative values separate from effect copy.
func new_skill_card(skill: Dictionary) -> Dictionary:
	var chain := matching_combo(skill.id)
	return {"type": CAT_NEW_SKILL, "skill_id": skill.id, "weight": 1.0, "name": skill.name,
		"label": skill.name, "attribute": skill.attribute, "category": _category(skill),
		"cooldown_seconds": float(skill.cooldowns[0]), "effect_desc": _new_skill_effect(skill),
		"combo_hint": combo_hint(skill.id, chain), "desc": _legacy_skill_desc(skill, chain)}

func _new_skill_effect(skill: Dictionary) -> String:
	var effect := String(skill.get("description", "")).strip_edges()
	return _behavior_name(skill.behavior) if effect.is_empty() else effect

func matching_combo(skill_id: StringName, replacing: StringName = &"") -> Dictionary:
	for chain: Dictionary in SKILLS.CHAINS:
		var pair_index: int = chain.parents.find(skill_id)
		if pair_index >= 0:
			var partner := StringName(chain.parents[1 - pair_index])
			if partner != replacing and skill_manager.has_skill(partner):
				return chain
	return {}

func combo_hint(skill_id: StringName, chain: Dictionary) -> String:
	if chain.is_empty():
		return ""
	if chain.get("fusion", false):
		return "与%s融合为「%s」" % [_partner_name(chain, skill_id), chain.name]
	return "自动解锁「%s」" % chain.name

func _partner_name(chain: Dictionary, skill_id: Variant) -> String:
	var pair_index: int = chain.parents.find(skill_id)
	return String(SKILLS.by_id(chain.parents[1 - pair_index]).name)

func _new_skill_desc(skill: Dictionary) -> String:
	return _legacy_skill_desc(skill, matching_combo(skill.id))

func _legacy_skill_desc(skill: Dictionary, chain: Dictionary) -> String:
	var description := "%s\n冷却 %.1f 秒" % [_new_skill_effect(skill), float(skill.cooldowns[0])]
	if chain.is_empty():
		return description
	if chain.get("fusion", false):
		return "与%s融合为「%s」\n%s\n两项素材停止单独施放" % [_partner_name(chain, skill.id), chain.name, chain.description]
	return description + "\n自动解锁组合「%s」" % chain.name

func _upgrade_desc(skill: Dictionary, level: int) -> String:
	var runtime := skill_manager.runtime_for(skill.id)
	var fusion := skill_manager.fusion_for(runtime)
	if not fusion.is_empty():
		var partner_level := skill_manager.runtime_for(runtime.fusion_partner).level
		return "融合技「%s」\n素材升至 Lv.%d 后，融合等级为 Lv.%d（取两项较低等级）。" % [
			fusion.name, level, mini(level, partner_level)]
	var stat: Array = EXPANSION_UPGRADE_STATS.get(StringName(skill.behavior), [])
	if stat.is_empty() and float(skill.get("base_damage", 0.0)) == 1.0 and skill.get("power") is Array:
		stat = ["power", "单次伤害", 1.0, ""]
	if stat.is_empty():
		return "伤害 +12%，冷却 −4%"
	var values: Array = skill[stat[0]]
	var before := _format_upgrade_stat(float(values[level - 2]) * float(stat[2]))
	var after := _format_upgrade_stat(float(values[level - 1]) * float(stat[2]))
	var cooldowns: Array = skill.cooldowns
	return "%s %s→%s%s\n升级后冷却 %.1f 秒" % [stat[1], before, after, stat[3], float(cooldowns[level - 1])]

func _format_upgrade_stat(value: float) -> String:
	return ("%.2f" % value).rstrip("0").trim_suffix(".")

func _category(skill: Dictionary) -> String:
	if skill.has("category"):
		return String(skill.category)
	match StringName(skill.behavior):
		SKILLS.BEHAVIOR_PULL, SKILLS.BEHAVIOR_MIST, SKILLS.BEHAVIOR_GEL:
			return "控制"
		_:
			return "进攻"

func _element_name(el: StringName) -> String:
	match el:
		SKILLS.ELEMENT_FIRE: return "火"
		SKILLS.ELEMENT_ICE: return "冰"
		SKILLS.ELEMENT_THUNDER: return "雷"
		SKILLS.ELEMENT_WIND: return "风"
		SKILLS.ELEMENT_POISON: return "毒"
		_: return "无"

func _behavior_name(b: StringName) -> String:
	match b:
		SKILLS.BEHAVIOR_BOTTLE: return "预判敌群位置投出药瓶，落地爆炸，伤害范围内的敌人。"
		SKILLS.BEHAVIOR_MARK: return "投瓶落地后对范围内的敌人施加脆弱"
		SKILLS.BEHAVIOR_BOUNCE: return "射出秘银液滴，命中后在附近敌人之间弹射。"
		SKILLS.BEHAVIOR_PULL: return "投出引力石，命中后在落点形成引力区，把附近敌人拉向中心。"
		SKILLS.BEHAVIOR_POOL: return "投出药剂，命中后留下腐蚀区域，持续伤害其中的敌人。"
		SKILLS.BEHAVIOR_MIST: return "投出迷雾瓶，命中后留下迷雾，使进入范围的敌人减速。"
		SKILLS.BEHAVIOR_CRYSTAL: return "朝目标方向依次升起地面晶簇，击中沿途的敌人。"
		SKILLS.BEHAVIOR_BLADE: return "朝敌人掷出飞刃，穿过并伤害沿途多个敌人。"
		SKILLS.BEHAVIOR_GEL: return "投出会追踪敌人的灵胶，命中时使其减速。"
		SKILLS.BEHAVIOR_NEEDLE: return "连续发射一簇高速魂针，打击射线上的敌人。"
		SKILLS.BEHAVIOR_PROJECTILE: return "投射"
		SKILLS.BEHAVIOR_BLAST: return "爆裂"
		SKILLS.BEHAVIOR_LINE: return "直线"
		SKILLS.BEHAVIOR_INSTANT: return "瞬间"
		SKILLS.BEHAVIOR_BOOMERANG: return "往返"
		SKILLS.BEHAVIOR_ORBIT: return "环绕"
		SKILLS.BEHAVIOR_ZONE: return "区域"
		SKILLS.BEHAVIOR_AOE: return "区域打击"
		SKILLS.BEHAVIOR_BEAM: return "射线"
		SKILLS.BEHAVIOR_SPIKE: return "突刺"
		_: return "?"
