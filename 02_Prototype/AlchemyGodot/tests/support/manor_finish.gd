extends RefCounted
## Drive the three real threshold casts before low-health HUD or settlement
## assertions. Steer each color, let the stun expire, then damage through
## the campaign's own damage route. Never set boss HP or skip the AI clock.

static func open_window(field) -> bool:
	var boss = field.boss
	if not boss.manor:
		return true
	if field.manor_intro:
		field.manor_intro.skip()
	var room = boss.manor
	for tick in 3000:
		if not room.duel:
			if room.duel_count == 3:
				return true
			var gate: float = room.next_gate_hp()
			var count: int = room.duel_count
			field.damage_enemy(boss.entry, boss.max_hp * 2.0)
			if boss.dying or not room.duel or room.duel_count != count + 1 or not is_equal_approx(boss.entry.hp,gate):
				push_error("A lethal hit must stop at the next landlord threshold")
				return false
		var duel = room.duel
		if duel.phase == "stun":
			if duel.invulnerable or field.player.manor_boundary.is_valid() or not duel.grains.is_empty():
				push_error("The mechanic must clear immediately on matching contact")
				return false
			if room.duel_count == 3:
				return true
		elif duel.phase == "track":
			for grain in duel.grains:
				if grain.color_id == duel.color_id:
					var aim: Vector2 = boss.body.position.direction_to(grain.at)
					var behind: Vector2 = grain.at + aim * 100.0
					field.player.position = behind if (behind.y-duel.line_y)*duel.player_side > 12.0 else grain.at - aim * 60.0
					break
		boss.advance(1.0 / 60.0, field.player, field._arena_hurt, field.burst)
	push_error("The third matching ear did not open a real damage window")
	return false

static func finish(field, damage: float) -> float:
	if not open_window(field):
		return 0.0
	return field.damage_enemy(field.boss.entry, damage)
