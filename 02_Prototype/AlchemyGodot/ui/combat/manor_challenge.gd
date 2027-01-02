extends Control
## The existing ConfirmationDialog owns the gate and its actions. This sheet
## only reads the current run when the player opens it.
const PAGE := preload("res://scripts/hd2d/regions/entry_folio.gd")
const F := PAGE.F
const ARENA := preload("res://scripts/boss_arena.gd")
const PAIRS := preload("res://scripts/trial_battle.gd")
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const PROPS := preload("res://art/manor/harvest_parts.png")
const LORD := preload("res://art/manor/actors/lord.png")
const GRAIN := preload("res://art/manor/abandoned_granary.png")
const HOE := preload("res://art/manor/actors/hoe.png")
const INPUT_LINE := preload("res://scripts/hd2d/input_line.gd")
const MOVES := [
	["hoe","敲杖点卯","击破稻草人，反伤庄园主"],
	["staff","横杖清场","闪出扇形范围"],
	["wall","划田封垄","穿过麦墙缺口"],
	["ear","收租","绿穗反噬，金穗变盾"],
]
var preparation: Array[Array] = []
var _role := ""
var _warning := ""
var _heading := ""
var _option := INPUT_LINE.new()
var _frame := Control.new()


static func present(dialog: ConfirmationDialog, field, target) -> void:
	var body := dialog.get_node_or_null("ManorChallenge")
	if not body:
		body = new()
		body.name = "ManorChallenge"
		dialog.add_child(body)
		body._bind(dialog,field)
	body._read_run(field,target)
	body.queue_redraw()


func _bind(dialog: ConfirmationDialog, field) -> void:
	custom_minimum_size = Vector2(1056,530)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dialog.borderless = true
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_frame.show_behind_parent = true
	add_child(_frame)
	_frame.draw.connect(F.draw_frame.bind(_frame))
	_frame.draw.connect(F.draw_border.bind(_frame))
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.offset_left = -19
	_frame.offset_top = -17
	_frame.offset_right = 19
	_frame.offset_bottom = 76
	dialog.theme = dialog.theme.duplicate()
	dialog.theme.set_constant("buttons_min_width","AcceptDialog",235)
	dialog.theme.set_constant("buttons_min_height","AcceptDialog",47)
	var ok := dialog.get_ok_button()
	var cancel := dialog.get_cancel_button()
	# Center the challenge between preparation and return, without rebuilding
	# the dialog's button bar or changing native shortcuts.
	if cancel.get_index() < ok.get_index():
		var slot := ok.get_index()
		ok.get_parent().move_child(ok,cancel.get_index())
		cancel.get_parent().move_child(cancel,slot)
	for button in [field.gate_mix_button,field.gate_brew_button,ok,cancel]:
		if button:
			PAGE.style_action(button,button == ok,20 if button == ok else 17)
	var close := PAGE.button(self,Rect2(1009,0,42,42),"×",30)
	close.name = "Close"
	close.pressed.connect(cancel.pressed.emit)
	PAGE.put(self,_option,Rect2(386,460,643,35))
	_option.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_option.mouse_filter = MOUSE_FILTER_IGNORE
	_option.add_theme_color_override("font_color", F.HONEY)
	_option.add_theme_font_size_override("font_size",15)


func _read_run(field, target) -> void:
	_heading = "挑战" + (target.boss_name if target else "庄园主")
	_role = "%d 级　　 生命　%d / %d" % [field.level,ceili(field.hp),ceili(field.max_health())]
	_warning = ""
	var gathering = field.quality_gathering
	var kit = field.quality_battle
	var paired := PAIRS.can_react(kit.active)
	if field.level < 3 and gathering.errand:
		_warning = "建议 3 级再进"
	elif field.hp < field.max_health()*0.75:
		_warning = "生命偏低"
	if not _warning.is_empty():
		_warning += "　再拾 %d 经验升级回满" % maxi(1,field.xp_needed()-field.xp)
	preparation.clear()
	if field._gate_mix_available():
		preparation.append(["mix","野外调和","配成双药，不扣库存"])
	elif kit.active.size() == 5:
		preparation.append(["green","五槽共鸣","染绿 3 份租粮"])
	elif paired:
		preparation.append(["green","双药反应","染绿 2 份租粮"])
	else:
		preparation.append(["hoe","稻草人","优先击破身边的稻草人"])
	if kit.root_tone != "":
		var root: PackedStringArray = kit.root_effect().split(" · ",false,1)
		var frost: bool = kit.root_tone == "trace"
		if root.size() == 2:
			preparation.append(["cold" if frost else "fire",root[0],root[1]])
		if kit.root_area() != "":
			preparation.append(["ice" if frost else "ember",kit.root_area(),kit.ground_tip().get_slice(" · ",1)])
	if kit.spring != "" and paired:
		preparation.append(["water","雾泉样本","双药反应可打断下次封垄" if gathering.revisit else "双药反应可打断一次封垄"])
	match kit.gate_brew:
		"dew": preparation.append(["water","回春露","已饮用"])
		"reserve": preparation.append(["water","回春露","损失 24 生命时自动回复 24"])
		"ward": preparation.append(["ice","凝甲露","双药反应后，下一击最多抵挡 14"])
		"boil": preparation.append(["fire","烈沸液","双药限时 8 秒，间隔 3 秒"])
	if kit.root_primed():
		preparation.append(["green","白根强化","共鸣可再触发一批" if kit.active.size() == 5 else "双药可再触发一批"])
	var suggestion := ""
	if field._gate_mix_available() and kit.active.is_empty() and field.save.get_value("trial","retry",false):
		suggestion = "可直接调两招，凝露回血或蒸爆增伤"
	elif gathering.mix_available() and not field._gate_mix_available():
		var choices: Array = gathering.mix_options()
		var pick: String = kit.root_partner() if kit.root_partner() in choices else ""
		if pick.is_empty() and not paired:
			for id in choices:
				if PAIRS.can_react(kit.active + [id]):
					pick = id
					break
		suggestion = "继续探索　按 {key:alchemy} 调和"
		if not pick.is_empty():
			suggestion += kit.CATALOG.title(pick)
			var effect := PAIRS.pair_summary(kit.active + [pick])
			if not paired and not effect.is_empty():
				suggestion += "，触发" + ("凝露回血" if effect == "凝露" else effect + "增伤")
			elif pick == kit.root_partner():
				suggestion += "，强化白根"
	if suggestion.is_empty() and "sk_firewall" in kit.active and "sk_mist_flask" in kit.active:
		suggestion = "沿雾边铺火墙，引稻草人踏进火路"
	_option.set_copy(suggestion)


