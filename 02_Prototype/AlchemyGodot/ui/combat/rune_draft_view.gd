extends "res://ui/combat/rune_draft_art.gd"
## The whole stone and its description form one large target. The same control
## bounds are used for painted states, pointer capture and keyboard selection.
const SOCKET_PITCH := 39.0
const FOLIO := preload("res://scripts/hd2d/folio.gd")
const HUB := Vector2(631,342)
const ORBIT := 171.0
const SKIP_BUTTON := preload("res://scripts/ui/skip_button.gd")

var zones: Array[Button] = []
var controls: Array[Dictionary] = []
var _reserve_rect: Rect2
var _targets := {}
var _card_lines := {}
var _boosts := {}
var _partners := {}
var _card_tiers := {}
var edit := false
var _tip_box := LIGHT.tip_box()

func _card_x(i: int) -> float:
	return 640.0+(i-(panel.cards.size()-1)*.5)*336

func reward_origin(key: String) -> Vector2:
	var index: int = panel.cards.find(key)
	if index < 0 or panel.talent_action=="refine":
		return Vector2(427,250)
	return Vector2(_card_x(index),243)

func active_host() -> String:
	if panel.replace_host in panel.runes.hosts:
		return panel.replace_host
	if panel.preferred in panel.runes.hosts:
		return panel.preferred
	return "" if panel.runes.hosts.is_empty() else panel.runes.hosts[0]


func _row(host:String) -> Vector2:
	return Vector2(172,184+89*panel.runes.hosts.find(host))


func _bottle(host: String) -> Vector2:
	if edit:
		return HUB if active_host()==host else _row(host)
	var hosts: Array = panel.runes.hosts
	return Vector2(640+(hosts.find(host)-(hosts.size()-1)*.5)*187,536)


func _socket(host: String, i: int) -> Vector2:
	var count: int = panel.runes.slots[host].size()
	if edit and active_host()==host:
		return HUB + Vector2.UP.rotated(TAU*i/count)*ORBIT
	return _bottle(host)+Vector2((i-(count-1)*.5)*SOCKET_PITCH,39 if edit else 101)


func _stored(n: int) -> Vector2:
	var count := mini(panel.PAGE,panel.reserve.size()-panel.PAGE*panel.page)
	return Vector2(1014+(n%2)*129,206+floori(n/2.0)*114 if count<=4 else 182+floori(n/2.0)*69)


func _zone(id: String, bounds: Rect2, target: Dictionary, disabled := false) -> void:
	var button: Button = SKIP_BUTTON.new() if id == "decline" else Button.new()
	button.name = id
	button.focus_mode = FOCUS_ALL if edit and not disabled else FOCUS_NONE
	button.flat = true
	if id != "decline":
		button.self_modulate.a = 0.0
	button.disabled = disabled
	button.mouse_default_cursor_shape = CURSOR_ARROW if disabled else CURSOR_POINTING_HAND
	target.disabled = disabled
	button.set_meta(&"zone",target)
	button.pressed.connect(panel.activate.bind(target))
	add_child(button)
	if id == "decline":
		(button as SKIP_BUTTON).place_top_right()
	else:
		button.position = bounds.position
		button.size = bounds.size
	zones.append(button)

## The panel captures keyboard input while paused. Reuse its real active
## hit zones, including the currently legal sockets and reserve page.
func editor_key(event: InputEventKey) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var index := zones.find(focused) if focused is Button else -1
	if event.keycode==KEY_TAB:
		var step := -1 if event.shift_pressed else 1
		if index<0 and step<0:
			index = 0
		for i in zones.size():
			index = posmod(index+step,zones.size())
			var zone := zones[index]
			if zone.disabled:
				continue
			zone.grab_focus()
			panel.hover = zone.get_meta(&"zone")
			panel.pointer = zone.get_rect().get_center()
			return
	elif event.keycode in [KEY_ENTER,KEY_KP_ENTER] and index>=0:
		var zone := zones[index]
		if not zone.disabled and zone.get_meta(&"zone")==panel.hover:
			panel.activate(panel.hover)

func hit_at(at: Vector2) -> Dictionary:
	for i in range(zones.size()-1,-1,-1):
		if zones[i].get_rect().has_point(at):
			return zones[i].get_meta(&"zone")
	return {}

func _button(action: String, title: String, x: float, y: float, w: float, enabled := true) -> void:
	var box := Rect2(x-w/2,y-17,w,34)
	if edit and action=="close":
		box = box.grow(7)
	_zone(action,box,{"kind":action},not enabled)
	controls.append({"id":action,"text":title,"box":box,"enabled":enabled})

func _offers() -> void:
	for i in panel.cards.size():
		var rune: String = panel.cards[i]
		_zone("Offer_"+rune,Rect2(_card_x(i)-149,135,298,288),{"kind":"card","rune":rune})
		var hosts: Array = []
		var up := {}
		for action in panel.runes.reward_actions(rune):
			if action.host not in hosts:
				hosts.append(action.host)
			if action.kind=="upgrade":
				up[action.host] = action.level
		_targets[rune] = hosts
		_boosts[rune] = up
		var tier := 1
		if panel._current() and panel.runes.queue[0].furnace==rune:
			tier = 2
		if panel.talent_action!="forge":
			_partners[rune] = panel.runes.partner_for(rune)
			if up.size()==hosts.size() and not up.is_empty():
				tier = int(up.values().min())
		_card_tiers[rune] = tier
		_card_lines[rune] = _lines(rune,tier,hosts[0] if hosts.size()==1 else "")

