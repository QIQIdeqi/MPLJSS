extends RefCounted
## 动作表中已含蓄力停帧、位移、腾空与鞭梢。按播放帧直接取格，末行空格不可播放。

const FPS := 20.0
const PLAYER_HEIGHT := preload("res://scripts/field_fauna_art.gd").PLAYER_HEIGHT
const LORD_HEIGHT := PLAYER_HEIGHT * 1.60
const HAND_HEIGHT := PLAYER_HEIGHT * 1.10
# 以站姿到脚底的原画身高定标，锄头和拖到脚下的鞭梢不计入身高。
const LORD_SCALE := LORD_HEIGHT / 180.0
const LORD := {"columns": 6, "foot": Vector2(165, 220), "scale": LORD_SCALE}
const WALK := {"columns": 4, "foot": Vector2(104, 198), "scale": LORD_SCALE}
const WALK_DISTANCE := 92.0
const FARMER := {"columns": 6, "foot": Vector2(99, 150), "scale": HAND_HEIGHT / 88.0}
const GLEANER := {"columns": 6, "foot": Vector2(99, 150), "scale": HAND_HEIGHT / 93.0}
const OVERSEER := {"columns": 4, "foot": Vector2(320, 246), "scale": HAND_HEIGHT / 98.0}
# Locomotion uses the same painted height as each attack. Each cycle contains two steps.
const HAND_WALKS := {"hoe":"hoe_walk", "glean":"glean_walk", "whip":"whip_walk"}
const HAND_STRIDE := 51.5
const ACTIONS := {
	"hoe_walk": [12, {"columns":4, "foot":Vector2(88,120), "scale":FARMER.scale}, "res://art/manor/actors/hoe_walk.png"],
	"glean_walk": [12, {"columns":4, "foot":Vector2(88,120), "scale":GLEANER.scale}, "res://art/manor/actors/glean_walk.png"],
	"whip_walk": [12, {"columns":4, "foot":Vector2(88,120), "scale":OVERSEER.scale}, "res://art/manor/actors/whip_walk.png"],
	"lord": [42, LORD, "res://art/manor/actors/lord.png"],
	"walk": [12, WALK, "res://art/manor/actors/walk.png"],
	"sweep": [31, LORD, "res://art/manor/actors/sweep.png"],
	"seal": [38, LORD, "res://art/manor/actors/seal.png"],
	"backlash": [24, LORD, "res://art/manor/actors/backlash.png"],
	"rent": [48, LORD, "res://art/manor/actors/rent.png"],
	"hoe": [26, FARMER, "res://art/manor/actors/hoe.png"],
	"glean": [28, GLEANER, "res://art/manor/actors/glean.png"],
	"claw": [26, GLEANER, "res://art/manor/actors/claw.png"],
	"rally": [32, OVERSEER, "res://art/manor/actors/rally.png"],
	"whip": [32, OVERSEER, "res://art/manor/actors/whip.png"],
}


## 在进房准备期提前解码，优先麦墙。逐张请求，退房后只收回在途的请求。
## 快进、读档直接进入招式仍由 pose 兜底。
static func warm(art: Sprite2D) -> void:
	if not art.is_inside_tree():
		return
	var tree := art.get_tree()
	var sheets: Dictionary = art.get_meta(&"manor_sheets")
	for action in ["walk", "seal", "hoe", "glean", "whip", "rally", "hoe_walk", "glean_walk", "whip_walk", "backlash", "sweep", "claw", "rent"]:
		if sheets.has(action):
			continue
		var path: String = ACTIONS[action][2]
		if ResourceLoader.load_threaded_request(path, "Texture2D") != OK:
			continue
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var sheet := ResourceLoader.load_threaded_get(path) as Texture2D
		if not is_instance_valid(art) or not art.is_inside_tree():
			return
		if sheet != null:
			sheets[action] = sheet


static func share_sheets(lord: Sprite2D, hand: Sprite2D) -> void:
	# 六个召唤位共用房间图集。
	var sheets: Dictionary = lord.get_meta(&"manor_sheets")
	hand.set_meta(&"manor_sheets", sheets)

static func walk(art: Sprite2D, distance: float) -> void:
	var gait := fposmod(distance, WALK_DISTANCE) / WALK_DISTANCE
	pose(art,"walk",gait * int(ACTIONS.walk[0]) / FPS)


static func hand_walk(art: Sprite2D, role: String, distance: float, face_left: bool) -> void:
	var action: String = HAND_WALKS[role]
	var gait := fposmod(distance,HAND_STRIDE) / HAND_STRIDE
	pose(art,action,gait * int(ACTIONS[action][0]) / FPS,face_left)


static func pose(art: Sprite2D, action: String, seconds: float, face_left: bool = true) -> void:
	var frames: int = ACTIONS[action][0]
	var actor: Dictionary = ACTIONS[action][1]
	# 只在当前房间的角色之间共享图集。
	var sheets: Dictionary = art.get_meta(&"manor_sheets") if art.has_meta(&"manor_sheets") else {}
	if not sheets.has(action):
		sheets[action] = load(ACTIONS[action][2])
		art.set_meta(&"manor_sheets", sheets)
	var texture: Texture2D = sheets[action]
	var flip := actor != LORD and not face_left
	var frame := clampi(floori(seconds * FPS), 0, frames - 1)
	# A walking or stationary hand can stay on the same cel for many ticks.
	if art.texture == texture and art.flip_h == flip and is_equal_approx(art.scale.x, actor.scale):
		if art.frame != frame:
			art.frame = frame
		return
	if art.texture != texture:
		art.frame = 0
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.region_enabled = false
		art.centered = true
		art.texture = texture
		art.hframes = actor.columns
		art.vframes = ceili(float(frames) / art.hframes)
	# HD-2D 直接同步 offset、scale 和 flip_h。保持碰撞脚点，受击染色由战斗层控制。
	art.flip_h = flip
	var offset: Vector2 = texture.get_size() / Vector2(art.hframes, art.vframes) * 0.5 - actor.foot
	if art.flip_h:
		offset.x = -offset.x
	art.offset = offset
	art.scale = Vector2.ONE * actor.scale
	art.frame = frame
