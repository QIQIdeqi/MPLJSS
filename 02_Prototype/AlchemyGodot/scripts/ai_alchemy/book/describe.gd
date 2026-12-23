extends RefCounted
## 这些文字完全由可执行规则生成。模型不负责描述效果或证明预算。
const P := preload("res://scripts/ai_alchemy/protocol.gd")
const FIRST := {"nearest":"最近目标","farthest":"最远目标","elite":"精英","weakest":"生命最低者","cluster":"密集处"}

static func effect(s: Dictionary) -> String:
	match s.status:
		"slow": return "减速 %d%%，持续 1.5 秒" % roundi(s.strength*100)
		"freeze","root": return "%s %s 秒" % [P.EFFECTS[s.status],s.strength]
		"push","pull": return "%s %s 格" % [P.EFFECTS[s.status],s.strength]
		"burn": return "主伤的 25% 分两次灼烧"
		_: return "无额外控制"

static func motion(s: Dictionary) -> String:
	match s.shape:
		"bolt": return "优先锁定%s，追踪 %d 发" % [FIRST[s.aim],s.ticks]
		"beam": return "朝%s射出 %s 格贯穿光束" % [FIRST[s.aim],s.reach]
		"fan": return "朝%s扫过 64° 扇面" % FIRST[s.aim]
		"ring": return "%s 秒内扩散至 %s 格" % [s.duration,s.radius]
		"chain": return "%d 次跳击，最多 %d 敌，跳距 %s 格" % [s.ticks,s.targets,s.radius]
		"orbit": return "三颗星绕身旋转 %s 秒" % s.duration
		"sigil": return "%s 秒后引爆 %s 格法阵" % [s.duration,s.radius]
		"trail": return "%s 秒沿路留下 %d 道足迹" % [s.duration,s.ticks]
		"ward": return "脚下 %s 格内，%s 秒治疗 %d 次" % [s.radius,s.duration,s.ticks]
		_: return "半径 %s 格，%s 秒脉动 %d 次" % [s.radius,s.duration,s.ticks]

static func summary(s: Dictionary) -> String:
	var first := "%s，%s。" % [P.TRIGGERS[s.trigger], motion(s)]
	var pieces := PackedStringArray()
	if s.status != "none":
		pieces.append(effect(s))
	if s.finish != "none":
		pieces.append(P.FINISH[s.finish])
	if s.heal > 0:
		pieces.append("共回复 %s" % s.heal)
	if pieces.is_empty():
		pieces.append("整招最多命中 %d 敌" % s.targets)
	return first + "\n" + " · ".join(pieces)

static func details(item: Dictionary) -> String:
	var s: Dictionary = item.spec
	var lines := PackedStringArray([P.FAMILIES[s.family]+" · "+P.SHAPES[s.shape]+" · "+P.TRIGGERS[s.trigger]+"发动",
		"每招占 %d 墨。冷却 %s 秒。折算预算 %.2f / %.1f。" % [s.cost,s.cooldown,item.used,item.limit]])
	if s.shape == "ward":
		lines.append("缺血且六格内有敌人才发动。需留在结界内，每跳治疗 %.2f，整招至多 %s 点。" % [s.heal / s.ticks,s.heal])
	else:
		lines.append("威力 %s，整招至多 %d 敌，%d 段。选敌偏好为%s，距离 %s 格。" % [s.power,s.targets,s.ticks,FIRST[s.aim],s.reach])
		if s.shape == "chain":
			lines.append("优先跳向新目标，落单时原地回弹。每击 %.2f 点基础伤害。" % item.program.per_wave)
		elif s.shape == "trail":
			lines.append("每拍结算当前和上一个足迹。重叠时同一目标只受一次伤害。")
		elif s.shape == "bolt":
			lines.append("飞行速度 %d 像素/秒。主弹锁定一敌，目标死亡后停止连发。" % s.speed)
		else:
			lines.append("每段按命中数分摊，最多除以 3。伤害仍受暴击、等级和地形影响。")
		if s.heal > 0:
			lines.append("首次造成实伤时回复 %s 点，全招仅一次。" % s.heal)
		if s.status != "none":
			lines.append(effect(s) + ("，最多 %d 敌，每敌一次。遵守首领与精英免控。" % item.program.control if item.program.control else "。"))
		if s.finish != "none":
			lines.append("主效果造成实伤后，以首个受击点为起点，用总威力的 25%% 触发一次%s。" % P.FINISH[s.finish])
	lines.append("美术配方　%s纹样 · %s尾迹 · %s色调。"%[P.ICON_NAMES[s.motif],P.TRAIL_NAMES[s.trail],P.PALETTE_NAMES[s.palette]])
	lines.append("实战独立编成。属性影响造型和选法，原版共鸣与四系被动不叠加。符文用于魔法弹。")
	if not item.repairs.is_empty():
		lines.append("本次调整　" + "，".join(item.repairs))
	return "\n".join(lines)
