extends Control
## A brass sample dish. The reagent blooms in the glass on hover or keyboard focus.
var tint:=Color("61f3d9")
var clock:=0.0
var pulse:=0.0
var motion:=true
var reagent:=-1
var marks:=PackedVector2Array()
var sealed:=-1

# Use the actual streamed socket, never ask the legacy placement RNG for a preview.
func set_roots(points:Array,center:Vector2,far:int) -> void:
	if points.size()!=3 or far<0: return
	var radius:=1.0
	for target:Vector2 in points: radius=maxf(radius,target.distance_to(center))
	for target:Vector2 in points: marks.append((target-center)*35.0/radius)
	sealed=far

func _diagram(c:Vector2) -> void:
	for i in marks.size():
		var p:=c+marks[i]
		var ice:=reagent==0 and sealed==i
		var ink:=Color("9af8ff") if ice else tint
		draw_line(c,p,Color(ink,0.6),2.0,true)
		draw_circle(p,9,Color("15363a"))
		if ice:
			for j in 3:
				var axis:=Vector2.from_angle(PI*j/3)*7
				draw_line(p-axis,p+axis,ink,2,true)
		else:
			draw_circle(p,6,ink)
			draw_circle(p,3,Color("573a27"))
			draw_circle(p,7.5+pulse*4,Color(tint,1-pulse),false,1.5,true)
			if motion: draw_circle(c.lerp(p,fmod(clock*0.75+i/3.0,1.0)),2,Color("fff7bf"))
	draw_circle(c,8,Color("2f2524"))
	draw_rect(Rect2(c-Vector2(5,5),Vector2(10,10)),Color("ffdb85"),false,2.0)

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
	if not marks.is_empty():
		_diagram(c)
		return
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
