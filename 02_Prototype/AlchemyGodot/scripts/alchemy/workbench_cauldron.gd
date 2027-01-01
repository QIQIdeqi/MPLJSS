extends "res://scripts/alchemy/workshop_canvas.gd"
## The furnace only paints. The workshop owns player input, state and the single save.
const EVENTS := ["常规炼制","回旋药涡","双生金露","浮沫护料"]
const COLORS := [GOLD,Color("#77ddff"),Color("#ffc459"),Color("#83fac6")]
const GOALS := ["","按住药液，顺时针搅半圈","按住一颗金露，向外拉开","点破或划过 3 团浮沫"]
# Boundaries in ms, then the original front-facing cel. The hand and staff never warp.
const CELLS := [
	[0,0],[155,1],[260,2],[320,3],[410,4],[480,2],[540,1],
	[620,2],[680,5],[770,3],[845,2],[910,1],[1035,3],[1105,4],[1200,3],[1265,1],
	[1340,2],[1395,5],[1485,2],[1545,1],[1670,2],[1735,3],[1805,4],[1965,3],
	[2025,2],[2085,1],[2195,0],
]
const SYLLABLES := [0.375,0.722,1.14,1.432,1.88]

func _draw() -> void:
	if not ui or not ui.visible or not ui.profile:
		return
	time = ui.clock
	var age: float = ui.elapsed
	var pouring: bool = ui.stage == "pour"
	var zoom := smoothstep(0,0.7,age) if pouring else (0.0 if ui.stage == "idle" else 1.0)
	background(zoom)
	match ui.stage:
		"idle","pour":
			if pouring:
				sprite("plinth",Vector2(720,550),Vector2(488,96),sin(PI*zoom))
				kettle(CENTER,3.0+zoom*1.5,ui.kind if age>0.54 else 0)
			if ui.potion_mode and time - ui.potion_made_at < 1.0:
				var t: float = time - ui.potion_made_at
				var at := Vector2(720,348) + Vector2.UP * smoothstep(0,0.6,t)*94
				fx("collect-burst",Vector2(720,348),t,1.9,0.74)
				potion_vial(ui.formula_kind,at,92,1.0-smoothstep(0.65,1.0,t))
			if pouring:
				# Mix the ingredients already thrown in, even if Brew was pressed mid-flight.
				fx("whirlpool",CENTER,age/0.92,2.2+zoom,0.52*sin(PI*age/0.92),0.69)
				label("调和",Vector2(720,76),32,Color(CREAM,zoom))
			flights()
		"play":
			_play_anomaly()
		"prayer":
			kettle(CENTER,4.5,ui.kind,false)
			var state: String = ui._operation.status()
			var waiting := {"queued":"祈祷已排队","connecting":"正在连接","sent":"等待愿望的回音"}
			label(waiting.get(state,"正在炼制"),Vector2(720,76),32,CREAM)
			label("本炉结束前无需再次开炉",Vector2(720,744),22,CREAM)
		"brew":
			_chant(age)
		"result","receipt":
			_reveal(age if ui.stage == "result" else age + (1.72 if ui.receipt.learned else 1.55))

func _play_anomaly() -> void:
	var k: int = ui.kind
	var p: Dictionary = ui.forecast
	var gain := ["","","每成功一炉，获得两份成品","本批失手不消耗材料"][k] as String
	if k == 1:
		var rate := FORGE.boosted_rate(p,1)
		gain = "下一炉成功率  %d%% → %d%%" % [p.rate,rate] if rate != p.rate else "下一炉成功率已达上限"
	if k != 2 and p.failures == 3 and not p.teaching:
		gain = "保底必成，返还 1 份辅料" if ui.batch_count == 1 else gain + "，保底返还 1 份辅料"
	elif p.teaching and k != 2:
		gain = "教学首炉必成" + ("，其余炉次享受加成" if ui.batch_count > 1 else "，本炉无需加成")
	label(EVENTS[k],Vector2(720,76),32,CREAM)
	label(gain,Vector2(720,127),19,COLORS[k])
	kettle(CENTER,4.5,k,false)
	ui.anomaly.draw(self,time - ui.batch_start,reduced)
	var hint: String = ui.anomaly.hint
	label((GOALS[k] if hint.is_empty() else hint) + "　·　空格放弃加成",Vector2(720,744),22,CREAM)
	if ui.anomaly.progress > 0.0:
		draw_rect(Rect2(609,774,222,4),Color("#a7c8bd35"))
		draw_rect(Rect2(609,774,222*ui.anomaly.progress,4),COLORS[k])

