extends RefCounted
## 收租场的粒子只读战斗时钟和落点，暂停时定格，不消耗战斗随机数。

const DUEL := preload("res://scripts/manor/duel_fx.gd")
const INK := Color("#572032")
const GRAIN := Color("#ffca57")
const LIGHT := Color("#fff4ba")
const ROOT := Color("#a54922")
const RED := Color("#ff443e")
const HAZARD := preload("res://scripts/fx/hazard_ground_ink.gd")
const ART := preload("res://scripts/manor/manor_art.gd")
const SEAL_RISE := 0.95
const SEAL_LIFE := 1.65
const SEED_RISE := 0.2
const SCORCH_SECONDS := 1.65
# 角色挂点以图集脚底为原点，地面的伤害范围仍由战斗事件决定。
const STAFF := Vector2(-62, 0) * ART.LORD_SCALE
const FRAMES := preload("res://scripts/manor/harvest_frames.gd")
const SPARK := preload("res://art/vfx/eleven/sheets/star_spark.png")

# 只在庄园主房间的前景实例存活期间持有。
var _atlas: Texture2D = load("res://art/manor/harvest_fx.png")

var _rig
var _flat: Transform2D
var _zoom: float


static func _actor_scale(rig) -> float:
	return rig.GRANARY.ACTOR_SCALE if is_instance_valid(rig) and rig.granary else 1.0


static func attach(boss: Node2D, state: Dictionary) -> Node2D:
	# 与战斗地面同级。放在 boss 树下会被 HD 视图捕获，变成铺在地上的第二份特效。
	var layer := CanvasLayer.new()
	layer.name = "ManorForeground"
	layer.layer = 0
	boss.get_parent().add_child(layer)
	boss.tree_exiting.connect(layer.queue_free)
	var front := Node2D.new()
	front.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var painter := new()
	var owner_ref := weakref(boss) as WeakRef
	front.draw.connect(func() -> void:
		var owner := owner_ref.get_ref() as Node2D
		if owner and owner.is_inside_tree():
			painter._foreground(front, owner, state)
	)
	layer.add_child(front)
	return front


# An etched frost star or a ring of ember dashes, distinct even without color.
static func root_mark(canvas:CanvasItem, at:Vector2, left:float, cold:bool) -> void:
	var ink:=Color(Color("92fff2") if cold else Color("ffb440"),minf(1.0,left*3.0))
	canvas.draw_circle(at,24,Color(ink,0.16*ink.a))
	canvas.draw_arc(at,23,-PI/2,TAU*minf(1.0,left/(3.0 if cold else SCORCH_SECONDS))-PI/2,28,ink,2.5)
	for i in 6:
		var d:=Vector2.from_angle(i*TAU/6.0)
		if cold:
			canvas.draw_line(at+d*6,at+d*28,ink,2.5)
			for side in [-1,1]:
				canvas.draw_line(at+d*21,at+d*16+d.orthogonal()*side*5,ink,2.5)
		else:
			canvas.draw_arc(at,17,i*TAU/6.0,i*TAU/6.0+0.65,5,ink,4.0)
			canvas.draw_circle(at+d*27,2.0,ink)

