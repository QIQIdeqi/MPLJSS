extends SceneTree
const Ink=preload("res://scripts/fx/hazard_ground_ink.gd")
func _initialize():
	run.call_deferred()
func run():
	var surface=Node2D.new()
	root.add_child(surface)
	surface.draw.connect(func():
		for distance in [5000,20000,40000,80000]:
			for i in 20:
				Ink.paint(surface,Vector2(distance,distance*0.87),63.0,Color.WHITE,i*0.15,true)
		print("WEB_INK_CASES 80")
	)
	surface.queue_redraw()
	await process_frame
	await process_frame
	await process_frame
	quit()
