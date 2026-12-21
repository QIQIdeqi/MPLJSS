@tool
extends Resource
## Regional enemy identity and mix; pressure and XP use the shared level curve.
const ENEMY_ROW := preload("res://levels/enemy_spawn_row.gd")
const PRESSURE := preload("res://levels/ordinary_pressure.gd")

@export var level_name := "第一关"
@export_range(0, 48, 1) var opening_count := 8
@export var mix_levels := PackedInt32Array([1, 2, 5, 8, 14])
@export var rows: Array[ENEMY_ROW]
@export_group("普通敌人与掉落")
@export var opening_radius := Vector2(420.0, 565.0)
@export var normal_radius := Vector2(540.0, 735.0)
@export_range(0.5, 5.0, 0.05) var ordinary_region_hp := 1.0
@export_range(1, 50, 1) var normal_coin_every := 1
@export_range(1, 50, 1) var normal_material_every := 1
@export_group("区域与事件")
@export_range(0.5, 5.0, 0.05) var event_region_hp := 1.0
@export_range(0.5, 2.0, 0.05) var level_damage_multiplier := 1.0

func plan(player_level: int, seconds: float) -> Dictionary:
	return PRESSURE.plan(player_level, PRESSURE.is_recovery(seconds), opening_count)

func ordinary_stats_for(row: ENEMY_ROW, player_level: int) -> Dictionary:
	return PRESSURE.ordinary_stats(player_level, row.ordinary_base_hp if row.ordinary_base_hp > 0.0 else row.base_hp,
		row.damage_multiplier, row.speed_multiplier, ordinary_region_hp, level_damage_multiplier, ENEMY_ROW.is_ranged(row.kind))

func event_stats_for(row: ENEMY_ROW, player_level: int) -> Dictionary:
	return PRESSURE.event_stats(player_level, row.base_hp * event_region_hp,
		row.damage_multiplier * level_damage_multiplier, row.speed_multiplier)

func pick_row(player_level: int, roll: float) -> ENEMY_ROW:
	var first := 0
	while first + 1 < mix_levels.size() and player_level >= mix_levels[first + 1]:
		first += 1
	var next := mini(first + 1, mix_levels.size() - 1)
	var blend := 0.0 if first == next else clampf(float(player_level - mix_levels[first]) / (mix_levels[next] - mix_levels[first]), 0.0, 1.0)
	var total := 0.0
	for row in rows:
		total += lerpf(weight(row, first), weight(row, next), blend)
	if total <= 0.0:
		return null
	var remaining := clampf(roll, 0.0, 0.999999) * total
	for row in rows:
		var chance := lerpf(weight(row, first), weight(row, next), blend)
		if remaining < chance:
			return row
		remaining -= chance
	return null

func row_for_kind(kind: int) -> ENEMY_ROW:
	for row in rows:
		if row and row.kind == kind and row.atlas:
			return row
	return null

func weight(row: ENEMY_ROW, column: int) -> float:
	if not row or not row.atlas or column < 0 or column >= row.mix_weights.size():
		return 0.0
	return maxf(0.0, row.mix_weights[column])

func validation_error() -> String:
	var count := mix_levels.size()
	if count == 0 or mix_levels[0] != 1:
		return "怪物构成的起始等级必须为 1"
	for i in range(1, count):
		if mix_levels[i] <= mix_levels[i - 1]:
			return "怪物构成等级必须递增"
	if not is_finite(ordinary_region_hp) or ordinary_region_hp <= 0.0 or not is_finite(event_region_hp) or event_region_hp <= 0.0 or not is_finite(level_damage_multiplier) or level_damage_multiplier <= 0.0:
		return "区域倍率必须为正数"
	if opening_radius.x < 0.0 or opening_radius.y < opening_radius.x or normal_radius.x < 0.0 or normal_radius.y < normal_radius.x:
		return "出生半径必须从近至远"
	for row in rows:
		if not row or row.display_name.strip_edges().is_empty() or row.kind < 0 or row.kind > 6:
			return "每行都需要有效的怪物名称和行为类型"
		if row.mix_weights.size() != count:
			return "%s 的权重列数与等级列数不一致" % row.display_name
		if not is_finite(row.base_hp) or row.base_hp <= 0.0 or not is_finite(row.ordinary_base_hp) or row.ordinary_base_hp < 0.0 or not is_finite(row.damage_multiplier) or row.damage_multiplier <= 0.0 or not is_finite(row.speed_multiplier) or row.speed_multiplier <= 0.0:
			return "%s 的生命、伤害和移动倍率必须有效" % row.display_name
		for chance in row.mix_weights:
			if not is_finite(chance) or chance < 0.0:
				return "%s 的权重必须是非负数" % row.display_name
			if chance > 0.0 and not row.atlas:
				return "%s 有出场权重，需要指定素材" % row.display_name
		if row.atlas and (row.atlas.get_width() % 4 != 0 or row.atlas.get_height() % row.movement_rows() != 0):
			return "%s 的素材尺寸需要能切成 4×%d 格" % [row.display_name, row.movement_rows()]
	return ""
