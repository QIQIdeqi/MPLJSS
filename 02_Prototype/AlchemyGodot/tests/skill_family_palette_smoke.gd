extends SceneTree
## A missing derivative silently displays the original atlas, so exercise the exported texture lookup.
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const BAKE := preload("res://tools/bake_skill_family_palettes.gd")
const DATA := preload("res://data/skills/skill_data.gd")

func _initialize() -> void:
	var entries := 0
	var sheets := 0
	for row: Dictionary in DATA.ROWS + DATA.CHAINS:
		if PALETTE.attribute_for(row.id) != row.attribute or PALETTE.main_color(row.id) != row.color:
			push_error("Wrong family color for " + String(row.id))
			quit(1)
			return
		entries += 1
	for family: String in BAKE.SOURCES:
		for group: String in BAKE.SOURCES[family]:
			var folder := group if group.begins_with("res://") else BAKE.VFX.path_join(group)
			for stem: String in BAKE.SOURCES[family][group].split(" "):
				var path := folder.path_join(stem + ".png")
				var source := load(path) as Texture2D
				var colored := PALETTE.texture_for(source, family)
				if colored == null or colored == source or colored != PALETTE.texture_for(source, family):
					push_error("Missing or uncached palette sheet for %s / %s" % [family, path])
					quit(1)
					return
				if colored.get_size() != source.get_size() or not _same_alpha(path, colored.resource_path):
					push_error("Changed frame layout or transparency: " + colored.resource_path)
					quit(1)
					return
				sheets += 1
	print("SKILL_FAMILY_PALETTE_PASS skills=%d sheets=%d" % [entries, sheets])
	quit()

func _same_alpha(source: String, variant: String) -> bool:
	var original := Image.load_from_file(ProjectSettings.globalize_path(source))
	var colored := Image.load_from_file(ProjectSettings.globalize_path(variant))
	original.convert(Image.FORMAT_RGBA8)
	colored.convert(Image.FORMAT_RGBA8)
	var a := original.get_data()
	var b := colored.get_data()
	if a.size() != b.size():
		return false
	for i in range(3, a.size(), 4):
		if a[i] != b[i]:
			return false
	return true