func _chant(age: float) -> void:
	var enter := smoothstep(0,0.27,age)
	var leave := smoothstep(2.14,ui.CHANT_TIME,age)
	var appear := smoothstep(0.03,0.25,age)*(1.0-leave)
	var body := Vector2(384,roundf(29 + 31*(1-smoothstep(0.065,0.405,age)) + 2*sin(TAU*(age-0.12)/1.54) + 11*leave))
	var staff := body + Vector2(200,124)
	var pos := Vector2(720,lerpf(300,401,enter))
	var frame := 0
	for cel in CELLS:
		if cel[0] > age*1000:
			break
		frame = cel[1]
	var voice := 0.0
	for when in SYLLABLES:
		voice += exp(-pow(age-when,2)/0.008)
	var channel := smoothstep(0.18,0.55,age)*(1-leave)
	var release := smoothstep(1.84,2.2,age)
	sprite("plinth",Vector2(720,631),Vector2(600,118),enter)
	light(Vector2(720,272),381,Color("#cb7834"),0.28*appear,0.88)
	light(staff,155,Color("#ff943f"),channel*(0.3+0.22*voice))
	tile("chant",frame,6,Vector2(160,112),body,Vector2(640,448),appear)
	kettle(pos,lerpf(4.5,2.85,enter),ui.kind if age < 0.25 else 0)
	if age < 0.52 and ui.anomaly.progress >= 1.0:
		ui.anomaly.draw(self,time-ui.batch_start,reduced)
	var col: Color = COLORS[ui.receipt.buff]
	if channel > 0.0:
		var core := (0.5+0.5*voice)*(1-0.54*release)
		light(staff,78,Color("#ffab3d"),channel*(0.36+0.38*core))
		light(staff,32,Color("#ffe56d"),channel*(0.60+0.21*core))
		star(staff,6+7*core,Color(Color("#ffdd66"),channel))
		star(staff,(6+7*core)*0.72,Color(Color.WHITE,channel))
		for i in 3:
			diamond(staff+Vector2.from_angle(i*TAU/3+age*1.55)*(36+6*sin(age*5.1+i)),2,Color(CREAM,channel))
		for i in SYLLABLES.size():
			var fraction: float = (age-SYLLABLES[i]+0.055)/(0.345 if i==4 else 0.52)
			_pulse(staff,pos,i,fraction,col)
		for i in 16:
			var u := fposmod(age*0.71+i*0.435,1)
			var p := pos + Vector2(sin(40*i+u*0.63)*117,(i%3)*9-u*(37+8*(i%5)))
			if p.x>635 and p.x<803 and p.y<323:
				continue
			draw_rect(Rect2(p.round(),Vector2(3,4)),Color(CREAM,sin(PI*u)*0.73*channel))
		light(pos,155,col,0.46*channel,0.5)
		fx("whirlpool",pos,fposmod(age*0.62,1),2.04,0.31*channel,0.58)
		light(pos,199,Color("#ffe297"),release*0.85,0.37)
	light(pos,297,Color("#ffe1a3"),leave*0.56,0.48)
	var p := clampf(age / ui.CHANT_TIME,0,1)
	var text: String = EVENTS[ui.receipt.buff] + ("已激活" if ui.receipt.buff else "")
	label("正在吟唱",Vector2(508,702),23,CREAM,HORIZONTAL_ALIGNMENT_LEFT)
	label(text,Vector2(720,704),18,SOFT)
	label("%d%%" % floori(p*100),Vector2(932,703),21,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(503,732,434,16),Color("#160d0b"))
	draw_rect(Rect2(503,732,434,16),Color("#a06d42"),false,1.5)
	draw_rect(Rect2(508,736,424*p,8),Color("#e5a24e"))
	draw_rect(Rect2(508,736,424*p,2),Color("#ffdc86"))
	for x in [504,936]:
		diamond(Vector2(x,740),6,GOLD)
		diamond(Vector2(x,740),3,Color("#281712"))
	var end := Vector2(508+424*p,740)
	light(end,28,Color("#ffc24a"),0.74,0.52)
	star(end,7,CREAM)