## 预警使用与伤害判定相同的地面几何。游戏镜头负责透视，勿在此处再压扁扇面。
static func draw(canvas: CanvasItem, state: Dictionary) -> void:
	if state.get("duel") != null:
		DUEL.ground(canvas, state.duel, state.boss, state.clock, _fan)
		return
	for e: Dictionary in state.events:
		var t: float = e.time
		var p := clampf(1.0 + t / maxf(0.001, e.warning), 0.0, 1.0)
		match e.action:
			"lord":
				if t >= -0.45:
					for i: int in e.points.size():
						var delay := i * float(e.get("interval",0.22))
						if t < delay:
							_target(canvas, e.points[i], 38, (t + 0.45) / (delay + 0.45), true)
						elif t - delay < 0.5:
							var f := (t - delay) * 2
							canvas.draw_circle(e.points[i], 25 + 35 * f, Color(GRAIN, 1 - f), false, 2)
				if t >= 0 and t < 0.8:
					var hd = canvas.get_parent().get("hd_view")
					var foot: Vector2 = e.origin + STAFF * _actor_scale(hd.world_view if is_instance_valid(hd) else null)
					for speed in [70.0, 100.0]:
						canvas.draw_circle(foot, 10 + t * speed, Color(LIGHT, 1.0 - t / 0.8), false, 2)
			"sweep", "claw", "hoe":
				if t < 0.0:
					_fan(canvas, e.origin, e.aim, e.radius, e.half_angle, p)
				elif e.action == "hoe" and t < 0.8:
					_cracks(canvas, e.origin, e.aim, e.radius, t)
			"whip":
				if t < 0.0:
					_lane(canvas, e.origin, e.target, e.width, p, true)
			"glean":
				var landing: float = e.flight + SEED_RISE
				if t < landing:
					_target(canvas, e.target, e.radius, (t + e.warning) / (e.warning + landing), false)
				elif t < landing + 0.65:
					canvas.draw_circle(e.target, e.radius, Color(ROOT, 0.5 * (1.0 - (t-landing) / 0.65)))
				if t >= 0.0 and t < e.flight:
					for point: Vector2 in e.points:
						var shadow: Vector2 = e.origin.lerp(point, t / e.flight)
						canvas.draw_circle(shadow, 5.0, Color("#300e2580"))
			"seal":
				if t >= 0.0 and t < SEAL_RISE + SEAL_LIFE:
					for segment: Array in e.segments:
						_lane(canvas, segment[0], segment[1], e.width, minf(1.0, t / SEAL_RISE), false)


static func _target(c: CanvasItem, at: Vector2, radius: float, p: float, summon: bool) -> void:
	# 无垠边野可能离世界原点很远，小三角在局部坐标下保持精度。
	c.draw_set_transform(at)
	at = Vector2.ZERO
	var tint := GRAIN if summon else Color("#ff7b4b")
	var contrast := HAZARD.WARNINGS._contrast(c)
	c.draw_circle(at, radius, Color("#ff922329") if summon else Color("#b82e2170"))
	c.draw_circle(at, radius, INK, false, 4.5 + contrast.x * 1.5)
	c.draw_circle(at, radius, tint.lerp(LIGHT, .18 * contrast.y), false, 2.2 + .35 * contrast.y)
	c.draw_circle(at, maxf(1.0, radius * (1.0 - p)), LIGHT, false, 1.8)
	for i in 4:
		var axis := Vector2.from_angle(i * PI * 0.5)
		var end := at + axis * (radius + 3.0)
		var side := axis.orthogonal() * 4.0
		c.draw_colored_polygon(PackedVector2Array([end - axis * 11.0, end - side, end + side]), LIGHT)
	c.draw_set_transform(Vector2.ZERO)


static func _fan(c: CanvasItem, at: Vector2, aim: Vector2, radius: float, half: float, p: float) -> void:
	c.draw_set_transform(at, aim.angle())
	var shape := PackedVector2Array([Vector2.ZERO])
	for i in 33:
		shape.append(Vector2.from_angle(lerpf(-half, half, i / 32.0)) * radius)
	c.draw_colored_polygon(shape, Color("#91233578"))
	shape.append(Vector2.ZERO)
	var contrast := HAZARD.WARNINGS._contrast(c)
	c.draw_polyline(shape, INK, 4.5 + contrast.x * 1.5)
	c.draw_polyline(shape, Color("#ffad58").lerp(LIGHT, .18 * contrast.y), 2 + .35 * contrast.y)
	c.draw_set_transform(at, aim.angle(), Vector2.ONE * maxf(0.03, p))
	shape.remove_at(shape.size() - 1)
	c.draw_colored_polygon(shape, Color("#fe693849"))
	c.draw_arc(Vector2.ZERO, radius, -half, half, 32, LIGHT, 1.8 / maxf(0.03, p))
	c.draw_set_transform(Vector2.ZERO)