func _draw() -> void:
	PAGE.text(self,Vector2(18,24),_heading,29,F.HONEY,HORIZONTAL_ALIGNMENT_LEFT)
	PAGE.text(self,Vector2(206,27),"废弃粮仓",17,F.MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	PAGE.rule(self,Vector2(18,59),Vector2(1036,59))
	_portrait()
	PAGE.text(self,Vector2(19,443),"当前角色",16,F.MUTED,HORIZONTAL_ALIGNMENT_LEFT)
	PAGE.text(self,Vector2(109,443),_role,18,F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)
	PAGE.text(self,Vector2(19,478),_warning,16,F.HONEY,HORIZONTAL_ALIGNMENT_LEFT)
	PAGE.section(self,Vector2(390,99),"首领招式",639)
	for i in MOVES.size():
		_item(MOVES[i],Vector2(416+323*(i%2),153+70*floori(i/2.0)))
	PAGE.section(self,Vector2(390,281),"本次准备",639)
	var spacing := 55 if preparation.size() > 4 else 71
	for i in preparation.size():
		_item(preparation[i],Vector2(416+323*(i%2),328+spacing*floori(i/2.0)))
	PAGE.rule(self,Vector2(18,497),Vector2(1036,497))
	PAGE.text(self,Vector2(528,521),"保留当前状态，地上未拾取的掉落将清除",16,F.MUTED)


func _portrait() -> void:
	var area := Rect2(18,82,337,334)
	draw_style_box(F.box(F.INK,F.BRASS,4),area.grow(2))
	var src := Rect2(GRAIN.get_width()*.255,0,GRAIN.get_width()*.49,GRAIN.get_height())
	draw_texture_rect_region(GRAIN,area,src,Color("bcb0bb"))
	for x in [32,280]:
		draw_texture_rect_region(PROPS,Rect2(x,82,61,81),Rect2(0,0,192,256))
	draw_set_transform(Vector2(187,360),0,Vector2(1,.18))
	draw_circle(Vector2.ZERO,110,Color("090813a5"))
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect_region(LORD,Rect2(-13,77,400,297),Rect2(1280,476,320,238))
	draw_rect(Rect2(18,365,337,51),Color("18121acf"))
	PAGE.text(self,Vector2(117,390),"首领生命",16,F.PAPER)
	PAGE.text(self,Vector2(229,390),str(roundi(ARENA.HEALTH[0]*ARENA.MANOR.LIFE_SCALE)),23,F.HONEY)


func _item(row: Array, at: Vector2) -> void:
	F.medallion(self,at,21,F.LINE)
	var icon: Texture2D = PROPS
	var src := Rect2()
	var extent := Vector2(34,34)
	var tint := Color.WHITE
	var tone := F.HONEY
	match row[0]:
		"hoe":
			icon = HOE
			src = Rect2(50,48,106,106)
		"staff":
			src = Rect2(416,0,64,122)
			extent = Vector2(20,36)
		"wall", "green":
			src = Rect2(598,309,131,162)
			if row[0] == "green":
				tint = Color("77ffb4")
				tone = F.MINT
		"ear": src = Rect2(247,279,139,106)
		"cold", "mix": icon = ART.instrument("tide")
		"fire": icon = ART.instrument("star")
		"ice": icon = ART.ingredient("nitrate_frost")
		"ember": icon = ART.ingredient("fire_powder")
		"water": icon = ART.ingredient("dew")
	if row[0] in ["ice","cold","water"]:
		tone = Color("a3e5ff")
	var rect := Rect2(at-extent*0.5,extent)
	if src.has_area():
		draw_texture_rect_region(icon,rect,src,tint)
	else:
		draw_texture_rect(icon,rect,false,tint)
	PAGE.text(self,at+Vector2(37,-12),row[1],18,tone,HORIZONTAL_ALIGNMENT_LEFT)
	PAGE.text(self,at+Vector2(37,12),row[2],15,F.PAPER,HORIZONTAL_ALIGNMENT_LEFT)
