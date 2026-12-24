# HD-2D 原图与生成记录

使用内置 ImageGen。保留原始输出，贴图由工程独立导入。分镜与地图继续使用各自的正式入口。[美术规范](../../../00_Doc/关卡/场景与美术.md)

[角色动画](Characters/README.md) · [工房与材料](Alchemy/README.md) · [技能图谱](Spells/README.md) · [符文与普攻](Runes/README.md)

村庄剧情使用[独立立绘](../../../02_Prototype/AlchemyGodot/assets/story/portraits/)，由[对话面板](../../../02_Prototype/AlchemyGodot/scripts/village_dialogue_panel.gd)按台词署名选择。下方保留的四格头像原图与生成记录仅供追溯。

在 Godot 工程目录运行 `godot --headless --script res://tools/hd2d/bake_emblem.gd`，从第六张图板生成 [192 × 192 瓶徽](../../../02_Prototype/AlchemyGodot/art/hd2d/ui/emblem.png)，用于启动页、游戏窗口与章节交接。替换立绘或重烘焙瓶徽后重新导入。完整步骤见[制作说明](../../../02_Prototype/AlchemyGodot/Docs/HD2D美术制作.md)。

第一轮明确了光线、场景地标和人物辨识点。屋面与水轮偏圆，石路对比过高。第二轮让构件逐格起落，降低通路对比，拉远镜头。正式制作选用第二轮的构件关系与第一轮的冷暖层次。角色图以服饰、轮廓和面料为准，原图集决定帧数和脚点。六地参考只指导区域材质与疏密，参考图里的额外建筑和道路不改变关卡配置。

## [01-first-light.png](01-first-light.png)

参考输入按顺序为 `02_Prototype/AlchemyGodot/art/village_v2/1796136164845-4e597154.jpg`、`02_Prototype/AlchemyGodot/art/lilita_motion/front.png`。

背景不透明。

```text
Use case: stylized-concept. Production art direction for an original fantasy RPG, 16:9 widescreen single keyframe, top down three-quarter gameplay camera pitched down 34 degrees. Reference image 1 is our established Greyford village, reference 2 is our heroine Lilita's existing motion atlas (identity only). Show a close section of the riverside path, traversable warm biscuit cobbled lane at center by a small watermill and a footbridge, the pharmacy uphill in the background, ink teal water, aromatic plants, layers of pines. A single tiny but exquisitely readable flat 2D hand-pixelled hero sprite stands near center, 10 percent of frame height, pale silver long hair with one upcurl, circlet of red roses, amber scarf, ivory dress and brown cloak, rose staff. ALL environment unmistakably real 3D micro-voxel modelling, physically stepped blocks of cut timber, offset courses of terracotta shingles with thick indigo eaves, cream lime plaster, deep timber framing, glass windows with amber squares, small brass fittings. Individual squared leaves collect into broad stepped masses of warm moss and deep teal, purple foxglove, golden dandelions. Fine coherent cubic modules, strong AO and subtle material variation, rich hand-placed narrative detail concentrated at edges. Luxurious HD-2D, low slant warm morning volumetric sunlight from upper left with cool blue violet shadows, crisp sunny middle plane and subtly soft far plane. Aim for a believable real game render, sophisticated color harmony, tactile scale. No HUD, no text, no border, no labels, no split view, no white backdrop, no round or smooth buildings, no low-poly triangles, no block character, no pixel filter over the scene.
```

## [02-greyford.png](02-greyford.png)

参考输入按顺序为 `01-first-light.png`。

背景不透明。

```text
Use case: style-transfer. Image 1 is the first art-direction pass for our original RPG. Iterate this SAME river mill and pharmacy village design, same flowers, heroine, warm light and teal shadows into a stricter, production-realistic HD-2D voxel scene. Single wide 16:9 gameplay screenshot composition, no text, no UI. Pull back to show a 10 meter wide playable slice at a 32 degree downward camera pitch. A smaller scale single flat hand-pixelled 2D sprite of the heroine at 9% of height, long silver hair, one upcurl, red roses, amber scarf, little brown cloak over ivory dress and twisted rose staff; dark mulberry outline and pixel clusters. Change ALL geometry other than her to strict 3D carved micro-voxel architecture. Orthogonal cubes only. Waterwheel a toothed stepped ring of square wooden blocks; overlapping shingle courses step in x and y like a staircase; chunky moss stair-caps, squared sprigs, cubes for all foliage. No curves, no smooth bevels, no painted brush marks. Readable larger planes under the fine detail. Subdue the road to a broad quiet pale sandstone ochre plane with very subtle offset brick patches. Keep the densest detail at shaded edges. Pine needles dark jade to olive gold; dark cyan running water and a few cream glints, deep aubergine contact occlusion, readable glowing amber window mullions at distance. Depth of field only very distant. Emphasize collectible premium miniatures expertly carved from a fine grid, rich cinematic lighting and spatial depth.
```

## [03-cast.png](03-cast.png)

