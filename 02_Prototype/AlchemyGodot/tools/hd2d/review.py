"""Pair unedited frames from the HD-2D review drivers into an offline contact sheet.

The capture directory has flow[-classic], regions[-classic]/world, book[-classic],
combat[-classic], gathering[-classic], crowd[-classic], maps[-classic], entry[-classic],
talents[-classic], forge and skills.
The last two drivers save both sets into one folder. Optional --runs JSON remaps
these folder names to local test runs. This tool never opens a save or runs the game.
"""
import argparse
import hashlib
import json
from pathlib import Path
from shutil import copyfile
import struct

HERE = Path(__file__).resolve().parent
GAME = HERE.parent.parent

# Entries correspond to the actual driver labels. Keep repeated views as references
# to one pair. Replacing any PNG must not require updating generated HTML by hand.
CATEGORIES = [
    ("村庄", "flow", "从主菜单进入格雷弗德。靠近药房和水磨，看前景遮挡、台阶、门槛与角色脚底。",
     """02-start 初到格雷弗德
02-apothecary 药房石阶
02-door 推门
02-inside-full 药屋剖视
02-overbench 长桌与药架
02-dialogue 队长
02-lilita 莉莉塔
02-out 离开药房
03-well 井边的村民
04-mill 河岸水磨
05-farm 菜畦与水槽
06-bridge 桥头花圃
07-bridge-over 俯瞰木桥
10-gate 东路雾门
18-return 战后回村"""),
    ("天候", "flow", "同一座村庄的昼夜和天气。看屋瓦积雪、窗灯、雨点落水，以及闪电时的任务文字。",
     """08-dusk 暮色
09-night 夜色
09-apothecary-night 入夜的药房
09-river-night 水磨夜景
09-well-night 井边灯火
09-night-rain 暴雨中的雾门
09-river-rain 雨打河面
09-weather-0 晴天
09-weather-1 降雨
09-weather-2 雷雨
09-flash 闪电
09-weather-3 风暴
09-weather-4 降雪
09-river-snow 河畔初雪
09-well-snow 雪中广场"""),
    ("五地", "regions", "普通战场使用关卡自己的预览种子。切换到第二机位，比较各地地表、植被与路边物件。",
     """greyford_01 格雷弗德外围
greyford_01-verge 近看乡野
trade_road_02 旧商路与受灾村庄
trade_road_02-verge 近看旧商路
manor_03 贵族庄园
manor_03-verge 近看庭园
pilgrimage_04 朝圣路
pilgrimage_04-verge 近看石龛
capital_05 王都下城
capital_05-verge 下城黄昏
skill_test 技能测试场"""),
    ("首领", "regions", "每处场地各有两个机位。检查人物剪影、场心纹章与可移动边界。造型沿用当前关卡的设定状态。",
     """greyford_01_boss 废弃粮仓
greyford_01_boss-low 粮仓低机位
trade_road_02_boss 旧商路场地
trade_road_02_boss-low 旧商路低机位
manor_03_boss 庄园场地
manor_03_boss-low 庄园低机位
pilgrimage_04_boss 朝圣路场地
pilgrimage_04_boss-low 朝圣路低机位
capital_05_boss 王都场地
capital_05_boss-low 王都低机位"""),
    ("边野", "regions", "边野种子 26。直接读取区块的通行格、桥向、事件点和高差摆放机位，检查桥头衔接与坡面落脚。",
     """wilds-00-entry 初入边野
wilds-01-elder 古树
wilds-cliff 断崖
wilds-ramp 坡道
wilds-bridge-x-pinch 横桥窄口
wilds-bridge-x-pullback 横桥开阔段
wilds-bridge-z-pinch 纵桥窄口
wilds-bridge-z-pullback 纵桥开阔段
wilds-valley-pinch 寒溪河谷窄口
wilds-valley-pullback 寒溪河谷开阔段
wilds-fishbone 回骨商道
wilds-maze 雾枝林障
wilds-three_yards 三隘营地
wilds-reinforcement_keep 引援古垒
wilds-hunt-arch 猎场门
wilds-hunt-court 废弃粮仓"""),
    ("交锋", "crowd", "固定 1 级、补充敌人与生命，使用同一路线的移动与闪避输入。对照日夜、降水、怪群、掉落与提示。战斗展示按脚本推进。",
     """greyford_01-378 格雷弗德外围 · 第 6 秒
greyford_01-889 格雷弗德外围 · 第 14 秒
greyford_01-1573 格雷弗德外围 · 第 26 秒
trade_road_02-378 旧商路 · 第 6 秒
trade_road_02-889 旧商路 · 第 14 秒
trade_road_02-1573 旧商路 · 第 26 秒
manor_03-378 贵族庄园 · 第 6 秒
manor_03-889 贵族庄园 · 第 14 秒
manor_03-1573 贵族庄园 · 第 26 秒
pilgrimage_04-378 朝圣路 · 第 6 秒
pilgrimage_04-889 朝圣路 · 第 14 秒
pilgrimage_04-1573 朝圣路 · 第 26 秒
capital_05-378 王都下城 · 第 6 秒
capital_05-889 王都下城 · 第 14 秒
capital_05-1573 王都下城 · 第 26 秒
greyford_wilds-378 无垠边野 · 第 6 秒
greyford_wilds-889 无垠边野 · 第 14 秒
greyford_wilds-1573 无垠边野 · 第 26 秒"""),
    ("采集", "gathering", "两处材料按测试位置摆放，比较贴地高度、近身按键和名字避让。实际位置沿用关卡与采集状态。",
     """greyford_01-pair 格雷弗德外围 · 硝霜与雾苔
greyford_01-near 格雷弗德外围 · 近身采集
trade_road_02-pair 旧商路 · 片岩与赤铜屑
trade_road_02-near 旧商路 · 近身采集
manor_03-pair 贵族庄园 · 夜光菌丝与凝胶珠
manor_03-near 贵族庄园 · 近身采集
pilgrimage_04-pair 朝圣路 · 石灰沉积
pilgrimage_04-near 朝圣路 · 近身采集
capital_05-pair 王都下城 · 碎岩堆
capital_05-near 王都下城 · 近身采集
greyford_wilds-pair 无垠边野 · 山野双点
greyford_wilds-near 无垠边野 · 近身采集"""),
    ("战斗", "combat", "1 级技能、组合与符文。先读危险范围，再看粒子层次和受击反馈。可用左右方向键换帧。",
     """01-star 星火 · 热熔带
02-tide 潮汐 · 水流鞭
03-crystal 晶核 · 晶簧片
04-aether 以太 · 沸腾馏液
05-salt 闪电瓶
06-growth 晶簇
07-link 魂针与符文
08-wall 组合 · 晶墙
09-wall-split 晶墙与分裂
10-elite 精英预警
11-snow 雪地预警
11-granary 庄园主召唤预警
12-dash 国王冲刺
13-fan 旧商路扇形蛛丝
14-live-low 低机位交锋
15-hit-low 低机位受击"""),
    ("工房", "forge", "比较相同配方在两套美术下的投料、预览、结果与低闪状态。使用隔离的工房数据。",
     """empty 空炉
ready 火粉与露水
success 初次开炉
known 已知配方
failure 失败反馈"""),
    ("技能", "skills", "从配方、出战编成到局内符文。最后两项展示保留的旧技能测试页在两套画面下的呈现。",
     """sealed 未发现配方
codex 技能图鉴
loadout 五槽编成
rewards 奖励选择
claim 领取奖励
rune-bag 符文背包
catalyst 催化
range 测试场
range-runes 测试场符文
legacy 旧技能测试
legacy-combo 组合技测试"""),
    ("天赋", "talents", "同一张星图的 69 个节点、78 条连线。比较费用不足、路径预览、购买后点亮和滚轮放大。",
     """talents-01-overview 天赋全图
talents-02-small 小窗口
talents-03-route 购买路径
talents-04-earned 点亮
talents-05-progress 进度
talents-06-zoom 节点特写"""),
    ("地图", "maps", "小地图、边野大地图直接读取当前地形与探索状态。检查朝向、河道、边界和事件位置。",
     """map-greyford_01 外围罗盘
map-trade_road_02 旧商路罗盘
map-manor_03 庄园罗盘
map-pilgrimage_04 朝圣路罗盘
map-capital_05 下城罗盘
map-signed 跨过坐标原点
map-wilds 边野罗盘
map-atlas 边野地图
map-atlas-river 河道
map-atlas-court 废弃粮仓"""),
    ("出战", "entry", "各地选关和进入战报。使用隔离演示数据检查编成、长材料清单、胜利结算和边野返回。",
     """01-greyford_01 格雷弗德外围
02-trade_road_02 旧商路与受灾村庄
03-manor_03 贵族庄园
04-pilgrimage_04 朝圣路
05-capital_05 王都下城
06-greyford_wilds 无垠边野
06-empty 空编成
07-close 结算与材料
08-victory 胜利战报
09-wilds-close 边野结算
10-wilds-standalone 独立测试入口"""),
    ("序章", "book", "P00 沿用十二幅原画、原有叙事顺序与配音。这里对照纸张、点色、字幕和控制层。",
     "\n".join(f"book-{i:02d} 第{i:02d}画" for i in range(1,13)) +
     "\nbook-ink 墨色\nbook-07-cue2 画内换句\nbook-pause 暂停\nbook-confirm 确认跳过"),
    ("流程", "flow", "正式菜单开始。测试在内存中推进前两段任务，进入出战界面后选取格雷弗德外围，战后返回村庄。",
     """00-title 主菜单
00-workshop-help 工房试玩选项
00-settings 设置
01-opening 序章开篇
01-pause 暂停翻页
01-skip 跳过确认
01-handoff 跨场过渡
02-confirm 返回确认
11-forge 工房
12-talents 炼金天赋
13-select 出战准备
14-field 正式出战
15-bag 战斗背包
16-pause 暂停战斗
17-run 战斗结算""")
]
HIGHLIGHTS = (
    "04-mill", "00-title", "02-start", "02-dialogue", "09-night-rain", "09-river-snow",
    "ready", "talents-03-route", "14-field", "greyford_01-889", "manor_03-pair", "manor_03-verge", "wilds-01-elder",
    "wilds-bridge-z-pinch", "wilds-hunt-court", "capital_05_boss-low", "13-fan",
    "map-atlas-river", "08-victory",
)

