extends Node
## 本局专用。由原场景的战斗时钟驱动，树暂停、升级面板和首领准备期间不抢跑。
const C := preload("res://scripts/ai_alchemy/compiler.gd")
const TARGETS := preload("res://scripts/ai_alchemy/combat/targets.gd")
const CAST := preload("res://scripts/ai_alchemy/combat/cast.gd")
const FX := preload("res://scripts/ai_alchemy/art/spell_fx.gd")
const START_SOUND := preload("res://audio/S_BrewStart.wav")
const HIT_SOUND := preload("res://audio/S_EnemyHit.wav")
const PITCH := {"star":1.18,"tide":0.92,"crystal":1.36,"aether":1.04}
const SCAN_INTERVAL := 0.12
var field
var slots: Array = []
var fx: FX
var active: Array = []
var stats := {"casts":0,"hits":0,"damage":0.0,"healing":0.0,"control":0,"burn":0,"tail":0,"peak":0,"sound":0}
var epoch := 0
var clock := 0.0
var _dodge_until := -1.0
var _hurt_until := -1.0
var _hurt_frame := -1
var _immune_until := {}
var _cast_sound: AudioStreamPlayer
var _hit_sound: AudioStreamPlayer
var _sound_until := 0.0
var _hit_until := 0.0
var _training := false
var _detached := false
var _prepared := false

func setup(host, specs: Array, training: bool) -> bool:
	field = host
	_hurt_frame = field.last_hp_loss_frame
	_training = training
	name = "InkRuntime"
	var plans := C.validated_loadout(specs)
	if plans.size() != specs.size():
		return false
	for entry: Dictionary in plans:
		slots.append({"spec":entry.spec, "program":entry.program, "left":0.0, "scan":0.0, "count":0})
	fx = FX.new()
	fx.name = "InkEffects"
	field.get_node("Interface").add_child(fx)
	fx.setup(field)
	_cast_sound = _audio(START_SOUND,-20.0)
	if training:
		_hit_sound = _audio(HIT_SOUND,-14.0)
	field.player.dodge_finished.connect(_on_dodge)
	return true

