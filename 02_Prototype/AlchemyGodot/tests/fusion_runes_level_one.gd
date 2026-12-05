extends SceneTree

const SKILLS := preload("res://data/skills/skill_data.gd")
const STAR := preload("res://scripts/skills/star_recipe_combat.gd")
const CRYSTAL := preload("res://scripts/skills/crystal_recipe_combat.gd")
const AETHER := preload("res://scripts/skills/aether_recipe_combat.gd")

class Field extends Node2D:
	var events: Array[Dictionary] = []
	func play_skill_fx(info: Dictionary) -> void:
		events.append(info)

var field := Field.new()
var manager := SkillManager.new()
var recipe
var enemies: Array[Dictionary] = []
var wall := INF
var clear_on_hit := false
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.add_child(field)
	manager.setup(&"", field)
	for rune: bool in [false, true]:
		_fuse(rune)
		_core(rune)
		_child(rune)
		_prison(rune)
		_zipper(rune)
		_steam(rune)
	_steam(true, true)
	_child(true, true)
	for jumps in [2, 3]:
		_child(true, false, jumps)
	manager.clear()
	recipe.clear()
	field.free()
	print("FUSION_RUNES_LEVEL_ONE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

func _equip(script: GDScript, combo: StringName, rune: StringName, enabled: bool) -> void:
	if recipe != null:
		recipe.clear()
	manager.clear()
	for child in field.get_children():
		child.free()
	enemies.clear()
	field.events.clear()
	clear_on_hit = false
	wall = INF
	manager.ability_id = rune if enabled else &"initial"
	manager.rune_effects = {"radius_scale":1.5}
	for material: String in SKILLS.combo_by_id(combo).parents:
		_check(manager.add_skill(material) and manager.runtime_for(material).level == 1, "ingredients must be level one")
	recipe = script.new()
	recipe.setup(manager.combo_rules)

func _enemy(x: float, y := 0.0, hp := 100.0) -> Dictionary:
	var body := Node2D.new()
	body.position = Vector2(x, y)
	field.add_child(body)
	var entry := {"body":body, "hp":hp}
	enemies.append(entry)
	return entry

func _hit(_id: StringName, entry: Dictionary, amount: float) -> bool:
	entry.hp = maxf(0.0, float(entry.hp) - amount)
	if clear_on_hit:
		recipe.clear()
	return true

func _clip(start: Vector2, end: Vector2) -> Vector2:
	if start.x < wall and end.x >= wall:
		return start.lerp(end, (wall - 0.1 - start.x) / (end.x - start.x))
	return end

func _context() -> Dictionary:
	return {"clip_segment":_clip, "combo_damage":_hit}

func _tick(delta: float) -> void:
	recipe.tick(delta, Vector2.ZERO, enemies, _context())

func _fuse(rune: bool) -> void:
	_equip(STAR, STAR.FUSE, &"reversal", rune)
	var first := _enemy(64)
	var bend := _enemy(128, 60)
	_tick(0.0)
	_tick(0.48)
	_check(first.hp == 72.0 and bend.hp == 100.0, "outbound fire reaches each bend in order")
	_tick(1.7)
	var expected := 55.2 if rune else 72.0
	_check(is_equal_approx(first.hp, expected) and is_equal_approx(bend.hp, expected), "returning fuse burns its original bent path at 60 percent")
	if rune:
		_check(field.events[0].state.pos.is_equal_approx(Vector2.ZERO), "firehead returns to the original cast position")

func _core(rune: bool) -> void:
	_equip(CRYSTAL, CRYSTAL.ROLLERS, &"reversal", rune)
	wall = 245.0
	var first := _enemy(55)
	var second := _enemy(120)
	var beyond := _enemy(255)
	_tick(0.0)
	_tick(0.55)
	_check(first.hp == 76 and second.hp == 76, "core grows on its outbound contacts")
	_tick(2.0)
	var expected := 61.6 if rune else 76.0
	var state: Dictionary = field.events[0].state
	_check(is_equal_approx(first.hp, expected) and is_equal_approx(second.hp, expected) and beyond.hp == 100,
		"core reverses at cover, preserves its tier and excludes enemies behind the wall")
	_check(state.tier == 2 and (not rune or state.pos.is_equal_approx(Vector2.ZERO)), "grown core position matches its actual return")

func _child(rune: bool, blocked := false, jumps := 1) -> void:
	_equip(STAR, STAR.CAST_STAR, &"bounce", rune)
	manager.rune_effects = {"extra_jumps":jumps}
	if blocked:
		wall = 143
	var parent := _enemy(62)
	var front := _enemy(111)
	var flank := _enemy(150, 80)
	var next := _enemy(211, 108)
	var last := _enemy(286, 120)
	var beyond := _enemy(350, 145)
	_tick(0.0)
	_tick(0.65)
	var s: Dictionary = field.events[0].state
	_check(parent.hp == 72 and front.hp == 80 and flank.hp == 100, "fragment hits once before its ricochet lands")
	if rune and not blocked:
		_check(not s.arc.is_empty() and s.arc.origin == front.body.position and s.arc.pos.y > 0,
			"visible star turns off its original lane from the real contact")
	_tick(2.0)
	var enabled := rune and not blocked
	_check(flank.hp == (87.0 if enabled else 100.0), "ricochet finds a clear nearby target off the fan")
	_check(next.hp == (87.0 if enabled and jumps >= 2 else 100.0) and last.hp == (87.0 if enabled and jumps >= 3 else 100.0),
		"one shared chain follows the equipped grade cap")
	_check(beyond.hp == 100 and parent.hp == 72 and front.hp == 80, "ricochet shares cast hit history and stops after its last hop")

func _prison(rune: bool) -> void:
	_equip(CRYSTAL, CRYSTAL.MIRROR, &"echo", rune)
	var center := _enemy(96)
	_enemy(104, 2)
	_tick(0.0)
	_tick(0.81)
	_check(center.hp == 64.0, "prison collapses before leaving an echo")
	_check_mark(CRYSTAL.MIRROR, center, rune)

func _zipper(rune: bool) -> void:
	_equip(AETHER, AETHER.FILM, &"echo", rune)
	var first := _enemy(64, 0, 5)
	var survivor := _enemy(124)
	_tick(0.66)
	_check(first.hp == 0.0 and survivor.hp == 68.0, "zipper marks a surviving target after the pinch")
	_check_mark(AETHER.FILM, survivor, rune)

func _check_mark(id: StringName, target: Dictionary, equipped: bool) -> void:
	_check((not manager.echo.is_empty()) == equipped and (not equipped or is_same(manager.echo.get("target", {}), target)), "only equipped rune marks the nearest survivor")
	var before: float = manager.chain_cooldowns[id]
	manager.combo_rules.direct_hit(id, target)
	_check(manager.chain_cooldowns[id] == before, "the marking recipe cannot consume its own echo")
	manager.combo_rules.direct_hit(&"sk_thunder_salt", target)
	_check(manager.echo.is_empty() and manager.chain_cooldowns[id] == before - (1.0 if equipped else 0.0), "other direct skill consumes the mark and refunds its recipe")

func _steam(rune: bool, terminal := false) -> void:
	_equip(AETHER, AETHER.SCALES, &"burst", rune)
	var target := _enemy(86, 0, 3)
	var near := _enemy(96, 72)
	var far := _enemy(96, 94)
	_tick(0.38)
	var remaining: float = recipe.intercept_damage(9.0, Vector2.ZERO, enemies, _context())
	_check(remaining == 0.0, "valve uses actual absorbed damage")
	clear_on_hit = terminal
	_tick(0.26)
	_check(target.hp == 0.0 and far.hp == 100.0, "direct steam impact can kill the primary target")
	_check(is_equal_approx(near.hp, 94.6 if rune and not terminal else 100.0), "burst hits nearby targets once and stops immediately on battle cleanup")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
