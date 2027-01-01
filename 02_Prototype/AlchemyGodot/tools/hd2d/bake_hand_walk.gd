extends SceneTree
## 离线烘焙。与庄园主的步态一样，取项目自己的站姿首帧作骨架，不在进房时处理像素。
## godot --headless --path . --script res://tools/hd2d/bake_hand_walk.gd
const BASE := "res://art/manor/actors/"
const CELL := Vector2i(160,144)
const FOOT := Vector2i(88,120)
const ORIGINS := {"hoe":Vector2i(99,150), "glean":Vector2i(99,150), "whip":Vector2i(320,246)}
const STEP_X := [-8,-5,-2,1,4,7, 8,7,4,0,-4,-7]
const LIFT := [0,0,0,0,0,0, 0,3,7,10,8,4]
const BOB := [0,1,0,-2,-3,-2]
const SWAY := [0,-1,-2,-2,-2,-1, 0,1,2,2,2,1]

func _initialize() -> void:
	for job: String in ORIGINS:
		var src := Image.load_from_file(ProjectSettings.globalize_path(BASE + job + ".png"))
		if not src:
			quit(1)
			return
		var sheet := Image.create(CELL.x * 4,CELL.y * 3,false,Image.FORMAT_RGBA8)
		for i in 12:
			var at := Vector2i(i%4,i/4) * CELL + FOOT
			_pose(src,sheet,job,i,at)
		if sheet.save_png(BASE + job + "_walk.png") != OK:
			quit(1)
			return
	quit()

# 原画局部坐标，分开脚与地上的鞭梢、锄头和手爪。
func _leg(job: String,p: Vector2i) -> int:
	match job:
		"hoe":
			if p.x < -23 or p.y < -14 or (absi(p.x) < 6 and p.y < -8): return 0
		"glean":
			if p.x < -21 or p.y < -11 or (absi(p.x) < 5 and p.y < -7): return 0
		"whip":
			if p.x < -26 or p.y < -24 or p.y > 2: return 0
	return -1 if p.x < 0 else 1

func _pose(src: Image,out: Image,job: String,i: int,at: Vector2i) -> void:
	var root: Vector2i = ORIGINS[job]
	var sway: int = SWAY[i]
	var bob: int = BOB[i%6]
	# 先画离地的脚，支撑脚不跟随躯干上下移动。脚趾最大行程取决于腿长。
	for side: int in [-1,1]:
		var phase := (i + (6 if side == 1 else 0)) % 12
		var scale_x := 0.5 if job == "glean" else 0.75
		var rise := roundi(LIFT[phase] * (0.58 if job == "glean" else 0.84))
		var hip := -24 if job == "whip" else (-14 if job == "hoe" else -11)
		for y in range(hip,3):
			var weight := smoothstep(hip,-6.0,y)
			var shift := roundi(lerpf(sway,STEP_X[phase] * scale_x,weight))
			var dy := mini(bob,0) if y == hip else 0
			for x in range(-26,27):
				var p := Vector2i(x,y)
				if _leg(job,p) != side: continue
				var c := src.get_pixelv(root + p)
				if c.a < 0.02: continue
				if rise > 0: c = c.darkened(rise * 0.015)
				var dest := at + p + Vector2i(shift,-rise)
				for j in range(dy,1):
					out.set_pixelv(dest + Vector2i(0,j),c)
	# 上身随落脚重心转移，帽檐/麦篓滞后一拍，锄头抬起，鞭梢贴地。
	# 从目标格反查原画，不能从原图向外推像素，避免麦篓和弯鞭在拉伸时断开。
	for y in range(-110,18):
		for x in range(-78,48):
			var offset := Vector2(sway,bob)
			offset.x += smoothstep(44,92,-y) * SWAY[(i+10)%12]
			if job == "hoe":
				offset.y -= smoothstep(14,45,-x) * smoothstep(-32,-15,y) * (4 + sway)
			elif job == "glean":
				offset.y += smoothstep(38,78,-y) * SWAY[(i+8)%12] * 0.6
			elif job == "whip":
				var drag := maxf(smoothstep(34,67,-x),smoothstep(2,9,y))
				offset = offset.lerp(Vector2(SWAY[(i+9)%12],0),drag)
			var dest := Vector2i(x,y)
			var p := dest - Vector2i(offset.round())
			if _leg(job,p) != 0: continue
			var c := src.get_pixelv(root+p)
			if c.a < 0.02: continue
			out.set_pixelv(at+dest,out.get_pixelv(at+dest).blend(c))
