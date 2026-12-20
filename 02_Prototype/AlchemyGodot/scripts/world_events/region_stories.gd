extends RefCounted
## Field-only incident vignettes. Order follows catalog.Kind; no story or inventory writes.
const C := preload("res://scripts/world_events/catalog.gd")
# title / first seconds: an observable cause and an actionable goal / consequence
const ROWS := {
	&"greyford_01": [
		["雾里的取样架","药瓶里浮着黑点，查查三处渗水的石缝。","三份水样都已封好。"],
		["草垛后的响动","草垛后响起第二阵脚步。拦住两拨追兵。","最后一只倒下，草里的小路露了出来。"],
		["牧道的三处缺口","短栅栏被撞开了。沿三处缺口清掉怪群。","三处缺口外，再没有怪物逼近。"],
		["泛绿的井圈","外围两座石坛在抽走泉水。先断两侧，再打中央精英。","石坛熄灭，泉眼重新冒出水。"],
		["滚落的取样瓶","药架空了三格。击倒携带者，再捡回三个瓶子。","三只瓶子重新排回木架。"],
		["药架下的气味","药汁渗进草地。别让循味的魔物撞翻药架。","木架保住了，试剂没有流光。"],
		["栅外的哨声","怪群正往领头者身边靠。截住援兵，击倒领头者。","哨声一停，栅栏不再摇晃。"]],
	&"trade_road_02": [
		["车辙里的石粉","断轴旁的轮印闪着银灰色。比对三处车辙。","三道轮印接上了，最后一道扎进蛛网。"],
		["断桥伏兵","桥板下传来刮擦声。挡住两波爬上桥头的伏兵。","伏兵退尽，桥头空出一条路。"],
		["蛛巢封路","三股蛛丝绷住了商道。循丝清掉三处巢穴。","三股丝垂下来，路面露出了车印。"],
		["缠丝的界石","桥头界石被蛛丝牵住。解开两座侧坛，再击败中央精英。","界石不再发响，桥面的蛛丝松了。"],
		["药袋的绑带","药箱少了三袋药。追上携带者，把掉落的药袋收回来。","药袋凑齐，箱盖重新扣紧。"],
		["商队的药箱","货车侧翻，药香漏出来了。别让扑来的怪物撞碎药箱。","箱底还在，商队的药保住了。"],
		["车后号手","桥下正在集结援兵。截断援兵，再击倒领头魔物。","号声断了，翻倒的货车后恢复安静。"]],
	&"manor_03": [
		["夜灯花的心跳","树篱后有花蕊一明一暗。给三株夜灯花授粉。","三株花开了，花心里露出菌丝。"],
		["花房夜客","门闩断了。挡住两拨循着花粉过来的魔物。","闯入者散尽，花粉终于落地。"],
		["爬满孢子的庭院","花圃边缘起了斑。到三处庭院清除孢群。","三处花圃不再扬起新孢子。"],
		["温室里的低鸣","两座侧坛正在喂养中央怪物。断开侧坛，再击败它。","温室安静下来，玻璃不再颤动。"],
		["被拖走的种匣","种匣边留着三道拖痕。击倒携带者，再收回三个种匣。","三枚标签还在，种子没有混在一起。"],
		["最后一盆母株","怪物循花香赶来。守住盆架，别让母株被撞碎。","花盆还立着，泥土里留着新芽。"],
		["树篱里的呼应","树篱后有怪物回应首领。先断增援，再击倒首领。","灌木丛里只剩叶片摩擦的声音。"]],
	&"pilgrimage_04": [
		["熄灭的引路灯","雾把石路吞了。依次点亮三处灯龛。","第三盏灯亮起，雾里又看得见路面。"],
		["石阶上的脚步","两拨魔物沿朝圣路逼近。守住石阶口。","灯影不再摇晃，石阶恢复了安静。"],
		["灯路上的岔口","三处岔路都出现了足迹。逐处清掉聚来的怪物。","三处岔口重新露出了石路。"],
		["倒燃的祈灯","两盏侧灯朝下吐火。先解除两座侧坛，再击败中央精英。","两盏灯的火苗终于朝上了。"],
		["散落的灯芯盒","灯芯盒被叼走了。追上三名携带者，再捡回盒子。","盒里的灯芯还是干的。"],
		["风口的长明灯","石灯前聚起了魔物。守住灯龛，别让灯盏碎掉。","风还在吹，灯芯没有熄。"],
		["碑林的回声","碑林深处接连响起嚎叫。截断增援，击倒首领。","最后一声嚎叫消散在石阶尽头。"]],
	&"capital_05": [
		["巡街的旧封条","铁架上的封条被撕开了。查对三处印记。","三处印记吻合，街口的旧账对上了。"],
		["街口的伏影","两拨魔物从街口冒出来。挡住它们，给巷口留条路。","巷口的灯又能照到街对面了。"],
		["三条堵死的街","三个街口都被占住了。逐条街引出怪群并清掉。","沿街三盏灯下，都能走人了。"],
		["铁灯里的余火","两盏铁灯的火引向中央。断开两座侧坛，再击败精英。","铁灯稳定下来，碎砖间不再冒火。"],
		["丢失的通行文书","三份带蜡印的文书被拖走了。击倒携带者，再取回文书。","蜡印虽缺了一角，三份文书都能辨认。"],
		["街角的文书架","怪物在撕咬挂架。守住架子，不要让文书落进泥里。","挂钩没断，封蜡的纸还在。"],
		["钟楼下的应召者","首领借援兵的应声变强。先清援兵，或赶在强化前击倒它。","再没有援兵应声。街上这场战斗结束了。"]]
}
const INVESTIGATION := ["黑雾的源头","泉眼里的黑斑爬进石缝了。查验三处渗漏点。","三瓶试剂都变了色，雾气正汇向同一处。"]
const OBJECTS := {
	&"greyford_01":"取样架", &"trade_road_02":"药箱", &"manor_03":"种植盆",
	&"pilgrimage_04":"灯龛", &"capital_05":"文书架"
}
# In streamed fields the last action is a physical hand-in; the old pocket
# maps still end on the last mechanism. Never promise the wrong objective.
const REPORT_LEADS := {
	&"greyford_01":"石缝渗出黑水。取样后，回木架核对记录。",
	&"trade_road_02":"断轴旁有银灰石粉。比对车辙，再回药箱核对。",
	&"manor_03":"夜灯花一明一暗。给花授粉，回盆架记下花色。",
	&"pilgrimage_04":"石路被雾吞没。点亮沿途灯龛，折回起点核对。",
	&"capital_05":"封条被撕开了。查三处印记，再回文书架核对。"
}
static func incident(region: StringName, kind: int, investigation := false, streamed := false, major := false) -> Array:
	if kind < 0 or kind >= C.TITLES.size() or not ROWS.has(region):
		return []
	var record: Array = ROWS[region][kind]
	var investigating := region == &"greyford_01" and kind == C.Kind.INTERACT and investigation
	if investigating: record = INVESTIGATION
	if streamed and kind == C.Kind.INTERACT:
		record = record.duplicate()
		record[1] = "泉眼的黑斑爬进了石缝。查渗漏点，回木架核对试剂。" if investigating else REPORT_LEADS[region]
	elif streamed and major and kind == C.Kind.EMPOWERED and region == &"capital_05":
		record = ["钟楼下的应召者","钟声招来三路援兵。截断两路，引出街心的持旗者。","持旗者倒下，钟楼下再没有援兵应声。"]
	return record

static func failure(region: StringName, reason: String) -> String:
	if not OBJECTS.has(region): return ""
	if reason == "守卫目标已损毁":
		return "%s没能保住。回到标记处可重试。" % OBJECTS[region]
	if reason == "事件超时": return "这次没赶上。整备后回到标记处重试。"
	if reason == "已离开事件范围": return "你暂时离开了。回到原处可以重新开始。"
	return ""
