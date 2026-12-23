class_name UiKit
extends RefCounted

## 界面的公共零件：配色、字体、主题，以及几种常用控件的写法。所有界面都用代码搭，不用场景文件。

const INK: Color = Color("2b2622")
const PANEL: Color = Color(0.13, 0.115, 0.10, 0.94)
const PANEL_LIGHT: Color = Color("3a332c")
const LINE: Color = Color("5a4f42")
const PAPER: Color = Color("f3ead8")
const DIM: Color = Color("b3a68e")
const GOLD: Color = Color("f0c75a")
const RED: Color = Color("e0584a")
const GREEN: Color = Color("6cc08b")
const SEAL: Color = Color("a8322d")
const STAR_COLORS: Array[Color] = [
	Color("b3a68e"), Color("c9c2b4"), Color("7fc48f"), Color("6fa8e0"), Color("c08be0"), Color("f0b040"),
]


static func theme() -> Theme:
	var t := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	t.default_font = font
	t.default_font_size = 15
	t.set_color("font_color", "Label", PAPER)
	t.set_color("default_color", "RichTextLabel", PAPER)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 6, 12))
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var fill: Color = {"normal": PANEL_LIGHT, "hover": Color("4c4338"), "pressed": Color("2a251f"),
				"disabled": Color("2c2722"), "focus": Color(0, 0, 0, 0)}[state]
		t.set_stylebox(state, "Button", box(fill, 5, 8, LINE if state != "focus" else Color(0, 0, 0, 0)))
	t.set_color("font_color", "Button", PAPER)
	t.set_color("font_hover_color", "Button", Color("fff6e0"))
	t.set_color("font_pressed_color", "Button", PAPER)
	t.set_color("font_disabled_color", "Button", Color("7d7363"))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 8)
	return t


static func box(fill: Color, radius: int = 6, margin: int = 8, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(margin)
	if border.a > 0.0:
		b.border_color = border
		b.set_border_width_all(1)
	return b


static func label(text: String, size: int = 15, color: Color = PAPER, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, on_pressed: Callable, size: int = 15) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(on_pressed)
	return b


## 主按钮：朱红底
static func primary(text: String, on_pressed: Callable, size: int = 18) -> Button:
	var b: Button = button(text, on_pressed, size)
	b.add_theme_stylebox_override("normal", box(SEAL, 5, 10, Color("d2695f")))
	b.add_theme_stylebox_override("hover", box(SEAL.lightened(0.12), 5, 10, Color("e88b80")))
	b.add_theme_stylebox_override("pressed", box(SEAL.darkened(0.15), 5, 10, Color("d2695f")))
	return b


static func icon(texture: Texture2D, size: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = texture
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func vbox(gap: int = 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func hbox(gap: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func stars(n: int) -> String:
	return "★".repeat(n)


static func star_color(n: int) -> Color:
	return STAR_COLORS[clampi(n, 0, 5)]


## 秘籍的底色：招式偏红，心法偏蓝
static func manual_color(m: ManualDef) -> Color:
	return Color("a8562d") if m.skill != "" else Color("35699a")


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