static func _lane(c: CanvasItem, start: Vector2, end: Vector2, width: float, p: float, whip: bool) -> void:
	c.draw_set_transform(start)
	end -= start
	start = Vector2.ZERO
	var path := HAZARD.capsule(start, end, width)
	c.draw_colored_polygon(path, Color("#a5273188") if whip else Color("#71262099"))
	path.append(path[0])
	var contrast := HAZARD.WARNINGS._contrast(c)
	c.draw_polyline(path, INK, 4.0 + contrast.x * 1.5)
	c.draw_polyline(path, Color("#ffa364").lerp(LIGHT, .18 * contrast.y), 1.8 + .35 * contrast.y)
	var tip := start.lerp(end, p)
	if whip:
		c.draw_line(start, tip, LIGHT, 2)
		var dir := start.direction_to(end) * 6.0
		for i in 4:
			var mark := start.lerp(end, 0.2 + i * 0.2)
			c.draw_polyline(PackedVector2Array([mark-dir-dir.orthogonal(), mark, mark-dir+dir.orthogonal()]), GRAIN, 2)
	else:
		var count := clampi(ceili(start.distance_to(end) / 16), 2, 48)
		var row := PackedVector2Array()
		for i in count + 1:
			var q := minf(p, float(i) / count)
			row.append(start.lerp(end, q) + Vector2.DOWN * sin(i * 5.3) * width * 0.27)
			if q >= p:
				break
		if row.size() >= 2:
			c.draw_polyline(row, INK, 6)
			c.draw_polyline(row, GRAIN, 2)
	if p < 1.0:
		_shine(c, tip, 9)
	c.draw_set_transform(Vector2.ZERO)


static func _cracks(c: CanvasItem, at: Vector2, aim: Vector2, radius: float, t: float) -> void:
	var opacity := 1.0 - smoothstep(0.44, 0.8, t)
	for i in range(-1, 2):
		var row := PackedVector2Array([at + aim * radius * 0.25])
		for j in clampi(ceili(t * 35), 1, 8):
			var spread := i * 0.04 * j + (_noise(j * 11 + i) - 0.5) * 0.10
			row.append(at + radius * (aim * (0.29 + j * 0.072) + aim.orthogonal() * spread))
		c.draw_polyline(row, Color(INK, opacity), 5.5)
		c.draw_polyline(row, Color(GRAIN, opacity), 2)


## 把地面点和卡面上的局部偏移分开投影。卡面跟随战斗视图的实际倾角。
func _at(foot: Vector2, offset := Vector2.ZERO) -> Vector2:
	if not is_instance_valid(_rig):
		return _flat * (foot + offset)
	var world: Vector3 = _rig.surface_at(foot)
	var on_card := Vector3(offset.x, -offset.y, 0).rotated(Vector3.RIGHT, _rig.ACTOR_CARD_TILT)
	return _rig.camera.unproject_position(world + on_card * _rig.UNITS_PER_PIXEL * _actor_scale(_rig))


# The quick gold trail recedes to the real health left after a hot sample.
# Paint in card space so a burning floor cannot hide the loss.
func _scorch(c:CanvasItem, hand:Dictionary) -> void:
	var left:float=hand.get("root_fx",0.0)
	if left<=0.0 or hand.hp<=0: return
	var alpha:=smoothstep(0.0,0.34,left)
	var at:=_at(hand.body.position,Vector2(0,-86)).round()-Vector2(18,0)
	var width:=roundf(36.0*clampf(hand.hp/hand.max_hp,0.0,1.0))
	var trail:=lerpf(36.0,width,smoothstep(0.16,0.94,SCORCH_SECONDS-left))
	c.draw_rect(Rect2(at-Vector2(2,2),Vector2(40,8)),Color(Color("361518"),alpha))
	c.draw_rect(Rect2(at,Vector2(roundf(trail),4)),Color(Color("ffdc82"),alpha))
	c.draw_rect(Rect2(at,Vector2(width,4)),Color(Color("f3743d"),alpha))


