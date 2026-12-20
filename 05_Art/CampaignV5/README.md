# 前五关 · 体素地域组件图册

`visual-direction.png` 是另行为本轮生成的 2D 造型方向稿，不是游戏截图。绘制前对照了 `05_Art/概念图/场景` 中的 9 张原画和 `00_Doc/关卡` 的五份区域设计；不使用第三方游戏贴图或模型。五行对应游戏顺序，左／中／右为地标、边界、地表细节。`mesh-review.png` 是依次导出 15 个实际模型，在 Blender CPU Cycles 中导入和独立渲染排版；每格独立缩放检查轮廓，**不是实机关卡、不是统一比例**。项目内采用实际 Godot 压缩网格与原有 HD2D shader；地形接入、场内遮挡、实际读路还应由集成 QA 进局检查。

|关卡|landmark（竖向地标）|boundary（横向矮障视觉）|verge（贴地细节）|
|---|---|---|---|
|格雷弗德外围|高脚谷仓鸽舍、麦色坡顶，双层巢口|柳条编篱、萌叶|田埂雏菊|
|旧商路与受灾村庄|残存货运绞盘、木轮绳钩、攀藤石墙|焦木叉撑与坍塌砌体|落下的粗绳与铁钉|
|贵族庄园|铜制三角晷针与刻度石台|修剪球木、庭园瓶柱与蔓藤|小串落紫花|
|朝圣路|石砌拱龛、内外两盏灯、祈愿布|层叠板岩坡缘|绑愿带的叠石|
|王都下城|市政警钟与旧砖楼座|铸铁路缘、排水格栅|锈钉与破瓦|

## 接入与重建

项目根指 `02_Prototype/AlchemyGodot`。Y 上、+Z 面向镜头，落脚面 Y=0，单位米；模型为美术件，不自带运行时碰撞、不定义可通行性。使用 `VOX.create("campaign_v5/<level_id>/<role>")`，复用项目材质、色板及接触遮蔽，不导入额外纹理或材质。不替代既有树冠、地表植物、桥体和生态资产，密集植被不应拿小道具拼成。事件交互物是独立 event 美术岗位，不混入这里的 15 件。

从项目根运行（Python 3 + NumPy、Godot 4.8）：

```bash
python tools/hd2d/build_campaign_v5.py
godot --headless --path . --script res://tools/hd2d/verify_campaign_v5.gd
# 可选：导出 Blender 可编辑的 glTF 2.0，勿把美术交换版本重复装入游戏包
python tools/hd2d/build_campaign_v5.py --interchange /tmp/campaign-v5-glb
blender -b -t 4 -P ../../05_Art/CampaignV5/preview_assets.py -- /tmp/campaign-v5-glb /tmp/campaign-v5-render
python ../../05_Art/CampaignV5/assemble_sheet.py /tmp/campaign-v5-render /tmp/campaign-v5-sheet.png
```

复测：相同代码按独立临时目录连续烘焙两次，15 个 .res 与 15 个 .glb 各自 SHA-256 逐项一致。所有 .res 由 Godot 4.8 重新读取，检查单个表面、索引、体素占据元数据、非空 AABB、脚底 0；15 个 .glb 由 Blender 4.3 CPU 渲染成功。检查图后修正了旧商路绞盘外侧桥座的支撑，已重新出烘焙和验收图。SVG/截图不能充当实物网格。本流程不主张已完成 Windows 硬件验收。
