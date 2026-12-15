extends RefCounted
## Rendering vocabulary shared by the production streamer and the support audit.
## Use exact editor brush paths. Unknown brushes keep their original presentation.
## All measurements are in metres relative to the generated (jittered) width
## and height. Registration never modifies a brush, weight, mask or collider.

const DEFAULT := "greyford_01"
const BRUSHES := {
	"res://art/oak.png": "oak",
	"res://art/bush.png": "bush",
	"res://art/fence.png": "fence",
	"res://art/crates.png": "crates",
	"res://art/regions/greyford_01/prop_a.png": "hay",
	"res://art/regions/greyford_01/prop_b.png": "sign",
	"res://art/regions/trade_road_02/prop_a.png": "ruin",
	"res://art/regions/trade_road_02/prop_b.png": "cart",
	"res://art/regions/manor_03/prop_a.png": "hedge",
	"res://art/regions/manor_03/prop_b.png": "urn",
	"res://art/regions/pilgrimage_04/prop_a.png": "stele",
	"res://art/regions/pilgrimage_04/prop_b.png": "shrine",
	"res://art/regions/capital_05/prop_a.png": "lamp",
	"res://art/regions/capital_05/prop_b.png": "brick",
}
# X and Z include silhouette overhangs. Zero width/depth preserves the model ratio.
# Y is a multiple of the authored sprite height. Yaw is capped in radians.
const FIT := {
	"oak":    {"size": Vector3(0, 1.15, 0), "yaw": 1.25},
	"bush":   {"size": Vector3(0, 0.66, 0), "yaw": 1.25, "low": true},
	"crates": {"size": Vector3(0.88, 0.70, 0.55), "yaw": 0.11},
	"fence":  {"size": Vector3(0.88, 0.62, 0.23), "yaw": 0.05},
	"hay":    {"size": Vector3(0.65, 0.69, 0.56), "yaw": 0.35},
	"sign":   {"size": Vector3(0, 0.72, 0), "yaw": 0.25},
	"ruin":   {"size": Vector3(0.61, 0.53, 0.23), "yaw": 0.045},
	"cart":   {"size": Vector3(0.64, 0.35, 0.34), "yaw": 0.085},
	"hedge":  {"size": Vector3(0.68, 0.52, 0.24), "yaw": 0.035},
	"urn":    {"size": Vector3(0, 0.56, 0), "yaw": 0.85},
	"stele":  {"size": Vector3(0, 0.61, 0), "yaw": 0.18},
	"shrine": {"size": Vector3(0, 0.74, 0), "yaw": 0.16, "lantern": 0.53},
	"lamp":   {"size": Vector3(0, 0.94, 0), "yaw": 0.24, "lantern": 0.67},
	"brick":  {"size": Vector3(0.65, 0.53, 0.23), "yaw": 0.045},
}
# Surface recipe indices match regions_field.gdshader. Stage and Boss variants
# read preset.theme_id from the same resource as the editor's 2D grid preview.
const THEMES := {
	"greyford_01": {
		"scatter": "regions/chaff",
		"stands": [["regions/harvest_fair", 1.23], ["regions/hay", 1.05]],
		"surface": 0, "landmark": "regions/farmhouse", "accent": "common/sunflower",
		"wings": ["common/oak", "regions/farmhouse"], "marker": "common/lantern",
		"verge": ["common/flowers", "common/flowers", "common/foxglove", "common/sunflower"],
		"oak": ["common/oak", "common/oak_b", "common/oak", "common/pine_b"],
		"bush": ["common/bush", "common/flowers", "common/bush", "common/foxglove"],
		"fence": ["common/fence"],
	},
	"trade_road_02": {
		"scatter": "regions/chips",
		"stands": [["regions/cloth_stall", 1.28], ["regions/caravan", 1.21]],
		"surface": 1, "landmark": "regions/market", "accent": "regions/dry",
		"wings": ["regions/burnt", "regions/ruin"], "marker": "regions/sign",
		"verge": ["regions/dry", "regions/dry", "common/flowers"],
		"oak": ["regions/burnt", "common/oak_b", "regions/burnt", "regions/maple"],
		"bush": ["regions/dry", "regions/dry", "common/rock"],
		"fence": ["common/fence", "regions/wall"],
	},
	"manor_03": {
		"scatter": "regions/petals",
		"stands": [["regions/rose_arbor", 1.66], ["regions/rose_arbor", 1.66]],
		"surface": 2, "landmark": "regions/manor", "accent": "regions/rose",
		"wings": ["regions/maple", "regions/belfry"], "marker": "regions/urn",
		"verge": ["regions/rose", "common/flowers", "regions/rose"],
		"oak": ["regions/maple", "common/oak_b", "regions/maple", "common/oak"],
		"bush": ["regions/rose", "common/bush", "common/flowers"],
		"fence": ["regions/balustrade"],
	},
	"pilgrimage_04": {
		"scatter": "regions/needles",
		"stands": [["regions/votives", 1.16], ["regions/votives", 1.16]],
		"surface": 3, "landmark": "regions/belfry", "accent": "regions/lavender",
		"wings": ["regions/stele", "common/pine_c"], "marker": "regions/shrine",
		"verge": ["regions/lavender", "common/foxglove", "regions/lavender"],
		"oak": ["common/pine", "common/pine_b", "common/pine_c", "common/oak_b"],
		"bush": ["regions/lavender", "common/foxglove", "regions/lavender", "common/bush"],
		"fence": ["regions/wall", "regions/railing"],
	},
	"capital_05": {
		"scatter": "regions/leaves",
		"stands": [["regions/royal_standard", 1.81], ["regions/royal_standard", 1.81]],
		"surface": 4, "landmark": "regions/capital", "accent": "regions/rose",
		"wings": ["regions/manor", "regions/brick"], "marker": "regions/lamp",
		"verge": ["regions/rose", "common/foxglove", "common/flowers"],
		"oak": ["regions/maple", "common/oak_b", "regions/maple"],
		"bush": ["regions/rose", "regions/lavender", "common/bush"],
		"fence": ["regions/railing"],
	},
}
const TRAIL := {
	"fence": {"id": "common/fence", "length": 0.98, "height": 0.47},
	"crate_stack": {"id": "common/crate", "length": 0.49, "height": 0.43},
	"wall": {"id": "regions/wall", "length": 1.0, "height": 0.38},
	"stump": {"id": "regions/stump", "length": 0.65, "height": 0.33},
	"logs": {"id": "regions/logs", "length": 1.10, "height": 0.37},
}
const DECK := ["regions/deck", "regions/deck_b", "regions/deck_c"]
const GROUND_COVER := ["regions/fern", "common/flowers", "common/foxglove", "common/rock", "common/bush"]
# A 5 x 5 sealed cap can carry a small silhouette. Only one model per
# support, with its own group fade. No repeatable landmark or collectible.
const CAP_TREES := ["common/pine", "common/pine_b", "common/pine_c"]
const CAP_RUINS := ["regions/ruin", "regions/wall", "regions/brick"]
const CAP_LIMIT := 16
const COVER_LIMIT := 190
# Small buildings on sealed rock shoulders only. Each list cycles once per
# destination (hub then three occupied pads), not once per random ground cell.
# [mesh, size in metres, desired offset in cells]. A 5 × 5 cell plinth is
# 1.20 m across. The base fits inside with room for yaw.
const OUTPOSTS := {
	"fishbone": [
		["regions/caravan", Vector3(1.14, 0.98, 0.79), Vector2(0,-14)],
		["regions/sign", Vector3(0.0, 0.87, 0.0), Vector2(-15,1)],
		["common/crates", Vector3(0.85, 0.56, 0.66), Vector2(15,1)],
	],
	"three_yards": [
		["regions/pavilion", Vector3(1.10, 1.34, 1.04), Vector2(0,-14)],
		["regions/logs", Vector3(1.11, 0.58, 0.64), Vector2(-15,1)],
		["common/lantern", Vector3(0.0, 1.19, 0.0), Vector2(15,1)],
	],
	"reinforcement_keep": [
		["regions/watchtower", Vector3(1.06, 1.96, 1.06), Vector2(-18,-4)],
		["regions/brick", Vector3(1.13, 0.82, 0.56), Vector2(0,-15)],
		["regions/beacon", Vector3(0.0, 1.14, 0.0), Vector2(17,3)],
	],
}
# Nearby road stops often share a single vista. Vary their cargo before
# repeating a silhouette. No RNG draw or additional anchor is required.
const POST_VARIANTS := {
	"regions/caravan": [
		["regions/cart", Vector3(1.08, 0.65, 0.72)],
		["common/barrel", Vector3(0.54, 0.68, 0.54)],
		["regions/hay", Vector3(0.82, 0.93, 0.77)],
	],
	"regions/logs": [
		["common/crates", Vector3(0.85, 0.56, 0.66)],
		["common/bench", Vector3(1.10, 0.46, 0.50)],
	],
}
const DEFAULT_MODELS := {
	"crates": "common/crates", "hay": "regions/hay", "sign": "regions/sign",
	"ruin": "regions/ruin", "cart": "regions/cart", "hedge": "regions/hedge",
	"urn": "regions/urn", "stele": "regions/stele", "shrine": "regions/shrine",
	"lamp": "regions/lamp", "brick": "regions/brick",
}