func _audio(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var source := AudioStreamPlayer.new()
	source.bus = &"SFX"
	source.stream = stream
	source.volume_db = db
	add_child(source)
	return source

func _on_dodge(_at: Vector2, _heading: Vector2) -> void:
	_dodge_until = clock + 0.65

func running() -> bool:
	return not _detached and is_instance_valid(field) and field.is_inside_tree() and field.stage_active \
		and field.combat and not field.ended and not field.boss_death and field.hp > 0.0

func clear() -> void:
	epoch += 1
	for state in active:
		state.stop()
	active.clear()
	_immune_until.clear()
	_prepared = false
	_dodge_until = -1
	_hurt_until = -1
	if is_instance_valid(field):
		_hurt_frame = field.last_hp_loss_frame
	_sound_until = clock
	_hit_until = clock
	if is_instance_valid(fx):
		fx.clear()
	for sound: AudioStreamPlayer in [_cast_sound,_hit_sound]:
		if is_instance_valid(sound):
			sound.stop()

func _exit_tree() -> void:
	_detached = true
	clear()

func prime_trial() -> void:
	# 仅木桩的“立即试放”可跳过一次发动条件。原目标、地形、伤害及控制规则照常。
	if _training:
		clear()
		for slot: Dictionary in slots:
			slot.count = 0
			slot.left = 0.0
			slot.scan = 0.0
		_prepared = true

func _ready_for(s: Dictionary, at: Vector2) -> bool:
	if s.shape == "ward" and field.hp >= field.max_health() - 0.0001:
		return false
	if _prepared:
		return true
	if s.shape == "ward" and TARGETS.area(field,at,384.0,1,false).is_empty():
		return false
	match s.trigger:
		"moving": return field.player.walked_this_frame and not field.player.locked
		"still": return not field.player.walked_this_frame and field.player.dodge <= 0.0
		"dodge": return _dodge_until >= clock
		"hurt": return _hurt_until >= clock
		"danger": return field.hp <= field.max_health() * 0.6
		"crowd": return TARGETS.area(field,at,192.0,2,false).size() >= 2
	return true

func tick(delta: float) -> void:
	if not running() or delta <= 0.0 or not is_finite(delta):
		return
	if is_instance_valid(field.boss) and field.boss.preparation > 0.0:
		return
	delta = minf(delta,0.1)
	clock += delta
	if field.last_hp_loss_frame > _hurt_frame:
		_hurt_frame = field.last_hp_loss_frame
		_hurt_until = clock + 0.8
	fx.advance(delta)
	var before := epoch
	for i in range(active.size()-1,-1,-1):
		var done: bool = active[i].advance(delta)
		if epoch != before or not running():
			return
		if done:
			active.remove_at(i)
	var claimed := {}
	for slot: Dictionary in slots:
		slot.left = maxf(0.0,slot.left - delta)
		slot.scan -= delta
		if slot.left > 0.00001 or slot.scan > 0.00001 or active.size() >= C.MAX_ACTIVE:
			continue
		slot.scan = SCAN_INTERVAL
		var at: Vector2 = field.player.position
		var s: Dictionary = slot.spec
		if not _ready_for(s,at):
			continue
		var target := {}
		if s.shape != "ward":
			target = TARGETS.choose(field,at,slot.program.reach_px,slot.program.select,{},5,"",slot,claimed)
			if target.is_empty():
				continue
		var state := CAST.new()
		if not state.start(self,slot,at,target):
			continue
		if not target.is_empty():
			claimed[target.id] = true
		active.append(state)
		slot.left = s.cooldown
		slot.count += 1
		stats.casts += 1
		stats.peak = maxi(stats.peak,active.size())
		if clock >= _sound_until:
			_cast_sound.pitch_scale = PITCH[s.family]
			_cast_sound.play()
			_sound_until = clock + 0.09
			stats.sound += 1
	_prepared = false

func damage(target: Dictionary, amount: float, s: Dictionary) -> float:
	if not running() or not TARGETS.current(field,target) or amount <= 0.0:
		return 0.0
	var at: Vector2 = target.body.position
	var before := epoch
	var actual: float = field.damage_combat_action(target.entry,amount)
	if actual <= 0.0:
		return 0.0
	stats.hits += 1
	stats.damage += actual
	if before == epoch and running():
		fx.emit_event(s,"impact",at,at,0.22)
		if _training and clock >= _hit_until:
			_hit_sound.play()
			_hit_until = clock + 0.07
			stats.sound += 1
	return actual

func heal(s: Dictionary, amount: float) -> void:
	if not running() or amount <= 0.0:
		return
	var actual: float = field.heal_player(amount)
	if actual > 0:
		stats.healing += actual
		fx.emit_event(s,"heal",field.player.position,field.player.position,0.48)

func apply_control(target: Dictionary, s: Dictionary, center: Vector2) -> bool:
	if not running() or not TARGETS.current(field,target):
		return false
	var e: Dictionary = target.entry
	if e.get("control_immune",false) or e.get("boss",false) or e.get("invulnerable",false):
		return false
	var at: Vector2 = e.body.position
	var duration := 0.25
	if s.status == "slow":
		if e.get("slow_immune",false):
			return false
		duration = 1.5
		var previous := float(e.get("slow_left",0.0))
		e.slow_left = maxf(previous,duration)
		e.slow_factor = minf(float(e.get("slow_factor",1.0)) if previous > 0.0 else 1.0,1.0 - s.strength)
	else:
		if e.get("elite",false) or e.get("anchored",false) or e.get("rewinding",false):
			return false
		if s.status in ["freeze","root"]:
			# 五本轮换也不能永久硬控。按实体生存期分隔免疫窗口。
			var stamp: String = target.id
			if _immune_until.get(stamp,-1.0) > clock:
				return false
			if _immune_until.size() >= TARGETS.MAX_SCAN:
				for key in _immune_until.keys():
					if _immune_until[key] <= clock:
						_immune_until.erase(key)
				if _immune_until.size() >= TARGETS.MAX_SCAN:
					return false
			_immune_until[stamp] = clock + 2.6
			duration = s.strength
			var key := "freeze_left" if s.status == "freeze" else "root_left"
			e[key] = maxf(float(e.get(key,0.0)),duration)
		elif s.status in ["push","pull"]:
			if e.get("displacement_immune",false):
				return false
			if at.distance_squared_to(center) < 1:
				center = field.player.position
			var towards := at.move_toward(center,s.strength * 64.0)
			if s.status == "push":
				towards = at + center.direction_to(at) * s.strength * 64.0
			var goal: Vector2 = field._clip_combo_walk(at,towards)
			if e.body is CharacterBody2D:
				e.body.move_and_collide(goal - at)
			else:
				e.body.position = goal
			if at.distance_squared_to(e.body.position) < 1:
				return false
		else:
			return false
	stats.control += 1
	fx.emit_event(s,"status",at,e.body.position,duration,0.0,{"actor":e.body})
	return true
