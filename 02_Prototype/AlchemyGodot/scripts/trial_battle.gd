extends RefCounted

const KEYS := preload("res://scripts/settings/controls.gd")
var guide: Node
var elapsed := 0.0
var sample_until := 0.0
var next := 0.6
var current := ""
var shown := {}
var rune_step := false

func _init(ui: Node) -> void:
	guide = ui

func hide() -> void:
	if is_instance_valid(guide) and not current.is_empty():
		guide.dismiss(current)
	current = ""

func show_step(id: String, title: String, body: String) -> void:
	hide()
	shown[id] = true
	current = "outskirts_" + id
	guide.hint(current, title, body, 5.5)
	next = elapsed + 7.0

func reward_open(panel) -> void:
	hide()
	if guide!=null and not rune_step and panel.runes.introductory:
		rune_step = true
		panel._message("战斗暂停中 · 先选上方一枚符文，再点下方要强化的招式", 1.2)
	next = elapsed + 2.0

func tick(f, delta: float) -> void:
	elapsed += delta
	if guide==null: return
	if elapsed < next:
		return
	next = elapsed + 0.25
	if f.stage_is_boss:
		if not shown.has("arena"):
			if f.level_id == &"greyford_01_boss":
				show_step("arena", "腐化之源", "橙线锁定后按 %s 侧闪。近身避开冲锋，下次双药反应更强。" % KEYS.label("dodge"))
			else:
				show_step("arena", "首领战", "看清预警再按 %s 闪避，离开危险区域。" % KEYS.label("dodge"))
		return
	if f.portal_ready and not shown.has("linger") and f.run_time-f.boss_gate_opened_at>=45 and not f.world_controls_blocked():
		show_step("linger","雾门一直为你留着","不用等到指定等级。想先变强，可以绕回去捡经验球，升级能回满血。")
		return
	if f.quality_gathering and f.quality_gathering.errand and f.level<3 and not shown.has("xp") and not f.portal_ready and f.pickups.size()>=5 and f.pickups.any(func(drop): return drop.kind!=0):
		show_step("xp","身后还留着经验","绕回来拾取魔物掉落的经验球，升级后能用符文强化招式。")
		return
	if f.quality_gathering and f.quality_gathering.errand and not f.quality_gathering.first_trip and not f.portal_ready:
		var mixes:int=f.quality_battle.field_mix.size()
		if f.quality_gathering.mix_available() and not shown.has("mix"+str(mixes)):
			show_step("mix"+str(mixes),"药篓里还有余料" if mixes==0 else "可以再调和一次","按 %s 选一招，只在这次探险生效。"%KEYS.label("alchemy"))
		elif mixes==1 and f.level<3 and not shown.has("event"):
			show_step("event","借用异变的力量","按 %s 看地图，完成一次事件或升到 3 级，能再调和一次。"%KEYS.label("world_map"))
		elif mixes==0 and not shown.has("ready"):
			show_step("ready","寻找腐化之源","按 %s 找区域事件。完成一次，或升到 5 级，首领门就会显形。"%KEYS.label("world_map"))
		return
	if f.portal_ready:
		if not shown.has("gate") and f.boss_gate_reveal_age > 0.9:
			show_step("gate", "首领门已出现", "蓝色门标下按 %s。可以先取雾露调和，再决定是否挑战。" % KEYS.label("interact"))
		return
	if not shown.has("move"):
		var skills: Array = f.quality_battle.active
		if "sk_fire_oil" in skills:
			show_step("move", "火油 · 留一道火线", "药剂会自动触发。沿弧线跑，让追兵踩上油迹。")
		elif "sk_mist_flask" in skills:
			show_step("move", "迷雾瓶 · 绕雾而行", "药瓶会自动投出。绕着雾边跑，把追兵带回雾里。")
		elif "sk_soul_needle" in skills:
			show_step("move", "魂针 · 拉开距离", "魂针命中有机会回血。绕开怪群，让敌人留在射程内。")
		else:
			show_step("move", "魔法弹 · 自动攻击", "保持移动，把追兵引到同一侧。")
		return
	if not shown.has("dodge") and not f.enemies.is_empty() and f.player.has_dash_charge():
		for enemy in f.enemies:
			if is_instance_valid(enemy.body) and enemy.body.position.distance_squared_to(f.player.position) < 220.0 * 220.0:
				show_step("dodge", "被围住了？", "朝空隙移动并按 %s 闪避。留一格体力脱身。" % KEYS.label("dodge"))
				return
	if f.quality_gathering and f.quality_gathering.first_trip and not f.quality_gathering.sites[0].get("harvested",false) and not shown.has("harvest"):
		for site in f.quality_gathering.sites:
			if site.has("position") and not site.get("harvested", false) and f.player.position.distance_to(site.position) < 310.0:
				show_step("harvest", "记住雾苔的叶子", "靠近按 %s 采样。露水藏在叶尖，要用硝霜试剂才能找到。" % KEYS.label("interact"))
				return
	if elapsed >= 14.0 and not shown.has("events") and f.quality_gathering and f.quality_gathering.first_trip and f.quality_gathering.sites[0].get("harvested",false) and not f.quality_gathering._clear_vein():
		show_step("events", "白霜下的线索", "把魔物引到矿皮附近击退，或完成一次区域事件。")

