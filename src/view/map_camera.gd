class_name MapCamera
extends Camera2D

## 看战场的镜头：WASD / 方向键 / 中键拖动平移，滚轮以鼠标为中心缩放。
## 能不能动由 enabled_input 决定（主界面上不能动）。

const PAN_SPEED: float = 600.0
const MIN_ZOOM: float = 0.3
const MAX_ZOOM: float = 4.0

var enabled_input: bool = true

var _dragging: bool = false


## 把大小为 size 的地图（左上角格子的中心在原点）完整放进屏幕上的 area 里
func fit(size: Vector2, margin: float, area: Rect2) -> void:
	var z: float = minf(area.size.x / size.x, area.size.y / size.y) * 0.97
	zoom = Vector2(z, z)
	var center: Vector2 = size * 0.5 - Vector2(margin, margin)
	position = center - (area.get_center() - get_viewport_rect().size * 0.5) / z


## 把 a、b 两点（战场坐标）连同四周 margin 一起放进屏幕上的 area 里，最多放大到 max_zoom
func frame(a: Vector2, b: Vector2, margin: float, area: Rect2, max_zoom: float) -> void:
	var box: Vector2 = (a - b).abs() + Vector2(margin, margin) * 2.0
	var z: float = clampf(minf(area.size.x / box.x, area.size.y / box.y), MIN_ZOOM, max_zoom)
	zoom = Vector2(z, z)
	position = (a + b) * 0.5 - (area.get_center() - get_viewport_rect().size * 0.5) / z


## 倍率不变，把 at（战场坐标）挪到屏幕上 area 的正中间
func center_on(at: Vector2, area: Rect2) -> void:
	position = at - (area.get_center() - get_viewport_rect().size * 0.5) / zoom.x


## 跟着鼠标拖动平移，relative 是屏幕上挪了多少
func pan(relative: Vector2) -> void:
	position -= relative / zoom.x


## 处理一个没被界面吃掉的输入事件
func handle(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					_zoom_at(event.position, 1.1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_zoom_at(event.position, 1.0 / 1.1)
			MOUSE_BUTTON_MIDDLE:
				_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		pan(event.relative)


func _zoom_at(at: Vector2, factor: float) -> void:
	var from_center: Vector2 = at - get_viewport_rect().size * 0.5
	var world: Vector2 = position + from_center / zoom.x
	var z: float = clampf(zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(z, z)
	position = world - from_center / z


func _process(delta: float) -> void:
	# 按着 Ctrl 的是快捷键（Ctrl+A 全选），不是平移
	if not enabled_input or Input.is_key_pressed(KEY_CTRL):
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	position += dir * PAN_SPEED * delta / zoom.x