func _foreground(c: CanvasItem, boss: Node2D, state: Dictionary) -> void:
	var scorch:bool=boss.mist_hunt and boss.manor and not boss.attacks_stopped and boss.manor.show_scorch()
	if state.events.is_empty() and state.shield <= 0.0 and not scorch and state.get("duel") == null:
		return
	var hd = boss.get_parent().get("hd_view")
	_rig = hd.world_view if is_instance_valid(hd) else null
	_flat = boss.get_global_transform_with_canvas()
	var art := boss.get("art") as Sprite2D
	if state.get("duel") != null:
		if not boss.attacks_stopped:
			DUEL.foreground(c, state.duel, state.boss, state.clock, self)
		return
	for e: Dictionary in state.events:
		_zoom = _at(e.origin).distance_to(_at(e.origin, Vector2(50, 0))) / 50.0
		match e.action:
			"lord":
				_summon(c, e, art.frame)
			"sweep", "hoe", "claw":
				_melee(c, e)
			"whip", "rally":
				_whip(c, e)
			"glean":
				_seeds(c, e)
			"seal":
				_furrow(c, e)
			"backlash", "rent":
				_palm(c, e, art.frame)
	if state.shield > 0.0:
		_shield(c, state.boss, state.clock)
	if scorch:
		for hand in boss.manor.members: _scorch(c,hand)
	if boss.mist_hunt and boss.manor and not boss.attacks_stopped:
		var hero=boss.get_parent().player
		if hero.dodge>0: return
		var threat:String=boss.manor.hand_warning(hero.position)
		if threat!="":
			var caption:String={"hoe":"躲锄击","claw":"躲抓击","whip":"横避长鞭","glean":"离开麦种"}[threat]
			var at:=_at(hero.position,Vector2(0,-91)).round()
			var shadow:=Color("391112")
			c.draw_colored_polygon(PackedVector2Array([at+Vector2(-7,4),at+Vector2(0,13),at+Vector2(7,4)]),shadow)
			c.draw_colored_polygon(PackedVector2Array([at+Vector2(-4,5),at+Vector2(0,10),at+Vector2(4,5)]),Color("ff8d51"))
			c.draw_string_outline(ThemeDB.fallback_font,at+Vector2(-52,2),caption,HORIZONTAL_ALIGNMENT_CENTER,104,15,6,shadow)
			c.draw_string(ThemeDB.fallback_font,at+Vector2(-52,2),caption,HORIZONTAL_ALIGNMENT_CENTER,104,15,Color("ffe3ad"))


## 整场只保留一张无角色的 PixelFX 图集。锚点在源图的命中处，时间由招式事件驱动。
func _play(c: CanvasItem, clip: String, at: Vector2, seconds: float, scale: Vector2,
		angle := 0.0, alpha := 1.0) -> void:
	if seconds < 0.0 or alpha <= 0.0:
		return
	var data: Array = FRAMES.CLIPS[clip]
	var n := floori(seconds * data[5])
	if n >= data[4]:
		return
	var cell := Vector2(data[1], data[2])
	var origin := Vector2(0, data[0]) + cell * Vector2(n % data[3], floorf(float(n) / data[3]))
	c.draw_set_transform(at.round(), angle, scale)
	c.draw_texture_rect_region(_atlas, Rect2(-data[6], cell), Rect2(origin, cell), Color(1, 1, 1, alpha))
	c.draw_set_transform(Vector2.ZERO)


func _summon(c: CanvasItem, e: Dictionary, frame: int) -> void:
	var t: float = e.time
	var strike := _at(e.origin, STAFF)
	if t < 0.0:
		var staff := Vector2(-59, -11) if frame < 5 else (Vector2(-66, -27) if frame < 12 else Vector2(-76, -72))
		var tip := _at(e.origin, staff * ART.LORD_SCALE)
		_play(c, "charge", tip, (t + 1.2) * 1.24, Vector2.ONE * _zoom * 0.74)
		return
	_play(c, "slam", strike, t * 2.7, Vector2.ONE * _zoom * 0.65, 0, 1.0 - smoothstep(0.68, 1.0, t))
	for i: int in e.points.size():
		var delay := i * float(e.get("interval",0.22))
		var age := t - delay
		var foot := _at(e.points[i])
		if age < 0.0:
			_thread(c, strike, foot, t / delay, -17 * _zoom, _zoom * 0.85)
		_play(c, "land", foot, age * 2.4, Vector2.ONE * _zoom * 0.94)
		_play(c, "bless", foot, (age + 0.19) * 3.9, Vector2.ONE * _zoom * 0.76, 0, 0.76)