func _path_point(staff: Vector2, pos: Vector2, i: int, z: float) -> Vector2:
	return staff.lerp(pos+Vector2(-33+i*15,3),z)-Vector2((149+11*(i%3))*sin(PI*z),sin(TAU*z)*(35-i*3))

func _pulse(staff: Vector2, pos: Vector2, i: int, z: float, col: Color) -> void:
	if z <= 0 or z > 1.75:
		return
	if z <= 1:
		for j in range(1,16):
			var u := z-j*0.014
			if u<0:
				break
			var q := _path_point(staff,pos,i,u)
			var n := (16-j)/16.0
			light(q,8+n*6,Color("#f0973e"),0.29*n)
			draw_rect(Rect2(q.round(),Vector2.ONE*(1+3*n)),Color(GOLD,n))
			if j%4==0:
				diamond(q+Vector2(sin(i*3+j)*14,cos(j*4)*14),2*n,CREAM)
		var tip := _path_point(staff,pos,i,z)
		light(tip,35,Color("#ff9e29"),0.66)
		star(tip,7+sin(15*z)*2,CREAM)
		draw_circle(tip,2.7,Color.WHITE)
	else:
		var kick := (z-1)/0.75
		var target := _path_point(staff,pos,i,1)
		light(target,100,col,0.7*(1-kick),0.44)
		draw_set_transform(target,0,Vector2(1,0.43))
		draw_arc(Vector2.ZERO,13+73*kick,0,TAU,60,Color(CREAM,0.9*(1-kick)),2.3,true)
		draw_set_transform(Vector2.ZERO)
		for j in 8:
			var splash := target+Vector2(sin(j*2.4)*kick*51,-(j%3+1)*17*sin(PI*kick))
			draw_rect(Rect2(splash.round(),Vector2(4,4)),Color(CREAM,1-kick))

func _reveal(age: float) -> void:
	var d: Dictionary = ui.receipt
	var phase := smoothstep(0,0.36,age)
	var k := lerpf(2.85,2.06,phase)
	var pos := Vector2(720,lerpf(401,347,phase))
	if not d.learned and not reduced:
		pos.x += roundf(10*sin(age*57)*(1-smoothstep(0.13,0.7,age)))
	light(pos,297,Color("#ffe1a3"),0.56*(1-phase),0.48)
	sprite("plinth",pos+Vector2(0,k*81),Vector2(198,39)*k)
	if d.learned:
		_corona(age,phase,d.extra > 0)
	kettle(pos,k,0 if d.learned else 4)
	if d.learned:
		_lift_flasks(age,pos,d)
	else:
		_return_materials(age,pos)
	_receipt(age,d)

func _corona(age: float, phase: float, twin: bool) -> void:
	var pos := Vector2(720,217)
	var p := smoothstep(0.07,0.69,age)
	light(pos,375,Color("#ffab39"),phase*(0.42+0.24*(1-smoothstep(1.03,1.72,age))),0.82)
	var r := (0.48+0.52*p)*(1.1 if twin else 1.0)
	for radius in [122,131]:
		draw_arc(pos,radius*r,0,TAU,112,Color(GOLD,0.58*phase),1.2,true)
	for i in 12:
		var b := i*PI/6+age*0.42
		var point := pos+Vector2.from_angle(b)*126*r
		draw_arc(pos,126*r,b+0.06,b+0.43,13,Color(CREAM,0.58*phase),2,true)
		diamond(point,4*r,Color(CREAM,phase))
		if i%3==0:
			star(point,9*r,Color(CREAM,phase))
	fx("sunburst",pos,(age-0.22)/1.35,4.4,0.84,0.85)
	if age>0.2 and age<1.56 and not reduced:
		var u := 1-pow(1-clampf((age-0.25)/1.26,0,1),3)
		var m := sin(PI*(age-0.2)/1.36)
		for i in 43:
			var a := 2.4*i+0.12*u
			var dist := (247+57*cos(i*11))*u
			var point := Vector2(720+cos(a)*dist,236+sin(a)*dist*0.63+68*u*u-67*u)
			if i%2==0:
				light(point,12,Color("#ffae3e"),m*0.79)
			star(point,(3+2*sin(8.82*i))*1.4*m,CREAM)