参考输入按顺序为 `02_Prototype/AlchemyGodot/art/lilita_motion/sprite_gen_sheet.png`、`02_Prototype/AlchemyGodot/art/village_hd/npcs/npc_captain_down_idle.png`、`02_Prototype/AlchemyGodot/art/village_hd/npcs/npc_villager_01.png`、`02_Prototype/AlchemyGodot/art/village_hd/npcs/npc_guard_stay.png`、`02_Prototype/AlchemyGodot/art/village_hd/npcs/npc_raziel_bench.png`。

背景不透明。

```text
Use case: stylized-concept. Game production character lineup art bible. Please take five provided original atlas references as exact identities, not layouts, in order: Lilita the apprentice, captain, villager with herbal basket, armored guard and Raziel the flying alchemy book. Redraw as five standing front-facing beautifully-crafted flat 2D pixel art sprites side by side on the SAME baseline evenly spaced on a solid midnight blue backdrop. One of each ONLY. Keep original two-and-a-half-head proportions, identity, scale, outfit, color, expression, iconic props in the supplied references. Hero with a silver-white lavender-shaded mane, one single upcurl, circlet of vivid red roses, ruby eyes, golden ochre bow, ivory dress, chocolate cloak, rose-branched staff. Captain with dark brown hair and maroon cape, villager with the basket, stern guard in cool slate armor and the small wine-brown grimoire, brass corner details and a wax stamp. Use honest square pixel clusters on a uniform 100-pixel-high base grid enlarged 4x integer nearest neighbor, one or two pixel dark plum outlines, no anti-aliasing, carefully designed color ramps in clusters, chestnut light and indigo shadow, one pixel cream rim only on upper left edges and tiny highlights on glass and metal. Professional, perfect compact silhouettes. Wide landscape composition with generous negative space. No typography, no frame grids, no checkers, no shadows, no scenery, no 3D people.
```

## [04-regions.png](04-regions.png)

参考输入按顺序为 `01-first-light.png`。

背景不透明。

```text
Use case: stylized-concept. A cohesive environment development plate for an original HD-2D fantasy alchemist RPG. Image 1 is the village color and style target only. Six tightly composed jewel-like, edge-to-edge 3D game environment vignettes in a clean 3 column by 2 row grid, landscape 16:9 wide sheet. Same elevated 35-degree downward gameplay perspective and scale in every vignette, no visible sky, empty walkable ground kept calm in the middle of each, interesting art at the sides. Use ONLY intricate grid-stepped three dimensional micro-voxel geometry, rich ambient occlusion, cinematic lighting on offset little blocks. Top left spring glade outside a village (lush rich fern meadow, haystack, wooden sign, oak casting dappled light), top middle scorched trade route (broken handcart and dusty brick ruin on a field of umber and camel ochre), top right overgrown noble estate (topiary and stone flower urn, mist blue flagstones and fallen crimson leaves). Bottom left teal pilgrimage hills (mossy votive lantern with golden flame and stelae in dusk, low violet heather), bottom middle lower capital (pale slate paving, ornate warm copper gas lamp and dark wine brick wall, cold night), bottom right wilderness (distinct tiered grassy cliffs, tall ancient oak and short wood beam bridge joining ledges, turquoise stream). Tiny pearl highlights only on glass and water, cooler shadow than light, desaturated hues on paths, cream dandelions and a little foxglove. Cinematic artistry, readable functioning game. No characters, no icons, no watermark, no labels, no UI, no text. No perspective from street level, no pixel filter, no flat illustration.
```

## [title.png](../../../02_Prototype/AlchemyGodot/art/hd2d/ui/title.png)

背景透明。

```text
Use case: logo-brand. Transparent isolated high-resolution game title wordmark for the existing original Chinese fantasy RPG. Required typography, one line of SIX large correctly formed simplified Chinese characters exactly "冒牌炼金术士" and a second smaller line in spaced, classic small-cap Roman serif letters exactly "THE PRETENDER ALCHEMIST". Check the characters separately 冒 牌 炼 金 术 士. Elegant hand-cut Chinese Song calligraphy with a confident silhouette in luminous warm parchment ivory, a thin golden inset and deep indigo / dark walnut cast edge for readability over game art. A beautifully precise slim brass orbital alchemical seal behind the middle two letters, rising to a single small perfectly recognizable potion flask with a tiny red rose and two green leaves above the title. Fine gilt herbs and one four-pointed star make up a gently arched underline. Rich restrained aged-brass details like an illuminated book frontispiece. Wide landscape lock-up, centered, high contrast, balanced, full mark and ornaments including tips comfortably inside the image. Strong readability even at 430px wide, immaculate negative space. Transparent background, no opaque plate, no environment, no mockup, no border, no extra words or text, no watermark, no glow cloud.
```

## [cauldron.png](../../../02_Prototype/AlchemyGodot/art/hd2d/ui/cauldron.png)

背景透明。