func _melee(c: CanvasItem, e: Dictionary) -> void:
	var t: float = e.time
	var start := _at(e.origin)
	var reach := _at(e.origin + e.aim * e.radius) - start
	var angle := reach.angle()
	match e.action:
		"sweep":
			# 将弧顶对准扇面中心轴，随朝向和相机俯角改变投影长度。
			var pivot := start + Vector2.UP * (ART.LORD_SCALE * 14.0) * _zoom
			_play(c, "sweep", pivot, t + 0.084, Vector2(reach.length() / 50.0, e.radius * _zoom / 56.0), angle + 0.26)
		"hoe":
			var foot := start + reach * 0.65
			_play(c, "slam", foot, t * 3.8, Vector2.ONE * _zoom * 0.55)
		"claw":
			var hit := start + reach * 0.58 + Vector2.UP * (ART.HAND_HEIGHT / 3.0) * _zoom
			_play(c, "claw", hit, t + 0.05, Vector2(-1.0 if e.left else 1.0, 1.0) * _zoom * 0.83)
			_play(c, "land", start, (t - 0.18) * 2.3, Vector2.ONE * _zoom * 0.42)


func _whip(c: CanvasItem, e: Dictionary) -> void:
	var t: float = e.time
	var side := 1 if e.left else -1
	if e.action == "whip":
		var start := _at(e.origin, Vector2(-55 * side, -50) * ART.OVERSEER.scale)
		var end := _at(e.target, Vector2(0, -17))
		var line := end - start
		# 原图的鞭尖在第 7 帧离手 76px，让它在判定帧抵达预警末端。
		_play(c, "whip", start, t + 0.22, Vector2(line.length() / 76.0, -side * _zoom), line.angle())
		return
	if t < 0.0:
		return
	var tip := _at(e.origin, Vector2(118 * side, -214) * ART.OVERSEER.scale)
	_play(c, "snap", tip, t * 1.5, Vector2.ONE * _zoom * 0.78)
	for point: Vector2 in e.points:
		var top := _at(point, Vector2.UP * ART.HAND_HEIGHT)
		_thread(c, tip, top, t / 0.75, -54 * _zoom, 0.63 * _zoom)
		_play(c, "bless", _at(point), (t - 0.38) * 2.7, Vector2.ONE * _zoom * 0.9)


func _seeds(c: CanvasItem, e: Dictionary) -> void:
	var t: float = e.time
	if t < 0.0:
		return
	var start := _at(e.origin, Vector2(-52 if e.left else 52, -63) * ART.GLEANER.scale)
	var q: float = t / e.flight
	for i: int in e.points.size():
		var target := _at(e.points[i])
		if q < 1.0:
			var trail := PackedVector2Array()
			for j in 9:
				var f := maxf(0, q - j * 0.014)
				trail.append(_curve(start, target, f, (-89 + (i-1) * 13) * _zoom))
			if q > 0.0:
				c.draw_polyline(trail, Color("#a06024ac"), 5 * _zoom)
				c.draw_polyline(trail, GRAIN, 2.7 * _zoom)
			_pixel_fx(c, SPARK, trail[0], 0, 0.61 * _zoom, Color(GRAIN, 0.55))
			_grain(c, trail[0], 7 * _zoom, q * 4 + i, Color("#ffea81"))
		else:
			_pixel_fx(c, SPARK, target, (t - e.flight) * 2.0, 0.7 * _zoom, GRAIN)
			if t < e.flight + SEED_RISE:
				_grain(c, target, 5 * _zoom, i)
	var age: float = t - e.flight - SEED_RISE
	var at := _at(e.target)
	# 三粒麦种共用一次落地破土，0.2 秒后与范围伤害同拍。
	_play(c, "land", at, age * 2.35, Vector2.ONE * _zoom * 0.95)
	_play(c, "wheat", at, (age + SEED_RISE) * 2.15, Vector2(0.88, 0.79) * _zoom)