func rebuild() -> void:
	for zone in zones:
		remove_child(zone)
		zone.queue_free()
	zones.clear()
	controls.clear()
	# Keep the last draw's text through the landing effect. The inventory has
	# already advanced and must not preview upgrades for the next draw.
	if panel.finishing:
		edit = false
		if _card_lines.is_empty():
			for rune in panel.cards:
				_targets[rune] = []
				_boosts[rune] = {}
				_card_lines[rune] = _lines(rune,1)
		return
	if panel.talent_action in ["","forge"]:
		_targets.clear()
		_card_lines.clear()
		_boosts.clear()
		_partners.clear()
		_card_tiers.clear()
	edit = panel.mode == "build" and panel.talent_action != "forge"
	var kit = panel.runes
	var special: String = panel.talent_action
	if special == "forge":
		_offers()
		_button("cancel","取消重铸",504,554,156)
		_button("forge","确认重铸",776,554,156,not panel.selected.is_empty())
		return
	if edit:
		if special=="materials":
			_button("cancel","取消",445,678,120)
			_button("preview","预览重铸",835,678,153,panel.reforge_pair.size()==2)
		else:
			_button("close","完成调整",1082,602,185)
			if kit.has_talent("c10") and not kit.reforged:
				_button("materials","重铸符文",1082,656,131)
	elif special!="":
		_button("cancel","返回选择",308,431,138)
		var label: String = {"seal":"确认封除","refine":"确认精炼","refresh":"确认刷新"}.get(special,"确认")
		_button("confirm",label,973,431,138,special!="refine" or panel.refine_uid!="")
	else:
		_offers()
		if not panel.cards.is_empty() and kit.has_talent("c1"):
			_button("refresh","刷新  ·  %d"%kit.refresh_left,140,106,133,kit.can_refresh())
		if not kit.refine_targets().is_empty():
			_button("refine","临场精炼",1003,106,130)
		if not panel.selected.is_empty() and kit.can_seal(panel.offer_id,panel.selected):
			_button("seal","封除所选",1145,106,123)
		if kit.is_early_choice(panel.actor_level):
			_button("close","稍后领取",1060 if panel.cards.is_empty() else 1150,34,125)
		if panel.cards.is_empty():
			_zone("decline",Rect2(),{"kind":"decline"})
	if special not in ["","materials","refine"]:
		return
	for host in kit.hosts:
		var pos := _bottle(host)
		var muted: bool = edit and panel.moving!="" and not panel.can_move_to(host)
		var box := Rect2(pos-Vector2(84,44),Vector2(168,126))
		var bounds := Vector2(SOCKET_PITCH,36)
		if edit:
			var mini_row := Rect2(_row(host)-Vector2(134,20),Vector2(268,40))
			if active_host()==host:
				_zone("Row_"+host,mini_row,{"kind":"host","host":host},muted or special!="")
				box = Rect2(pos-Vector2.ONE*66,Vector2.ONE*132)
				bounds = Vector2.ONE*(78 if kit.slots[host].size() <= 5 else 66)
			else:
				box = mini_row
		_zone("Vial_"+host,box,{"kind":"host","host":host},muted or special!="")
		for i in kit.slots[host].size():
			var uid: String = kit.slots[host][i]
			var target := {"kind":"hole","host":host,"slot":i,"uid":uid}
			var disabled: bool = muted or (edit and panel.moving=="" and uid.is_empty())
			if special=="materials":
				disabled = true
			if special=="refine":
				disabled = uid=="" or kit.instances[uid].level!=1
			_zone("RuneSlot_%s_%d"%[host,i+1],Rect2(_socket(host,i)-bounds*.5,bounds),target,disabled)
	if not edit:
		return
	_reserve_rect = _reserve_bounds()
	_zone("Reserve",_reserve_rect,{"kind":"reserve"},special=="materials" or panel.owner_of(panel.moving).is_empty())
	var page_start: int = panel.page*panel.PAGE
	var count := mini(panel.PAGE,panel.reserve.size()-page_start)
	for i in count:
		var uid: String = panel.reserve[page_start+i]
		var disabled: bool = special=="materials" and not kit.reforge_material(uid)
		_zone("Stored_"+uid,Rect2(_stored(i)-Vector2(57,30 if count<=4 else 22),Vector2(114,96 if count<=4 else 66)),{"kind":"stored","uid":uid},disabled)
	if panel.reserve.size()>panel.PAGE:
		_button("prev","‹",1014,530,34,panel.page>0)
		_button("next","›",1143,530,34,page_start+panel.PAGE<panel.reserve.size())

func _reserve_bounds() -> Rect2:
	return Rect2(956,150,250,365)

func reserve_contains(point:Vector2) -> bool:
	return _reserve_rect.has_point(point)

func _lines(key: String, tier: int, host := "") -> Array:
	return RUNE_TEXT.card(key,tier,host)