def dimensions(file):
    with file.open("rb") as stream:
        header = stream.read(24)
    if not header.startswith(b"\x89PNG\r\n\x1a\n") or header[12:16] != b"IHDR":
        raise ValueError(f"Expected PNG: {file}")
    return struct.unpack_from(">II", header, 16)


def copy_verified(src, dst):
    original = hashlib.sha256(src.read_bytes()).digest()
    copyfile(src, dst)
    if hashlib.sha256(dst.read_bytes()).digest() != original:
        raise ValueError(f"Frame changed while building review: {src}")


def build(frames, output, runs, film=None):
    folders = [output / "art" / s for s in ("hd", "classic")]
    for d in folders:
        d.mkdir(parents=True, exist_ok=True)
    copy_verified(GAME / "art/hd2d/ui/emblem.png", output / "art/emblem.png")
    pairs = {}
    sections = []
    for name, driver, hint, views in CATEGORIES:
        group = []
        for line in views.splitlines():
            stem, title = line.split(" ", 1)
            if stem in pairs:
                raise ValueError(f"Duplicate frame {stem}")
            dims = []
            for index, folder in enumerate(folders):
                merged = driver in {"forge", "skills"}
                key = driver + ("-classic" if index and not merged else "")
                src = frames / runs.get(key, key)
                if driver == "regions":
                    src /= "world"
                filename = ("classic-" if index and merged else "") + stem + ".png"
                src /= filename
                size = dimensions(src)
                if not size[1] or abs(size[0] / size[1] - 16/9) > .003:
                    raise ValueError(f"Unmatched frame format: {src}: {size}")
                copy_verified(src, folder / (stem + ".png"))
                dims.append(" × ".join(map(str, size)))
            pairs[stem] = [title, *dims, name]
            group.append(stem)
        sections.append([name, hint, group])
    if set(HIGHLIGHTS) - pairs.keys():
        raise ValueError("Missing highlighted frames")
    sections.insert(0, ["精选", "", HIGHLIGHTS])
    template = (HERE / "review.html").read_text(encoding="utf-8")
    content = template.replace("/*FRAMES*/null", json.dumps([pairs, sections], ensure_ascii=False))
    if content == template:
        raise ValueError("Missing template marker")
    if film:
        with film.open("rb") as stream:
            if stream.read(8)[4:] != b"ftyp":
                raise ValueError(f"Expected an MP4 preview: {film}")
        target = output / "Greyford-HD2D.mp4"
        if target.resolve() != film.resolve():
            copy_verified(film, target)
        link = ('<a href="Greyford-HD2D.mp4" target="_blank" rel="noopener" '
                'title="脚本控制的实机导览，含加速昼夜和隐藏界面的镜头">▶　实机短片</a>')
        content = content.replace("<!--TOUR-->", link)
    (output / "index.html").write_text(content, encoding="utf-8")
    print(f"HD2D_REVIEW {len(pairs)} pairs in {len(sections)-1} sections: {output / 'index.html'}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("frames", type=Path)
    cli.add_argument("output", type=Path)
    cli.add_argument("--runs", type=Path)
    cli.add_argument("--film", type=Path, help="Attach a scripted in-game MP4 to the header")
    args = cli.parse_args()
    build(args.frames, args.output, json.loads(args.runs.read_text(encoding="utf-8-sig")) if args.runs else {}, args.film)