func _furrow(c: CanvasItem, e: Dictionary) -> void:
	var t: float = e.time
	if t < -0.45 or t >= SEAL_RISE + SEAL_LIFE:
		return
	if t < 0.75:
		var left := _at(e.origin, Vector2(-112, 2) * ART.LORD_SCALE)
		var right := _at(e.origin, Vector2(59, 2) * ART.LORD_SCALE)
		var tip := left.lerp(right, smoothstep(-0.1, 0.1, t))
		var fade := 1.0 - smoothstep(0.31, 0.75, t)
		c.draw_line(left, tip, Color(INK, fade), 5 * _zoom)
		c.draw_line(left, tip, Color(GRAIN, fade), 2 * _zoom)
		_shine(c, tip, _zoom * (10 + sin(26 * t) * 3) * fade)
		if t >= 0.05 and t <= 0.50:
			for segment: Array in e.segments:
				var source := left if segment[0].x < segment[1].x else right
				_thread(c, source, _at(segment[0]), (t - 0.05) / 0.45, -12 * _zoom, _zoom * 0.73, GRAIN, false)
		return
	# 每个麦垄片段含 6 株麦穗，根部覆盖 124 源像素。仅投影两端，按各自长度铺满，
	# 保留中间的通路。两边从外向内发芽，伤害开始时完成生长，撤去前才下沉。
	var age := t - SEAL_RISE
	for segment: Array in e.segments:
		var start: Vector2 = segment[0]
		var end: Vector2 = segment[1]
		var count := maxi(1, roundi(start.distance_to(end) / 135.0))
		var a := _at(start)
		var step := (_at(end) - a) / float(count)
		for i in count:
			var f := (i + 0.5) / count
			var clock := maxf(0, age + 0.20 - f * 0.07) * 2.4
			if age > 0.0:
				clock = lerpf(0.48 - f * 0.168, 1.55, minf(age / 1.4, 1.0))
				if age > 1.4:
					clock += (age - 1.4) * 2.4
			var height := 1.10 if i % 2 == 0 else 0.98
			_play(c, "wheat", a + step * (i + 0.5), clock, Vector2(step.x / 124.0, height * _zoom))


# 按动作图集中的掌眼相对脚底坐标取锚点。反噬第 10 帧、收租第 29 帧分别失衡和握拳。
func _palm(c: CanvasItem, e: Dictionary, frame: int) -> void:
	var t: float = e.time
	# 掌眼位置沿用切帧前 442 像素高的原稿坐标。
	var unit := ART.LORD_HEIGHT / 442.0
	if e.action == "backlash":
		var hand := Vector2(149, -232)
		if frame >= 9 and frame < 14:
			hand = Vector2(150, -154)
		elif frame >= 4 and frame < 9:
			hand = Vector2(170, -335)
		elif frame >= 2 and frame < 17:
			hand = Vector2(124, -196)
		elif frame >= 17 and frame < 21:
			hand = Vector2(150, -225)
		var eye := _at(e.origin, hand * unit + Vector2.RIGHT * 5 * sin(PI * clampf(t / 0.45, 0, 1)))
		var broken := _at(e.target, Vector2.UP * ART.HAND_HEIGHT * 0.46)
		_play(c, "break", broken, (t + 0.4) * 1.65, Vector2.ONE * _zoom * 0.67)
		_thread(c, broken, eye, (t + 0.4) / 0.4, -51 * _zoom, _zoom, RED)
		_play(c, "break", eye, t, Vector2.ONE * _zoom)
		return
	var hand := Vector2(150, -242)
	if frame >= 5 and frame < 14:
		hand = Vector2(200, -240)
	elif frame >= 14 and frame < 28:
		hand = Vector2(148, -230)
	elif frame >= 28 and frame < 33:
		hand = Vector2(148, -247)
	elif frame >= 33 and frame < 40:
		hand = Vector2(65, -187)
	elif frame >= 40 and frame < 45:
		hand = Vector2(137, -239)
	var eye := _at(e.origin, hand * unit)
	if t < 0:
		_play(c, "charge", eye, t + 1.4, Vector2.ONE * _zoom)
	for i: int in e.points.size():
		var foot := _at(e.points[i])
		var age := t + 0.7
		var start := foot + Vector2.UP * (ART.HAND_HEIGHT * 0.25) * _zoom
		_play(c, "bless", foot, (age + 0.42) * 2.6, Vector2.ONE * _zoom * 0.91)
		var stained:=i<int(e.get("stained",0))
		_thread(c,start,eye,age/0.7,(-60 if i%2==0 else 25)*_zoom,_zoom,Color("66ffda") if stained else GRAIN)
		if stained and t>=0.0: _play(c,"break",eye,t,Vector2.ONE*_zoom*0.7)
	if not e.points.is_empty():
		_play(c, "snap", eye, t, Vector2.ONE * _zoom * 0.85)