func _lift_flasks(age: float,pos: Vector2,d: Dictionary) -> void:
	var q := clampf((age-0.11)/0.57,0,1)-1
	var rise := 1+2.35*q*q*q+1.35*q*q
	var glow := sin(PI*clampf(age/0.86,0,1))
	light(pos,305,Color("#ffb843"),0.22+glow*0.72,0.18)
	fx("collect-burst",pos,(age-0.05)/0.76,3.62,0.88,0.87)
	var shine := sin(PI*clampf((age-0.17)/0.42,0,1))
	light(pos-Vector2(0,40),359,Color("#ffee9b"),0.84*shine,0.096)
	light(pos-Vector2(0,66),158,Color("#ffecad"),0.53*shine)
	for j in 21:
		var u := fposmod(age*0.71+j*0.172,1)
		var spark := pos+Vector2(sin(j*9.4+u*0.26)*(74+(j%5)*24),7-u*225)
		star(spark,(1.9+j%4)*sin(PI*u),Color(CREAM,sin(PI*u)))
	var sides := [-1,1] if d.extra else [0]
	for side in sides:
		var at := pos+Vector2(side*89*smoothstep(0.18,0.63,age),-(142 if side else 149)*rise+sin(4*age+side)*3)
		var diameter := (186 if side else 228)*rise
		light(at,diameter*0.89,Color("#ffbc46"),0.52)
		flask(d.skill,at,diameter,-0.045*sin(age*2.7))
		fx("key-glint",at+Vector2(0.18,-0.14)*diameter,(age-0.54)/0.71,1.8)

func _return_materials(age: float,pos: Vector2) -> void:
	var u := clampf(age/1.32,0,1)
	for i in 8:
		var a := i*2.31
		var r := clampf((age-i*0.014)*4.8,0,1)
		if r<1:
			sprite("foam",pos+Vector2(cos(a)*82,sin(a)*20-r*25),Vector2.ONE*(12+40*r))
	var puff := smoothstep(0.08,0.36,age)*(1-smoothstep(0.57,1.43,age))
	light(pos-Vector2(0,22),155,Color("#ba7bae"),puff*0.6,0.7)
	fx("smoke-bomb",pos+Vector2(0,19),(age-0.06)/1.49,2.26,0.99,1.14)
	for i in 17:
		var a := 2.4*i
		var spark := pos+Vector2(sin(a)*(53+u*118),-u*(94+cos(a)*77)-77*u*(1-u))
		draw_rect(Rect2(spark.round(),Vector2(3+i%4,3+i%3)),Color(Color("#ffa75f"),sin(PI*u)))
	var keep := [ui.forecast.main,ui.forecast.aux] if ui.receipt.buff == 3 else [ui.forecast.aux]
	var fly := smoothstep(0.37,0.98,age)
	var fade := smoothstep(0.39,0.56,age)
	if fade <= 0:
		return
	for i in keep.size():
		var side := -1 if keep.size() == 2 and i == 0 else 1
		var end := 98*side if keep.size() == 2 else 0
		var at := Vector2(pos.x+sin(PI*fly)*side*153+end*fly,lerpf(pos.y,189,fly)-102*sin(PI*fly))
		light(at,96,Color("#a8d498"),0.33*fade)
		draw_arc(at,48,0,TAU,48,Color(GOLD,0.62*fade),1.4,true)
		draw_circle(at,43,Color(Color("#211713"),0.92*fade))
		material(keep[i],at,65,fade)
		label(MAT.name_of(keep[i])+"已保留",at+Vector2(0,74),19,Color(MINT,smoothstep(0.87,1.19,age)))

