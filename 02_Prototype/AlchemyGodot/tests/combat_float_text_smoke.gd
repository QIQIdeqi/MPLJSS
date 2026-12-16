extends SceneTree

const TEXT := preload("res://scripts/fx/combat_float_text.gd")
const WORLD := preload("res://scripts/hd_battle_world.gd")
const EVENT := preload("res://scripts/field_enemy.gd")
var tested := 0
var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, explanation: String) -> void:
	tested += 1
	if not ok:
		fails += 1
		push_error(explanation)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var benchmark := 12.0
	var normal := TEXT.classify(3.0,4.0)
	var edge := TEXT.classify(benchmark,4.0)
	var heavy := TEXT.classify(17.0,4.0)
	var burst := TEXT.classify(32.0,4.0)
	var occupied: Array[Rect2] = [Rect2(-15,-11,30,22)]
	check(TEXT.clear_lane(Vector2(30,22), []) == Vector2.ZERO and
			TEXT.clear_lane(Vector2(30,22), occupied) == Vector2(0,-27),
			"a lone hit stays above its victim and a second nearby hit gets a clear lane")
	check(normal.tier == TEXT.Tier.NORMAL and normal.size < edge.size and edge.tier == TEXT.Tier.NORMAL,"normal sizes grow to the exact ordinary boundary")
	check(heavy.tier == TEXT.Tier.HEAVY and heavy.size > edge.size, "heavy size still uses net damage")
	var crit := TEXT.classify(3.0,4.0,true)
	check(burst.tier == TEXT.Tier.BURST and burst.text == "32" and burst.ink == TEXT.IVORY, "large hits do not simulate crits")
	check(crit.tier == TEXT.Tier.CRITICAL and crit.ink == TEXT.ORANGE_RED and crit.text == "3!" and crit.lifetime == 0.60, "small real crit has orange-red punctuation")
	check(normal.ink == TEXT.IVORY and heavy.ink == TEXT.IVORY and normal.text == "3", "ordinary damage has one ivory ink")
	check(TEXT.classify(28.8,4.0).tier == TEXT.Tier.BURST and TEXT.classify(28.79,4.0).tier == TEXT.Tier.HEAVY,"threshold uses unrounded damage")
	check(heavy.size > TEXT.classify(17.0,6.0).size and TEXT.classify(99999.0,6.0).size < 1.6,"big hits stay bounded")
	check(TEXT.jump(0.0) == 0.0 and TEXT.jump(.42) == 1.0 and is_equal_approx(TEXT.jump(.95),0.68), "impact, peak, partial fall")
	check(TEXT.pixel_text("30!") and TEXT.pixel_text("+5.7") and not TEXT.pixel_text("雷衣 减伤 5.0"),"pixel digits and readable status fallback")
	var face := TEXT.PIXEL_FONT.face()
	check(TEXT.player_health(0).is_empty() and TEXT.player_health(-0.01).text == "-<0.1", "no signed zero")
	for symbol in "0123456789!+-.<" + TEXT.PIXEL_FONT.SHIELD:
		check(face.has_char(symbol.unicode_at(0)) and face.get_string_size(symbol,HORIZONTAL_ALIGNMENT_LEFT,-1,32).x > 0.0,"glyph "+symbol)
	var field = (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.field_seed = 77
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.stage_active = true
	field.level = 4
	var origin: Vector2 = field.player.position
	var row = field.enemy_config.row_for_kind(EVENT.Kind.SKELETON)
	var target: Dictionary = field.add_enemy_at(row,origin + Vector2(40,0),10.0,false)
	var receipts: Array[float] = []
	for amount in [3.0,17.0,32.0]:
		receipts.append(field.damage_enemy(target,amount))
	check(receipts == [3.0,17.0,32.0],"damage calculation is unchanged")
	var small: Label = field._combat_popups[0]
	var gold: Label = field._combat_popups[1]
	var fire: Label = field._combat_popups[2]
	check(small.text == "3" and fire.text == "32" and small.position != fire.position,"fallback path uses real hit text and alternating offsets")
	check(small.z_index > 64 and small.scale.x > 1.0 and gold.scale.x > small.scale.x and fire.scale.x > gold.scale.x,
		"all 2D damage tiers pop above combat effects immediately")
	check(small.get_theme_font_size("font_size") < gold.get_theme_font_size("font_size")
		and gold.get_theme_font_size("font_size") < fire.get_theme_font_size("font_size"),"2D fonts are ordered by hit strength")
	check(small.get_theme_font("font") == face and gold.get_theme_font("font") == face and fire.get_theme_font("font") == face,"2D uses pixel font at all sizes")
	target.hp = 1.0
	var hit: float = field.damage_enemy(target,999.0)
	check(hit == 1.0 and field._combat_popups.back().text == "1","overkill doesn't turn the victim's one actual HP into a giant popup")
	field._show_restored_health(7.0,origin)
	check(field._combat_popups.back().text == "+7","healing isn't treated as damage")
	field.clear_combat_effects()
	check(field._combat_popups.is_empty(),"fallback clears popups when battle ends")

	# Build the real HD effects layer without requiring a display server.
	var hd := WORLD.new()
	root.add_child(hd)
	hd.add_child(hd.attack_effects)
	hd.add_child(hd.combo_effects)
	for i in 40:
		hd.show_damage_feedback(origin,3.0,4.0)
	check(hd.damage_numbers.size() == TEXT.MAX_VISIBLE,"swarm display is hard-capped")
	check(hd._hit_bursts == 8,"same-frame transparent emitter budget is bounded")
	hd.show_damage_feedback(origin,32.0,4.0,true)
	var big: Label3D = hd.damage_numbers.back()
	check(hd.damage_numbers.size() == TEXT.MAX_VISIBLE and big.text == "32!"
		and big.font == face and big.modulate == TEXT.ORANGE_RED and big.font_size > hd.damage_numbers.front().font_size
		and big.render_priority > hd.damage_numbers.front().render_priority,
		"HD follows the same typography and a critical displaces a weak hit under load")
	check(big.scale.x > 1.0 and hd.damage_numbers.front().outline_render_priority > 64,
		"HD burst starts fully legible, above even the last PixelFX layer")
	await create_timer(.30).timeout
	check(is_instance_valid(big) and is_equal_approx(big.scale.x,1.0),"burst eases back after the punch")
	await create_timer(.55).timeout
	check(not is_instance_valid(big),"animation expires and frees the popup")
	hd.clear_skill_fx()
	check(hd.damage_numbers.is_empty(),"HD cleanup resets the list and budgets")
	hd.queue_free()
	field.queue_free()
	await process_frame
	print("COMBAT FLOAT TEXT %d/%d" % [tested-fails,tested])
	quit(int(fails!=0))
