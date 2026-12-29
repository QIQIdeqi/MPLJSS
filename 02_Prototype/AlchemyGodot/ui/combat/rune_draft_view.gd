extends "res://ui/combat/rune_draft_art.gd"
## The whole stone and its description form one large target. The same control
## bounds are used for painted states, pointer capture and keyboard selection.
const SOCKET_PITCH := 38.0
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
	return 640.0+(i-(panel.cards.size()-1)*.5)*275

func reward_origin(key: String) -> Vector2:
	var index: int = panel.cards.find(key)
	if index < 0 or panel.talent_action=="refine":
		return Vector2(427,250)
	return Vector2(_card_x(index),178)

func _bottle(host: String) -> Vector2:
	var hosts: Array = panel.runes.hosts
	return Vector2(640+(hosts.find(host)-(hosts.size()-1)*.5)*176,365 if edit else 515)

func _socket(host: String, i: int) -> Vector2:
	var count: int = panel.runes.slots[host].size()
	return Vector2(_bottle(host).x+(i-(count-1)*.5)*SOCKET_PITCH,475 if edit else 608)

func _stored(n: int) -> Vector2:
	var count := mini(panel.PAGE,panel.reserve.size()-panel.PAGE*panel.page)
	return Vector2(640+(n-(count-1)*.5)*39,585)

func _zone(id: String, bounds: Rect2, target: Dictionary, disabled := false) -> void:
	var button: Button = SKIP_BUTTON.new() if id == "decline" else Button.new()
	button.name = id
	button.focus_mode = FOCUS_NONE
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

func hit_at(at: Vector2) -> Dictionary:
	for i in range(zones.size()-1,-1,-1):
		if zones[i].get_rect().has_point(at):
			return zones[i].get_meta(&"zone")
	return {}

func _button(action: String, title: String, x: float, y: float, w: float, enabled := true) -> void:
	var box := Rect2(x-w/2,y-17,w,34)
	_zone(action,box,{"kind":action},not enabled)
	controls.append({"id":action,"text":title,"box":box,"enabled":enabled})

func _offers() -> void:
	for i in panel.cards.size():
		var rune: String = panel.cards[i]
		_zone("Offer_"+rune,Rect2(_card_x(i)-126,105,252,297),{"kind":"card","rune":rune})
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
			_button("close","继续战斗  Esc",640,681,172)
			if kit.has_talent("c10") and not kit.reforged:
				_button("materials","重铸符文",990,585,121)
	elif special!="":
		_button("cancel","返回选择",308,431,138)
		var label: String = {"seal":"确认封除","refine":"确认精炼","refresh":"确认刷新"}.get(special,"确认")
		_button("confirm",label,973,431,138,special!="refine" or panel.refine_uid!="")
	else:
		_offers()
		if not panel.cards.is_empty():
			_button("refresh","刷新  ·  %d"%kit.refresh_left,308,431,133,kit.can_refresh())
		if not kit.refine_targets().is_empty():
			_button("refine","临场精炼",973,431,133)
		if not panel.selected.is_empty() and kit.can_seal(panel.offer_id,panel.selected):
			_button("seal","封除所选",1124,431,119)
		if kit.is_early_choice(panel.actor_level):
			_button("close","稍后领取",1060 if panel.cards.is_empty() else 1150,56,125)
		if panel.cards.is_empty():
			_zone("decline",Rect2(),{"kind":"decline"})
	if special not in ["","materials","refine"]:
		return
	for host in kit.hosts:
		var pos := _bottle(host)
		var muted: bool = edit and panel.moving!="" and not panel.can_move_to(host)
		_zone("Vial_"+host,Rect2(pos-Vector2(77,82 if edit else 51),Vector2(154,174 if edit else 126)),{"kind":"host","host":host},muted or special!="")
		var bounds := Vector2(SOCKET_PITCH,36)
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
	_zone("Reserve",_reserve_rect,{"kind":"reserve"},special=="materials")
	var page_start: int = panel.page*panel.PAGE
	for i in mini(panel.PAGE,panel.reserve.size()-page_start):
		var uid: String = panel.reserve[page_start+i]
		var disabled: bool = special=="materials" and not kit.reforge_material(uid)
		_zone("Stored_"+uid,Rect2(_stored(i)-Vector2(19,20),Vector2(38,40)),{"kind":"stored","uid":uid},disabled)
	if panel.reserve.size()>panel.PAGE:
		_button("prev","‹",_reserve_rect.position.x+22,_reserve_rect.get_center().y,34,panel.page>0)
		_button("next","›",_reserve_rect.end.x-22,_reserve_rect.get_center().y,34,page_start+panel.PAGE<panel.reserve.size())

