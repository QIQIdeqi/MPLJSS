@tool
extends Resource

const DEFAULT_DENSITY := 28.0
const DEFAULT_HEIGHT := 0.30

@export_group("立体草")
## 草皮每平方米的草簇数。设为 0 关闭。
@export_range(0.0, 32.0, 0.5, "suffix:簇/㎡") var grass_density := DEFAULT_DENSITY:
	set(value):
		value = clampf(value, 0.0, 32.0)
		if not is_equal_approx(grass_density, value):
			grass_density = value
			emit_changed()
## 草叶高度，世界单位为米。
@export_range(0.04, 0.32, 0.01, "suffix:m") var grass_height := DEFAULT_HEIGHT:
	set(value):
		value = clampf(value, 0.04, 0.32)
		if not is_equal_approx(grass_height, value):
			grass_height = value
			emit_changed()