# Introductory pair reactions are separate from the full five-skill resonance.
const OIL := "sk_fire_oil"
const MIST := "sk_mist_flask"
const NEEDLE := "sk_soul_needle"
const SALT := "sk_thunder_salt"
const PAIRS := [
	[SALT, MIST, "雷雾", 18.0, "雷盐＋迷雾：雷雾，追加 18 伤害"],
	[OIL, MIST, "蒸爆", 18.0, "火油＋迷雾：蒸爆，追加 18 伤害"],
	[NEEDLE, MIST, "凝露", 8.0, "魂针＋迷雾：凝露，追加 8 伤害，回血 4"],
	[NEEDLE, OIL, "引燃", 15.0, "魂针＋火油：引燃，追加 15 伤害"]
]
var pair_ready := 0.0

static func can_react(active:Array) -> bool:
	return active.size()<5 and PAIRS.any(func(pair): return pair[0] in active and pair[1] in active)


static func pair_summary(active:Array, detailed:=false) -> String:
	if active.size()>=5: return ""
	var found:=PackedStringArray()
	for pair in PAIRS:
		if pair[0] in active and pair[1] in active:
			found.append(pair[4] if detailed else pair[2])
	return ("\n" if detailed else "、").join(found)

static func mix_rule(boil:bool) -> String:
	return "两药在 8 秒内击中同一敌人，反应后等 3 秒。" if boil else "两药在 4 秒内击中同一敌人，反应后等 5 秒。"

static func pair_hint(id:String, active:Array) -> String:
	for pair in PAIRS:
		if (id==pair[0] and pair[1] in active) or (id==pair[1] and pair[0] in active):
			return pair[4]
	return ""

func react(f, enemy:Dictionary, id:String) -> float:
	if id not in [OIL,MIST,NEEDLE,SALT] or not f.quality_battle or f.quality_battle.active.size()>=5:
		return 0.0
	var previous:String = enemy.get("trial_reagent","")
	var age:float = elapsed - float(enemy.get("trial_at",-10.0))
	enemy.trial_reagent=id
	enemy.trial_at=elapsed
	var catalyzed:bool=f.quality_battle.gate_brew=="boil"
	if previous==id or age>(8.0 if catalyzed else 4.0) or elapsed<pair_ready: return 0.0
	for pair in PAIRS:
		if not ((previous==pair[0] and id==pair[1]) or (previous==pair[1] and id==pair[0])): continue
		pair_ready=elapsed+(3.0 if catalyzed else 5.0)
		enemy.erase("trial_reagent")
		var at:Vector2=enemy.body.position
		var color:=Color("84ffe1") if pair[2]=="凝露" else Color("ffd271")
		f.quality_battle.pair_counts[pair[2]]=int(f.quality_battle.pair_counts.get(pair[2],0))+1
		if pair[2]=="凝露":
			var gain:float=f.heal_player(4.0)
			f.quality_battle.pair_heal+=gain
			if gain>0: f._show_restored_health(gain,f.player.position)
		if f.quality_battle.gate_brew=="ward" and enemy.get("boss",false) and is_instance_valid(f.boss) and f.boss.first_encounter and not f.boss.ward_ready:
			f.boss.ward_ready=true
			f._hero_receipt("凝甲 · 下次抵挡 14",Color("#a2eafa"),f.player.position)
		var counter:=0.0
		if enemy.get("boss",false) and is_instance_valid(f.boss) and f.boss.first_encounter and f.boss.quenched:
			f.boss.quenched=false
			f.boss.counters+=1
			counter=24.0
			print("QUENCH_SPENT ",pair[2]," ",elapsed)
		var label:String=pair[2]+(" · 淬火 +24" if counter>0 else "")+(" · 催化 +50%" if f.quality_battle.spring=="spark" else "")
		if is_instance_valid(f.hd_view) and is_instance_valid(f.hd_view.world_view):
			f.hd_view.world_view.show_combat_text(at,label,color)
		else:
			f.show_combat_text(at,label,color)
		f.quality_battle.pair_hits+=1
		f.record_greyford("pair",{"name":pair[2]})
		if f.stage_is_boss:
			print("BOSS_PAIR ",pair[2]," ",elapsed)
			if f.quality_battle.spring!="" and is_instance_valid(f.boss) and not f.boss.first_encounter:
				f.boss.spring_charge=true
		return (pair[3]*1.5 if f.quality_battle.spring=="spark" else pair[3])+counter
	return 0.0