func _heading(label: String, sub: String) -> void:
	words(label,Vector2(41,39),25,BONE,true,505,HORIZONTAL_ALIGNMENT_LEFT)
	rule(Vector2(640,65),1250,Color(GOLD,.32))
	words(sub,Vector2(636,39),16,AQUA,false,579)


# The inner amber edge is the currently equipped radius. The mint edge
# is the next tier at the same scale, even on a furnace roll starting at II.
func _area_sample(at:Vector2,host:String,tier:int,alpha:float) -> void:
	var old_rank:int=panel.runes.rank(host,"area_up") if not host.is_empty() else 0
	if tier<=old_rank: return
	var old:=1.0+RUNES.stat_bonus("area_up",old_rank)
	var next:=1.0+RUNES.stat_bonus("area_up",tier)
	var outer:=78.0
	var inner:=outer*old/next
	var low:=preload("res://scripts/settings/graphics.gd").workshop_low_flash(get_node_or_null("/root/GameSettings"))
	var wave:=1.0 if low else smoothstep(0.0,0.35,panel.focus_age)
	# Keep highlights inside the stone's card and outside the lettering.
	draw_circle(at,inner,Color(GOLD,0.84*alpha),false,1.25,true)
	var mint:=Color("9bffde",alpha)
	draw_circle(at,outer,mint,false,1.8,true)
	if wave<1.0:
		draw_circle(at,lerpf(inner,outer,wave),Color(mint,(1.0-wave)*0.9),false,2.0,true)
	for dir in [Vector2.LEFT,Vector2.RIGHT]:
		draw_line(at+dir*inner,at+dir*outer,mint,1.4,true)
		LIGHT.diamond(self,at+dir*outer,3.0,mint)

