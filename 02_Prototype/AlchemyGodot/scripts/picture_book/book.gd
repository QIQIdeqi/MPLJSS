@tool
extends Resource

enum ImageEntrance { FADE, INK }

const Page = preload("res://scripts/picture_book/page.gd")

@export var title: String = "未命名绘本"
@export var background_texture: Texture2D
@export var background_color: Color = Color("18212b")
## One shared ink/paper color curve, independent of the chosen entrance.
@export var use_parchment_palette: bool = false
@export_range(0.65, 0.99, 0.001) var palette_background_white: float = 0.94
## Governs the illustration entrance only. Paper, captions and exit keep their existing timing.
@export_enum("普通淡入", "羊皮纸手绘") var image_entrance_style: int = ImageEntrance.FADE
## A positive duration reserves the end of each exit for a paper turn and enables typed narration.
@export_range(0, 2, 0.01) var storybook_turn_seconds: float = 0.0
## Legacy color field: retain its opacity; the player derives black or white from each page's ink.
@export var text_shadow_color: Color = Color(0, 0, 0, 0.85)
@export var text_shadow_offset: Vector2 = Vector2(2, 2)
@export var text_shadow_outline_size: int = 0
@export var pages: Array[Resource] = []

## Resolve from the beginning every time: selection and reorder cannot leave
## stale inherited content behind. The first page inherits an empty layer.
func resolve(page_index: int) -> Dictionary:
	var result: Dictionary = {
		"image": null, "palette_source_white": 0.92, "palette_accent_rect": Rect2(), "text": "", "image_rect": Rect2(0, 0, 1280, 720),
		"text_rect": Rect2(96, 540, 1088, 130), "font_size": 32,
		"text_color": Color.WHITE, "image_fit": Page.ImageFit.COVER,
		"text_shadow_color": text_shadow_color,
		"text_shadow_offset": text_shadow_offset, "text_shadow_outline_size": text_shadow_outline_size,
	}
	if page_index < 0 or page_index >= pages.size():
		return result
	for i in range(page_index + 1):
		var page: Resource = pages[i]
		if not page is Page:
			continue
		match page.image_action:
			Page.Action.REPLACE:
				result.image = page.image
				result.palette_source_white = page.palette_source_white
				result.palette_accent_rect = page.palette_accent_rect
			Page.Action.CLEAR:
				result.image = null
		match page.text_action:
			Page.Action.REPLACE:
				result.text = page.text.replace("\r\n", "\n").replace("\r", "\n")
			Page.Action.CLEAR:
				result.text = ""
	var current: Resource = pages[page_index]
	if current is Page:
		result.image_rect = current.image_rect
		result.image_fit = current.image_fit
		result.text_rect = current.text_rect
		result.text_backdrop_color = current.text_backdrop_color
		result.text_backdrop_padding = current.text_backdrop_padding
		result.font_size = current.font_size
		result.text_color = current.text_color
	return result

## Authoring utility: sample once on import, never while flipping pages.
static func estimate_palette_white(texture: Texture2D) -> float:
	if texture == null:
		return 0.92
	var pixels: Image = texture.get_image()
	if pixels == null or pixels.is_empty():
		return 0.92
	if pixels.is_compressed() and pixels.decompress() != OK:
		return 0.92
	pixels.resize(mini(pixels.get_width(), 160), mini(pixels.get_height(), 90), Image.INTERPOLATE_BILINEAR)
	var levels := PackedFloat32Array()
	for y in pixels.get_height():
		for x in pixels.get_width():
			var color := pixels.get_pixel(x, y)
			if color.a >= 0.9:
				levels.append(color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722)
	if levels.is_empty():
		return 0.92
	levels.sort()
	return clampf(levels[roundi((levels.size() - 1) * 0.96)], 0.65, 0.99)

func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(storybook_turn_seconds) or storybook_turn_seconds < 0.0:
		errors.append("纸页翻动时间须为非负有限数。")
	if not is_finite(palette_background_white) or palette_background_white < 0.65 or palette_background_white > 0.99:
		errors.append("空纸采样白点须在 0.65–0.99 之间。")
	if image_entrance_style not in [ImageEntrance.FADE, ImageEntrance.INK]:
		errors.append("图片入场效果无效。")
	if pages.is_empty():
		errors.append("绘本至少需要一页。")
	for i in pages.size():
		var page: Resource = pages[i]
		var prefix: String = "第 %d 页：" % (i + 1)
		if not page is Page:
			errors.append(prefix + "不是有效的绘本页面资源。")
			continue
		if page.image_action not in [Page.Action.KEEP, Page.Action.REPLACE, Page.Action.CLEAR] or page.text_action not in [Page.Action.KEEP, Page.Action.REPLACE, Page.Action.CLEAR]:
			errors.append(prefix + "内容操作无效。")
		if page.image != null and (not page.image.resource_path.begins_with("res://") or page.image.resource_path.contains("::")):
			errors.append(prefix + "图片必须引用项目内的独立资源（res://）。")
		for field in ["image_rect", "text_rect"]:
			var rect: Rect2 = page.get(field)
			if not rect.position.is_finite() or not rect.size.is_finite() or rect.size.x <= 0 or rect.size.y <= 0:
				errors.append(prefix + "图片和文本框必须具有有效的正宽高。")
		if not is_finite(page.palette_source_white) or page.palette_source_white < 0.65 or page.palette_source_white > 0.99:
			errors.append(prefix + "插画采样白点须在 0.65–0.99 之间。")
		var accent: Rect2 = page.palette_accent_rect
		if not accent.position.is_finite() or not accent.size.is_finite() or accent.size.x < 0.0 or accent.size.y < 0.0 or not Rect2(0, 0, 1, 1).encloses(accent):
			errors.append(prefix + "点色保护区域必须在原图 0–1 坐标内。")
		if page.image_fit not in [Page.ImageFit.COVER, Page.ImageFit.CONTAIN]:
			errors.append(prefix + "图片适配模式无效。")
		if page.font_size < 8 or page.font_size > 144:
			errors.append(prefix + "字号须为 8–144。")
		if page.subtitle_cues.size() != page.subtitle_offsets.size():
			errors.append(prefix + "每条画内字幕必须有一个时间点。")
		else:
			var previous_offset := 0.0
			for j in page.subtitle_offsets.size():
				var offset: float = page.subtitle_offsets[j]
				if page.text_action != Page.Action.REPLACE or page.subtitle_cues[j].strip_edges().is_empty() or not is_finite(offset) or offset + 0.00001 < previous_offset + 0.3 or offset + 0.3 > page.hold_seconds + 0.00001:
					errors.append(prefix + "画内字幕必须非空、依次相隔至少 0.3 秒，并在停留结束前完成。")
				previous_offset = offset
		for field in ["image_delay", "image_duration", "text_delay", "text_duration", "hold_seconds", "exit_duration", "text_backdrop_padding"]:
			var value: float = page.get(field)
			if not is_finite(value) or value < 0:
				errors.append(prefix + "过渡和停留时间不能为负数或非有限数。")
	return errors
