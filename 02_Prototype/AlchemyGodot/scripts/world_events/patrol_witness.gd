extends Node
## The scout is at the first post. The captain only appears after the ambush.
const ART := preload("res://scripts/hd2d/character_art.gd")
const Keys := preload("res://scripts/settings/controls.gd")
var field
var sprite := Sprite2D.new()
var speech := Label.new()
var _anchor := Vector2.INF
var _captain := false
var _time := 0.0
var _line := ""
var _tail:=Polygon2D.new()
var _motion := true

func setup(stage, layer:Control) -> void:
	field=stage
	_motion=not preload("res://scripts/settings/graphics.gd").workshop_low_flash(stage.get_node_or_null("/root/GameSettings"))
	sprite.name="PatrolWitness"
	sprite.hide()
	sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.hframes=4
	sprite.offset=Vector2(0,-49)
	sprite.scale=Vector2.ONE*0.66
	stage.actors.add_child(sprite)
	speech.name="PatrolSpeech"
	speech.hide()
	speech.mouse_filter=Control.MOUSE_FILTER_IGNORE
	speech.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	speech.add_theme_font_size_override("font_size",16)
	speech.add_theme_color_override("font_color",Color("#fff0cb"))
	var card:=StyleBoxFlat.new()
	card.bg_color=Color("#24180ef2")
	card.border_color=Color("#e1b272")
	card.set_border_width_all(1)
	card.set_corner_radius_all(7)
	card.content_margin_left=13
	card.content_margin_right=13
	card.content_margin_top=6
	card.content_margin_bottom=6
	speech.add_theme_stylebox_override("normal",card)
	_tail.polygon=PackedVector2Array([Vector2(-8,0),Vector2(8,0),Vector2(0,9)])
	_tail.color=Color("#e1b272")
	speech.add_child(_tail)
	layer.add_child(speech)
	# Follow the camera after its frame has been updated.
	process_priority=24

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

func _process(delta:float) -> void:
	var ev=field.world_events
	if not ev or not field.stage_active or field.ended:
		speech.hide()
		sprite.hide()
		return
	var safe:bool=field.patrol_safe()
	var at_post:bool=ev.kind==ev.C.Kind.INTERACT and ev.state in [ev.State.OFFERED,ev.State.ACTIVE,ev.State.RESULT]
	if not safe and not at_post:
		sprite.hide()
		speech.hide()
		return
	if _anchor!=ev.center or _captain!=safe:
		_place(ev.center,safe)
	_time+=delta
	sprite.show()
	sprite.flip_h=field.player.position.x<sprite.position.x
	sprite.frame=2 if safe and _time<1.2 else (int(_time*3.0)%4 if _motion else 0)
	var near:bool=field.player.position.distance_to(sprite.position)<340.0
	if not near or get_tree().paused:
		speech.hide()
		return
	var text:="哨兵　快看这边！\n查查哨点旁的三块路标。"
	if safe:
		text="队长　咳……是你？\n先看看我的人。"
	elif ev.state==ev.State.RESULT:
		text="哨兵　前面的林子里！\n我听见他们了！" if not field.boss_gate_progress.completed.is_empty() else "哨兵　别走远，路标还在。"
	elif ev.state==ev.State.ACTIVE and ev.assay.get("action")=="trace":
		text="哨兵　手能动了，多谢！\n我认得这块，剩下的交给你。"
	elif ev.state==ev.State.ACTIVE:
		text="哨兵　烟升起来了！查完路标，\n顺着回信就能找到他们。" if ev.assay.get("action")=="signal" else "哨兵　靠近路标按 %s。\n别动，让药液浸透刻痕。"%Keys.label("interact")
	if _line!=text:
		_line=text
		speech.text=text
		speech.reset_size()
		if _motion:
			speech.modulate.a=0.0
			speech.create_tween().tween_property(speech,"modulate:a",1.0,0.18)
	var point:Vector2=field.hd_view.screen_at(sprite.position) if is_instance_valid(field.hd_view) else field.actors.get_global_transform_with_canvas()*sprite.position
	var bounds:=speech.get_viewport_rect().size
	speech.visible=Rect2(Vector2.ZERO,bounds).has_point(point)
	var pos:=point-Vector2(speech.size.x*0.5,87.0+speech.size.y)
	_tail.visible=pos.y>=65
	_tail.position=Vector2(speech.size.x*0.5,speech.size.y)
	if pos.y<65: pos.y=point.y+14
	speech.position=pos.clamp(Vector2(8,8),bounds-speech.size-Vector2(8,8)).round()
