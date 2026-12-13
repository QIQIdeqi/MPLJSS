# 非正式试装记录（历史，已退出候选，不代表正式村庄）

# 格雷弗德与无垠边野：分片表现落地记录

## 资产如何接入

新做物件的可见细节必须来自有明确取样区的二维画稿。脚下空间、坡高、碰撞和摄像机仍是原来的真实空间，不用平面广告牌取代深度。使用预先标注的 UV，生成物件时组装，不逐帧切图。参考[制作规范](2D分片视差生产规范.md)、[八方旅人画面研究](八方旅人画面研究.md)。[旧版资产审计](现有游戏资产审计.md)是改造前的快照，不是当前验收单。

- 无垠边野：栅栏的立柱、盖面、两层横档取自村庄的 `fence_seg.png`；堆货的盖、正侧面来自 `crates.png`；苔墙、树桩和原木取自新绘制的 `art/expedition_rebuild/painted_wilds/forest_salvage.png` 透明图集，分别标出顶面、石沿、断面和树皮。分片按长轴及原占地组装，视角变化时用真实深度而非重新变形。首领门外框借用雾门石柱与横梁，中央留给玩法传送特效。
- 格雷弗德：水井按屋脊、檐、井口和井壁分层。雾门保留原遮雪图和内部光，石柱与门芯深度分开。桥栏和桥板缝按桥段合批；庭院、农场和磨坊的围栏、矮石墙、田埂与沟缘按所在物件合批。原来的辅助几何只保留定位、方向和尺寸，不再与画片双绘；既有草丛排除区、桥面和碰撞体独立。桥缝改成窄色线，避免粗条抢掉木纹。
- 共用 `scripts/projected_scenery/painted_batch.gd` 输出顶点、像素 UV、三角索引和单表面；`world_projection.gd` 挂接绘制、投影和整件半透。配方分别在 `trail_paint.gd`、`village_relief.gd`、`village_trim.gd`。没有画稿或未校准时，保留原物件，不从名字猜测三维造型。

## 复查方法与边界

1. 运行 `tests/painted_trail_facets_smoke.gd`（隔离用户目录，附加 `-- --migration-test`）：五种户外道具横、纵两向的足迹、UV、单表面、整组淡入淡出和回收；门洞无面片挡光；村庄水井、雾门及合批材质登记在降雪队列，旧可见辅助件隐藏。本次正式村庄 288 件辅助件合并为 23 组，361/361 项通过。组数不等于总渲染批次，阴影另计。
2. 复查 `world_scenery_projection_smoke.gd`、`wilds_tree_occlusion_smoke.gd`、`village_river_house_facets_smoke.gd`。检查投影、轮轴及遮挡；不得把场景注册通过当成全图观感通过。
3. 用真实场景 `village_greyford.tscn`、`greyford_wilds.tscn`，镜头近/默认/远俯视分别检查。村庄站在桥南端向雾门看，边野种子 26 以第一个围栏、货箱和苔墙为锚点。跨区瞬移测试必须等视野内邻块实际挂载后再截取稳定帧。本轮 Linux 兼容渲染截图不替代 Windows、全部季节、全部种子或真实低配帧率验证。
4. 剩余原有结构：正式村庄的农场水桶与踏脚石、铁匠铺烟囱、水车轴承与支架、药屋门厅门扇和五金仍使用原结构；渔屋码头另有木板、栈桩合批。轮盘贴画、门洞内景和贴地阴影不算新增体块。替换前分别做水位、草排除界线、轮轴运动、入屋剖视、倒影回归。旧五关的整张组合图及未标注资产不在本批重绘范围。旧演示场景不作为正式入口验收结果。

### 村庄剩余可见体块清单

在正式村庄外景挂载完毕后，遍历 `world_view` 的可见 MeshInstance3D，排除仅投影节点，按 BoxMesh、CylinderMesh、SphereMesh 统计出 **31 件**。这是当前镜头场景树的可见状态，并非单帧实际提交数，也不是全游戏三维物件总数。

| 节点组 | 件数 | 实例及注意事项 |
| --- | ---: | --- |
| 农场水桶 | 4 | OakStaves、WaterSurface、Hoop ×2；桶口和水面深度须分开 |
| 农场石径 | 4 | SteppingStone ×4；原始轮廓也参与草地排除 |
| 铁匠铺 | 1 | Chimney；现有烟囱画稿贴在原结构上 |
| 水车 | 5 | WallBearing、ThroughAxle、OutboardBearing、LeftBrace、RightBrace；需与转轮共轴 |
| 药屋门厅 | 17 | DoorJamb ×2、DoorLintel、ApothecarySign、DoorSill、JambFoot ×2、DoorReveal ×2、VestibuleCeiling、OpenWoodenDoor、DoorStrap ×2、DoorHinge ×2、DoorLatch、DoorHandle |

表格**不包含**已合并成 ArrayMesh 的原有体块。渔屋码头另有 PlankFloor、Tread、TimberPiles，药屋另有 PlankedGallery、GalleryWallsAndPosts、VialTableFrame、StillCounterFrame。更换这些画面时不要连同承托用的静态体、门厅遮挡检测、倒影和草地排除数据一起删除。

测试记录：隔离副本投影覆盖 391/391，初轮巨树遮挡 34/34。村庄实机可从高处看到水井顶部、拱桥踏面与栏杆分离，雾门中心留有发光区；边野同机位远近可见栅栏端面和货箱盖。三帧内强行跨区瞬移会拍到尚未挂载的背景，等待当前相机所需区块都完成挂载后复拍，背景恢复。这一复查不对跨区加载峰值或硬件帧率作保证。
