extends RefCounted
## 单次施放的有限状态机。每步只向前推进一拍，不接受跳转地址、回调或嵌套施法。
const T := preload("res://scripts/ai_alchemy/combat/targets.gd")
const MAX_LIFE := 8.0
const WINDUP := 0.14
const ORBS := 3
var owner
var field
var epoch: int
var _slot: Dictionary
var s: Dictionary
var plan: Dictionary
var phase := "wind"
var age := 0.0
var elapsed := 0.0
var origin: Vector2
var center: Vector2
var initial: Dictionary
var leg: Dictionary
var travel := {}
var _distance := 0.0
var _max_distance := 0.0
var _pulse := 0
var _contacts := 0
var _receipts := 0
var _seen := {}
var _control := 0
var _first := {}
var _first_at := Vector2.ZERO
var _burn := {}
var _snapshot := []
var _swept := {}
var _sweep_share := 0.0
var _sweep_left := 0.0
var _next_sample := 0.09
var _last_sweep := 0.0
var _footprint := Vector2.INF
var _total := 0.0
var _dosed := false
var _end := Vector2.ZERO

func start(host, slot: Dictionary, at: Vector2, target: Dictionary) -> bool:
	owner = host
	field = owner.field
	epoch = host.epoch
	_slot = slot
	s = slot.spec
	plan = slot.program
	origin = at
	initial = target
	center = at if initial.is_empty() else Vector2(initial.body.position)
	if plan.cast in ["field","sigil"] and not field.ground_effect_reaches(origin,center):
		return false
	if plan.cast == "beam":
		_end = field._clip_skill_width(origin,origin + origin.direction_to(center) * plan.reach_px,plan.radius_px * 2.0)
		if _end.distance_to(origin) + 1 < center.distance_to(origin):
			return false
	owner.fx.emit_event(s,"cast",origin,center,WINDUP+0.06)
	return true

func stop() -> void:
	travel.finished = true
	phase = "done"
	_burn.clear()
	_snapshot.clear()

func live() -> bool:
	return phase != "done" and owner.epoch == epoch and owner.running()

func _next(step: String) -> void:
	phase = step
	elapsed = 0.0

func advance(delta: float) -> bool:
	age += delta
	elapsed += delta
	if not live() or age > MAX_LIFE:
		stop()
		return true
	match phase:
		"wind":
			if elapsed >= WINDUP:
				_launch()
		"flight": _flight(delta)
		"next_leg":
			if elapsed >= 0.10:
				_continue_flight()
		"pulse": _zone()
		"seal":
			if elapsed >= s.duration:
				owner.fx.emit_event(s,"burst",center,center,0.25,plan.radius_px)
				_wave(T.area(field,center,plan.radius_px,T.MAX_POOL),plan.per_wave,center)
				_finish_main()
		"sweep": _sweep()
		"tail":
			if elapsed >= 0.20:
				_tail()
		"return":
			if elapsed >= 0.22:
				_wave(T.line(field,_first_at,_end,14,T.MAX_POOL),plan.tail_power,_first_at,true)
				_finish_tail()
		"burn":
			if elapsed >= 0.4:
				_embers()
	return phase == "done"

func _launch() -> void:
	match plan.cast:
		"bolt","chain":
			if not T.current(field,initial):
				initial = T.choose(field,origin,plan.reach_px,plan.select)
				if initial.is_empty():
					_slot.left = 0.2
					stop()
					return
			_fire(origin,initial,plan.reach_px)
		"beam","fan":
			var fan: bool = plan.cast == "fan"
			if fan:
				_end = origin + origin.direction_to(center) * plan.reach_px
			owner.fx.emit_event(s,plan.cast,origin,_end,0.22,plan.radius_px)
			_wave(T.line(field,origin,_end,plan.radius_px,T.MAX_POOL,fan),plan.per_wave,origin)
			_finish_main()
		"sigil":
			owner.fx.emit_event(s,"sigil",origin,center,s.duration,plan.radius_px)
			_next("seal")
		"field","trail","ward":
			if plan.cast != "field":
				center = origin
			if plan.cast != "trail":
				owner.fx.emit_event(s,"zone",origin,center,s.duration,plan.radius_px)
			_next("pulse")
		"ring","orbit":
			center = origin
			travel = {"pos":origin,"finished":false}
			owner.fx.emit_event(s,plan.cast,origin,origin,s.duration,plan.radius_px,
				{"count":ORBS,"turns":1.0,"phase":0.0,"state":travel})
			# 接触候选每隔 0.09 秒重查。首轮分母锁定，后续进入者仍共用整招额度。
			_refresh_sweep()
			_sweep_share = plan.per_wave / clampi(_snapshot.size(),1,3)
			_sweep_left = plan.per_wave * maxf(1,float(s.targets)/3.0)
			_next("sweep")
		_: stop()