func _reserve_bounds() -> Rect2:
	var w := maxf(432,144+39*mini(panel.PAGE,panel.reserve.size()))
	return Rect2(640-w*.5,564,w,42)

func _lines(key: String, tier: int, host := "") -> Array:
	return [RUNES.description_for(key,host),RUNES.tier_hint(key,tier,host)]

func _heading(label: String, sub: String) -> void:
	var wing := maxf(97,_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,32).x*.5+31)
	for side in [-1,1]:
		var p := Vector2(640+side*wing,42)
		LIGHT.diamond(self,p,4,GOLD)
		LIGHT.diamond(self,p+Vector2(side*10,0),1.55,GOLD)
		rule(p+Vector2(side*92,0),150,Color(GOLD,.65))
	rule(Vector2(640,10),165,GOLD)
	LIGHT.diamond(self,Vector2(640,10),3.7,GOLD)
	words(label,Vector2(640,41),30,BONE,true,520)
	words(sub,Vector2(640,76),15,DULL,false,725)

func _caption(key: String, x: float, muted: bool) -> void:
	var hosts: Array = _targets[key]
	var upgrades: Dictionary = _boosts[key]
	var tint := GHOST if muted else DULL
	if panel.finishing:
		if key==panel.hit.get("rune"):
			words("已强化" if panel.hit.upgrade else "已镶嵌",Vector2(x,379),15,HONEY,true)
		return
	if upgrades.size() and panel.talent_action!="forge":
		var msg := PackedStringArray()
		for host in upgrades:
			msg.append(RUNES.host_name(host)+" ↑"+ROMAN[upgrades[host]])
		if upgrades.size()<hosts.size():
			msg.append("另可新装")
		words("  ".join(msg) if msg.size()<=3 else "可升级 %d 项 · 下方查看"%upgrades.size(),Vector2(x,379),14,HONEY,false,222)
	elif hosts.size()==panel.runes.hosts.size() and hosts.size()>2:
		words("任选一招生效",Vector2(x,379),15,tint)
	elif hosts.size()<=2:
		var width := 0.0
		for host in hosts:
			width += RUNES.host_name(host).length()*14+40
		var left := x-width*.5
		for host in hosts:
			disk(host,Vector2(left+16,379))
			var name_width := RUNES.host_name(host).length()*14
			words(RUNES.host_name(host),Vector2(left+33,379),14,tint,false,name_width+4,HORIZONTAL_ALIGNMENT_LEFT)
			left += name_width+40
	else:
		for i in hosts.size():
			disk(hosts[i],Vector2(x+(i-(hosts.size()-1)*.5)*34,379))

