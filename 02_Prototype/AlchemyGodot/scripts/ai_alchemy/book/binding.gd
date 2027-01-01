extends Control
## 保留实时试放区域，界面静态装饰只在布局变化时绘制。
const STYLE := preload("res://scripts/hd2d/town_style.gd")
const F := STYLE.F

func _ready() -> void:
	var paper := get_node("../Veil") as ColorRect
	paper.material = F.IMPRINT
	paper.draw.connect(_wash.bind(paper))

func _wash(paper: Control) -> void:
	var sky := Color("#110e18b8")
	STYLE.shade(paper, Rect2(Vector2.ZERO, paper.size),
		sky.blend(Color("#281a21bb")), sky.blend(Color("#241a2d33")))

func _draw() -> void:
	STYLE.heading(self,"星砂魔法书")
	STYLE.rail(self,640,98,555)
	draw_line(Vector2(44,625),Vector2(1236,625),STYLE.LINE)
	F.diamond(self,Vector2(640,625),3,F.GOLD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2351
	for i in 105:
		var at:=Vector2(rng.randf_range(0,1280),rng.randf_range(0,720))
		F.diamond(self,at,rng.randf_range(0.8,1.8),Color(F.BRASS,rng.randf_range(.1,.4)))
	STYLE.ring(self,Vector2(714,136),36,F.HONEY,true)
	for i in 5:
		STYLE.ring(self,Vector2(272+109*i,667),27,F.BRASS,false)