func _shield(c: CanvasItem, at: Vector2, clock: float) -> void:
	var eye := _at(at, Vector2(0, -90) * ART.LORD_SCALE)
	var size := _at(at, Vector2(117, -90) * ART.LORD_SCALE).distance_to(eye) / 29.0
	_play(c, "ward", eye, fposmod(clock, 2.4), Vector2.ONE * size, 0, 0.74)


static func _noise(index: int) -> float:
	return fposmod(sin(index * 413.79 + 0.3) * 45674.32, 1.0)


static func _pixel_fx(c: CanvasItem, sheet: Texture2D, at: Vector2, t: float, size: float, tint: Color) -> void:
	if t < 0.0 or t >= 1.0:
		return
	var frame := floori(t * 24)
	var cell := sheet.get_size() / Vector2(6, 4)
	var src := Rect2(Vector2(frame % 6, floori(frame / 6.0)) * cell, cell)
	var pivot := Vector2(0.36, 0.5)
	var extent := cell * size
	c.draw_texture_rect_region(sheet, Rect2((at - pivot * extent).round(), extent), src, tint)


static func _shine(c: CanvasItem, at: Vector2, size: float, tint: Color = LIGHT) -> void:
	if size < 1.0:
		return
	var x := Vector2.RIGHT * size * 0.74
	var y := Vector2.DOWN * size
	var d := Vector2.ONE * size * 0.15
	var e := Vector2(d.x, -d.y)
	c.draw_colored_polygon(PackedVector2Array([at-y, at+e, at+x, at+d, at+y, at-e, at-x, at-d]), tint)


static func _grain(c: CanvasItem, at: Vector2, size: float, angle: float, tint: Color = GRAIN) -> void:
	if size < 0.9:
		return
	var tip := Vector2.from_angle(angle - PI * 0.5) * size
	var side := tip.orthogonal() * 0.54
	var shape := PackedVector2Array([at + tip, at + side, at - tip, at - side])
	c.draw_colored_polygon(shape, tint)
	if size > 2.4:
		shape.append(shape[0])
		c.draw_polyline(shape, Color(ROOT, tint.a), 1.0)
		c.draw_line(at, at + tip * 0.62, Color(LIGHT, tint.a), 1.0)


static func _curve(start: Vector2, end: Vector2, t: float, bend: float) -> Vector2:
	return start.lerp(end, t) + Vector2.DOWN * (4.0 * bend * t * (1.0 - t))


static func _thread(c: CanvasItem, start: Vector2, end: Vector2, t: float, bend: float,
		size: float, tint: Color = GRAIN, grains := true) -> void:
	if t < 0.0 or t > 1.0:
		return
	var points := PackedVector2Array()
	var head := minf(1.0, t * 1.72)
	var tail := maxf(0.0, t * 1.72 - 0.72)
	for i in 21:
		points.append(_curve(start, end, lerpf(tail, head, i / 20.0), bend))
	if head > tail:
		var alpha := 0.21 + 0.76 * sin(t * PI)
		c.draw_polyline(points, Color(INK, alpha * 0.8), 5.0 * size)
		c.draw_polyline(points, Color(tint, alpha), 3.2 * size)
		c.draw_polyline(points, Color(LIGHT, alpha), 1.25 * size)
	if grains:
		for i in 12:
			var f := t * 1.69 - i * 0.06
			if f > 0.0 and f < 1.0:
				var drift := Vector2(sin(i * 91), cos(i + 5 * f)) * sin(f * PI) * 12.0 * size
				_grain(c, _curve(start, end, f, bend) + drift, (3 + _noise(i) * 4) * size, f - 1.7, tint)
	_shine(c, points[-1], size * 10)
