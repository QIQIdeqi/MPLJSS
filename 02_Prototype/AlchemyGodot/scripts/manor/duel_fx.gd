extends RefCounted
## Health-gate presentation only. The warning, floor, actor and HUD all read
## the same duel. No extra collision, clocks, load-time images or simulation.
const HAZARD := preload("res://scripts/fx/hazard_ground_ink.gd")
const YELLOW := Color("#ffce32")
const BLUE := Color("#40b7ff")
const HOT := Color("#ff4d32")
const CREAM := Color("#fff5cc")
const INK := Color("#21121f")


static func hue(id: int) -> Color:
	return YELLOW if id == 0 else BLUE


static func _text(c: CanvasItem, center: Vector2, words: String, color: Color,
		size_px := 15, width := 160.0, face: Font = null) -> void:
	if not face:
		face = ThemeDB.fallback_font
	var baseline := (center + Vector2(-width * 0.5, size_px * 0.38)).round()
	c.draw_string_outline(face, baseline, words, HORIZONTAL_ALIGNMENT_CENTER, width, size_px, 5, Color(INK, color.a))
	c.draw_string(face, baseline, words, HORIZONTAL_ALIGNMENT_CENTER, width, size_px, color)


static func _halo(c: CanvasItem, at: Vector2, tint: Color, radius: float, strength: float) -> void:
	for i in 5:
		c.draw_circle(at, radius * (1.0 - i * 0.16), Color(tint, 0.072 * strength))


static func _badge(c: CanvasItem, at: Vector2, id: int, r: float) -> void:
	# Shape as well as colour: a sun for gold, a diamond for blue.
	var color := hue(id)
	if id == 0:
		c.draw_circle(at, r + 1.7, INK)
		c.draw_circle(at, r, color)
		c.draw_circle(at, r * 0.48, CREAM)
	else:
		var points := PackedVector2Array([at + Vector2.UP * r * 1.38, at + Vector2.RIGHT * r,
				at + Vector2.DOWN * r * 1.38, at + Vector2.LEFT * r, at + Vector2.UP * r * 1.38])
		c.draw_colored_polygon(points.slice(0, 4), color)
		c.draw_polyline(points, INK, 3.7, true)
		c.draw_polyline(points, Color("#a8edff"), 1.3, true)


static func hud(panel: Control, face: Font, duel) -> void:
	var tint := hue(duel.color_id)
	var writing := tint.lightened(0.33)
	var left := "黄穗" if duel.color_id == 0 else "蓝穗"
	var right := ""
	var right_ink := CREAM
	var p := clampf(duel.elapsed / maxf(duel.duration, 0.001), 0.0, 1.0)
	var remain := maxf(0.0, duel.duration - duel.elapsed)
	if duel.invulnerable:
		left += " · 无敌"
	if duel.enraged:
		right_ink = Color("#ff997c")
	match duel.phase:
		"enter":
			right = "亲自收租"
		"track", "lock":
			right = "狂暴 · " if duel.enraged else ""
			right += "瞄准" if duel.phase == "track" else "锁定"
		"swap":
			right = "换至北侧" if duel.player_side > 0 else "换至南侧"
			right_ink = Color("#ffe1a4")
		"rush":
			right = "狂暴 · 冲锋" if duel.enraged else "冲锋"
		"frenzy":
			right = "狂暴  %.1fs" % (ceilf(remain * 10.0) * 0.1)
			tint = HOT
		"stun":
			left = "可攻击"
			writing = CREAM
			right = "眩晕  %.1fs" % (ceilf(remain * 10.0) * 0.1)
			tint = CREAM
	if duel.center_miss and duel.phase in ["track", "lock", "rush"]:
		if duel.enraged:
			right = "狂暴·全场预警" if duel.phase == "track" else "狂暴·全场横扫"
		else:
			var which := "南" if duel.player_side > 0 else "北"
			right = which + ("侧预警" if duel.phase == "track" else "侧扫场")
		right_ink = Color("#ff9474")
	if duel.phase != "stun":
		_badge(panel, Vector2(28, 23), duel.color_id, 5.6)
	_text(panel, Vector2(81, 22), left, writing, 15, 105, face)
	_text(panel, Vector2(310, 20), right, right_ink, 15, 120, face)
	if duel.phase == "stun" or duel.phase == "frenzy":
		p = 1.0 - p
	if duel.phase == "lock" or duel.phase == "rush":
		p = 1.0
		tint = HOT
	panel.draw_rect(Rect2(260, 31, 100, 4), INK)
	if p > 0.0:
		panel.draw_rect(Rect2(260, 31, 100 * p, 4), tint)