func _refresh_sweep() -> void:
	_snapshot.clear()
	var orbit: bool = plan.cast == "orbit"
	var radius: float = plan.radius_px + (24.0 if orbit else 0.0)
	for t: Dictionary in T.area(field,center,radius,T.MAX_POOL):
		if _swept.has(t.id):
			continue
		if orbit and absf(center.distance_to(t.body.position)-plan.radius_px)>24.0:
			continue
		_snapshot.append(t)
		if _snapshot.size()>=s.targets-_swept.size():
			break

func _sweep() -> void:
	var progress := minf(1.0,elapsed/s.duration)
	var orbit: bool = plan.cast=="orbit"
	var previous := center
	if orbit:
		center=field.player.position
		travel.pos=center
		# 越过裂谷的闪避、传送不在二者之间补碰撞。
		if center.distance_to(previous)>56.0 or not T.clear_path(field,previous,center):
			previous=center
	if elapsed>=_next_sample and _swept.size()<s.targets and _sweep_left>0.001:
		_refresh_sweep()
		_next_sample=elapsed+0.09
	for t: Dictionary in _snapshot:
		if _sweep_left<=0.001 or _swept.size()>=s.targets:
			break
		if _swept.has(t.id) or not T.current(field,t):
			continue
		var pos: Vector2 = t.body.position
		var distance := center.distance_to(pos)
		var crossed: bool = distance<=plan.radius_px*progress and distance>=plan.radius_px*_last_sweep-18.0
		if orbit:
			crossed = false
			for i in ORBS:
				var phase_offset := float(i)/ORBS
				var a: Vector2 = previous + Vector2.from_angle(TAU*(_last_sweep+phase_offset))*plan.radius_px
				var b: Vector2 = center + Vector2.from_angle(TAU*(progress+phase_offset))*plan.radius_px
				var contact := Geometry2D.get_closest_point_to_segment(pos,a,b)
				if pos.distance_squared_to(contact)<=24.0*24.0:
					crossed=true
					break
		if crossed and T.clear_path(field,center,pos) and field.ground_effect_reaches(center,pos):
			_swept[t.id]=true
			var share:=minf(_sweep_share,_sweep_left)
			_sweep_left-=share
			_contact(t,share,center)
			if not live():
				return
	_last_sweep=progress
	if progress>=1:
		travel.finished=true
		_finish_main()

func _zone() -> void:
	var step: float = s.duration / plan.pulses
	if elapsed + 0.00001 < step:
		return
	elapsed -= step
	_pulse += 1
	if plan.cast == "ward":
		var at: Vector2 = field.player.position
		if at.distance_to(center) <= plan.radius_px and field.ground_effect_reaches(center,at) and T.clear_path(field,center,at):
			owner.heal(s,s.heal / plan.pulses)
	elif plan.cast == "trail":
		# 每次脉动新留一印，上一印再结算一次。重叠区去重，绝不把两枚脚印当成两次施法。
		center = field.player.position
		var life := 0.35 if _pulse>=plan.pulses else step+0.14
		owner.fx.emit_event(s,"trail",center,center,life,plan.radius_px)
		var here := T.area(field,center,plan.radius_px,T.MAX_POOL)
		if _footprint.is_finite():
			var seen := {}
			for t: Dictionary in here:
				seen[t.id]=true
			for t: Dictionary in T.area(field,_footprint,plan.radius_px,T.MAX_POOL):
				if not seen.has(t.id) and here.size()<T.MAX_POOL:
					here.append(t)
		_footprint=center
		_wave(here,plan.per_wave,center)
	else:
		_wave(T.area(field,center,plan.radius_px,T.MAX_POOL),plan.per_wave,center)
	if _pulse >= plan.pulses:
		_finish_main()

func _fire(at: Vector2, target: Dictionary, reach: float) -> void:
	if not T.current(field,target):
		_finish_main()
		return
	leg = target
	_distance = 0.0
	_max_distance = reach
	travel = {"pos":at,"finished":false}
	owner.fx.emit_event(s,"flight",at,target.body.position,reach / s.speed + 0.12,0.0,{"state":travel})
	_next("flight")

func _flight(delta: float) -> void:
	if not T.current(field,leg):
		travel.finished = true
		_finish_main()
		return
	var at: Vector2 = travel.pos
	var actual: Vector2 = leg.body.position
	var next := at.move_toward(actual,minf(delta*s.speed,_max_distance-_distance))
	var clipped: Vector2 = field._clip_combo_segment(at,next)
	_distance += at.distance_to(clipped)
	travel.pos = clipped
	if clipped.distance_squared_to(next) > 0.1:
		travel.finished = true
		_finish_main()
		return
	if actual.distance_to(clipped) <= T.HIT_RADIUS and T.clear_path(field,clipped,actual):
		travel.finished = true
		center = actual
		_pulse += 1
		var landed := _contact(leg,plan.per_wave,origin)
		if not live():
			return
		if landed and _pulse < plan.pulses:
			_next("next_leg")
		else:
			_finish_main()
	elif _distance >= _max_distance - 0.01:
		travel.finished = true
		_finish_main()

