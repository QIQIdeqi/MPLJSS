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
	target._qr_side = true
	target._qr_source = "sk_soul_needle"
	field.show_enemy_hit_feedback(target,1.2)
	var receipt: Label = field._combat_popups.back()
	check(receipt.text=="2" and receipt.get_theme_color("font_color")==TEXT.IVORY,"first side hit is immediately visible in ivory")
	field.show_enemy_hit_feedback(target,1.2)
	check(field._combat_popups.size()==4 and receipt.text=="3","two receipts update one visible label, rounding after addition")
	target._qr_source = "sk_thunder_salt"
	field.show_enemy_hit_feedback(target,2.0)
	target._qr_source = ""
	field.show_enemy_hit_feedback(target,2.0)
	field.show_enemy_hit_feedback(target,2.0)
	check(field._combat_popups.size()==7 and receipt.text=="3","different and untagged sources cannot extend a rune popup")
	target.erase("_qr_side")
	target.erase("_qr_source")
	field.show_damage_number(origin,1.0,false,"a/needle",2.0)
	field.show_damage_number(origin,2.0,false,"a/needle",2.08)
	field.show_damage_number(origin,4.0,false,"a/needle",2.081)
	check(field._combat_popups.size()==9 and field._combat_popups[7].text=="3"
			and field._combat_popups[8].text=="4","2D merge expires 80 ms after first impact, not the latest hit")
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
	check(is_instance_valid(big) and not big.visible and hd.damage_numbers.is_empty(),"animation expires and returns the popup")
	check(hd._popup_pool._idle.size() == TEXT.MAX_VISIBLE, "a full burst returns every HD slot")
	check(field._popup_pool._idle.size() == TEXT.MAX_VISIBLE, "2D cleanup returns every slot")
	hd.clear_skill_fx()
	check(hd.damage_numbers.is_empty(),"HD cleanup resets the list and budgets")
	hd.show_damage_feedback(origin,1.2,4.0,false,"a/needle",1.0)
	var first: Label3D = hd.damage_numbers.back()
	check(first.text=="2" and first.modulate==TEXT.IVORY,"first HD side hit is visible in the contact frame")
	hd.show_damage_feedback(origin,1.2,4.0,false,"a/needle",1.08)
	hd.show_damage_feedback(origin,4.0,4.0,true,"a/needle",1.08)
	hd.show_damage_feedback(origin,1.2,4.0,false,"b/needle",1.08)
	hd.show_damage_feedback(origin,1.2,4.0,false,"a/volley",1.08)
	hd.show_damage_feedback(origin,5.0,4.0,false,"a/needle",1.081)
	check(hd.damage_numbers.size()==5 and first.text=="3" and hd.damage_numbers.back().text=="5",
			"HD groups only the same source and victim for the first 80 ms")
	check(hd.damage_numbers[1].text=="4!" and hd.damage_numbers[1].modulate==TEXT.ORANGE_RED,
			"critical damage never folds into a noncritical side hit")
	hd.clear_skill_fx()
	hd.queue_free()
	field.queue_free()
	await process_frame
	print("COMBAT FLOAT TEXT %d/%d" % [tested-fails,tested])
	quit(int(fails!=0))
