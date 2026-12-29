extends Control
## Only exists while the player has marked an enemy. The dictionary, not
## the pooled sprite, identifies the spawn selected by the player.
var arena
var runes

static func center(field, enemy: Dictionary) -> Vector2:
	var point: Vector2 = enemy.body.position
	if is_instance_valid(field.hd_view):
		return field.hd_view.world_view.screen_at(point,.24)
	return field.get_global_transform_with_canvas() * (point+Vector2.UP*24)

static func pick(field, q, at: Vector2) -> Dictionary:
	var found := {}
	var best := 38.0**2
	for enemy in field.enemies:
		if not q._living(enemy): continue
		var dist := at.distance_squared_to(center(field,enemy))
		if dist<best:
			best = dist
			found = enemy
	return found

func bind(field, q) -> void:
	arena = field
	runes = q
	mouse_filter = MOUSE_FILTER_IGNORE
	_process(0)

func _process(_delta: float) -> void:
	var e: Dictionary = runes.fire_lock
	if not arena.quality_battle or arena.quality_battle.runes!=runes or runes.rank("sk_fireball","tracking")==0 or not runes._living(e) or not arena.enemies.any(func(other): return is_same(other,e)):
		runes.fire_lock = {}
		hide()
		queue_free()
		return
	position = center(arena,e).round()

func _draw() -> void:
	for i in 4:
		var axis := Vector2.RIGHT.rotated(i*PI*.5)
		var side := axis.orthogonal()
		var tip := axis*17.0
		var v := PackedVector2Array([tip+side*5,tip+axis*4,tip-side*5])
		draw_polyline(v,Color("50212a"),5.0)
		draw_polyline(v,Color("ffe392"),2.0)
