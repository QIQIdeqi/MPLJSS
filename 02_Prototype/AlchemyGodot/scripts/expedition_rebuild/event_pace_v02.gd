extends RefCounted
## Active play windows (from acceptance, never from map reveal). Mastery is
## a bonus, not a second failure condition. Defense's objective remains 25s.
const C := preload("res://scripts/world_events/catalog.gd")
# x = mastery threshold, y = failure deadline. Deadlines allow an interrupted
# channel or a wrong turn; they are not minimum durations or wait gates.
const WINDOWS := {
	C.Kind.INTERACT: Vector2(25,39), C.Kind.WAVES: Vector2(27,42),
	C.Kind.SECTORS: Vector2(29,46), C.Kind.ALTARS: Vector2(28,43),
	C.Kind.RECOVER: Vector2(28,43), C.Kind.DEFEND: Vector2(25,34),
	C.Kind.EMPOWERED: Vector2(27,43)
}
const MAJOR_WINDOWS := {
	C.Kind.SECTORS:Vector2(30,48), C.Kind.EMPOWERED:Vector2(29,46)
}

static func window(kind:int,major:bool)->Vector2:
	return MAJOR_WINDOWS[kind] if major and MAJOR_WINDOWS.has(kind) else WINDOWS.get(kind,Vector2(26,42))

static func budget(level:int,major:bool)->Dictionary:
	var n:=clampi(level-1,0,16)
	return {"first_wave":5+floori(n*.35),"wave_step":2,
		"mechanism_patrol":4+floori(n*.13), "altar_sentries":3+floori(n*.13),
		"sector":(2+floori(n*.12)) if major else (3+floori(n*.22)),
		"recovery":11+floori(n*.34),"raider":5+floori(n*.30),
		"altar_escort":2+floori(n*.15),"support":(9 if major else 5)+floori(n*.15),
		"live_cap":42 if major else 36,"attack_slots":mini(8,4+floori(n*.25))}