func _continue_flight() -> void:
	if plan.cast == "bolt":
		_fire(origin,initial,plan.reach_px)
		return
	var target := T.choose(field,center,plan.radius_px,"nearest",_seen,s.targets,leg.id)
	_fire(center,target,plan.radius_px)

func _wave(list: Array, total: float, at: Vector2, tail := false) -> void:
	# 先按整招目标余量取快照，再按有效命中数分摊，后续脉冲不能被未登记的新敌挤掉。
	# 在密集的同时受击候选中优先兑现玩家选择的精英、弱敌等主目标。
	if not tail and not initial.is_empty():
		for i in list.size():
			if list[i].id == initial.id:
				if i > 0:
					list.push_front(list.pop_at(i))
				break
	var eligible: Array = []
	var room: int = s.targets - _seen.size()
	var limit: int = mini(s.targets,3) if tail else s.targets
	for t: Dictionary in list:
		if not _seen.has(t.id):
			if room <= 0:
				continue
			room -= 1
		eligible.append(t)
		if eligible.size() == limit:
			break
	var share := total / clampi(eligible.size(),1,3)
	for target: Dictionary in eligible:
		_contact(target,share,at,tail)
		if not live():
			return

func _contact(t: Dictionary, base: float, at: Vector2, tail := false) -> bool:
	if not live() or _receipts >= plan.receipts or _contacts >= plan.contacts or not T.current(field,t):
		return false
	# 整次施放限制不同目标总数。真实伤害、暴击、护盾、死亡仍由现有战场处理。
	if not _seen.has(t.id) and _seen.size() >= s.targets:
		return false
	_contacts += 1
	var budget := minf(base,plan.max_damage - _total)
	if budget <= 0.0:
		return false
	_total += budget
	var pos: Vector2 = t.body.position
	var ember := budget * 0.25 if plan.hit == "burn" and not tail else 0.0
	_receipts += 1
	if owner.damage(t,budget - ember,s) <= 0.0 or not live():
		return false
	if tail:
		_seen[t.id] = true
		owner.stats.tail += 1
		return true
	if _first.is_empty():
		_first = t
		_first_at = pos
	if not _dosed and s.heal > 0.0:
		_dosed = true
		owner.heal(s,s.heal)
	if not _seen.has(t.id):
		_seen[t.id] = true
		if _control < plan.control and owner.apply_control(t,s,at):
			_control += 1
	if ember > 0 and T.current(field,t):
		if not _burn.has(t.id):
			_burn[t.id] = {"target":t,"dose":0.0}
			owner.fx.emit_event(s,"status",pos,pos,1.15,0.0,{"actor":t.body})
		_burn[t.id].dose += ember
	return true

func _finish_main() -> void:
	if not live():
		return
	if plan.tail_power > 0.0 and not _first.is_empty():
		_next("tail")
	else:
		_finish_tail()

func _tail() -> void:
	match plan.then:
		"echo":
			if T.current(field,_first) and _first_at.distance_to(_first.body.position)<=384.0 and T.clear_path(field,_first_at,_first.body.position):
				owner.fx.emit_event(s,"echo",_first_at,_first.body.position,0.23,36.0)
				_contact(_first,plan.tail_power,_first_at,true)
		"burst":
			owner.fx.emit_event(s,"burst",_first_at,_first_at,0.27,64.0)
			_wave(T.area(field,_first_at,64,T.MAX_POOL),plan.tail_power,_first_at,true)
		"return":
			var to: Vector2 = _first_at.move_toward(field.player.position,384.0)
			_end = field._clip_skill_width(_first_at,to,28)
			owner.fx.emit_event(s,"return",_first_at,_end,0.22)
			_next("return")
			return
	_finish_tail()

func _finish_tail() -> void:
	if not live():
		return
	_pulse = 0
	_next("burn" if not _burn.is_empty() else "done")

func _embers() -> void:
	_pulse += 1
	elapsed -= 0.4
	for bucket: Dictionary in _burn.values():
		if _receipts >= plan.receipts:
			stop()
			return
		_receipts += 1
		if owner.damage(bucket.target,bucket.dose * 0.5,s) > 0.0:
			owner.stats.burn += 1
		if not live():
			return
	if _pulse >= 2:
		stop()
