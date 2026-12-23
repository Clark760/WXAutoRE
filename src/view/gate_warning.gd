class_name GateWarning
extends Node2D

## 城门预警和失败回放的标记（设计文档 6.7）：
## - 有敌人离城门不到 5 步：那一路的城门闪红，城门不在画面里时在屏幕边缘画箭头；
## - 回放时画出破门的敌人一路走过来的脚印。

const FLASH_PER_SECOND: float = 2.5
const EDGE_MARGIN: float = 46.0

var _map: BattleMap
var _pixel: PackedVector2Array = PackedVector2Array()
var _hex_size: float = 16.0
var _lanes: LaneStatus
var _route: PackedInt32Array = PackedInt32Array()
## 破门的敌人这一刻画在哪（走到两格之间也跟着）
var _runner: Vector2 = Vector2.ZERO
## 屏幕上没被面板挡住的区域
var _screen: Rect2 = Rect2()


func setup(map: BattleMap, pixel: PackedVector2Array, hex_size: float, lanes: LaneStatus) -> void:
	_map = map
	_pixel = pixel
	_hex_size = hex_size
	_lanes = lanes
	_route = PackedInt32Array()
	queue_redraw()


func show_route(cells: PackedInt32Array, runner: Vector2) -> void:
	_route = cells
	_runner = runner


func refresh(screen: Rect2) -> void:
	_screen = screen
	queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	var to_screen: Transform2D = get_global_transform_with_canvas()
	var zoom: float = maxf(0.05, to_screen.get_scale().x)
	_draw_route(zoom)
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * FLASH_PER_SECOND)
	for lane in _map.gate_areas.size():
		if lane >= _lanes.nearest.size() or not _lanes.is_danger(lane):
			continue
		var sum := Vector2.ZERO
		for c in _map.gate_areas[lane]:
			sum += _pixel[c]
			draw_circle(_pixel[c], _hex_size * (1.1 + 0.5 * pulse), Color(1.0, 0.25, 0.18, 0.35 + 0.5 * pulse))
		_draw_edge_arrow(sum / _map.gate_areas[lane].size(), to_screen, zoom, pulse)


func _draw_edge_arrow(gate: Vector2, to_screen: Transform2D, zoom: float, pulse: float) -> void:
	var at: Vector2 = to_screen * gate
	if _screen.has_point(at):
		return
	var inner: Rect2 = _screen.grow(-EDGE_MARGIN)
	var edge: Vector2 = at.clamp(inner.position, inner.end)
	var dir: Vector2 = (at - edge).normalized()
	var tip: Vector2 = edge + dir * 22.0
	var side: Vector2 = dir.orthogonal() * 16.0
	var back: Transform2D = to_screen.affine_inverse()
	draw_colored_polygon(PackedVector2Array([back * tip, back * (edge + side), back * (edge - side)]),
			Color(1.0, 0.3, 0.2, 0.55 + 0.45 * pulse))
	draw_circle(back * (edge - dir * 8.0), 7.0 / zoom, Color(1.0, 0.3, 0.2, 0.55 + 0.45 * pulse))


func _draw_route(zoom: float) -> void:
	if _route.size() < 2:
		return
	var points := PackedVector2Array()
	for c in _route:
		points.append(_pixel[c])
	points[-1] = _runner
	draw_polyline(points, Color(0.1, 0.05, 0.04, 0.6), 7.0 / zoom, true)
	draw_polyline(points, Color("ff5a48"), 3.5 / zoom, true)
	draw_circle(points[0], 6.0 / zoom, Color("ff5a48"))
	draw_arc(points[-1], _hex_size * 1.25, 0.0, TAU, 32, Color("ff5a48"), 3.0 / zoom, true)