func _offer(i: int) -> void:
	var key: String = panel.cards[i]
	var active: bool = panel.hit.get("rune")==key if panel.finishing else panel.focus_rune()==key
	var muted: bool = panel.finishing and not active
	var x := _card_x(i)
	var age: float = panel.age
	var reveal := clampf((age-i*.075)/.4,0,1)
	var accent := smoothstep(0,.17,panel.focus_age) if active else 0.0
	if panel.finishing:
		accent = (1.0-smoothstep(0,.4,panel.hit.time)*.55) if active else 0.0
	var tint := HONEY if active else BONE
	if i > 0:
		var axis := x-168
		gradient(Rect2(axis,146,1,126),Color(GOLD,0),Color(GOLD,.37))
		gradient(Rect2(axis,272,1,132),Color(GOLD,.37),Color(GOLD,0))
		LIGHT.diamond(self,Vector2(axis,273),6,GOLD)
		LIGHT.diamond(self,Vector2(axis,273),5,DARK)
		LIGHT.diamond(self,Vector2(axis,273),2.3,HONEY)
	var hotkey := preload("res://scripts/settings/controls.gd").label("rune_%d" % (i+1),true)
	var cap := maxf(24,_font.get_string_size(hotkey,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+12)
	cut(Rect2(x-cap*.5,137,cap,24),4,GOLD if active else DARK,tint)
	words(hotkey,Vector2(x,149),14,DARK if active else BONE,true,cap)
	var pos := Vector2(x,243)
	ornament(pos,71.5,active)
	var alpha := reveal*(.4 if active and panel.dragging else .5 if muted else 1.0)
	var drift := sin(panel.clock*2.12+i*1.72)*1.9
	stone(key,pos+Vector2(0,drift+(1-reveal)*17),(114+8*accent)*(.82+.18*reveal+.05*sin(reveal*PI)),accent,alpha)
	var desc: Array = _card_lines[key]
	var tier: int = _card_tiers.get(key,1)
	if active and not panel.finishing and panel.talent_action != "forge":
		var host := str(panel.select_host.get("host",panel.hover.get("host","")))
		if host.is_empty() and not _boosts[key].is_empty():
			host = _boosts[key].keys()[0]
		tier = _boosts[key].get(host,tier)
		if not host.is_empty(): desc = _lines(key,tier,host)
		if key=="area_up" and not host.is_empty() and tier>panel.runes.rank(host,key):
			_area_sample(pos,host,tier,alpha)
			desc = ["金圈当前 · 青圈镶嵌后",desc[1]]
	var title: String = RUNES.NAMES[key]+" "+ROMAN[tier]
	words(title,Vector2(x,343),23,GHOST if muted else tint,true,287)
	words(desc[0],Vector2(x,375),16,GHOST if muted else BONE,false,302)
	words(desc[1],Vector2(x,404),17,GHOST if muted else AQUA,true,302)
	if panel._current():
		var q: Dictionary = panel.runes.queue[0]
		if key==q.fixed or key==q.furnace:
			var label := "首炉定纹" if key==q.fixed else "炉纹 · 新装Ⅱ"
			cut(Rect2(x-52,288,104,23),5,DARK,GOLD)
			words(label,Vector2(x,299),14,GOLD)
		elif not _partners.get(key,{}).is_empty():
			var pair: Dictionary = _partners[key]
			var title_link := "与%s的%s联动" % [RUNES.host_name(pair.host),pair.mate]
			words(title_link,Vector2(x+86,150),13,AQUA,false,126)


func _refine_detail() -> void:
	var uid: String = panel.refine_uid
	if not panel.runes.instances.has(uid):
		words("在下方选择一枚已装备的Ⅰ级符文",Vector2(640,242),21,BONE,true,580)
		return
	var item: Dictionary = panel.runes.instances[uid]
	var host: String = panel.owner_of(uid)
	stone(item.rune,Vector2(427,250),115,0.75)
	words(panel._name(uid)+" → Ⅱ",Vector2(508,219),22,BONE,true,432,HORIZONTAL_ALIGNMENT_LEFT)
	words(value_text(item.rune,item.level,host),Vector2(508,252),16,DULL,false,454,HORIZONTAL_ALIGNMENT_LEFT)
	words("精炼后  "+value_text(item.rune,2,host),Vector2(508,285),14,HONEY,false,465,HORIZONTAL_ALIGNMENT_LEFT)

func _special() -> void:
	var kit = panel.runes
	var action: String = panel.talent_action
	if action=="refine":
		_heading("临场精炼","消耗本次奖励，将一枚已装符文升到Ⅱ级")
		_refine_detail()
	else:
		var title := "刷新符文"
		var detail := "重新抽取候选符文，消耗一次刷新"
		if action=="seal":
			title = "封除「%s」"%RUNES.NAMES[panel.selected]
			detail = "本局升级不再抽到这枚符文，保留其他候选"
			stone(panel.selected,Vector2(640,207),130,1)
		_heading(title,"请确认本次操作")
		words(detail,Vector2(640,318),18,BONE,true,774)
	var warning := "确认后消耗本次奖励" if action=="refine" else "此操作无法撤回"
	if panel._has_bonus_card():
		var q: Dictionary = kit.queue[0]
		var warn := PackedStringArray()
		if q.fixed!="" and (action!="seal" or panel.selected==q.fixed):
			warn.append("将失去首炉定纹，主料不退")
		if q.furnace!="" and (action!="seal" or panel.selected==q.furnace):
			warn.append("将失去炉纹Ⅱ级机会")
		if warn.size():
			warning = " · ".join(warn)
	words(warning,Vector2(640,431),15,GOLD,false,515)

func equipped_tip() -> Dictionary:
	if not panel.visible or panel.mode!="reward" or panel.finishing or panel.talent_action not in ["","refine"]:
		return {}
	var target: Dictionary = panel.hover
	if target.get("kind")!="hole":
		return {}
	var host: String = target.host
	var slot: int = target.slot
	# Read the old instance from this exact socket, even if the incoming
	# rune is incompatible or would upgrade a different socket.
	var slots: Array = panel.runes.slots.get(host,[])
	if slot<0 or slot>=slots.size():
		return {}
	var uid: String = slots[slot]
	var item: Dictionary = panel.runes.instances.get(uid,{})
	if item.is_empty():
		return {}
	# Keep the popover steady across a row of sockets. Leave both the
	# selected bottle and the whole row of replacement targets exposed.
	var bottle := _bottle(host)
	var width := 324.0
	var gap := maxf(88.0,panel.runes.slots[host].size()*SOCKET_PITCH*0.5+12)
	var x := bottle.x+gap if bottle.x<=640 else bottle.x-gap-width
	var link: Dictionary = panel.runes.partner_for(item.rune,host,"",true)
	var rect := Rect2(x,bottle.y-50,width,119)
	if not link.is_empty():
		rect.position.y -= 22
		rect.size.y += 22
	var detail := "%s · 符文位 %d / %d"%[RUNES.host_name(host),slot+1,slots.size()]
	detail += panel._catalyst_note(host,item.rune)
	return {"uid":uid,"host":host,"slot":slot,"rune":item.rune,"rect":rect,
		"title":panel._name(uid),"detail":detail,"body":value_text(item.rune,item.level,host),"pair":link}

func _draw_equipped_tip() -> void:
	var tip := equipped_tip()
	if tip.is_empty():
		return
	var rect: Rect2 = tip.rect
	var p := rect.position
	draw_style_box(_tip_box,rect)
	LIGHT.tip_trim(self,rect,GOLD)
	stone(tip.rune,p+Vector2(38,33),48,0.25)
	words(tip.title,p+Vector2(68,23),20,GOLD,true,164,HORIZONTAL_ALIGNMENT_LEFT)
	words("已满级" if panel.runes.instances[tip.uid].level == 3 else "已装备",p+Vector2(282,24),14,HONEY)
	words(tip.detail,p+Vector2(68,47),14,DULL,false,rect.size.x-84,HORIZONTAL_ALIGNMENT_LEFT)
	draw_line(p+Vector2(17,62),p+Vector2(rect.size.x-17,62),Color("#967442"))
	var width := rect.size.x-34
	var height := _font.get_multiline_string_size(tip.body,HORIZONTAL_ALIGNMENT_LEFT,width,15).y
	var baseline := p+Vector2(17,88-height*.5+_font.get_ascent(15))
	draw_multiline_string(_font,baseline,tip.body,HORIZONTAL_ALIGNMENT_LEFT,width,15,-1,BONE)
	if not tip.pair.is_empty():
		words("搭配%s · %s" % [tip.pair.mate,RUNE_TEXT.short_link(tip.pair.hint)],p+Vector2(17,126),14,GOLD,false,width,HORIZONTAL_ALIGNMENT_LEFT)

func _focus_link() -> String:
	var key: String = panel.focus_rune()
	if key=="" or panel.finishing:
		return ""
	var host := str(panel.select_host.get("host",panel.hover.get("host",panel.replace_host)))
	var link: Dictionary = _partners.get(key,{})
	if not host.is_empty():
		var replacement := str(panel.select_host.get("old",""))
		if host == panel.replace_host and panel.hover.get("kind")=="hole":
			replacement = str(panel.hover.get("uid",""))
		link = panel.runes.partner_for(key,host,replacement)
	if link.is_empty():
		return ""
	return "%s＋%s　%s" % [RUNES.host_name(link.host),link.mate,RUNE_TEXT.short_link(link.hint)]

func _hint() -> String:
	if panel.notice_time>0 and not (panel.notice.begins_with("战斗暂停中") and panel.focus_rune()!=""):
		return panel.notice
	var key: String = panel.focus_rune()
	var host := str(panel.hover.get("host",""))
	if not panel.replace_host.is_empty():
		if panel.hover.get("uid","")!="" and host==panel.replace_host:
			return "换下「%s」，旧符文移至备用区"%panel._name(panel.hover.uid)
		return "%s已满 · 点选要替换的孔位，旧符文移至备用区"%RUNES.host_name(panel.replace_host)
	if edit:
		if panel.talent_action=="materials":
			return "选取两枚备用Ⅰ级符文  %d / 2 · 预览不消耗材料"%panel.reforge_pair.size()
		if panel.moving!="":
			if host!="" and not panel.can_move_to(host):
				return "技能不适配或已有同名符文"
			if panel.hover.get("uid","") not in ["",panel.moving] and host!="":
				return "换下「%s」，旧符文移至备用区"%panel._name(panel.hover.uid)
			return "点选亮起的孔位移装，或拖入备用区"
		return "移装保留等级"
	if key=="":
		if panel.cards.is_empty():
			return "仍可选择临场精炼" if not panel.runes.refine_targets().is_empty() else ""
		return ""
	var ups: Dictionary = _boosts.get(key,{})
	if host=="" and not ups.is_empty():
		host = ups.keys()[0]
	if not panel.select_host.is_empty():
		host = panel.select_host.host
	if host!="":
		var a: Dictionary = panel.target_for(host)
		if a.is_empty():
			return "%s无法镶嵌「%s」"%[RUNES.host_name(host),RUNES.NAMES[key]]
		var note: String = panel._catalyst_note(host,key)
		if a.kind=="upgrade":
			return "%s · %s %s → %s    %s%s"%[RUNES.host_name(host),RUNES.NAMES[key],ROMAN[a.level-1],ROMAN[a.level],value_text(key,a.level,host),note]
		if a.kind=="swap":
			if not panel.select_host.is_empty():
				return "%s · 替换「%s」，旧符文移至备用区"%[RUNES.host_name(host),panel._name(panel.select_host.old)]
			return RUNES.host_name(host)+"已满 · 选定后指定替换孔位"
		if panel.hover.get("uid","")!="" and panel.select_host.is_empty():
			return "这个孔位已有符文，选择空孔或点击药瓶自动装入"
		var effect := value_text(key,a.level,host).replace("本技能","").replace("本招","")
		return "%s · %s" % [RUNES.host_name(host),effect]
	var usable: Array = _targets.get(key,[])
	if usable.size() == 1:
		return "仅可镶入%s" % RUNES.host_name(usable[0])
	return "选择药瓶，镶入%s" % RUNES.NAMES[key]

func _enter_hint(center: Vector2, action: String, pixels: int) -> void:
	var cap := FOLIO.INPUT.width(_font, "Enter")
	var label_width := _titles.get_string_size(action,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	var start := center - Vector2((cap + 9 + label_width) * 0.5, 0)
	FOLIO.INPUT.draw(self, start, "Enter")
	words(action, start + Vector2(cap + 9 + label_width * 0.5, 0), pixels, BONE, true)


func _top() -> void:
	var kit = panel.runes
	if panel.talent_action=="forge":
		_heading("重铸符文","选择一枚新符文，确认后收入备用区")
		for i in panel.cards.size():
			_offer(i)
		words("确认后消耗「%s」和「%s」"%[panel._name(panel.reforge_pair[0]),panel._name(panel.reforge_pair[1])],Vector2(640,468),17,GOLD,false,720)
	elif panel.talent_action!="":
		_special()
	else:
		var level: int = kit.reward_level(panel.offer_id)
		var title := "升级奖励" if level>0 else "获得符文"
		if not panel.finishing and kit.is_early_choice(panel.actor_level):
			title = "起手试配"
		var sub := ""
		if kit.ten_bolt_slots:
			sub = "空编出战 · 魔法弹可装备 %d 枚符文" % RUNES.TEN_BOLT_SOCKET_COUNT
		if kit.pending_count() > (0 if panel.finishing else 1):
			sub += "    待领 %d 份"%kit.pending_count()
		_heading(title,sub)
		if level > 0 and not panel.cards.is_empty() and not kit.is_early_choice(panel.actor_level):
			words("Lv. %d   →   Lv. %d"%[maxi(1,level-1),level],Vector2(1152,39),18,AQUA,true,198)
		var prompt := "选择一枚符文"
		if panel.finishing:
			prompt = "升级完成" if panel.hit.get("upgrade",false) else "镶嵌完成"
		if panel.cards.is_empty():
			prompt = "暂无可选符文"
		words(prompt,Vector2(640,110),24,BONE,true,230)
		for side in [-1,1]:
			var p := Vector2(640+side*105,110)
			rule(p+Vector2(side*54,0),100,Color(GOLD,.48))
			LIGHT.diamond(self,p,3,GOLD)
		for i in panel.cards.size():
			_offer(i)
		if panel.cards.is_empty() and not panel.finishing:
			_enter_hint(Vector2(640,246), "继续战斗", 21)
		FRAME.rule(self,Vector2(117,433),Vector2(1163,433))
		var link := _focus_link()
		var accent := HONEY if panel.notice_time>0 or panel.focus_rune()!="" else BONE
		var y := 466 if link == "" else 451
		var confirm: bool = not panel.select_host.is_empty() and not panel.cards.is_empty() and not panel.finishing
		words(_hint(),Vector2(640,y),17,accent,true,810 if confirm else 982)
		if confirm:
			_enter_hint(Vector2(1100,y+6), "确认", 16)
		if link!="":
			words(link,Vector2(640,474),14,AQUA,false,939)

func _rack() -> void:
	var kit = panel.runes
	var focus: String = panel.focus_rune()
	var looking: bool = not focus.is_empty() or not panel.moving.is_empty()
	var refine: bool = panel.talent_action=="refine"
	var mat: bool = panel.talent_action=="materials"
	for host: String in kit.hosts:
		var pos := _bottle(host)
		var a: Dictionary = panel.target_for(host)
		var compatible := true
		if looking:
			compatible = panel.can_move_to(host) if edit else not a.is_empty()
		var muted: bool = not compatible or mat or (panel.replace_host!="" and panel.replace_host!=host)
		var flash: bool = panel.hit.get("host","")==host
		var over: bool = panel.hover.get("host","")==host or panel.select_host.get("host","")==host
		var highlight: bool = (over or flash or (edit and not looking and panel.preferred==host)) and not muted
		var pulse := minf(1.0,panel.hit.time/.58) if flash else 1.0
		var display := str(kit.borrowed_skill) if host==kit.borrowed_owner and kit.borrowed_skill!="" else host
		bottle(display,pos,edit,looking,muted,highlight,pulse)
		var title := RUNES.host_name(display)
		if display!=host:
			title += " · 借"+RUNES.host_name(host)
		words(title,pos+Vector2(0,63),16,Color("716668") if muted else AQUA if highlight else BONE,true,175)
		if not a.is_empty() and not muted and not flash and (a.kind!="equip" or a.level==2):
			var label := "替换" if a.kind=="swap" else "新装Ⅱ"
			if a.kind=="upgrade":
				label = "升"+ROMAN[a.level]
			words(label,pos+Vector2(66,0),14,HONEY if a.kind=="swap" else AQUA,true,57)
		var radius := 14.5
		for i in kit.slots[host].size():
			var uid: String = kit.slots[host][i]
			var here: bool = not muted and not panel.hover.get("disabled",false) and panel.hover.get("host")==host and panel.hover.get("slot")==i
			var chosen: bool = panel.select_host.get("host")==host and panel.select_host.get("slot")==i
			var mark: bool = chosen or here or (flash and panel.hit.slot==i) or (uid!="" and uid==panel.moving)
			if here and not a.is_empty() and a.kind!="swap" and uid!="" and a.slot!=i:
				mark = false
			if refine:
				mark = uid!="" and kit.instances[uid].level==1
			elif not a.is_empty() and a.kind!="swap":
				mark = mark or (uid=="" if a.kind=="equip" else a.slot==i)
			elif panel.replace_host==host:
				mark = true
			var resting: bool = display!=host and not uid.is_empty() and not kit.supports(display,kit.instances[uid].rune)
			var at := _socket(host,i)
			var hidden_item: bool = (panel.dragging and uid==panel.moving) or (flash and panel.hit.slot==i and panel.hit.time<.2 and not panel.hit.upgrade)
			badge("" if hidden_item else uid,at,mark and not muted,muted or (refine and not mark) or resting,radius)
			if chosen or (here and (mark or uid!="")) or (refine and uid==panel.refine_uid and uid!=""):
				LIGHT.diamond(self,at+Vector2.DOWN*(radius+5),3,HONEY)
			if not muted and a.get("kind")=="upgrade" and a.slot==i:
				words("↑",at+Vector2(11,-13),14,HONEY,true,20)

func _display_host(host: String) -> String:
	var kit = panel.runes
	return str(kit.borrowed_skill) if host == kit.borrowed_owner and kit.borrowed_skill!="" else host


func _draw_editor() -> void:
	var kit = panel.runes
	var active := active_host()
	var replacing:bool = not panel.replace_host.is_empty()
	_heading("替换符文" if replacing else ("魔法弹" if kit.ten_bolt_slots else "调整符文"),"")
	for axis in [331,932]:
		draw_line(Vector2(axis,88),Vector2(axis,649),Color(GOLD,.22))
		LIGHT.diamond(self,Vector2(axis,367),6,GOLD)
		LIGHT.diamond(self,Vector2(axis,367),5,DARK)
		LIGHT.diamond(self,Vector2(axis,367),2,HONEY)
	FRAME.section(self,Vector2(47,121),"已装备技能",242)
	FRAME.section(self,Vector2(969,121),"备用符文",245)
	if active.is_empty():
		return
	ornament(HUB,ORBIT)
	bottle(_display_host(active),HUB,true,true,false,true,1.0)
	for host: String in kit.hosts:
		var row := _row(host)
		var slots: Array = kit.slots[host]
		var muted:bool = panel.moving!="" and not panel.can_move_to(host)
		var hover: bool = panel.hover.get("host")==host and not panel.hover.get("disabled",false) and not muted
		var title := RUNES.host_name(_display_host(host))
		if _display_host(host)!=host:
			title += " · 借"+RUNES.host_name(host)
		var tint := GHOST if muted else HONEY if active==host else AQUA if hover else BONE
		if hover: FRAME.highlight(self,Rect2(row-Vector2(134,20),Vector2(268,40)),false)
		flask_icon(_display_host(host),Vector2(72,row.y+3),48,0.35 if muted else 1.0)
		words(title,Vector2(115,row.y),18,tint,true,122,HORIZONTAL_ALIGNMENT_LEFT)
		words("%d / %d" % [slots.size()-slots.count(""),slots.size()],Vector2(271,row.y),15,tint,false,65)
		for i in slots.size():
			var uid: String = slots[i]
			var pointed: bool = hover and panel.hover.get("slot",-1)==i
			var mark: bool = pointed or uid!="" and uid==panel.moving
			var rest: bool = host!=_display_host(host) and uid!="" and not kit.supports(_display_host(host),kit.instances[uid].rune)
			var at := _socket(host,i)
			var radius := (38 if slots.size()<=5 else 31) if host==active else 13
			if host==active and not pointed and (mark or replacing):
				FRAME.ring(self,at,radius,AQUA if mark else GOLD,true)
			var available: bool = not panel.moving.is_empty() and not muted and (uid=="" or replacing)
			badge("" if panel.dragging and uid==panel.moving else uid,at,mark or available,muted or rest,radius,pointed)
	_draw_reserve()
	var uid: String = panel.preview_uid(active)
	var item:Dictionary = kit.instances.get(uid,{})
	if not item.is_empty():
		words(panel._name(uid),Vector2(631,574),22,HONEY,true)
		var host:String=panel.owner_of(uid)
		var note:String=panel._catalyst_note(host,item.rune) if host!="" else ""
		if kit.marks.has(uid): note+=" · 已触发"
		if item.level==3: note+=" · 已满级"
		effect_line(item.rune,item.level,host,note,Vector2(631,607))
		if host!="":
			var pair: Dictionary = kit.partner_for(item.rune,host,"",true)
			if not pair.is_empty():
				words("与%s联动 · %s" % [pair.mate,RUNE_TEXT.short_link(pair.hint)],Vector2(631,633),14,GOLD,false,553)
	else:
		words(RUNES.host_name(active),Vector2(631,581),21,HONEY,true)
		words("可在备用区选择符文" if panel.reserve.size() else "暂无已装符文",Vector2(631,614),16,DULL)
	words(_hint(),Vector2(631,657),15,HONEY if panel.notice_time>0 else DULL,false,574)


func _draw_reserve() -> void:
	var on: bool = panel.hover.get("kind") in ["stored","reserve"] and not panel.hover.get("disabled",false)
	if on or panel.dragging:
		cut(_reserve_rect,9,Color("#86532918"),Color(HONEY,.36))
	if panel.reserve.is_empty():
		words("拖至此处卸下符文",_reserve_rect.get_center(),17,DULL,false,236)
	else:
		var start: int = panel.page*panel.PAGE
		var count: int = mini(panel.PAGE,panel.reserve.size()-start)
		for i in count:
			var uid: String = panel.reserve[start+i]
			var pointed: bool = on and uid==panel.hover.get("uid","")
			var mark: bool = uid==panel.moving or uid in panel.reforge_pair or pointed
			var pos := _stored(i)
			var compact := count>4
			badge("" if panel.dragging and uid==panel.moving else uid,pos,mark,false,18 if compact else 30,pointed)
			words(panel._name(uid),pos+Vector2(0,32 if compact else 50),13 if compact else 15,HONEY if mark else BONE,false,120)
	if panel.reserve.size()>panel.PAGE:
		words("%d / %d" % [panel.page+1,ceili(panel.reserve.size()/float(panel.PAGE))],Vector2(1079,530),14,DULL)
	FRAME.rule(self,Vector2(966,554),Vector2(1216,554))


func _effects() -> void:
	if panel.dragging:
		var key := str(panel.selected)
		if edit and panel.runes.instances.has(panel.moving):
			key = panel.runes.instances[panel.moving].rune
		for i in range(1,panel.trail.size()):
			var f: float = float(i)/panel.trail.size()
			draw_line(panel.trail[i-1],panel.trail[i],Color(GOLD,f*.72),1+f*3,true)
		stone(key,panel.pointer,73,1)
	if panel.hit.is_empty():
		return
	var h: Dictionary = panel.hit
	var elapsed: float = h.time
	var dest := Vector2(640,585)
	if h.host!="":
		dest = _socket(h.host,h.slot)
	elif h.uid in panel.reserve:
		var n: int = panel.reserve.find(h.uid)-panel.page*panel.PAGE
		if n<0 or n>=panel.PAGE:
			return
		dest = _stored(n)
	var from: Vector2 = h.get("origin",_bottle(h.host) if h.host!="" else dest)
	var travel := .13 if h.get("from_drag",false) else .32 if h.has("origin") else .18
	if elapsed<travel:
		var t := smoothstep(0,travel,elapsed)
		var bend := Vector2(0,-minf(52,from.distance_to(dest)*.16))
		var pos := from.lerp(dest,t)+bend*sin(t*PI)
		for i in range(1,7):
			var v := maxf(0,t-i*.025)
			var trail := from.lerp(dest,v)+bend*sin(v*PI)
			LIGHT.halo(self,trail,18-i,Color(GOLD,(1-i*.14)*.65))
		stone(h.rune,pos,lerpf(64,23,t),1)
	if h.host!="":
		fx("bless",_bottle(h.host)+Vector2.DOWN*41,maxf(0,elapsed-travel*.5)*3.45,.9,.95)
	elapsed -= travel*.8
	fx("collect" if h.upgrade else "hit",dest+Vector2.DOWN*(33 if h.upgrade else 27),elapsed*(1.83 if h.upgrade else 1.36),1.08)

func _draw() -> void:
	if not is_instance_valid(panel) or not panel.runes:
		return
	if edit:
		_draw_editor()
		FOLIO.keys(self,["左键|选择 / 拖动","右键|卸下","Esc|取消" if panel.replace_host!="" or panel.moving!="" else "Esc|返回战斗"])
	else:
		_top()
		if panel.talent_action in ["","refine"]:
			_rack()
		if panel.talent_action=="" and not panel.finishing:
			if panel.cards.is_empty():
				FOLIO.keys(self,["Enter|跳过"])
			elif panel.dragging:
				FOLIO.keys(self,["左键|松开镶嵌","Esc|取消拖动"])
			elif not panel.selected.is_empty():
				FOLIO.keys(self,["左键|点击药瓶 / 孔位" if panel.replace_host=="" else "左键|选择替换孔位","← →|选择目标","Enter|确认","Esc|取消选择"])
			else:
				var labels := PackedStringArray()
				for i in panel.cards.size():
					labels.append(preload("res://scripts/settings/controls.gd").label("rune_%d"%(i+1),true))
				FOLIO.keys(self,[" / ".join(labels)+"|选择符文","左键|点选 / 拖动"])
	for item in controls:
		var over: bool = panel.hover.get("kind")==item.id and item.enabled
		if edit and item.id=="close":
			var r:Rect2 = item.box
			FRAME.plate(self,r,Color("ffda78") if over else Color("edc362"),Color("b67724"),HONEY,7)
			FRAME.plate(self,r.grow(-3),Color.TRANSPARENT,Color.TRANSPARENT,Color(HONEY,.55),5)
			words(item.text,item.box.get_center(),20,BONE,true)
		else:
			cut(item.box,6,GOLD if over else DARK,GOLD if over else Color("#8d754f") if item.enabled else Color("#765236"))
			words(item.text,item.box.get_center(),15,DARK if over else BONE if item.enabled else GHOST,over,item.box.size.x-6)
	if not edit and not panel.cards.is_empty() and panel.talent_action=="" and panel.clock<1.1:
		fx("rise",Vector2(640,240),panel.clock*2.55,1.4,.62*(1.0-smoothstep(.32,1.04,panel.clock)))
	_effects()
	_draw_equipped_tip()
	if not edit and not panel.cards.is_empty() and panel.runes.introductory and panel.talent_action=="" and not panel.finishing and panel.runes.reward_level(panel.offer_id)==2:
		_lesson()

func _lesson():
	var choosing:bool=panel.selected.is_empty()
	var t:float=(sin(panel.clock*4)+1)*0.5
	var tint:=Color("ffcf77")
	# Keep the tutorial cue outside the number keys, descriptions and sockets.
	var anim:=7.0*t
	if choosing:
		for i in panel.cards.size():
			_point(Vector2(_card_x(i),128+anim*.6),tint)
	else:
		for host in panel.runes.hosts:
			if panel.target_for(host).is_empty(): continue
			var center:=_bottle(host)
			draw_arc(center,44+anim*0.4,0,TAU,48,Color(tint,0.52+0.4*t),2.3,true)
			_point(center+Vector2(0,-52+anim),tint)

func _point(at:Vector2,c:Color):
	draw_polyline(PackedVector2Array([at+Vector2(-8,-6),at+Vector2(0,1),at+Vector2(8,-6)]),c,3.0,true)
