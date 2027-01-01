extends "res://scripts/eleven_skill_painter.gd"
## Transparent, nearest-filtered PixelFX sheets. The combat cast owns age and hit timing.

const EXTRA := preload("res://scripts/simple_family_sheets.gd").SHEETS
const RUNE_ART := preload("res://scripts/skills/quality_rune_fx.gd")
const ULTIMATE_ART := preload("res://scripts/skills/resonance_ultimate_fx.gd")
const MIXED_ART := preload("res://scripts/skills/resonance_mixed_fx.gd")
const ULTIMATE_SHEETS := preload("res://scripts/resonance_ultimate_sheets.gd").SHEETS
const GRAPHICS := preload("res://scripts/settings/graphics.gd")
const CONTACT := preload("res://scripts/fx/skill_contact_feedback.gd")
const HAZARD := preload("res://scripts/fx/hazard_ground_ink.gd")

var source := Vector2.ZERO
var aim := Vector2.ZERO
var forward := Vector2.RIGHT
var side := Vector2.DOWN
var radius := 0.0
var arc := 0.0
var lifetime := 0.0
var field_animation: CanvasLayer
var reaction_family := ""
var low_flash := false


# Load only the contact sheets used by the opening loadout and the basic
# bolt. The first hit used to resolve all its family-specific PNGs at once.
static func prepare_contacts(skills: Array) -> void:
	var families := {PALETTE.DATA.ATTRIBUTE_AETHER: true}
	for skill in skills:
		var family := PALETTE.attribute_for(skill)
		if family != "":
			families[family] = true
	for family in families:
		for key in ["cast_glint", "contact_spark", "contact_burst"]:
			PALETTE.texture_for(EXTRA[key], family)
		match family:
			PALETTE.DATA.ATTRIBUTE_STARFIRE:
				PALETTE.texture_for(SHEETS.star_spark, family)
			PALETTE.DATA.ATTRIBUTE_TIDE:
				PALETTE.texture_for(EXTRA.water_crown, family)
			PALETTE.DATA.ATTRIBUTE_CRYSTAL_CORE:
				PALETTE.texture_for(SHEETS.crystal_splinter, family)
			PALETTE.DATA.ATTRIBUTE_AETHER:
				for sheet in [EXTRA.mana_wisp, EXTRA.mana_release, SHEETS.aether_dose, SHEETS.aether_shuttle, SHEETS.aether_knot]:
					PALETTE.texture_for(sheet, family)


func _sheet(key: String) -> Texture2D:
	if ULTIMATE_SHEETS.has(key):
		return ULTIMATE_SHEETS[key]
	var tex: Texture2D = EXTRA[key] if EXTRA.has(key) else super._sheet(key)
	if id == HAZARD.SPORE_FX:
		return PALETTE.texture_for(tex, PALETTE.DATA.ATTRIBUTE_AETHER)
	if id == CONTACT.ID:
		return PALETTE.texture_for(tex, state.attribute)
	if id == "resonance_mixed_fx":
		return PALETTE.texture_for(tex, MIXED_ART.CATALOG.FAMILY_NAMES.get(reaction_family, ""))
	return tex


func setup(info: Dictionary) -> void:
	sample_height = info.get("surface_y", Callable())
	id = String(info.skill_id)
	event_name = String(info.event)
	state = info.get("state", info)
	if id in ["resonance_mixed_fx","resonance_ultimate_fx"]:
		reaction_family = state.get("family", event_name.get_slice("_", 1))
		var owner_fx: Node = world if world != null else canvas
		if is_instance_valid(owner_fx) and owner_fx.is_inside_tree():
			low_flash = GRAPHICS.workshop_low_flash(owner_fx.get_node_or_null("/root/GameSettings"))
		low_flash = low_flash or state.get("low_flash", false)
	source = state.get("origin", info.get("from", Vector2.ZERO))
	aim = info.get("target", source) if event_name == "bolt_flight" else state.get("target", info.get("target", source))
	forward = state.get("direction", source.direction_to(aim))
	if forward.is_zero_approx():
		forward = Vector2.RIGHT
	side = forward.orthogonal()
	radius = float(state.get("radius", 60.0))
	arc = float(state.get("angle", PI / 3.0))
	lifetime = float(state.get("duration", 0.5))


func render(delta: float) -> bool:
	surfaces_used = 0
	cursor = 0
	draw_order = 0
	var active: bool
	match id:
		"resonance_ultimate_fx": active = ULTIMATE_ART.render(self, delta)
		"resonance_mixed_fx": active = MIXED_ART.render(self, delta)
		HAZARD.SPORE_FX: active = HAZARD.spore_wafts(self)
		CONTACT.ID: active = CONTACT.render(self, delta)
		RUNE_ART.ID: active = RUNE_ART.render(self, delta)
		_: return false
	if not active:
		return false
	_hide_unused()
	return true


func _hide_unused() -> void:
	for i in range(cursor, sprites.size()):
		sprites[i].hide()
	for i in range(surfaces_used, clipped_surfaces.size()):
		clipped_surfaces[i].hide()