# The inner amber edge is the currently equipped radius. The mint edge
# is the next tier at the same scale, even on a furnace roll starting at II.
func _area_sample(at:Vector2,host:String,tier:int,alpha:float) -> void:
	var old_rank:int=panel.runes.rank(host,"area_up") if not host.is_empty() else 0
	if tier<=old_rank: return
	var old:=1.0+RUNES.stat_bonus("area_up",old_rank)
	var next:=1.0+RUNES.stat_bonus("area_up",tier)
	var outer:=83.0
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
	var muted: bool = not active and (panel.finishing or panel.focus_rune()!="")
	var x := _card_x(i)
	var age: float = panel.age
	var reveal := clampf((age-i*.075)/.4,0,1)
	var accent := smoothstep(0,.17,panel.focus_age) if active else 0.0
	if panel.finishing:
		accent = (1.0-smoothstep(0,.4,panel.hit.time)*.55) if active else 0.0
	var edge := Color("#dbb96d92") if active else Color("#99876561")
	gradient(Rect2(x-119,126,238,180),Color("#321a0b00"),Color("#321a0b91"))
	gradient(Rect2(x-119,306,238,82),Color("#321a0b91"),Color("#21130da0"))
	draw_colored_polygon(PackedVector2Array([Vector2(x-119,388),Vector2(x+119,388),Vector2(x+109,398),Vector2(x-109,398)]),Color("#21130da0"))
	for side in [-1,1]:
		gradient(Rect2(x+side*119,200,1,188),Color(edge,0),edge)
		draw_line(Vector2(x+side*119,388),Vector2(x+side*109,398),edge,1,true)
		LIGHT.diamond(self,Vector2(x+side*114,393),2.25,GOLD if active else edge)
	draw_line(Vector2(x-109,398),Vector2(x+109,398),edge)
	var t: float = panel.clock
	var pos := Vector2(x,183+sin(t*2.12+i*1.72)*2.8-9*accent+(1-reveal)*22)
	var light := accent*(.92+.08*sin(t*5))
	var alpha := reveal*(.44 if active and panel.dragging else .85 if muted else 1.0)
	stone(key,pos,(132+22*accent)*(.82+.18*reveal+.05*sin(reveal*PI)),light,alpha,.022*sin(t*1.64+i)-.04*accent)
	if active:
		LIGHT.star(self,pos+Vector2(-35,-43),2.8+2.2*sin(t*3.8),BONE)
		for side in [-1,1]:
			var d: float = RUNES.NAMES[key].length()*14.5+12.0
			LIGHT.diamond(self,Vector2(x+side*d,275),3,GOLD)
			rule(Vector2(x+side*(d+20),275),41,Color(GOLD,.66))
	var tint := DULL if muted else BONE
	words(RUNES.NAMES[key],Vector2(x,275),26,Color("#ffe3a1") if active else tint,true,192)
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
			desc=["金圈当前 · 青圈镶嵌后",desc[1]]
	words(desc[0],Vector2(x,321 if desc[1]=="" else 310),16,tint,false,222)
	words(ROMAN[tier]+"　"+desc[1],Vector2(x,335),16,GHOST if muted else HONEY,false,222)
	rule(Vector2(x,357),162,Color(GOLD,.47))
	_caption(key,x,muted)
	if panel._current():
		var q: Dictionary = panel.runes.queue[0]
		if key==q.fixed or key==q.furnace:
			var label := "首炉定纹" if key==q.fixed else "炉纹 · 新装Ⅱ"
			cut(Rect2(x-52,226,104,23),5,DARK,GOLD)
			words(label,Vector2(x,237),14,GOLD)
		elif not _partners.get(key,{}).is_empty():
			var pair: Dictionary = _partners[key]
			var title := "联动 · %s＋%s" % [RUNES.host_name(pair.host),pair.mate]
			cut(Rect2(x-92,226,184,23),5,DARK,GOLD)
			words(title,Vector2(x,237),14,HONEY,false,176)

func _detail() -> void:
	var kit = panel.runes
	var uid: String = panel.refine_uid if panel.talent_action=="refine" else panel.preview_uid()
	if not kit.instances.has(uid):
		if edit:
			words("选中已装或备用的符文，查看效果并调整位置",Vector2(640,174),18,DULL,false,630)
		else:
			words("在下方选择一枚已装备的Ⅰ级符文",Vector2(640,242),21,BONE,true,580)
		return
	var item: Dictionary = kit.instances[uid]
	var host: String = panel.owner_of(uid)
	var start := 178 if edit else 250
	stone(item.rune,Vector2(427,start),115,0.75)
	var title: String = panel._name(uid)
	if not edit:
		title += " → Ⅱ"
	words(title,Vector2(508,start-31),22,BONE,true,432,HORIZONTAL_ALIGNMENT_LEFT)
	words(value_text(item.rune,item.level),Vector2(508,start+2),16,DULL,false,454,HORIZONTAL_ALIGNMENT_LEFT)
	var place: String = "备用区" if host=="" else "已装于"+RUNES.host_name(host)+panel._catalyst_note(host,item.rune)
	if item.level == 3:
		place += " · 已满级，本局不再抽到"
	if kit.marks.has(uid):
		place += " · 已触发"
	if not edit:
		place = "精炼后  "+value_text(item.rune,2)
	words(place,Vector2(508,start+35),14,HONEY,false,465,HORIZONTAL_ALIGNMENT_LEFT)
	if edit and host!="":
		var link: Dictionary = kit.partner_for(item.rune,host,"",true)
		if not link.is_empty():
			words("与%s联动 · %s"%[link.mate,RUNE_TEXT.short_link(link.hint)],Vector2(508,start+60),14,GOLD,false,505,HORIZONTAL_ALIGNMENT_LEFT)

