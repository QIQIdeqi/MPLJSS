extends SceneTree
## From the project root: godot --headless --script tools/bake_skill_family_palettes.gd
## Bake once during authoring so a first cast never reads back or recolors a GPU texture.
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const VFX := "res://art/vfx/"
const ELEVEN := "eleven/sheets/"
const SIMPLE := "simple_family/"
const CONTACT := "cast_glint contact_spark contact_burst"
const SOURCES := {
	"星火": {
		SIMPLE: CONTACT,
		ELEVEN: "star_trace star_burn star_wick star_spark star_copper star_glyph star_impact star_coal roller_glass roller_garnet"
	},
	"潮汐": {
		SIMPLE: CONTACT + " water_jet water_bead water_crown water_glass water_vapour"
	},
	"晶核": {
		SIMPLE: CONTACT + " stone_fault",
		ELEVEN: "crystal_prism crystal_ray crystal_jaws crystal_mica crystal_settling_grit crystal_splinter roller_garnet roller_glass"
	},
	"以太": {
		SIMPLE: CONTACT + " wax_effigy wax_resonance wax_seal",
		ELEVEN: "aether_filament aether_shuttle aether_knot aether_eruption aether_dose aether_life star_copper distill_dew"
	}
}

func _initialize() -> void:
	var count := 0
	var only_missing := "--missing-only" in OS.get_cmdline_user_args()
	for family: String in SOURCES:
		var folder := PALETTE.ROOT.path_join(PALETTE.FOLDERS[family])
		if DirAccess.make_dir_recursive_absolute(folder) != OK:
			push_error("Cannot create palette directory: " + folder)
			quit(1)
			return
		var ramp: Array = PALETTE.RAMPS[family]
		var lut := PackedColorArray()
		for index in 256:
			var t := index * (ramp.size() - 1.0) / 255.0
			var lo := floori(t)
			lut.append(ramp[lo].lerp(ramp[mini(lo + 1, ramp.size() - 1)], t - lo))
		for group: String in SOURCES[family]:
			var directory := group if group.begins_with("res://") else VFX.path_join(group)
			for stem: String in SOURCES[family][group].split(" "):
				var name := stem + ".png"
				if only_missing and FileAccess.file_exists(folder.path_join(name)):
					continue
				if not _bake(directory.path_join(name), folder.path_join(name), lut):
					quit(1)
					return
				count += 1
	print("Baked %d skill-family textures" % count)
	quit()

func _bake(source: String, dest: String, lut: PackedColorArray) -> bool:
	var image := Image.load_from_file(ProjectSettings.globalize_path(source))
	if image == null or image.is_empty():
		push_error("Cannot read " + source)
		return false
	image.convert(Image.FORMAT_RGBA8)
	var pixels := image.get_data()
	for i in range(0, pixels.size(), 4):
		if pixels[i + 3] == 0:
			continue
		# Retain both perceived brightness and the bright core of saturated PixelFX sparks.
		var r := int(pixels[i])
		var g := int(pixels[i + 1])
		var b := int(pixels[i + 2])
		var value := (r * 54 + g * 183 + b * 19 + 128) >> 8
		var color := lut[(3 * value + maxi(r, maxi(g, b)) + 2) >> 2]
		pixels[i] = color.r8
		pixels[i + 1] = color.g8
		pixels[i + 2] = color.b8
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, pixels)
	if image.save_png(dest) != OK:
		push_error("Cannot save " + dest)
		return false
	return true
