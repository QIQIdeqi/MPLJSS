extends RefCounted

const REACTIONS := preload("res://scripts/run/quality_reactions.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_runes.gd")
const PERIOD := 6.0
const VERSION := 1
const REPORT_FORMAT := {"damage":"额外伤害 %.1f","heal":"有效治疗 %.1f","absorb":"实际吸收 %.1f","control":"额外控制 %.1f 秒","movement":"额外位移 %.1f 格"}
var runes := RUNES.new()
var planned: Array[String] = []
var active: Array[String] = []
var groups: Array[Dictionary] = []
var elapsed := 0.0
var last := {}
var shares := {}
var remaining := {}
var totals := {}
var occurrences := {}
var beat := 0
var rewarded_level := 1

func setup(field: Node, ids: Array) -> void:
	runes.setup(field)
	for raw_id in ids:
		var id := String(raw_id)
		if planned.size() == 5:
			break
		if CATALOG.recipe_index(id) > 0 and not planned.has(id):
			planned.append(id)

func configure_talents(ranks: Dictionary, run_id: String, fixed_rune := "", carries_furnace := false) -> void:
	if runes.talent_configured:
		return
	activate_level(1)
	runes.configure_talents(ranks, planned.is_empty(), fixed_rune, carries_furnace)
	if runes.has_talent("c2") and not run_id.is_empty():
		runes.enqueue("%s:level:2" % run_id)

func activate_level(level: int) -> void:
	var count := mini(planned.size(), clampi(level + 1, 2, 5))
	if count == active.size():
		return
	active.assign(planned.slice(0, count))
	groups = REACTIONS.candidates(active)
	runes.set_hosts(active)

func sync_level(level: int, run_id: String) -> void:
	for next in range(rewarded_level + 1, level + 1):
		activate_level(next)
		rewarded_level = next
		runes.enqueue("%s:level:%d" % [run_id, next])
	activate_level(level)

func advance(delta: float, fighting: bool) -> void:
	if not fighting or delta <= 0.0:
		return
	elapsed += delta
	while elapsed + 0.000001 >= PERIOD:
		elapsed = maxf(0.0, elapsed - PERIOD)
		beat += 1
		var chosen := REACTIONS.choose(groups, runes.take_contributions())
		shares.clear()
		remaining.clear()
		if chosen.is_empty():
			last.clear()
			continue
		last = {"label":chosen.label, "members":chosen.members.duplicate(), "kind":chosen.kind}
		occurrences[last.label] = int(occurrences.get(last.label, 0)) + 1
		if runes.has_talent("c7"):
			runes.recharge_reaction(active,chosen.members,0.5*clampi(int(runes.talent_ranks.c7),1,2))
		var share := float(chosen.power) / float(chosen.members.size())
		for id in chosen.members:
			shares[id] = share
			remaining[id] = share

func take_bonus(host: String, base_cycle_fraction: float) -> float:
	var available := float(remaining.get(host, 0.0))
	var used := clampf(float(shares.get(host, 0.0)) * maxf(0.0, base_cycle_fraction), 0.0, available)
	if used > 0:
		remaining[host] = available - used
	return used

func record_actual(host: String, kind: String, amount: float) -> void:
	if amount <= 0.0 or not REPORT_FORMAT.has(kind) or not planned.has(host):
		return
	if not totals.has(host):
		totals[host] = {}
	totals[host][kind] = float(totals[host].get(kind, 0.0)) + amount

func report_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var most := ""
	for label in occurrences:
		if most.is_empty() or int(occurrences[label]) > int(occurrences[most]):
			most = label
	if not most.is_empty():
		lines.append("最常反应　%s ×%d" % [most, occurrences[most]])
	for id in planned:
		var parts := PackedStringArray()
		for kind in totals.get(id, {}):
			parts.append(REPORT_FORMAT[kind] % totals[id][kind])
		if not parts.is_empty():
			lines.append("%s　%s" % [CATALOG.title(id), "　".join(parts)])
	return lines

func snapshot() -> Dictionary:
	return {"version":VERSION, "planned":planned.duplicate(), "elapsed":elapsed,
		"beat":beat, "rewarded_level":rewarded_level, "last":last.duplicate(true), "shares":shares.duplicate(), "remaining":remaining.duplicate(),
		"totals":totals.duplicate(true), "occurrences":occurrences.duplicate(), "runes":runes.snapshot()}

func restore(state: Dictionary, level: int) -> void:
	rewarded_level = maxi(1, int(state.get("rewarded_level", level)))
	activate_level(mini(rewarded_level, level))
	elapsed = clampf(float(state.get("elapsed", 0.0)), 0.0, PERIOD)
	beat = maxi(0, int(state.get("beat", 0)))
	for key in ["last","shares","remaining","totals","occurrences"]:
		if state.get(key) is Dictionary:
			set(key, state[key].duplicate(true))
	runes.restore(state.get("runes", {}))
	runes.set_hosts(active)
