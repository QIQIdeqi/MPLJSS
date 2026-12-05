@tool
extends Resource
## A single picture-book slide. KEEP inherits content, not the local layout.

enum Action { KEEP, REPLACE, CLEAR }
enum ImageFit { COVER, CONTAIN }

@export var title: String = "新页面"
@export_enum("保留上一页", "换成新内容", "清空") var image_action: int = Action.REPLACE
@export var image: Texture2D
## Source luminance of a light paper area. Consult the book palette only when enabled.
@export_range(0.65, 0.99, 0.001) var palette_source_white: float = 0.92
## Optional region in normalized image UV for preserving the muted olive accent.
@export var palette_accent_rect: Rect2 = Rect2()
@export_enum("保留上一页", "换成新内容", "清空") var text_action: int = Action.REPLACE
@export_multiline var text: String = ""
## Optional subtitle changes within this illustration. Offsets are measured from hold start.
@export var subtitle_cues: PackedStringArray = PackedStringArray()
@export var subtitle_offsets: PackedFloat32Array = PackedFloat32Array()
@export var image_rect: Rect2 = Rect2(0, 0, 1280, 720)
@export var text_rect: Rect2 = Rect2(96, 540, 1088, 130)
@export_range(8, 144, 1) var font_size: int = 32
@export var text_color: Color = Color.WHITE
@export_range(0, 30, 0.05) var image_delay: float = 0.0
@export_range(0, 30, 0.05) var image_duration: float = 0.5
@export_range(0, 30, 0.05) var text_delay: float = 0.0
@export_range(0, 30, 0.05) var text_duration: float = 0.5
@export var auto_advance: bool = false
@export_range(0, 300, 0.1) var hold_seconds: float = 3.0

@export_enum("覆盖裁切", "完整显示") var image_fit: int = ImageFit.COVER
@export_range(0, 30, 0.05) var exit_duration: float = 0.5

@export var text_backdrop_color: Color = Color.TRANSPARENT
@export_range(0, 120, 1) var text_backdrop_padding: float = 20.0
