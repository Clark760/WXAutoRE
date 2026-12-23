class_name MapText
extends RefCounted

## 在战场上写字：字号按屏幕像素算，镜头怎么缩放都看得清，带一圈深色描边。
## 字体由这个对象持有，用它的节点要把它存成成员变量（局部变量的字体在真正渲染之前就被释放了，见 GlyphPainter）。

const OUTLINE_COLOR: Color = Color("1a1714")

var _font: SystemFont = SystemFont.new()


func _init() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	_font.font_weight = 700


## 以 at（战场坐标）为中心写字，只能在 on 的 _draw 里调用。zoom：画布现在放大了多少倍
func draw(on: CanvasItem, text: String, at: Vector2, size: int, color: Color, zoom: float) -> void:
	on.draw_set_transform(at, 0.0, Vector2.ONE / zoom)
	var width: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var origin := Vector2(-width * 0.5, size * 0.35)
	on.draw_string_outline(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(OUTLINE_COLOR, color.a))
	on.draw_string(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	on.draw_set_transform(Vector2.ZERO)


## 画布现在放大了多少倍
static func zoom_of(on: CanvasItem) -> float:
	return maxf(0.05, on.get_global_transform_with_canvas().get_scale().x)