## Project the real bounds once in floor space, never a screen-space rectangle.
## Before lock the tint is a prediction and disappears if the sight touches an ear.
## Swap begins with one impact; the travelling light afterwards only conveys motion.
static func _floor_warning(c: CanvasItem, d, clock: float) -> void:
	if d.full_hit_fx > 0.0:
		var v := clampf(d.full_hit_fx / 0.38, 0.0, 1.0)
		c.draw_rect(d.bounds, Color("#ffb361", 0.35 * v * v))
		c.draw_rect(d.bounds.grow(-3.0), Color(CREAM, v), 6.0)
	var swapping: bool = d.phase == "swap"
	if not swapping and (not d.center_miss or d.phase not in ["track", "lock", "rush"]):
		return
	var side: float = 1.0 if d.enraged else d.player_side
	var half: Vector2 = d.bounds.size * 0.5
	var locked: bool = d.phase != "track"
	var flash := 1.0 - smoothstep(0.0, 0.27, d.elapsed) if swapping else 0.0
	var fade := 1.0 - smoothstep(0.16, 0.83, d.elapsed) if swapping else 1.0
	var pulse := 0.5 + 0.5 * sin(clock * (10.0 if locked else 5.0))
	var tint := Color("#f5362d") if locked else Color("#e84824")
	var amount := 0.10 + pulse * 0.05
	if locked:
		amount = (0.27 + pulse * 0.07 + flash * 0.20) * fade
	c.draw_set_transform(d.bounds.get_center(), 0.0, Vector2(1, side))
	var area := Rect2(-half.x, 0.0, half.x * 2.0, half.y)
	if d.enraged:
		area = Rect2(-half, d.bounds.size)
	if fade > 0.0:
		c.draw_rect(area, Color(tint, amount))
		c.draw_rect(area.grow(-2.5), Color(tint.lightened(0.28), (0.92 if locked else 0.56) * fade), 4.0 if locked else 2.0)
		# Diagonal warning stripes terminate exactly at the playable rectangle.
		var spacing := 39.0 if locked else 55.0
		var advance := 0.0 if swapping else fposmod(clock * 26.0, spacing)
		for i in ceili((area.size.x + area.size.y) / spacing) + 1:
			var x := -half.x - area.size.y + spacing * i + advance
			var a := maxf(-half.x - x, 0.0)
			var b := minf(area.size.y, half.x - x)
			if b > a:
				c.draw_line(Vector2(x+a, area.position.y+a), Vector2(x+b, area.position.y+b),
						Color("#ff8360", amount * 0.64), 5.0 if locked else 3.0)
		if flash > 0.0:
			c.draw_rect(area, Color("#ffd48a", 0.24 * flash))
	if swapping:
		var u := smoothstep(0.01, d.duration, d.elapsed)
		var alpha := sin(PI * u)
		# Sweep from the hit side, cross the midline, dissipate on the receiving side.
		var y := lerpf(half.y * 0.82, -half.y * 0.74, u)
		for i in range(-5,6):
			var x := half.x * i / 5.6
			for j in 2:
				var pos := Vector2(x, y + 16.0 * j)
				var row := PackedVector2Array([pos+Vector2(-11,8),pos,pos+Vector2(11,8)])
				c.draw_polyline(row, Color(INK, alpha), 6.0)
				c.draw_polyline(row, Color(CREAM, alpha), 3.0)
	c.draw_set_transform(Vector2.ZERO)


