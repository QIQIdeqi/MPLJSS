extends RefCounted

const KEYS := preload("res://scripts/settings/controls.gd")
const SKILLS := preload("res://scripts/skills/quality_skill_catalog.gd")
var guide: Node
var elapsed := 0.0
var sample_until := 0.0
var next := 0.6
var current := ""
var shown := {}
var rune_step := false

# The commission tracks collected samples, not an inventory balance. Using
# a reagent in the workshop must not make the player gather that sample twice.
static func herb_count(data:ConfigFile) -> int:
	if data.get_value("trial","foraged",false): return 0
	return clampi(int(data.get_value("trial","herb_count",0)),0,2)

static func missing_herbs(data:ConfigFile) -> String:
	return ["采齐雾苔、硝霜和露水","雾苔已记下，还缺硝霜和露水","已有两味，只差露水"][herb_count(data)]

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

func gate_menu_opened() -> void:
	# The confirmation dialog already explains the choice. Never replay stale brew advice over it.
	hide()
	shown["gate"]=true
	shown["linger"]=true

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
				var lesson:="击倒稻草人，反伤庄园主。活着的会被收去变成护盾。"
				if f.quality_battle.active.size()==5:
					lesson="五槽共鸣能染绿 3 份租粮。绿穗反噬，金穗变盾。别追远，趁喘息靠近庄园主。"
				elif can_react(f.quality_battle.active):
					lesson="双药反应能染绿 2 份租粮。绿穗反噬，金穗变盾。别追远，趁喘息靠近庄园主。"
				show_step("arena","庄园主在等着收租",lesson)
			else:
				show_step("arena", "首领战", "看清预警再按 %s 闪避，离开危险区域。" % KEYS.label("dodge"))
		return
	if f.portal_ready and not shown.has("linger") and f.run_time-f.boss_gate_opened_at>=45 and not f.world_controls_blocked():
		show_step("linger","雾门一直为你留着","不用等到指定等级。想先变强，可以绕回去捡经验球，升级能回满血。")
		return
	# The field tracker already covers pickup, mixing, events and return.
	if f.quality_gathering and f.quality_gathering.errand and not f.quality_gathering.first_trip and not f.portal_ready:
		return
	if f.portal_ready:
		if not shown.has("gate") and f.boss_gate_reveal_age > 0.9:
			var action:="取雾露或挑战" if f.quality_battle.gate_brew.is_empty() else "确认挑战"
			if f.quality_gathering and f.quality_gathering.errand and ward_at_gate(f):
				action="取雾露，可选凝甲露"
			var prep:="升级能回满生命。" if f.hp<f.max_health() else "也可先拾经验球选符文。"
			show_step("gate", "首领门已开 · 随时可进", "到蓝门旁按 %s %s。%s" % [KEYS.label("interact"),action,prep])
		return
	if not shown.has("move") and not rune_step:
		var skills: Array = f.quality_battle.active
		if not skills.is_empty() and SKILLS.STARTERS.has(skills[0]):
			var info: Dictionary = SKILLS.STARTERS[skills[0]]
			show_step("move", SKILLS.title(skills[0]) + " · " + info.style, info.tip.replace("\n", ""))
		elif "sk_firewall" in skills:
			show_step("move", "火墙 · 拦截追兵", "药剂会自动触发。退到墙后，让追兵穿过火墙。")
		elif "sk_mist_flask" in skills:
			show_step("move", "迷雾瓶 · 绕雾而行", "药瓶会自动投出。绕着雾边跑，把追兵带回雾里。")
		elif "sk_soul_needle" in skills:
			show_step("move", "魂针 · 拉开距离", "魂针命中有机会回血。绕开怪群，让敌人留在射程内。")
		else:
			show_step("move", "魔法弹 · 自动攻击", "保持移动，把追兵引到同一侧。")
		return
	if f.hp < f.max_health()*0.7 and not shown.has("dodge") and not f.enemies.is_empty() and f.player.has_dash_charge():
		for enemy in f.enemies:
			if is_instance_valid(enemy.body) and enemy.body.position.distance_squared_to(f.player.position) < 220.0 * 220.0:
				show_step("dodge", "被围住了？", "朝空隙移动并按 %s 闪避。留一格体力脱身。" % KEYS.label("dodge"))
				return

# Introductory pair reactions are separate from the full five-skill resonance.
const OIL := "sk_firewall"
const MIST := "sk_mist_flask"
const NEEDLE := "sk_soul_needle"
const SALT := "sk_fireball"
const PAIRS := [
	[SALT, MIST, "焰雾", 18.0, "火球＋迷雾瓶：焰雾，追加 18 伤害"],
	[OIL, MIST, "蒸爆", 18.0, "火墙＋迷雾瓶：蒸爆，追加 18 伤害"],
	[NEEDLE, MIST, "凝露", 8.0, "魂针＋迷雾瓶：凝露，追加 8 伤害，回血 4"],
	[NEEDLE, OIL, "引燃", 15.0, "魂针＋火墙：引燃，追加 15 伤害"]
]
var pair_ready := 0.0

