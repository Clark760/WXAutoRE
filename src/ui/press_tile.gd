class_name PressTile
extends PanelContainer

## 能点、能右键、能按住拖走的小块：单位卡片和编组标签都用它。
## 点它发 clicked，按住拖动发 drag_started。

signal clicked
signal right_clicked
signal drag_started

const DRAG_PIXELS: float = 6.0

## 最近一次按下鼠标时有没有按住 Shift
var shift_held: bool = false

var _pressed_at: Vector2 = Vector2.INF


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			right_clicked.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed_at = event.position
				shift_held = event.shift_pressed
			elif _pressed_at != Vector2.INF:
				_pressed_at = Vector2.INF
				clicked.emit()
			accept_event()
	elif event is InputEventMouseMotion and _pressed_at != Vector2.INF and event.position.distance_to(_pressed_at) > DRAG_PIXELS:
		_pressed_at = Vector2.INF
		drag_started.emit()
