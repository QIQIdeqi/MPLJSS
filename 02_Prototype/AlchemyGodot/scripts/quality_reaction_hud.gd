extends Control

## Five-slot battle HUD. The footer and the practice arena share the same rack.
const RACK := preload("res://ui/combat/apothecary_rack.gd")
const FOOTER := preload("res://ui/combat/apothecary_footer.tscn")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")

const LIGHT := preload("res://ui/combat/apothecary_light.gd")
var rack := RACK.new()
var footer: Control
var context: Label
var xp: ProgressBar
var starter_hint: Label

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
	rack.edit_requested.connect(hud.open_rune_editor)
	rack.reaction_requested.connect(hud.open_reaction_details)
	add_child(rack)
	place_rack(rack)
	footer = FOOTER.instantiate()
	add_child(footer)
	starter_hint = footer.get_node("StarterHint")
	context = footer.get_node("Context")
	xp = footer.get_node("Experience")
	hud.get_node("Right/ControlsLegend").hide()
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
	starter_hint.visible = battle.runes.is_early_choice(field.level) and rack.hovered_slot < 0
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
		context.position.x = rack.bottle_rect(0).position.x - context.size.x - 20.0
		context.text = "回生 %d/1" % (0 if field.talent_run.revived else 1)