static func theme_for(preset: Resource) -> Dictionary:
	if preset != null and "theme_id" in preset:
		return THEMES.get(String(preset.theme_id), THEMES[DEFAULT])
	return THEMES[DEFAULT]


static func stamp(seed_value: int, at_px: Vector2, role: String) -> int:
	# Stable after unload/revisit, independent of object creation order, frame
	# number, draw distance and all gameplay random streams.
	return hash(["hd2d/scenery/v1", seed_value, Vector2i((at_px * 16.0).round()), role])


static func model_for(theme: Dictionary, role: String, key: int) -> String:
	if theme.has(role):
		var variants: Array = theme[role]
		return variants[posmod(key, variants.size())]
	return DEFAULT_MODELS.get(role, "")


static func ground_weights(texture: Texture2D, layer: int) -> Color:
	# Linear data, not display colors. RGB = turf, earth, masonry. A nonzero
	# fourth channel selects an authored custom texture by its same array ID.
	match texture.resource_path:
		"res://art/grass.png", "res://art/regions/greyford_01/ground.png":
			return Color(1, 0, 0, 0)
		"res://art/dirt.png":
			return Color(0, 1, 0, 0)
		"res://art/regions/trade_road_02/ground.png":
			return Color(0, 0.34, 0.66, 0)
		"res://art/cobblestone.png", "res://art/regions/manor_03/ground.png", \
				"res://art/regions/pilgrimage_04/ground.png", "res://art/regions/capital_05/ground.png":
			return Color(0, 0, 1, 0)
		_:
			return Color(0, 0, 0, layer + 1)
