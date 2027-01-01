extends RefCounted
## Real masonry/timber, not a billboard or a light effect. Batch all details
## per landmark; share the ordinary project pigment shader and sightline fade.
const VOX:=preload("res://scripts/hd2d/voxel.gd")
static func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	return st

static func box(st:SurfaceTool,c:Vector3,span:Vector3,tone:Color,turn:=0.,axis:=Vector3.BACK,metal:=false):
	var b:=Basis(axis,turn)
	# Same layout as tools/hd2d/voxel.py. Alpha is a material ID, not opacity.
	var color := Color(tone, 1.0 / 3.0 if metal else 0.0)
	for side in [[0,2,3,1],[4,5,7,6],[0,4,6,2],[1,3,7,5],[2,6,7,3],[0,1,5,4]]:
		var p:Array[Vector3]=[]
		for v:int in side:
			p.append(Vector3(v&1,(v>>1)&1,(v>>2)&1)*span)
		var normal := (p[1]-p[0]).cross(p[2]-p[0]).normalized()
		var u := (normal.abs().max_axis_index()+1)%3
		var v := (u+1)%3
		var n := b*normal
		# Outward, clockwise faces. UV carries corner light and snow exposure.
		for i in [0,2,1,0,3,2]:
			var q := p[i]
			st.set_color(color)
			st.set_normal(n)
			st.set_uv(Vector2(1.0 if q.y > 0.0 else .82, maxf(n.y, 0.0)))
			st.set_custom(0, Color(q[u], q[v], span[u]-q[u], span[v]-q[v]))
			st.add_vertex(c+b*(q-span*.5))
static func add(parent:Node3D,st:SurfaceTool,label:String):
	var part:=MeshInstance3D.new();part.name=label;part.mesh=st.commit()
	part.material_override=VOX.material();part.set_meta("high_gate_craft",true);parent.add_child(part)
static func gate(root:Node3D):
	var st := _surface()
	# Build a stepped four-face stone portal, open from forecourt to patrol path.
	# Keep the opening within the existing player/navigation project and its fog plane.
	var rock:=[Color("#748079"),Color("#83918b"),Color("#7d8880"),Color("#9eaaa2")]
	for side in [-1.,1.]:
		box(st,Vector3(side*.76,.095,.0),Vector3(.35,.19,.44),rock[2])
		for i in 9:
			var wide:=.23+(.06 if i%3==0 else 0.)
			box(st,Vector3(side*.76,.25+i*.172,0),Vector3(wide,.163,.32),rock[i%4])
		box(st,Vector3(side*.76,1.78,.0),Vector3(.38,.12,.41),rock[3])
		box(st,Vector3(side*.67,1.97,0),Vector3(.19,.39,.28),rock[0],side*.33)
		for j in 2:
			box(st,Vector3(side*(.45+j*.22),2.15-j*.105,0),Vector3(.30,.22,.36),rock[(j+1)%4],side*-.33)
		# Flared slate ridge points towards the choke instead of a glowing rectangle.
		for j in 5:
			box(st,Vector3(side*(.12+j*.205),2.48-j*.085,-.03),Vector3(.234,.092,.49),Color("#475b5d"),-side*.35)
	box(st,Vector3(0,2.26,0),Vector3(.30,.37,.36),Color("#b1a994"))
	box(st,Vector3(0,2.53,-.03),Vector3(.26,.12,.56),Color("#657473"))
	add(root,st,"SurveyedPortalMasonry")
static func well(root:Node3D):
	var st := _surface()
	var stones:=[Color("#898f86"),Color("#a9a695"),Color("#737f78"),Color("#b9b49e")]
	for course in 3:
		for i in 12:
			var a:=TAU*(i+(course%2)*.5)/12.
			box(st,Vector3(sin(a)*.255,.065+course*.085,cos(a)*.255),Vector3(.145,.079,.10),stones[(i+course)%4],a,Vector3.UP)
	for side in [-1.,1.]:
		box(st,Vector3(side*.30,.56,-.025),Vector3(.075,.68,.085),Color("#745639"))
		box(st,Vector3(side*.30,.88,-.025),Vector3(.11,.055,.115),Color("#a17d50"))
	box(st,Vector3(0,.815,-.025),Vector3(.73,.08,.08),Color("#614934"))
	box(st,Vector3(.025,.694,-.025),Vector3(.70,.022,.036),Color("#514940"),0.,Vector3.BACK,true)
	box(st,Vector3(.00,.69,-.025),Vector3(.13,.093,.093),Color("#957851"))
	box(st,Vector3(.025,.47,.012),Vector3(.018,.42,.018),Color("#bd9f6a"))
	for k in 8:
		var a:=TAU*k/8.
		box(st,Vector3(.025+sin(a)*.065,.283,.012+cos(a)*.065),Vector3(.053,.095,.021),Color("#866a48"),a,Vector3.UP)
	# Dark, recessed water only. No saturated canopy, no emission.
	box(st,Vector3(0,.046,0),Vector3(.36,.025,.36),Color("#586e67"))
	add(root,st,"WellHeadWindlassAndBucket")
	water_delivery(root)

# One batched mesh in the well's normal occlusion group. The well stays open.
# Only the suspect *spring* water is tied shut. Green ribbon = safe well water.
static func water_delivery(root:Node3D):
	var st := _surface()
	var brass:=Color("d5a054")
	var iron:=Color("41373b")
	for sign_x in [-1.,1.]:
		var center:=Vector3(sign_x*.333,0.052,.236)
		var sealed:bool=sign_x<0
		var size:=1.07 if sealed else .92
		for i in 8:
			var angle:=TAU*i/8.0
			var radial:=Vector3(sin(angle),0,cos(angle))*size
			box(st,center+radial*.115+Vector3.UP*.123,Vector3(.103,.24,.027)*size,Color("b0794a") if i%2 else Color("855132"),angle,Vector3.UP)
			for y in [.058,.207]:
				box(st,center+radial*.13+Vector3.UP*y,Vector3(.11,.026,.016)*size,brass if y>.1 else iron,angle,Vector3.UP,true)
		if sealed:
			box(st,center+Vector3.UP*.258,Vector3(.232,.024,.232),Color("bf875b"))
			box(st,center+Vector3(.0,.20,.151),Vector3(.084,.183,.014),Color("aa372a"))
			for turn in [-.7,.7]:
				box(st,center+Vector3(0,.281,.0),Vector3(.29,.013,.052),Color("a53028"),turn,Vector3.UP)
			box(st,center+Vector3(.0,.186,.16),Vector3(.054,.054,.012),Color("ffe5aa"),PI*.25)
		else:
			box(st,center+Vector3.UP*.202,Vector3(.175,.01,.175),Color("4ac7c3"))
			box(st,center+Vector3(.018,.213,.028),Vector3(.073,.01,.023),Color("cafff0"))
			for side in [-.09,.09]: box(st,center+Vector3(side,.272,0),Vector3(.013,.15,.013),iron)
			box(st,center+Vector3.UP*.344,Vector3(.191,.025,.02),brass)
	# A woven drop on the well beam is readable from the square.
	var banner:=Vector3(.26,.67,.065)
	box(st,banner,Vector3(.22,.39,.031),Color("136157"))
	for y in [-.171,.17]: box(st,banner+Vector3(0,y,.018),Vector3(.219,.025,.016),brass)
	for row in 6:
		var span:float=[.032,.068,.10,.127,.12,.068][row]
		box(st,banner+Vector3(0,.104-row*.036,.024),Vector3(span,.036,.01),Color("b8fcec"))
	add(root,st,"WaterDelivery")
	root.get_node("WaterDelivery").hide()
