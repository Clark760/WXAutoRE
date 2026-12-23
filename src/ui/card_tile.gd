class_name CardTile
extends PressTile

## 小卡片的公共部分：图标 + 名字 + 一行小字，能灰掉、能描边。单位卡片和秘籍卡片都是它。

var _enabled: bool = true
var _selected: bool = false
var _icon: Control
var _title: Label
var _note: Label


func _init(icon: Control, title: String, title_color: Color, note: String, min_width: float = 0.0) -> void:
	custom_minimum_size = Vector2(min_width, 0)
	_icon = icon
	var row: HBoxContainer = UiKit.hbox(7)
	row.add_child(icon)
	var text: VBoxContainer = UiKit.vbox(0)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title = UiKit.label(title, 14, title_color)
	_note = UiKit.label(note, 12, UiKit.DIM)
	# 文字放不下就截断，不能把面板撑宽
	_title.clip_text = true
	_note.clip_text = true
	text.add_child(_title)
	text.add_child(_note)
	row.add_child(text)
	add_child(row)
	_style(false)
	mouse_entered.connect(_style.bind(true))
	mouse_exited.connect(_style.bind(false))


func set_title(text: String) -> void:
	_title.text = text


func add_extra(c: Control) -> void:
	get_child(0).add_child(c)


## 灰掉：买不起、已经上阵
func set_enabled(value: bool) -> void:
	_enabled = value
	modulate = Color.WHITE if value else Color(1, 1, 1, 0.5)


## 临时调过明暗（拖秘籍时）以后，恢复原来的样子
func restore() -> void:
	set_enabled(_enabled)


## 描一圈蓝边：备战时选中的人
func set_selected(value: bool) -> void:
	_selected = value
	_style(false)


func _style(hot: bool) -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color("4c4338") if hot and _enabled else UiKit.PANEL_LIGHT, 5, 5,
			PrepBoard.SELECT_COLOR if _selected else UiKit.LINE))
