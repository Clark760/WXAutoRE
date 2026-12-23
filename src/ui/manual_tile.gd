class_name ManualTile
extends CardTile

## 一本秘籍的小卡片：代表字 + 名字 + 一行小字。商店、奖励、手上的秘籍都用它。

signal hovered(m: ManualDef)

var manual: ManualDef


func _init(m: ManualDef, note: String, icon_size: float = 34.0, min_width: float = 0.0) -> void:
	manual = m
	super(seal(m, icon_size), m.name, UiKit.PAPER, note, min_width)
	mouse_entered.connect(func() -> void: hovered.emit(manual))
	mouse_exited.connect(func() -> void: hovered.emit(null))


## 一句话说明值不值得要：给手上哪个侠客最合适
static func advice(m: ManualDef, heroes: Array) -> String:
	var best: Array = SkillPairs.learners(m, heroes)
	if best.is_empty():
		return "手上还没有能学的侠客"
	return "给%s多 %d 组搭配" % [best[0][1].def.name, best[0][0]] if best[0][0] > 0 else "暂时接不上搭配"


## 秘籍的图标：一个方块，中间是代表字
static func seal(m: ManualDef, side: float) -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(side, side)
	p.size = Vector2(side, side)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.manual_color(m), 3, 0, Color(UiKit.PAPER, 0.7)))
	var l: Label = UiKit.label(m.glyph, int(side * 0.62))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p
