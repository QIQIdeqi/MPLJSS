extends RefCounted
## Pixel art shared between the full status strips and actor markers. The only
## generated textures are tiny, immutable UI glyphs. Clocks belong to gameplay.
const ART_BITS := {
	"burn":[
	"......a....",
	".....ab....",
	".....abb...",
	"..a.abcb.a.",
	"..babccbab.",
	".abccddcba.",
	".abccddcba.",
	".abcdddcba.",
	"..abcddba..",
	"...abcca...",
	"....aaa...."],
	"ice":[
	".....c.....",
	".c..bcb..c.",
	"..c..c..c..",
	".bcc.c.ccb.",
	"....cdc....",
	"bcccdddcccb",
	"....cdc....",
	".bcc.c.ccb.",
	"..c..c..c..",
	".c..bcb..c.",
	".....c....."],
	"fracture":[
	"...cc..d...",
	".cccc..ccc.",
	".cbba.ccbc.",
	".cab..cabc.",
	".ccbcccabc.",
	".cbaccabbc.",
	"..c..cabc..",
	"..c.c.bbc..",
	"...cc.bc...",
	"....c.c....",
	".....c....."],
	"tide":[
	"...........",
	"....cccc...",
	"...ccddcc..",
	"..ccbaaac..",
	"..cba..cb..",
	".ccba...b..",
	".cbbba.....",
	"ccaabcc..cc",
	"aa....cccc.",
	"...ccc..ab.",
	"..ba..cc..."],
	"spark":[
	"......ccb..",
	".....cdb...",
	"....cdb....",
	"...cdb.....",
	"..cddccccc.",
	".ccccdddb..",
	"....adcb...",
	"....ccb....",
	"...ccb.....",
	"..cb.......",
	"..b........"],
	"reserve":[
	"...ddddd...",
	"....bcb....",
	"....cdc....",
	"...c...c...",
	"..c..b..c..",
	".c.bcccbbc.",
	".cdcbbabbc.",
	".ccbabbbbc.",
	"..cbbbbbc..",
	"...ccccc...",
	"..........."],
	"armor": [".....d.....", "..dddcddd..", ".dcccdcccd.", ".dbbcacbbd.", ".dbbcacbbd.", ".dbbcccbbd.", "..dbcccbd..", "..dbbcbad..", "...dbabd...", "....dad....", ".....d....."],
	"haste": ["...........", ".cc...cc...", "..dc...dc..", "..bdc..bdc.", ".aacdc.aadc", "bbccdcdcccd", ".aacdc.aadc", "..bdc..bdc.", "..dc...dc..", ".cc...cc...", "..........."],
	"bind": ["...accc....", "..bc..cc...", ".bd....cb..", ".dc...bca..", "..dc.bcb...", ".abcccbcca.", "..ccddcc...", ".cca..acc..", "acc....bcca", ".c...a...c.", "....cc....."],
	"film": [".....d.....", "...cdcdc...", "..cdcbcdc..", ".cdcbabcdc.", "dcbbaaabbcd", "abccdcdccba", ".aabcccbaa.", ".ccbbabbcc.", "...dcacd...", "....cdc....", ".....a....."]
}
const GRADIENT := {
	"burn":["b12d27","fa572d","ffb438","fff0a4"],
	"fracture":["5f3282","9a56bc","d698f5","ffe6ff"],
	"ice":["3261a0","56b3ee","9bdeff","efffff"],
	"tide":["284788","3486d9","6bddfa","afffff"],
	"spark":["bd4926","ffa338","ffe454","fffcc2"],
	"reserve":["097068","22b092","68faca","ddffef"],
	"armor": ["164578", "447fc0", "83d5ff", "f3fdff"],
	"haste": ["186358", "3fb898", "91eed2", "fff6ba"],
	"bind": ["643459", "984f7f", "f5a9d5", "fcf1c0"],
	"film": ["4a2855", "8a6fae", "d6a1fa", "fff7e1"]
}

static var _icons := {}


static func _tile(image: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	image.fill_rect(Rect2i(x,y,w,h),color)


static func texture(kind: String, up: bool, small: bool) -> Texture2D:
	var id := kind + ("+" if up else "-") + ("s" if small else "l")
	if _icons.has(id):
		return _icons[id]
	var grid: Array = ART_BITS[kind]
	var colors: Array = GRADIENT[kind]
	var r := 10 if small else 16
	var q := 3 if small else 5
	var mid := r+q+3
	var img := Image.create(mid*2,mid*2,false,Image.FORMAT_RGBA8)
	var edge := Color("#67ebc5") if up else Color("#ffc16c")
	var copper := Color("#298e81") if up else Color("#915636")
	var inside := Color("#142c36") if up else Color("#2d1c2c")
	var sign_y := -1 if up else 1
	for step in [2,1,0,-1]:
		var ink: Color = [inside,edge,copper,Color("#0e0b16")][step+1]
		var d: int = r+step
		var a: int = mid-d
		_tile(img,a,a+4,2*d,2*d-8,ink)
		_tile(img,a+4,a,2*d-8,2*d,ink)
		_tile(img,a+2,a+2,2*d-4,2*d-4,ink)
		for j in q:
			var w: int = (q-j)*2+step
			_tile(img,mid-w,mid+(d+j-2)*sign_y-int(up),2*w,2,ink)
	for j in range(3,2*r-3):
		var k := 1.0-absf(j-r)/r
		img.set_pixel(mid-r+j,mid-r+1,inside.lerp(Color("#fffae6"),k*.75))
	for j in 4:
		_tile(img,mid-r+2,mid-r+4+j*2,2*r-4,2,inside.lerp(edge,.10-j*.025))
	var scale := 1 if small else 2
	for border in [1,0]:
		for j in 11:
			for i in 11:
				var cell: String = grid[j][i]
				if cell == ".":
					continue
				var fill := Color("#0b0b18") if border else Color(colors["abcd".find(cell)])
				var origin: int = mid-floori(5.5*scale)-border
				_tile(img,origin+scale*i,origin+scale*j,scale+2*border,scale+2*border,fill)
	_icons[id] = ImageTexture.create_from_image(img)
	return _icons[id]


static func draw(view: Control, center: Vector2, item: Dictionary, small: bool) -> void:
	var icon := texture(item.kind,item.up,small)
	view.draw_texture(icon,center-icon.get_size()*.5)
	if item.total > 0 and item.left < item.total:
		var elapsed := clampf(1.0-item.left/item.total,0,1)
		var radius := 9.0 if small else 15.0
		var points := PackedVector2Array([center,center+Vector2.UP*radius])
		for corner in [Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)]:
			if elapsed <= .125+.25*(points.size()-2):
				break
			points.append(center+corner*radius)
		var dir := Vector2.UP.rotated(TAU*elapsed)
		points.append(center+dir*(radius/maxf(absf(dir.x),absf(dir.y))))
		if elapsed > .0001:
			view.draw_colored_polygon(points,Color("#100e19ba"))
	if small:
		return
	var label: String = "%.1f"%(ceilf(item.left*10)*.1) if item.left>0 else item.value
	if not label.is_empty():
		var font := view.get_theme_default_font()
		var p := center+Vector2(-28,19)
		view.draw_string_outline(font,p,label,HORIZONTAL_ALIGNMENT_RIGHT,50,14,4,Color("#0d0c17"))
		view.draw_string(font,p,label,HORIZONTAL_ALIGNMENT_RIGHT,50,14,Color("#fffae6"))
