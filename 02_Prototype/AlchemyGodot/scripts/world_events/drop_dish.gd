extends Control
## A brass sample dish. The reagent blooms in the glass on hover or keyboard focus.
var tint:=Color("61f3d9")
var clock:=0.0
var pulse:=0.0
var motion:=true
var reagent:=-1

func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	motion=not preload("res://scripts/settings/graphics.gd").workshop_low_flash(get_node_or_null("/root/GameSettings"))
	set_process(motion)

func preview(slot:int):
	reagent=slot
	tint=Color("60ebd1") if slot==0 else Color("ffc562")
	pulse=0 if motion else 1
	queue_redraw()

func _process(delta):
	clock+=delta
	pulse=minf(1,pulse+delta*2.8)
	queue_redraw()

func _draw():
	var c:=size*0.5
	draw_circle(c+Vector2(0,4),57,Color("6c3e2348"))
	draw_circle(c,56,Color("734523"))
	draw_circle(c,54,Color("dab05f"))
	draw_circle(c,50,Color("3e271f"))
	draw_circle(c,47,Color("183031"))
	for i in 32:
		var dir:=Vector2.RIGHT.rotated(i*TAU/32)
		draw_line(c+dir*50,c+dir*(54 if i%4==0 else 52),Color("7e4e2e"),1.4,true)
	for j in 5:
		draw_circle(c,43-j*7,Color(tint,0.13+0.03*j))
	draw_arc(c,12+32*pulse,0,TAU,60,Color(tint,0.85-0.75*pulse),2,true)
	draw_arc(c,44,3.42,4.82,28,Color("fff9dbc0"),2.5,true)
	# Crystal branches grow along the rim. The heated starter releases rising sparks.
	for i in 9:
		var dir:=Vector2.RIGHT.rotated(clock*0.24+i*TAU/9)
		var p:=c+dir*(32+4*sin(clock*2+i))
		if reagent==0:
			var tip:=c+dir*(34+9*pulse)
			draw_line(p,tip,tint,1.6,true)
			for side in [-1,1]:
				draw_line(tip-dir*3,tip-dir*7+dir.orthogonal()*side*3,Color(tint,pulse),1.3,true)
		elif reagent==1:
			var a:=fmod(clock*0.77+i/9.0,1.0)
			p=c+Vector2(sin(i*2.85+clock)*31,28-a*60)
			draw_line(p+Vector2(0,5),p,Color("ffaf44",1-a),2,true)
		draw_circle(p,1.6+0.8*sin(clock*3+i),Color(tint,0.94))
