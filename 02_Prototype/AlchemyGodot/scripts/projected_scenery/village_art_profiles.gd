extends RefCounted
## Greyford atlas-pixel control points and roof masks. No renderer logic.
## SE1–3 from fix/art/profiles_southeast.gd (review2 calibrated).
## NorthHut reuses BankHouse points (same north_hut_clean.png atlas).

const PAINTED_HOUSE_FACETS := {
	"EastHouse": {
		"eave_left": Vector2(0, 94), "eave_joint": Vector2(174, 132), "eave_right": Vector2(256, 115),
		"gable": Vector2(76, 16), "gable_left": true, "ridge_back": Vector2(157, 17),
		"toe_y": Vector3(200, 211, 194),
	},
	"BankHouse": {
		"eave_left": Vector2(0, 122), "eave_joint": Vector2(106, 132), "eave_right": Vector2(211, 101),
		"gable": Vector2(61, 65), "gable_left": true, "ridge_back": Vector2(153, 19),
		"toe_y": Vector3(171, 185, 167),
	},
	"NorthHut": {
		"eave_left": Vector2(0, 122), "eave_joint": Vector2(106, 132), "eave_right": Vector2(211, 101),
		"gable": Vector2(61, 65), "gable_left": true, "ridge_back": Vector2(153, 19),
		"toe_y": Vector3(171, 185, 167),
	},
	"SouthEast1": {
		"eave_left": Vector2(0, 106), "eave_joint": Vector2(102, 126), "eave_right": Vector2(217, 96),
		"gable": Vector2(74, 44), "gable_left": true, "ridge_back": Vector2(152, 15),
		"toe_y": Vector3(176, 191, 170),
	},
	"SouthEast2": {
		"eave_left": Vector2(0, 96), "eave_joint": Vector2(104, 120), "eave_right": Vector2(213, 90),
		"gable": Vector2(64, 48), "gable_left": true, "ridge_back": Vector2(146, 12),
		"toe_y": Vector3(166, 181, 160),
	},
	"SouthEast3": {
		"eave_left": Vector2(0, 106), "eave_joint": Vector2(102, 126), "eave_right": Vector2(217, 96),
		"gable": Vector2(74, 44), "gable_left": true, "ridge_back": Vector2(152, 15),
		"toe_y": Vector3(176, 191, 170),
	},
	"FishingHut": {
		"eave_left": Vector2(0, 89), "eave_joint": Vector2(119, 109), "eave_right": Vector2(226, 90),
		"gable": Vector2(178, 45), "gable_left": false, "ridge_back": Vector2(67, 12),
		"toe_y": Vector3(182, 198, 178),
	},
	"RiversideHouse": {
		"eave_left": Vector2(0, 91), "eave_joint": Vector2(120, 108), "eave_right": Vector2(226, 86),
		"gable": Vector2(66, 25), "gable_left": true, "ridge_back": Vector2(158, 13),
		"toe_y": Vector3(184, 199, 183),
	},
}
const PAINTED_ROOF_MASKS := {
	"FishingHut": preload("res://art/village_v2/full_restoration/fishing_hut_roof_mask.svg"),
	"RiversideHouse": preload("res://art/village_v2/full_restoration/plaza_house_roof_mask.svg"),
	"EastHouse": preload("res://art/village_v2/full_restoration/east_house_roof_mask.svg"),
	"BankHouse": preload("res://art/village_v2/full_restoration/north_hut_roof_mask.svg"),
	"NorthHut": preload("res://art/village_v2/full_restoration/north_hut_roof_mask.svg"),
	"SouthEast1": preload("res://art/village_v2/full_restoration/se_house1_roof_mask.svg"),
	"SouthEast2": preload("res://art/village_v2/full_restoration/se_house2_roof_mask.svg"),
	"SouthEast3": preload("res://art/village_v2/full_restoration/se_house1_roof_mask.svg"),
}
