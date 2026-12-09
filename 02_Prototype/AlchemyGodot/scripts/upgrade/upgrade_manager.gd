class_name UpgradeManager
extends RefCounted
# 局内技能成长：新技能候选及已装备技能的强化信息。

const SKILLS := preload("res://data/skills/skill_data.gd")
const COMBO_RULES := preload("res://scripts/skills/skill_combo_rules.gd")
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
## Only authored values actually read by combat. Generic power/range rows
## use the same runtime accessors as casts, including any run-local config.
const RANK_STATS := {
	SKILLS.BEHAVIOR_BOTTLE: [["radius_units", "爆炸半径", 1.0, " 格"]],
	SKILLS.BEHAVIOR_MARK: [["vulnerability", "脆弱增伤", 100.0, "%"]],
	SKILLS.BEHAVIOR_BOUNCE: [["targets", "最多命中", 1.0, " 个"], ["bounce_units", "弹射距离", 1.0, " 格"]],
	SKILLS.BEHAVIOR_PULL: [["radius_units", "牵引半径", 1.0, " 格"], ["duration", "持续时间", 1.0, " 秒"]],
	SKILLS.BEHAVIOR_POOL: [["radius_units", "腐蚀半径", 1.0, " 格"], ["duration", "持续时间", 1.0, " 秒"]],
	SKILLS.BEHAVIOR_MIST: [["radius_units", "迷雾半径", 1.0, " 格"], ["duration", "持续时间", 1.0, " 秒"], ["slow", "减速", 100.0, "%"]],
	SKILLS.BEHAVIOR_CRYSTAL: [["count", "晶簇数量", 1.0, " 个"]],
	SKILLS.BEHAVIOR_BLADE: [["targets", "最多命中", 1.0, " 个"]],
	SKILLS.BEHAVIOR_GEL: [["slow", "减速", 100.0, "%"], ["slow_duration", "减速时长", 1.0, " 秒"]],
	SKILLS.BEHAVIOR_NEEDLE: [["count", "魂针数量", 1.0, " 枚"]],
	SKILLS.BEHAVIOR_FROST_POWDER: [["duration", "冻结时长", 1.0, " 秒"]],
	SKILLS.BEHAVIOR_WIND_FLASK: [["push_units", "推开距离", 1.0, " 格"]],
	SKILLS.BEHAVIOR_FEATHER_DRAUGHT: [["speed_bonus", "跑速提升", 100.0, "%"]],
	SKILLS.BEHAVIOR_WIND_BOOTS: [["dodge_bonus", "闪避距离提升", 100.0, "%"]],
	SKILLS.BEHAVIOR_RETURN_WIND_POWDER: [["window", "追加闪避窗口", 1.0, " 秒"]],
	SKILLS.BEHAVIOR_RENEWAL_FLASK: [["heal", "每跳治疗", 1.0, " 点"]],
	SKILLS.BEHAVIOR_DEW_TONIC: [["heal", "每次治疗", 1.0, " 点"]],
	&"mica_armor": [["absorb", "每片抵消", 1.0, " 点"]],
	&"vital_scales": [["heal", "命中后治疗", 1.0, " 点"]],
}

var _damage_projection := Callable()

func setup(skills: SkillManager, damage_projection := Callable()) -> void:
	skill_manager = skills
	_damage_projection = damage_projection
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
	if skill_manager.quality_mode:
		return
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
		var pair_index: int = chain.parents.find(String(skill_id))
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
	var pair_index: int = chain.parents.find(String(skill_id))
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

## A read-only projection. Never change the active skill or its cooldown.
func equipped_rank_stats(runtime: SkillRuntime) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var next := SkillRuntime.new()
	next.config = runtime.config
	next.level = mini(runtime.level + 1, MAX_SKILL_LEVEL)
	var fusion := skill_manager.fusion_for(runtime)
	if fusion.is_empty():
		var scale := skill_manager.cooldown_scale
		rows.append(_rank_stat("Cooldown", "技能冷却", runtime.cooldown() * scale, next.cooldown() * scale, " 秒"))
		if runtime.damage() > 0.0:
			var label := "每次基础伤害"
			if runtime.behavior() in [SKILLS.BEHAVIOR_POOL, SKILLS.BEHAVIOR_MIST, SKILLS.BEHAVIOR_FIRE_OIL]:
				label = "每跳基础伤害"
			var arena_scale := _arena_damage_scale()
			rows.append(_rank_stat("Damage", label, runtime.damage()*arena_scale, next.damage()*arena_scale, " 点"))
		for spec: Array in RANK_STATS.get(runtime.behavior(), []):
			var key: String = spec[0]
			var before := float(runtime.value(key, 0.0)) * float(spec[2])
			var after := float(next.value(key, 0.0)) * float(spec[2])
			if not is_equal_approx(before, after):
				rows.append(_rank_stat(key, spec[1], before, after, spec[3]))
		if not is_equal_approx(runtime.range_px(), next.range_px()):
			rows.append(_rank_stat("Range", "索敌范围", runtime.range_px() / SKILLS.UNIT,
				next.range_px() / SKILLS.UNIT, " 格"))
	var chain := matching_combo(runtime.skill_id) if fusion.is_empty() else fusion
	if not chain.is_empty():
		var partner := skill_manager.runtime_for(_partner_id(chain, runtime.skill_id))
		if partner != null:
			var before := COMBO_RULES.rank_for_levels(runtime.level, partner.level)
			var after := COMBO_RULES.rank_for_levels(next.level, partner.level)
			var prefix := "组合" if fusion.is_empty() else "融合"
			rows.append(_rank_stat("ComboRank", prefix + "等级", before, after, " 级"))
			rows.append(_rank_stat("ComboCooldown", prefix + "冷却", float(chain.cooldown), float(chain.cooldown), " 秒"))
			if chain.has("base_damage"):
				var base := float(chain.base_damage)*_arena_damage_scale()
				rows.append(_rank_stat("ComboDamage", prefix + "基础伤害",
					base * COMBO_RULES.scale_for_rank(before), base * COMBO_RULES.scale_for_rank(after), " 点"))
	return rows

func _arena_damage_scale() -> float:
	return float(_damage_projection.call()) if _damage_projection.is_valid() else 1.0

func _partner_id(chain: Dictionary, skill_id: StringName) -> StringName:
	var pair_index: int = chain.parents.find(String(skill_id))
	return StringName(chain.parents[1 - pair_index]) if pair_index >= 0 else &""

func _rank_stat(key: String, label: String, before: float, after: float, suffix: String) -> Dictionary:
	return {"key":key, "label":label, "before":before, "after":after,
		"before_text":_format_upgrade_stat(before) + suffix, "after_text":_format_upgrade_stat(after) + suffix}

func _upgrade_desc(skill: Dictionary, level: int) -> String:
	var runtime := skill_manager.runtime_for(StringName(skill.id))
	if runtime == null:
		return ""
	var lines := PackedStringArray(["Lv.%d → Lv.%d" % [runtime.level, level]])
	for row in equipped_rank_stats(runtime):
		if row.key.ends_with("Cooldown") or not is_equal_approx(row.before, row.after):
			lines.append("%s %s → %s" % [row.label, row.before_text, row.after_text])
	return "\n".join(lines)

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