static func ground(c: CanvasItem, duel, boss_at: Vector2, clock: float, fan: Callable) -> void:
	if duel.phase == "frenzy" and duel.attack_time >= -duel.attack_warning and duel.attack_time < 0:
		fan.call(c, duel.attack_origin, duel.attack_aim, duel.attack_radius, duel.attack_half,
				1.0 + duel.attack_time / maxf(0.001, duel.attack_warning))
	if duel.phase in ["frenzy","stun"]:
		return
	var p := 1.0
	if duel.phase == "enter":
		p = smoothstep(1.1, 1.45, duel.elapsed)
	if p <= 0.0:
		return
	var side := float(duel.player_side)
	if duel.phase == "swap":
		side = -side
	var mid := Vector2(duel.bounds.get_center().x, duel.line_y)
	if duel.phase == "enter":
		mid.y = lerpf(duel.bounds.position.y - 30.0,duel.line_y,smoothstep(1.15,2.68,duel.elapsed))
	_floor_warning(c, duel, clock)
	if duel.line_active():
		# The lone retry ear has a ground ring, but no divider or arrows.
		var edge: Vector2 = Vector2.RIGHT * duel.bounds.size.x * 0.5 * p
		c.draw_line(mid-edge, mid+edge, Color("#421d24"), 4.6)
		c.draw_line(mid-edge, mid+edge, Color("#ffce70"), 1.9)
		for i in range(-5, 6):
			var loc := mid + edge * (i * 0.18)
			c.draw_polyline(PackedVector2Array([loc + Vector2(-5,6*side), loc + Vector2(0,10*side), loc + Vector2(5,6*side)]), Color("#f5a65a"), 1.8)
	for sprout: Dictionary in duel.grains:
		var tint := hue(sprout.color_id)
		var radius: float = duel.grain_radius
		var at: Vector2 = sprout.at
		c.draw_circle(at, radius, Color(tint, 0.20))
		c.draw_circle(at, radius, INK, false, 4.0)
		c.draw_circle(at, radius, tint, false, 2.0)
		c.draw_circle(at, radius * (0.77 + 0.10 * sin(clock*6)), Color(tint, 0.54), false, 1.7)
	if duel.line_active() and duel.bounce_fx > 0:
		var bounce: Vector2 = duel.bounce_at
		var v := clampf(duel.bounce_fx / 0.4, 0.0, 1.0)
		c.draw_line(bounce - Vector2.RIGHT * 58, bounce + Vector2.RIGHT * 58, Color(CREAM, v), 5.0)
		for i in 3:
			var a := bounce + Vector2(0, side * (18 * i + 52 * (1.0 - v)))
			c.draw_polyline(PackedVector2Array([a+Vector2(-15,0),a+Vector2(0,10*side),a+Vector2(15,0)]),Color(YELLOW,v),3)
	if duel.phase in ["track", "lock", "rush"]:
		var start: Vector2 = boss_at if duel.phase == "rush" else duel.origin
		var target: Vector2 = duel.path_end()
		# Keep the player's bearing past the contact without claiming it deals damage.
		if target.distance_squared_to(duel.target) > 0.01:
			c.draw_dashed_line(target, duel.target, Color("#ffedbcac"), 2.2, 9.0)
		var frozen: bool = duel.phase != "track"
		if duel.has_turn and not duel.past_turn:
			# A shallow angle may hit a side wall first. The second leg is
			# dangerous too, but only the true endpoint gets a lock reticle.
			_path(c, start, duel.turn, duel.contact_radius(), frozen, clock, false)
			start = duel.turn
		_path(c, start, target, duel.contact_radius(), frozen, clock)


static func _path(c: CanvasItem, start: Vector2, end: Vector2, radius: float, locked: bool, clock: float, cap := true) -> void:
	# Centre every polygon about zero. The remote Wilds gates can sit tens
	# of thousands of units from the origin, where tiny arrowheads lose precision.
	var delta := end - start
	var length := delta.length()
	var tint := HOT if locked else Color("#ffab59")
	c.draw_set_transform(start)
	var path := HAZARD.capsule(Vector2.ZERO, delta, radius)
	c.draw_colored_polygon(path, Color("#e93b237e") if locked else Color("#e16c383d"))
	path.append(path[0])
	c.draw_polyline(path, INK, 5)
	c.draw_polyline(path, tint, 2.5)
	if length > 2:
		c.draw_line(Vector2.ZERO, delta, Color(CREAM, 0.85 if locked else 0.48), 1.5)
		var tangent := delta.normalized()
		var w := tangent.orthogonal() * minf(11, radius * 0.6)
		var shift := 0.0 if locked else fposmod(clock * 55, 49.0)
		for i in ceili(length / 49.0):
			var dist := shift + 49.0 * i
			if dist < 19.0 or dist > length - 15.0:
				continue
			var tip := tangent * dist
			var a := tip - tangent * 11
			c.draw_polyline(PackedVector2Array([a+w,tip,a-w]), CREAM, 3.0)
	if cap:
		c.draw_circle(delta, radius * 0.72, CREAM, false, 1.8)
	c.draw_set_transform(Vector2.ZERO)


