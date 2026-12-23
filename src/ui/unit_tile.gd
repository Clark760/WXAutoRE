class_name UnitTile
extends PanelContainer

## 一张小卡片：棋子图案 + 名字 + 一行小字。商店、奖励、名册、敌情都用它。
## 点它发 clicked，按住拖动发 drag_started，鼠标停在上面发 hovered（离开时发 null）。

signal clicked
signal right_clicked
signal drag_started
signal hovered(d: UnitDef)

const DRAG_PIXELS: float = 6.0

var def: UnitDef

var _pressed_at: Vector2 = Vector2.INF
var _enabled: bool = true
var _title: Label
var _note: Label


func _init(d: UnitDef, texture: Texture2D, note: String, icon_size: float = 34.0, min_width: float = 0.0) -> void:
	def = d
	custom_minimum_size = Vector2(min_width, 0)
	var row: HBoxContainer = UiKit.hbox(7)
	row.add_child(UiKit.icon(texture, icon_size))
	var text: VBoxContainer = UiKit.vbox(0)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title = UiKit.label(d.name, 14, UiKit.star_color(d.star) if d.star > 0 else UiKit.PAPER)
	_note = UiKit.label(note, 12, UiKit.DIM)
	# 文字放不下就截断，不能把面板撑宽
	_title.clip_text = true
	_note.clip_text = true
	text.add_child(_title)
	text.add_child(_note)
	row.add_child(text)
	add_child(row)
	_style(false)
	mouse_entered.connect(func() -> void: _style(true); hovered.emit(def))
	mouse_exited.connect(func() -> void: _style(false); hovered.emit(null))


func set_title(text: String) -> void:
	_title.text = text


func add_extra(c: Control) -> void:
	get_child(0).add_child(c)


## 灰掉：买不起、已经上阵
func set_enabled(value: bool) -> void:
	_enabled = value
	modulate = Color.WHITE if value else Color(1, 1, 1, 0.5)


func _style(hot: bool) -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color("4c4338") if hot and _enabled else UiKit.PANEL_LIGHT, 5, 5, UiKit.LINE))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			right_clicked.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed_at = event.position
			elif _pressed_at != Vector2.INF:
				_pressed_at = Vector2.INF
				clicked.emit()
			accept_event()
	elif event is InputEventMouseMotion and _pressed_at != Vector2.INF and event.position.distance_to(_pressed_at) > DRAG_PIXELS:
		_pressed_at = Vector2.INF
		drag_started.emit()