func _receipt(age: float,d: Dictionary) -> void:
	var opacity := smoothstep(0.25,0.58,age)
	if opacity <= 0:
		return
	var title := "炼金失败"
	var line := "下一炉必成" if d.pity >= 3 else "连续失败  %d / 3" % d.pity
	if d.learned:
		title = "首次炼成" if d.first else "炼成成功"
		var names := PackedStringArray()
		for id: String in d.outputs:
			names.append("%s ×%d" % [SKILLS.title(id),d.outputs[id]])
		line = "　".join(names)
	label(title,Vector2(720,53),32,Color(CREAM if d.learned else Color("#efbba4"),opacity))
	label(line,Vector2(720,563),23 if line.length() > 13 else 30,Color(CREAM,opacity))
	for side in [-1,1]:
		diamond(Vector2(720+side*98,55),4,Color(GOLD,opacity))
		draw_line(Vector2(720+side*109,55),Vector2(720+side*236,55),Color(GOLD,0.4*opacity))
		if line.length() <= 10:
			diamond(Vector2(720+side*168,565),4,Color(GOLD,opacity))
	var summary := "成功 %d 炉　　失败 %d 炉" % [d.successes,d.failures]
	if d.extra:
		summary += "　　额外 +%d 份" % d.extra
	if d.guaranteed:
		summary += "　　保底 %d 炉" % d.guaranteed
	if d.teaching and d.successes==1 and d.failures==0 and not d.extra:
		summary = "成药已入库，下次可从雾门带出村"
	label(summary,Vector2(720,605),21,Color(CREAM,opacity))
	var rows := PackedStringArray(["消耗 %s × %d" % [MAT.name_of(ui.forecast.main),d.spent_main],"%s × %d" % [MAT.name_of(ui.forecast.aux),d.spent_aux]])
	if d.refunded:
		rows.append("保底返还辅料 %d 份" % d.refunded)
	if d.buff == 3 and d.failures:
		rows.append("护料保留主料 %d 份" % d.failures)
	if d.potion != "":
		rows.append("%s × %d" % [FORGE.POTIONS[d.potion],d.successes])
	if d.learned:
		if d.potion == "":
			rows.append("库存 %d → %d" % [d.before,d.after])
		if d.pity == 3:
			rows.append("下一炉必成")
	elif d.pity < 3:
		rows.append("连续失败 3 次后必成")
	label("　·　".join(rows),Vector2(720,643),18,Color(SOFT,opacity))
	var bonuses := PackedStringArray()
	for kind: String in d.gained:
		bonuses.append("获得%s ×%d" % [FORGE.POTIONS[kind],d.gained[kind]])
	if d.talent_note != "":
		bonuses.append(d.talent_note)
	if not ui.rack_note.is_empty():
		bonuses.append(ui.rack_note)
	if not bonuses.is_empty():
		label("　".join(bonuses),Vector2(720,672),17,Color("a8f4d5") if not ui.rack_note.is_empty() else Color(GOLD,opacity))
	if ui.stage == "receipt":
		draw_button(ui.get_node("%Return"))
		if ui.packing and not reduced:
			_pack_flight(d.skill,ui.elapsed)

func _pack_flight(id:String,elapsed:float) -> void:
	# Follow the rim, keeping the material counts and result readable.
	var t := smoothstep(0.0,0.48,elapsed)
	var src := Vector2(720,208)
	var dst := Vector2(897,721)
	var at := src.lerp(dst,t) + Vector2(246,-22)*sin(t*PI)
	light(at,62,Color("91edd8"),0.44)
	flask(id,at,104.0-56.0*t,0.28*sin(t*PI))
	for j in 6:
		var v := clampf(t-j*0.035,0.0,1.0)
		star(src.lerp(dst,v)+Vector2(246,-22)*sin(v*PI),3.4*(1-j*0.14),CREAM)
	if t>0.9:
		fx("key-glint",dst,(elapsed-0.34)/0.3,1.15)
