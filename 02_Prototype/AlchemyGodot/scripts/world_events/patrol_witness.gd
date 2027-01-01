extends Node
## The scout is at the first post. The captain only appears after the ambush.
const ART := preload("res://scripts/hd2d/character_art.gd")
const Keys := preload("res://scripts/settings/controls.gd")
const Arrival := preload("res://scripts/world_events/enemy_arrival_fx.gd")
var _shown := false
var _fade: Tween
var field
var sprite := Sprite2D.new()
var _anchor := Vector2.INF
var _captain := false
var _time := 0.0
var _line := ""
var _motion := true

func setup(stage) -> void:
	field=stage
	_motion=not preload("res://scripts/settings/graphics.gd").workshop_low_flash(stage.get_node_or_null("/root/GameSettings"))
	sprite.name="PatrolWitness"
	sprite.hide()
	sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.hframes=4
	sprite.offset=Vector2(0,-49)
	sprite.scale=Vector2.ONE*0.66
	stage.actors.add_child(sprite)

func _place(at:Vector2, rescued:bool) -> void:
	_anchor=at
	_captain=rescued
	var file:="npc_captain_down_idle.png" if rescued else "npc_guard_stay.png"
	sprite.texture=ART.npc(ART.TOWN+file)
	# The last ambusher can be chased well outside the original post.
	# Anchor only once, where the player actually finished the rescue.
	if rescued: at=field.player.position
	sprite.position=at
	for offset in [Vector2(-104,28),Vector2(104,28),Vector2(-68,-32),Vector2(68,-32)]:
		if field._gate_walk_clear(at,at+offset):
			sprite.position=at+offset
			break
	_time=0.0
	_line=""

func _reveal(active: bool) -> void:
	if active == _shown:
		return
	_shown = active
	if _fade and _fade.is_valid():
		_fade.kill()
	_fade = Arrival.fade(sprite, active)

func _process(delta:float) -> void:
	var ev=field.world_events
	if not ev or not field.stage_active or field.ended:
		_reveal(false)
		return
	var safe:bool=field.patrol_safe()
	var at_post:bool=ev.kind==ev.C.Kind.INTERACT and ev.state in [ev.State.OFFERED,ev.State.ACTIVE,ev.State.RESULT]
	if not safe and not at_post:
		_reveal(false)
		return
	if _anchor!=ev.center or _captain!=safe:
		_place(ev.center,safe)
	_time+=delta
	_reveal(true)
	sprite.flip_h=field.player.position.x<sprite.position.x
	sprite.frame=2 if safe and _time<1.2 else (int(_time*3.0)%4 if _motion else 0)
	var near:bool=field.player.position.distance_to(sprite.position)<340.0
	if not near or get_tree().paused:
		return
	var text := "快看这边！查查哨点旁的三块路标。"
	if safe:
		text = "咳……是你？先看看我的人。"
	elif ev.state == ev.State.RESULT:
		text = "前面的林子里！我听见他们了！" if not field.boss_gate_progress.completed.is_empty() else "别走远，路标还在。"
	elif ev.state == ev.State.ACTIVE and ev.assay.get("action") == "trace":
		text = "手能动了，多谢！我认得这块，剩下的交给你。"
	elif ev.state == ev.State.ACTIVE:
		text = "烟升起来了！查完路标，顺着回信就能找到他们。" if ev.assay.get("action") == "signal" else "靠近路标按 %s。别动，让药液浸透刻痕。" % Keys.label("interact")
	elif not ev.tried_sites.has("scout"):
		text = "先别管我，队长还在林子里！" + text
	if field.town_done(&"c02_cleared"):
		if safe: text="哨道清了。多亏你的药，我的人都回来了。"
		elif ev.state==ev.State.OFFERED: text="又见面了。给我换个药？路标也得复查。"
		elif ev.state==ev.State.RESULT and not field.boss_gate_progress.completed.is_empty(): text="林子里还有动静，去看看！"
	# Once per event phase. Retry only if another modal currently owns input.
	if text != _line and field.show_battle_reply("队长" if safe else "哨兵", text, "patrol_rescue" if safe else "patrol_scout"):
		_line = text