func _special() -> void:
	var kit = panel.runes
	var action: String = panel.talent_action
	if action=="refine":
		_heading("临场精炼","消耗本次奖励，将一枚已装符文升到Ⅱ级")
		_detail()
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
	var x := bottle.x+88 if bottle.x<=640 else bottle.x-88-width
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
		return "点击或拖动符文移装，右键卸下 · 移装保留等级"
	if key=="":
		if panel.cards.is_empty():
			return "仍可选择临场精炼" if not panel.runes.refine_targets().is_empty() else ""
		return "点击或拖动符文至下方药瓶。战斗中点底栏可以改装。"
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
		var confirm := " · 回车确认" if not panel.select_host.is_empty() else ""
		return "%s · %s%s" % [RUNES.host_name(host),effect,confirm]
	var usable: Array = _targets.get(key,[])
	if usable.size() == 1:
		return "只能装给%s · 点击下方亮起的图标" % RUNES.host_name(usable[0])
	return "「%s」只强化一招 · 指向下方图标查看效果" % RUNES.NAMES[key]

func _top() -> void:
	var kit = panel.runes
	if edit:
		_heading("调整符文" if panel.talent_action=="" else "重铸符文","移装保留等级，同名符文无法叠放" if panel.talent_action=="" else "两枚备用Ⅰ级符文换一次三选一")
		_detail()
	elif panel.talent_action=="forge":
		_heading("重铸符文","选择一枚新符文，确认后收入备用区")
		for i in panel.cards.size():
			_offer(i)
		words("确认后消耗「%s」和「%s」"%[panel._name(panel.reforge_pair[0]),panel._name(panel.reforge_pair[1])],Vector2(640,468),17,GOLD,false,720)
	elif panel.talent_action!="":
		_special()
	else:
		var level: int = kit.reward_level(panel.offer_id)
		var title := "等级提升" if level>0 else "获得符文"
		if not panel.finishing and kit.is_early_choice(panel.actor_level):
			title = "起手试配"
		var sub := "选择符文，再选择要强化的技能"
		if kit.ten_bolt_slots:
			sub = "空编出战 · 魔法弹可装备 %d 枚符文" % RUNES.TEN_BOLT_SOCKET_COUNT
		elif kit.hosts.size() == 1:
			sub = "选择符文，强化「%s」" % RUNES.host_name(kit.hosts[0])
		if panel.cards.is_empty():
			sub = "仍可查看下方已装备的符文"
		if level>0:
			sub = ("提前领取 " if title=="起手试配" else "")+"Lv. %d   ·   "%level+sub
		if panel.finishing:
			sub = "符文已强化" if panel.hit.get("upgrade",false) else "镶嵌完成"
			if kit.pending_count()>0:
				sub += "   ·   待领 %d 份"%kit.pending_count()
		elif kit.pending_count()>1:
			sub += "   ·   待领 %d 份"%kit.pending_count()
		if kit.sealed_type!="":
			sub += "   ·   已封除"+str(RUNES.NAMES[kit.sealed_type])
		_heading(title,sub)
		for i in panel.cards.size():
			_offer(i)
		if panel.cards.is_empty() and not panel.finishing:
			words("本次没有可选符文，按回车跳过",Vector2(640,200),21,BONE,true)
		if not panel.finishing:
			words("符文升至Ⅲ级后，本局不再抽到同名符文",Vector2(640,671),15,DULL)
		var link := _focus_link()
		words(_hint(),Vector2(640,431 if link=="" else 417),16,HONEY if panel.notice_time>0 else BONE,true,514)
		if link!="":
			words(link,Vector2(640,439),14,HONEY,false,514)