static func can_react(active:Array) -> bool:
	if active.size()>=5: return false
	active=SKILLS.rule_ids(active)
	return PAIRS.any(func(pair): return pair[0] in active and pair[1] in active)


# The gate prompt, potion page and click handler must agree. In-room replay
# uses its own loss count after the first clear.
static func ward_at_gate(f) -> bool:
	return f.quality_battle.gate_brew.is_empty() and int(f.save.get_value("trial","mist_losses",0))>=2 and can_react(f.quality_battle.active)

static func pair_summary(active:Array, detailed:=false) -> String:
	if active.size()>=5: return ""
	active=SKILLS.rule_ids(active)
	var found:=PackedStringArray()
	for pair in PAIRS:
		if pair[0] in active and pair[1] in active:
			found.append(pair[4] if detailed else pair[2])
	return ("\n" if detailed else "、").join(found)

static func mix_rule(boil:bool) -> String:
	return "两药在 8 秒内击中同一敌人，所有双药共用 3 秒间隔。" if boil else "两药在 4 秒内击中同一敌人，所有双药共用 5 秒间隔。"

static func pair_hint(id:String, active:Array) -> String:
	active=SKILLS.rule_ids(active)
	id=SKILLS.rule_id(id)
	for pair in PAIRS:
		if (id==pair[0] and pair[1] in active) or (id==pair[1] and pair[0] in active):
			return pair[4]
	return ""

func react(f, enemy:Dictionary, id:String) -> float:
	var rule := SKILLS.rule_id(id)
	if rule not in [OIL,MIST,NEEDLE,SALT] or not f.quality_battle or f.quality_battle.active.size()>=5:
		return 0.0
	var previous:String = enemy.get("trial_reagent","")
	var prior := SKILLS.rule_id(previous)
	var age:float = elapsed - float(enemy.get("trial_at",-10.0))
	enemy.trial_reagent=id
	enemy.trial_at=elapsed
	var catalyzed:bool=f.quality_battle.gate_brew=="boil"
	if prior==rule or age>(8.0 if catalyzed else 4.0) or elapsed<pair_ready: return 0.0
	for pair in PAIRS:
		if not ((prior==pair[0] and rule==pair[1]) or (prior==pair[1] and rule==pair[0])): continue
		pair_ready=elapsed+(3.0 if catalyzed else 5.0)
		enemy.erase("trial_reagent")
		var at:Vector2=enemy.body.position
		var color:=Color("84ffe1") if pair[2]=="凝露" else Color("ffd271")
		f.quality_battle.pair_counts[pair[2]]=int(f.quality_battle.pair_counts.get(pair[2],0))+1
		var gain:=0.0
		if pair[2]=="凝露":
			gain=f.heal_player(4.0)
			f.quality_battle.pair_heal+=gain
		# A pair on any hand arms a selected guard. Quench still needs a hit on the lord.
		if f.quality_battle.gate_brew=="ward" and f.stage_is_boss and is_instance_valid(f.boss) and f.boss.mist_hunt and not f.boss.ward_ready:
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
		var extra:float=pair[3]*(1.5 if f.quality_battle.spring=="spark" else 1.0)+counter
		if f.quality_battle.pair_counts[pair[2]]==1 and f is Node:
			var rack=f.get_node_or_null("Interface/CombatHUD/ApothecaryHUD/ApothecaryRack")
			if rack:
				var screen:Vector2=f.hd_view.screen_at(at) if is_instance_valid(f.hd_view) else f.get_global_transform_with_canvas()*at
				rack.first_pair(previous,id,pair[2],extra,gain,screen)
		f.quality_battle.pair_hits+=1
		f.record_greyford("pair",{"name":pair[2]})
		if f.stage_is_boss:
			if f.quality_battle.film_charges>0: f.quality_battle.reacted.emit()
			if is_instance_valid(f.boss) and f.boss.manor: f.boss.manor.on_resonance(2)
			print("BOSS_PAIR ",pair[2]," ",elapsed)
			# Until the first clear, one sample can stop one wall. Revisit keeps its repeatable counter.
			if f.quality_battle.spring!="" and is_instance_valid(f.boss) and (not f.boss.first_encounter or f.quality_battle.sealed_waves==0):
				f.boss.spring_charge=true
		return extra
	return 0.0