# The interactive grains keep the sun/diamond read at every zoom. A faceted
# husk catches light on one side and falls into amber / cobalt on the other.
static func _ear(c: CanvasItem, at: Vector2, id: int, k: float, t: float) -> void:
	var tint := hue(id)
	var amber := id == 0
	var core := Color("#fffad2") if amber else Color("#d9ffff")
	var middle := Color("#fff06e") if amber else Color("#78e6ff")
	var underside := Color("#d97612") if amber else Color("#2255b4")
	var phase := t * 3.1 + at.x * 0.002
	var p := at - Vector2(0, 33 * k + 1.45 * sin(phase))
	_halo(c, p, tint, 48 * k, 1.47)
	_halo(c, at, tint, 25 * k, 1.23)
	c.draw_set_transform(p, 0.058 * sin(phase), Vector2.ONE * k)
	for i in 5:
		var u := fposmod(t * 0.69 + i * 0.211, 1.0)
		var pos := Vector2((22 + 5 * sin(i * 2.7 + t)) * (-1 if i % 2 else 1), 22 - 62 * u)
		c.draw_rect(Rect2(pos.round(),Vector2.ONE * 2.3), Color(middle,sin(u*PI)))
	c.draw_line(Vector2(0,-19),Vector2(0,31),INK,7.0)
	c.draw_line(Vector2(0,-19),Vector2(0,31),tint,4.0)
	c.draw_line(Vector2(-1,-13),Vector2(-1,30),core,1.3)
	for i in 3:
		for side: float in [-1.0,1.0]:
			var yy := 16.0 - i * 12
			var hull := PackedVector2Array([Vector2(0,yy),Vector2(8*side,yy-1),Vector2(14*side,yy-7),
					Vector2(16*side,yy-17),Vector2(6*side,yy-14),Vector2(0,yy-7)])
			var tip := hull[3]
			var awn := tip + Vector2(3*side,-5-i)
			c.draw_line(tip,awn,Color(INK,0.93),2.7)
			c.draw_line(tip,awn,core,1.1)
			c.draw_colored_polygon(hull,underside)
			var ridge := Vector2(8*side,yy-8)
			c.draw_colored_polygon(PackedVector2Array([hull[0],ridge,tip,hull[4],hull[5]]),middle)
			c.draw_colored_polygon(PackedVector2Array([hull[0],hull[1],hull[2],tip,ridge]),tint)
			c.draw_line(hull[1],hull[2],underside,3.9)
			c.draw_polyline(PackedVector2Array([hull[5],hull[4],tip]),core,3.9)
			hull.append(hull[0])
			c.draw_polyline(hull,INK,2.1,true)
			c.draw_line(ridge,tip-Vector2(2*side,-2),core,1.1,true)
	_badge(c, Vector2(0,-25), id, 6.6)
	c.draw_set_transform(Vector2.ZERO)