func _rack() -> void:
	var kit = panel.runes
	var top := 269.0 if edit else 458.0
	var width := clampf(kit.hosts.size()*176+28,405,1084)
	gradient(Rect2(640-width/2,top,width,edit_height()*.5),Color("#2d180e08"),Color("#2d180e88"))
	gradient(Rect2(640-width/2,top+edit_height()*.5,width,edit_height()*.5),Color("#2d180e88"),Color("#2d180e08"))
	rule(Vector2(640,top),width,Color("#dbba7b92"))
	LIGHT.diamond(self,Vector2(640,top),3.6,GOLD)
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
		if highlight:
			for sign_x in [-1,1]:
				LIGHT.diamond(self,pos+Vector2(sign_x*(69 if edit else 51),2),3.1,GOLD)
		var display := str(kit.borrowed_skill) if host==kit.borrowed_owner and kit.borrowed_skill!="" else host
		bottle(display,pos,edit,looking,muted,highlight,pulse)
		var title := RUNES.host_name(display)
		if display!=host:
			title += " · 借"+RUNES.host_name(host)
		if not edit and not flash and kit.hosts.size() <= 2:
			if SKILLS.STARTERS.has(display):
				title += " · " + SKILLS.STARTERS[display].style
			elif display == "sk_firewall":
				title = "火墙 · 拦截追兵"
			elif display == "sk_mist_flask":
				title = "迷雾瓶 · 留雾减速"
			if looking and not panel.finishing and kit.hosts.size() > 1:
				var tag := "不适配" if a.is_empty() else ("仅此招可装" if _targets.get(focus,[]).size()==1 else "可镶嵌")
				if (a.is_empty() or (a.kind=="equip" and a.level==1)) and not (panel.runes.introductory and not edit and panel.runes.reward_level(panel.offer_id)==2):
					words(tag,Vector2(pos.x,top+5),14,GHOST if a.is_empty() else HONEY,true,124)
		words(title,pos+Vector2(0,78 if edit else 58),16,GHOST if muted else BONE,true,167)
		if not a.is_empty() and not muted and not flash and (a.kind!="equip" or a.level==2):
			var label = "选择替换" if a.kind=="swap" else "新装 Ⅱ"
			if a.kind=="upgrade":
				label = ROMAN[a.level-1]+" → "+ROMAN[a.level]
			cut(Rect2(pos.x-38,top-4,76,21),5,DARK,Color(HONEY,.65))
			words(label,Vector2(pos.x,top+6),13,HONEY,true,74)
		var radius := 16.0
		for i in kit.slots[host].size():
			var uid: String = kit.slots[host][i]
			var here: bool = panel.hover.get("host")==host and panel.hover.get("slot")==i
			var chosen: bool = panel.select_host.get("host")==host and panel.select_host.get("slot")==i
			var mark: bool = chosen or here or (flash and panel.hit.slot==i) or (uid!="" and uid==panel.moving)
			if here and not a.is_empty() and a.kind!="swap" and uid!="" and a.slot!=i:
				mark = false
			if refine:
				mark = uid!="" and kit.instances[uid].level==1
			elif not a.is_empty() and a.kind!="swap":
				mark = mark or (a.slot==i and not (over and a.kind=="equip" and panel.hover.get("kind")=="hole" and panel.hover.get("uid")==""))
			elif panel.replace_host==host:
				mark = true
			var resting: bool = display!=host and not uid.is_empty() and not kit.supports(display,kit.instances[uid].rune)
			var at := _socket(host,i)
			var hidden_item: bool = (panel.dragging and uid==panel.moving) or (flash and panel.hit.slot==i and panel.hit.time<.2 and not panel.hit.upgrade)
			badge("" if hidden_item else uid,at,mark and not muted,muted or (refine and not mark) or resting,radius)
			if (here and (mark or uid!="")) or (refine and uid==panel.refine_uid and uid!=""):
				LIGHT.diamond(self,at+Vector2.DOWN*(radius+5),3,HONEY)
			if not muted and a.get("kind")=="upgrade" and a.slot==i:
				words("↑",at+Vector2(11,-13),14,HONEY,true,20)

func edit_height() -> float:
	return 246.0 if edit else 179.0

