# 生产决策与资料核验（2026-12-20）

**先在 X 搜索，区分读到的内容。** 检索 MagicaVoxel workflow、palette、voxel environment 和创作者 @ephtracy / @Sir_carma。找到 [Sir Carma 原帖](https://x.com/Sir_carma/status/1051867299303440384)、[HuntingFluff 原帖](https://x.com/HuntingFluff/status/1046417418459975681) 及 [ephtracy 自己索引进展的原页面](https://www.patreon.com/magicavoxel/posts/progress-70493756)。搜索环境没能打开头两帖原文，官方 oEmbed 也超时，**不把这两帖当教程或已观看的视频**。代以可核查的作者资料：[Sir Carma 本人口述](https://80.lv/articles/sir-carma-magica-voxel-was-like-having-infinite-legos-in-my-computer)、[Christophe Tritz 谈实际制作](https://80.lv/articles/making-mysterious-voxel-pillars-in-magicavoxel)。后者反复从编辑空间回到渲染检查灯色与氛围；本项目改成逐件检查游戏相机和缩小至交互标记大小时的辨认度，不照搬他的雾色。

**三款游戏的取舍。** [D3 团队：Reaper of Souls 美术](https://news.blizzard.com/en-us/article/20064922/two-years-tons-of-artcelebrating-reaper-of-souls)：概念/区域特效风格/道具制作和技术装配分别有人负责，废墟道具也用能讲出历史的特征；本次将配方、外形与玩法节点明确分责。[D4 环境组](https://news.blizzard.com/en-us/article/23788294/diablo-iv-quarterly-updatemarch-2022)：以区域经济/历史牵引不同文化道具层，同时让随机拼接关卡保留统一的轮廓和亮度；本项目复用生成架构，不复用全部灰绿色森林饰件。[PoE2 第一章庄园与墓穴设计的作者页](https://www.chanderlieve.com/projects/Ka0aRB) 将场景气氛画和道具概念一起呈现，庄园墙也是合作对象。借鉴“原画与物件同审”，不是复刻建筑。这里是作者资料研究，不是声称通关或逐帧看过全部关卡。

**工具与许可。**
- [MagicaVoxel 原作者的 .vox 规格](https://github.com/ephtracy/voxel-model/blob/master/MagicaVoxel-file-format-vox.txt) 供交换；[软件作者与许可](https://ephtracy.github.io/)（软件本身不能混入再分发包）。本批随源提供独立生成的 VOX，不打包编辑器。
- [Blender 扩展：MagicaVoxel VOX Format](https://extensions.blender.org/add-ons/blender-magicavoxel/) 可选，可调 mesh 合并、中心与材质映射；[ogt_vox](https://github.com/jpaver/opengametools) 可选做多模型/实例交换。没有把两者当游戏必须依赖，也没有将其源码或第三方样件纳入生成物；本仓已有低成本的原生面烘焙链，直接复用优于引入第二套构建系统。
- [Voxel Max 的 2D 导入说明](https://voxelmax.com/manual/mac/importing)：直接转图是平面对象，不代表真实体积。本项目在二维阶段明确每片深度、相互遮挡和转侧面，再体素雕形并从同一成品生成正交图。
- 所有新事件模型、图板、色层和构建代码本次原创；区域原画继续留在项目原路径，只作造型参照。不含上文游戏画面、模型、贴纸或 X 媒体。