static func foreground(c: CanvasItem, d, boss_at: Vector2, clock: float, fx) -> void:
	var foot: Vector2 = fx._at(boss_at)
	var k := clampf(foot.distance_to(fx._at(boss_at,Vector2(50,0))) / 50.0, 0.38, 2.25)
	var screen := c.get_viewport_rect().grow(-18.0)
	for sprout: Dictionary in d.grains:
		var point: Vector2 = fx._at(sprout.at)
		var scale := clampf(point.distance_to(fx._at(sprout.at,Vector2(50,0))) / 50.0, 0.76, 1.52)
		if screen.has_point(point):
			_ear(c, point, sprout.color_id, scale, clock)
		else:
			var edge := point.clamp(screen.position + Vector2(16,65), screen.end - Vector2(16,98))
			_badge(c, edge, sprout.color_id, 8)
			var dir := edge.direction_to(point)
			c.draw_line(edge+dir*9,edge+dir*15,hue(sprout.color_id),3.0)
	if d.line_active() and d.bounce_fx > 0:
		var a: Vector2 = fx._at(d.bounce_at)
		var v := clampf(d.bounce_fx / 0.4, 0.0, 1.0)
		_text(c,a + Vector2(44, -25 - 20*(1-v)), "弹回", Color(CREAM, v))
	var tint := hue(d.color_id)
	if d.full_hit_fx > 0.0:
		var flash := smoothstep(0.0, 0.20, d.full_hit_fx)
		_text(c, screen.get_center() + Vector2(0, -screen.size.y * 0.22), "全场横扫", Color(CREAM, flash), 19)
	if d.phase == "swap":
		var fraction := clampf(d.elapsed / d.duration, 0.0, 1.0)
		var next := "北侧" if d.player_side > 0 else "南侧"
		var marker := "扫场" if fraction < 0.23 else "换至" + next
		var strength := 1.0 - smoothstep(0.78, 1.0, fraction)
		var pos := screen.get_center() + Vector2(0, -screen.size.y * 0.22)
		_text(c, pos, marker, Color(CREAM, strength), 19)
		if fraction < 0.24:
			_burst(c, foot, maxf(0.0, 0.4 - d.elapsed * 1.52), HOT, k, fx)
	if not screen.has_point(foot):
		if d.phase == "stun":
			return
		var edge := foot.clamp(screen.position + Vector2(52,71), screen.end - Vector2(52,105))
		_text(c, edge, "庄园主", tint.lightened(0.3))
		_badge(c, edge - Vector2(0,20), d.color_id, 7)
		return
	var center: Vector2 = fx._at(boss_at,Vector2(0,-51))
	var above: Vector2 = fx._at(boss_at,Vector2(0,-117))
	if above.y < 95.0:
		above = center + Vector2(58.0*k, -5.0*k)
	if d.phase == "enter":
		var eye: Vector2 = fx._at(boss_at,Vector2(35,-36))
		var light := smoothstep(2.02,2.38,d.elapsed) * (1.0 - smoothstep(2.40,2.6,d.elapsed))
		if light > 0:
			_halo(c,eye,tint,55*k,light)
			fx._shine(c,eye,23*k*light,CREAM)
	if d.phase == "stun":
		for i in 3:
			var a := (clock * 4.9 + i * TAU / 3)
			fx._shine(c, above + Vector2(21*cos(a),7*sin(a))*k, maxf(6.0, 9*k), YELLOW)
		if d.stun_fx > 0.0:
			_burst(c, center, d.stun_fx, tint, k, fx)
		return
	if d.phase == "enter" and d.elapsed < 2.40:
		return
	if d.enraged:
		# Isolate red on the outside only. The palm and the emblem stay blue/yellow.
		for side in [-1,1]:
			for i in 3:
				var tail := PackedVector2Array()
				for j in 7:
					var u := j/6.0
					tail.append(foot + Vector2(side*(43+6*i+u*16+7*u*sin(13*clock+j+i)), -10-u*(74+i*10+14*sin(11*clock+i))) * k)
				c.draw_polyline(tail,Color(HOT,0.68),3.6*k,true)
				c.draw_polyline(tail,Color("#ffa444d4"),1.35*k,true)
		if d.phase == "frenzy" and d.attack_time >= 0.0 and d.attack_time <= 0.25:
			_sweep(c, d, fx, k)
	_halo(c,center,tint,62*k,0.66)
	for i in 14:
		var u := fposmod(clock*0.82 + i*0.236, 1.0)
		var spot := foot + Vector2((48+0.64*i)*cos(i*2.117+clock*0.76),-u*109)*k
		c.draw_circle(spot,maxf(1.1,2.45*k),Color(tint,sin(u*PI)))
	_badge(c, above, d.color_id, clampf(k*9.0,7.0,13.0))
	if d.phase in ["track","lock"]:
		var palm: Vector2 = fx._at(boss_at,Vector2(35,-54))
		_halo(c,palm,tint,36*k,1.08)
		fx._shine(c,palm,(10+sin(clock*16)*3)*k,CREAM)
	if d.phase == "lock":
		var label: Vector2 = fx._at(d.target)
		if screen.has_point(label) and label.y >= 75.0 and label.y < screen.end.y - 118:
			_text(c,label + Vector2(0,34),"锁定",Color("#ffce91"))
	if d.block_fx > 0.0:
		_text(c, center + Vector2(67*k,-21*k),"无敌",CREAM,14)
	if d.miss_fx > 0.0 and d.phase != "swap":
		_burst(c, foot, d.miss_fx, HOT, k, fx)


static func _burst(c: CanvasItem, at: Vector2, left: float, color: Color, k: float, fx) -> void:
	var p := clampf(1.0-left/0.4,0.0,1.0)
	for i in 20:
		var theta := i * 2.63
		var f := Vector2(cos(theta),sin(theta))
		var tip := at + f * (13+66*p) * k
		c.draw_line(tip,tip+f*13*k,Color(color,1.0-p),2.8*k,true)
	fx._shine(c,at,38*(1.0-p)*k,CREAM)


static func _sweep(c: CanvasItem, d, fx, k: float) -> void:
	var p := clampf(d.attack_time / 0.25, 0, 1)
	var arc := PackedVector2Array()
	for i in 31:
		var angle := lerpf(d.attack_half,-d.attack_half, float(i)*minf(1.0,p*2.15)/30.0)
		arc.append(fx._at(d.attack_origin + d.attack_aim.rotated(angle) * d.attack_radius))
	if p > 0.0:
		c.draw_polyline(arc,Color(HOT,1.0-p),maxf(3.0,19*k),true)
		c.draw_polyline(arc,Color(CREAM,1.0-p),maxf(1.0,5*k),true)
