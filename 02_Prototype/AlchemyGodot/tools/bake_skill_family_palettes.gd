extends SceneTree
## From the project root: godot --headless --script tools/bake_skill_family_palettes.gd
## Bake once during authoring so a first cast never reads back or recolors a GPU texture.
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const VFX := "res://art/vfx/"
const ELEVEN := "eleven/sheets/"
const ORIGINAL := "v2/pixelfx/"
const EXPANDED := "skill_expansion/"
const COMBOS := "fixed_combos/"
const ICE_WIND := "pixelfx_ice_wind/"
const SIMPLE := "simple_family/"
const CONTACT := "cast_glint contact_spark contact_burst"
const SOURCES := {
	"星火": {
		SIMPLE: CONTACT + " fire_fan",
		ELEVEN: "star_ribbon star_trace star_burn star_moth star_wick star_spark star_copper star_glyph star_impact star_lash star_coal star_hammerstone recipe_rivet_thud roller_glass roller_garnet recipe_lamp_bowl",
		ORIGINAL: "brittle_mark_break",
		EXPANDED: "thunder_salt fire_oil",
		COMBOS: "furnace thunder_coat",
		"v2/px_blast_flask/": "grenade_blast_24f",
		"res://scenes/fx/": "brew_result_vial"
	},
	"潮汐": {
		SIMPLE: CONTACT + " water_jet water_bead water_crown water_glass water_shutter water_crest water_vapour",
		ORIGINAL: "mithril_flight mithril_impact gravity_flight gravity_zone acid_impact acid_zone mist_zone",
		EXPANDED: "mercury_ring wind_flask return_wind",
		COMBOS: "rewind_anchor cleanser", ICE_WIND: "tide_mirror tide_wave wind_burst",
		"v2/": "mist_flask_cloud_24f", "res://scenes/fx/": "brew_result_vial"
	},
	"晶核": {
		SIMPLE: CONTACT + " stone_fault",
		ELEVEN: "crystal_prism crystal_ray crystal_jaws crystal_shell crystal_mica crystal_cube crystal_sand crystal_settling_grit crystal_splinter roller_garnet roller_glass",
		ORIGINAL: "crystal_impact obsidian_impact", EXPANDED: "wind_boots",
		COMBOS: "crystal_gate", ICE_WIND: "ice_wall frost_nova"
	},
	"以太": {
		SIMPLE: CONTACT + " wax_effigy wax_resonance wax_seal",
		ELEVEN: "aether_filament aether_shuttle aether_knot aether_simmer aether_eruption aether_pan aether_fulcrum aether_dose aether_life copy_film_strip distill_mouth valve_steam star_copper distill_dew distill_surge",
		ORIGINAL: "needle_flight", "v2/spirit_gel/": "spirit_gel_flight_24f spirit_gel_impact_24f",
		EXPANDED: "feather_draught renewal_flask dew_tonic", COMBOS: "opening_counter dew_pickup"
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