```text
Use case: stylized-concept. Single isolated game UI item, high-quality HD-2D pixel-art copper cauldron in a luxurious miniature fantasy apothecary. 3/4 top view from 25 degrees above horizontal. Broad squat rounded ribbed dark peacock-blue cast iron pot with an extremely readable stepped silhouette on three small claw feet, polished aged-brass lip, rings for handles, gilt alchemical diamond and ivy engraved in the center, pinprick highlights, slight patina. Within the oval rim we see an inviting luminous turquoise elixir with a few bright honey gold sparks rising a short distance. Under the pot, a handful of small overlapping dark charcoal blocks with orange glowing cracks on a compact bronze circular brazier, casting light up onto the underside. Soft lavender shadows, warm upper-left highlights and turquoise bounce. Square real pixel-art clusters with crisp sharp edges, rich 16bit sprite game craftsmanship, 180px pixel-art scale nearest neighbor enlarged. Square framing, cauldron centered and large, exactly one object and ample transparent margin around all sides including feet. No scene, no floor, no text, no UI panel, no background, no props behind it. Genuine transparent background.
```

## [05-dialogue.png](05-dialogue.png)

参考输入按顺序为 `02_Prototype/AlchemyGodot/art/hd2d/characters/lilita.png 的待机帧预览 hero-1.png`、`02_Prototype/AlchemyGodot/art/village_hd/npcs/hd2d/ 的四行图集预览 town.png`。

背景透明。

```text
Create a SQUARE 2 by 2 transparent sprite atlas, exactly FOUR original close-up shoulder bust portraits as premium RPG pixel artwork. Match the supplied real pixel sprite references, not their grid layout. Every subject faces slightly to the right, very readable expression, full hair inside frame. No environment, no background, alpha between and around portraits. Each subject occupies ONLY its own quarter of the image, centered at 25% or 75% spacing horizontally and vertically. Have a margin of clear pixels on all 4 sides of each cell. Chests cropped at a clean straight horizontal line at the very base of their isolated bust. No overlapping the other cells. NO borders or frames. No graphic labels, no words. High-end classic Japanese fantasy pixel portraits with an authentic 92x92 drawn pixel grid per character, chunky crisp stepped edges, intentional dark plum outer keylines, grouped highlights and distinctive hand-pixelled eye shading, copper rim light from upper left. No smooth digital painting, no antialiasing, no extra particles. Very legible at thumbnail size.
TOP LEFT ONLY: Lilita, the girl from the first sprite atlas. Pale rose-silver hair flowing loosely to shoulders, fringe, her little single curl pointing up, rose headband of four vibrant crimson roses and dark olive leaves above brow. Red alert eyes looking right, worried about her missing mother, parted lips, small brown cloak, thick gold bow necktie over full white collar, gentle but determined. No implements.
TOP RIGHT ONLY: bearded guard captain from first row of the second atlas. A middle aged man in a dark wine cape with grey fur collar clasped by a round gold pin, brown swept wavy hair, thick beard, square jaw, stern furrowed brows, mouth open to ask a question. No helmet or crown.
BOTTOM LEFT ONLY: friendly young male village herb seller, second row of the second atlas. Tousled orange brown hair with cowlick, warm brown eyes, cream peasant shirt with simple traditional brown leather vest, honest face, answering with concern.
BOTTOM RIGHT ONLY: the magic BOOK from row 4 of the second atlas, NO HUMAN, floating tilted antique brown leather grimoire with gilt brass corners, ruby wax seal enclosing a scarlet wrapping ribbon, a slim triangular alchemy sigil with 3 circular vertices, a few cream pages peeking out. Mysterious violet light leaking out softly from between pages, no face. Accurate book shape, not anthropomorphic.
Remember exactly 4 subjects separated in 2x2 invisible cells, all on transparent canvas.
```

## [06-rose-flask.png](06-rose-flask.png)

参考输入按顺序为 `02_Prototype/AlchemyGodot/art/hd2d/ui/title.png`。

背景透明。

```text
Create a single original GAME APPLICATION ICON in a square transparent canvas. Use the embossed crimson potion bottle ornament at the very top of my supplied wordmark as the design reference, with NO lettering. A masterfully pixel-painted front-facing round glass vial of luminous rose-red potion in a brass alchemist's cradle. Chunky bright golden cork collar, dark amber cork, glints on the creamy white beveled glass, deep garnet liquid with a translucent slanted wave meniscus and a white-gold four-point sparkle on the surface. The compact gold setting gently curls up around the bottom with a single scarlet rose centralized below the bottle and one small dark olive-teal leaf to either side. Small dark plum outline on all outward edges. Warm light from top left, grouped game-art shadow shapes. Rich high-detail crisp retro RPG pixel art on a logical 64x64 grid with visible clean pixel steps and organized palette, very clear and immediately legible at 32px. No antialiasing or photographic textures. Bold simple silhouette that nearly fills the entire square, balanced and wide. The entire subject fits into the image with transparent margin. No extra items, no letters, no surrounding circles or compass, no border, NO backplate, no cast shadow underneath it, just the iconic rose potion and its foot. Fully clear alpha transparency around the outside.
```
