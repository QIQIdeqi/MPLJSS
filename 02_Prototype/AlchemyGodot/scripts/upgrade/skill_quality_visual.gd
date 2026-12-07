extends RefCounted
## Shared marks for basic skills in the draft and skill pickers.

const SKILLS := preload("res://data/skills/skill_data.gd")
const MARKS := {
	&"common": {"label": "普通", "edge": Color("#5081a7"), "icon": preload("res://ui/skill_alchemy/quality_common.svg")},
	&"fine": {"label": "精良", "edge": Color("#9169ad"), "icon": preload("res://ui/skill_alchemy/quality_fine.svg")},
	&"epic": {"label": "史诗", "edge": Color("#a3781e"), "icon": preload("res://ui/skill_alchemy/quality_epic.svg")},
}

static func quality_label(id: StringName) -> String:
	var mark: Dictionary = MARKS.get(SKILLS.quality_of(id), {})
	return mark.get("label", "")

static func icon_for(id: StringName) -> Texture2D:
	var mark: Dictionary = MARKS.get(SKILLS.quality_of(id), {})
	return mark.get("icon")

static func apply_frame(style: StyleBoxFlat, id: StringName, width := 3) -> void:
	var mark: Dictionary = MARKS.get(SKILLS.quality_of(id), {})
	if not mark.is_empty():
		style.border_color = mark.edge
		style.set_border_width_all(width)

static func style_choice_button(button: Button, id: StringName) -> void:
	if SKILLS.quality_of(id).is_empty():
		return
	# Keep each interaction state's own fill and the theme's separate focus ring.
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		if not button.has_theme_stylebox(state):
			continue
		var original := button.get_theme_stylebox(state) as StyleBoxFlat
		if original:
			var framed := original.duplicate() as StyleBoxFlat
			apply_frame(framed, id)
			button.add_theme_stylebox_override(state, framed)
