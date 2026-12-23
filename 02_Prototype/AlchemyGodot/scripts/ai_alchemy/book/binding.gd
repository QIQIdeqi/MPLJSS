extends Control
## 与项目绘本共用纸纹。只在尺寸变化时重画书脊、烫金与衬底。
const PAPER := preload("res://picture_books/prologue/paper/blank-paper.png")
const BOOK := preload("res://art/ui/workshop/book.png")
const F := preload("res://scripts/hd2d/folio.gd")
const INK := Color("#59311f")
const BRASS := Color("#d3a15b")

func _draw() -> void:
	draw_rect(Rect2(0,0,1280,720),Color("#0c1820"))
	# An armillary sphere behind the folio.
	var hub := Vector2(640,360)
	for i in 9:
		draw_arc(hub,338+i*37,0,TAU,164,Color("#ce935626"),1.0,true)
	for i in 64:
		var v := Vector2.from_angle(i*TAU/64)
		draw_line(hub + v*300,hub + v*740,Color("#af86541d"),1,true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1972
	for i in 154:
		var at := Vector2(rng.randi_range(0,1280),rng.randi_range(0,720))
		_diamond(at,rng.randf_range(0.6,2.1),Color(BRASS,rng.randf_range(.22,.80)))
	_plate(Rect2(45,92,1190,515),Color("#061013"),Color.TRANSPARENT,16)
	_plate(Rect2(44,76,1192,514),Color("#542a22"),Color("#271315"),18)
	_plate(Rect2(48,80,1184,506),Color("#6e3526"),BRASS,14)
	_plate(Rect2(53,85,1174,496),Color("#371f1a"),Color("#9d5d30"),10)
	for i in 4:
		draw_rect(Rect2(62+i,101-i*3,1156-i*2,470+i*2),Color("#af7542") if i%2==0 else Color("#ecc58a"))
	draw_texture_rect(PAPER,Rect2(65,91,1150,474),false,Color("#fff4e4"))
	for i in 48:
		var shade := Color("#4f2a1b",0.30 * pow(1-i/48.0,2.0))
		draw_rect(Rect2(640+i,92,1,473),shade)
		draw_rect(Rect2(639-i,92,1,473),shade)
		for edge in [65,1214]:
			var x: int = edge + (i if edge == 65 else -i)
			draw_rect(Rect2(x,91,1,474),Color(shade,shade.a*0.56))
	for i in 2:
		var side := -1 if i==0 else 1
		var mid := 640 + side*286
		draw_rect(Rect2(mid-270,100,540,455),Color("#ac783d88"),false,1.0)
		for dy in [100,555]:
			for dx in [mid-270,mid+270]:
				var p := Vector2(dx,dy)
				_diamond(p,6,Color("#936330"))
				_diamond(p,3,Color("#ffd993"))
				var arm := Vector2(signi(mid-dx)*27,0)
				var foot := Vector2(0,signi(300-dy)*27)
				draw_line(p+arm,p+arm*0.35+foot*0.35,Color("#9a602a99"),1.5,true)
				draw_line(p+foot,p+arm*0.35+foot*0.35,Color("#9a602a99"),1.5,true)
	draw_rect(Rect2(637,88,6,479),Color("#3b1918"))
	for y in [112,148,308,344,505,541]:
		_plate(Rect2(623,y,34,7),Color("#c7944e"),Color("#734223"),3)
		draw_line(Vector2(627,y+2),Vector2(651,y+2),Color("#f8d48d"),1.0)
	for dir in [-1,1]:
		var x: float = 640 + 130*dir
		draw_line(Vector2(x,39),Vector2(x+114*dir,39),Color("#c6975999"),1,true)
		_diamond(Vector2(x,39),5,BRASS)
		_diamond(Vector2(x+125*dir,39),2,BRASS)
	_plate(Rect2(60,632,1160,71),Color("#1b2930ef"),Color("#9a733f"),10)
	draw_texture_rect(BOOK,Rect2(511,14,50,50),false)

func _plate(rect: Rect2, color: Color, edge: Color, radius: int) -> void:
	draw_style_box(F.box(color,edge,radius),rect)

func _diamond(at: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at+Vector2(0,-r),at+Vector2(r,0),at+Vector2(0,r),at+Vector2(-r,0)]),color)