func _draw_reserve() -> void:
	var on: bool = panel.hover.get("kind") in ["stored","reserve"] or panel.hit.get("host","none")==""
	var center := _reserve_rect.get_center()
	cut(_reserve_rect,9,Color("#704221") if on else Color("#382215f3"),BONE if on else Color("#a68c5f94"))
	words("备用符文  ·  %d"%panel.reserve.size(),Vector2(640,540),17,GOLD,true)
	if panel.reserve.is_empty():
		var x := 550
		var y := center.y
		draw_polyline(PackedVector2Array([Vector2(x-7,y),Vector2(x-5,y+7),Vector2(x+5,y+7),Vector2(x+7,y)]),GOLD,1.4,true)
		draw_line(Vector2(x,y-8),Vector2(x,y+1),GOLD,1.4)
		LIGHT.diamond(self,Vector2(x,y),2.3,GOLD)
		words("拖至此处卸下符文",center+Vector2.RIGHT*12,16,DULL)
	else:
		if panel.reserve.size()<=panel.PAGE:
			words("卸下",Vector2(_reserve_rect.position.x+35,center.y),14,GOLD)
			words("＋",Vector2(_reserve_rect.end.x-27,center.y),18,GOLD)
		else:
			words("%d / %d"%[panel.page+1,ceili(panel.reserve.size()/float(panel.PAGE))],Vector2(_reserve_rect.end.x+35,center.y),13,DULL,false,60)
		var start: int = panel.page*panel.PAGE
		for i in mini(panel.PAGE,panel.reserve.size()-start):
			var uid: String = panel.reserve[start+i]
			var mark: bool = uid==panel.moving or uid in panel.reforge_pair or uid==panel.hover.get("uid","")
			var muted: bool = panel.talent_action=="materials" and not panel.runes.reforge_material(uid)
			badge("" if panel.dragging and panel.moving==uid else uid,_stored(i),mark,muted,16.2)
	words(_hint(),Vector2(640,639),16,HONEY if panel.notice_time>0 else DULL,false,820)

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
	gradient(Rect2(0,103,1280,235),Color("#26140700"),Color("#26140740"))
	gradient(Rect2(0,338,1280,124),Color("#26140740"),Color("#30160a14"))
	gradient(Rect2(0,375,1280,345),Color("#29130600"),Color("#190c07b0"))
	_top()
	if panel.talent_action in ["","materials","refine"]:
		_rack()
		if edit:
			_draw_reserve()
	for item in controls:
		var over: bool = panel.hover.get("kind")==item.id and item.enabled
		cut(item.box,6,GOLD if over else Color("#382115"),GOLD if over else Color("#8d754f") if item.enabled else Color("#765236"))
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
	var cx:=137 if choosing else mini(300, int(_bottle(panel.runes.hosts[0]).x)-160)
	var cy:=181 if choosing else 535
	var tip:=Vector2(cx,cy)
	var paper:=preload("res://picture_books/prologue/paper/blank-paper.png")
	draw_set_transform(tip,-0.05)
	draw_texture_rect(paper,Rect2(-87,-39,174,78),false)
	draw_rect(Rect2(-83,-35,166,70),Color("ae793e"),false,1)
	words("挑一枚符文" if choosing else ("回车确认镶嵌" if not panel.select_host.is_empty() else "点发光的招式"),Vector2(0,-13),18,Color("673713"),true,160)
	words("看它能强化谁" if choosing else "只强化这一招",Vector2(0,14),15,Color("794623"),false,160)
	draw_set_transform(Vector2.ZERO)
	for i in 4:
		var a:=fposmod(panel.clock*0.8+i*0.25,1.0)
		draw_circle(tip+Vector2(91+a*16,-a*12),2.4*sin(a*PI),tint)
	var anim:=7.0*t
	if choosing:
		for i in panel.cards.size():
			_point(Vector2(_card_x(i),100+anim),tint)
	else:
		for host in panel.runes.hosts:
			if panel.target_for(host).is_empty(): continue
			var center:=_bottle(host)
			draw_arc(center,44+anim*0.4,0,TAU,48,Color(tint,0.52+0.4*t),2.3,true)
			_point(center+Vector2(0,-52+anim),tint)

func _point(at:Vector2,c:Color):
	draw_polyline(PackedVector2Array([at+Vector2(-8,-6),at+Vector2(0,1),at+Vector2(8,-6)]),c,3.0,true)
