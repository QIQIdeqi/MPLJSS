extends Control

const BINDINGS := preload("res://scripts/settings/controls.gd")
## Five-slot battle HUD. The footer and the practice arena share the same rack.
const RACK := preload("res://ui/combat/apothecary_rack.gd")
const FOOTER := preload("res://ui/combat/apothecary_footer.tscn")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
const GLINT := preload("res://ui/story_ui/q_level_glint.gd")

const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const DARK := Color("#171f1c")
const BONE := Color("#fff0cf")
var _pending := 0
var rack := RACK.new()
var footer: Control
var pick: Button
var bag: Button
var bottle: Button
var context: Label
var xp: ProgressBar
var level_glint := GLINT.new()

static func place_rack(widget: Control) -> void:
	widget.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	widget.offset_left = -330.0
	widget.offset_right = 330.0
	widget.offset_top = -307.0
	widget.offset_bottom = 0.0

func setup(hud: Control) -> void:
	name = "ApothecaryHUD"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	rack.name = "ApothecaryRack"
	add_child(rack)
	place_rack(rack)
	footer = FOOTER.instantiate()
	add_child(footer)
	pick = footer.get_node("Runes")
	bag = footer.get_node("Bag")
	bottle = footer.get_node("Catalyst")
	context = footer.get_node("Context")
	xp = footer.get_node("Experience")
	pick.pressed.connect(hud.toggle_alchemy)
	bag.pressed.connect(hud.toggle_bag)
	bottle.pressed.connect(hud.open_catalyst)
	pick.add_child(level_glint)
	hud.get_node("Right/ControlsLegend").hide()
	pick.draw.connect(_shortcut.bind(pick,"alchemy","符文"))
	bag.draw.connect(_shortcut.bind(bag,"skill_bag","背包"))
	BINDINGS.watch(self)
	xp.draw.connect(_xp_trim)
	xp.mouse_entered.connect(xp.get_node("Value").show)
	xp.mouse_exited.connect(xp.get_node("Value").hide)
	var shade := GradientTexture2D.new()
	shade.fill_from = Vector2(.5,0)
	shade.fill_to = Vector2(.5,1)
	shade.gradient = Gradient.new()
	shade.gradient.colors = PackedColorArray([Color("#08161600"),Color("#08161679")])
	var wash := TextureRect.new()
	wash.name = "HudShade"
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.texture = shade
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wash)
	move_child(wash,0)
	wash.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	wash.offset_top = -139

func _refresh_bindings() -> void:
	pick.queue_redraw()
	bag.queue_redraw()

func _shortcut(button: Button, action: String, caption: String) -> void:
	var key := BINDINGS.label(action, true)
	var pending := _pending if button==pick else 0
	var hover := button.is_hovered() and not button.disabled
	var glow := Color("#ffe5a0") if pending>0 or hover else BONE
	var font := get_theme_default_font()
	var mid := Vector2(12,button.size.y*.5)
	var label := mid+Vector2(17,5)
	LIGHT.halo(button,mid+Vector2(17,0),43,Color("#121c1aaa"))
	button.draw_rect(Rect2(mid-Vector2(12,12),Vector2(24,24)),DARK)
	button.draw_rect(Rect2(mid-Vector2(10,10),Vector2(20,20)),glow if pending>0 or hover else Color("#20302c"))
	button.draw_rect(Rect2(mid-Vector2(10,10),Vector2(20,20)),glow,false,1)
	button.draw_string(font,mid+Vector2(-10,5),key,HORIZONTAL_ALIGNMENT_CENTER,20,14,DARK if pending>0 or hover else glow)
	button.draw_string_outline(font,label,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,4,DARK)
	button.draw_string(font,label,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,glow)
	if pending>0:
		var point := mid+Vector2(62,0)
		button.draw_circle(point,11,DARK,true,-1,true)
		button.draw_circle(point,10,glow,true,-1,true)
		button.draw_string(font,point+Vector2(-10,4),str(pending),HORIZONTAL_ALIGNMENT_CENTER,20,12,DARK)

func _xp_trim() -> void:
	var mid := Vector2(0,xp.size.y*.5)
	LIGHT.diamond(xp,mid,2.9,Color("#d5ae64"))
	LIGHT.diamond(xp,mid+Vector2(xp.size.x,0),2.9,Color("#d5ae64"))
	LIGHT.diamond(xp,mid+Vector2(xp.size.x*xp.ratio,0),3.2,Color("#c1ffe2"))

func refresh(hud: Control, battle, delta: float) -> void:
	var field = hud.field
	var available: bool = hud._skill_actions_available()
	rack.visible = available
	footer.visible = available
	if not available:
		return
	rack.refresh(field, battle, delta)
	pick.disabled = not field.can_open_skill_alchemy()
	pick.position.x = rack.button_left()
	bag.position.x = rack.button_right()
	bottle.visible = not battle.catalyst.is_empty()
	bottle.position.x = bag.position.x+bag.size.x+10
	var pending: int = battle.runes.pending_count()
	if _pending != pending:
		_pending = pending
		pick.queue_redraw()
	pick.tooltip_text = "有 %d 次符文选择" % pending if pending>0 else "查看和调整已获符文"
	level_glint.update_glint(delta, not pick.disabled, pending, 0.5+0.5*sin(hud.skill_upgrade_pulse))
	var required: int = field.xp_needed()
	xp.max_value = required
	xp.value = field.xp
	var inset := (5-maxi(1,battle.planned.size()))*RACK.STEP*.5
	xp.position.x = 145+inset
	xp.size.x = 417-2*inset
	footer.get_node("Level").position.x = xp.position.x-86
	footer.get_node("Level").text = "Lv. %d" % field.level
	footer.get_node("Experience/Value").text = "%d / %d" % [field.xp,required]
	context.visible = field.talent_run.ranks.get("c5",0)>0
	if context.visible:
		context.position.x = pick.position.x-125
		context.text = "回生 %d/1" % (0 if field.talent_run.revived else 1)
