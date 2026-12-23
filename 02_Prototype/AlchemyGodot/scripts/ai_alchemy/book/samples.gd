extends RefCounted
## 云端本机 Ollama + Qwen3-4B-Instruct-2507，实测只锁属性和墨量，2026-12-23 UTC。
## 手工核对过的原始标量。和现场炼制同样编译、限额、逐项披露修正，绝不在失败时替换现场结果。
const PAGES := [
	{"wish":"在怪物最密集处洒下燃烧药池，脉动三次再爆裂，留下螺旋星芒。",
	"id":"ink_8e16fd02322a4624545b226e",
	"raw":{"name":"星涌爆燃","family":"star","cost":3,"shape":"field","trigger":"crowd","aim":"cluster",
	"status":"burn","finish":"burst","cooldown":5.2,"duration":1.8,"power":24,"heal":0,"radius":1.2,"reach":4,
	"speed":500,"strength":0.5,"targets":3,"ticks":3,"motif":"star","trail":"helix","palette":"dawn","seed":12345}},
	{"wish":"让蓝色的冰链像闪电那样在周围敌人间跳跃三次，冻结最先接触的两个目标。",
	"id":"ink_111debdcc415427c57c536ec",
	"raw":{"name":"冰链疾跃","family":"tide","cost":2,"shape":"chain","trigger":"auto","aim":"nearest",
	"status":"freeze","finish":"burst","cooldown":4.5,"duration":1.2,"power":24,"heal":0,"radius":1,"reach":4,
	"speed":560,"strength":0.5,"targets":3,"ticks":3,"motif":"shard","trail":"lightning","palette":"dawn","seed":12345}},
	{"wish":"让三枚冰蓝水晶碎片绕着自己旋转两秒。击退遇到的敌人。",
	"id":"ink_dfeb318a9f4caa58fc7182ce",
	"raw":{"name":"碎晶旋绕","family":"crystal","cost":2,"shape":"orbit","trigger":"auto","aim":"nearest",
	"status":"push","finish":"none","cooldown":4.5,"duration":2,"power":12,"heal":0,"radius":0.8,"reach":4,
	"speed":500,"strength":0.5,"targets":1,"ticks":1,"motif":"shard","trail":"helix","palette":"dawn","seed":12345}},
	{"wish":"受伤后在我脚下展开羽毛结界，分四次恢复生命。",
	"id":"ink_aded1c29148eb452fc9d6c4c",
	"raw":{"name":"羽息庇护","family":"aether","cost":2,"shape":"ward","trigger":"hurt","aim":"nearest",
	"status":"none","finish":"none","cooldown":5,"duration":1.5,"power":0,"heal":8,"radius":1.2,"reach":4,
	"speed":500,"strength":0,"targets":1,"ticks":4,"motif":"feather","trail":"ribbon","palette":"dawn","seed":12345}}
]
