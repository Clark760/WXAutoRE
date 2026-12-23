class_name PrepBoard
extends Node2D

## 备战时的战场（设计文档 4.7）：地图、双方棋子、连携连线、拖动时的落点预览。
## 只负责画和"鼠标在哪格、指着谁"，拖放的规则在 PrepScreen。

const HEX_SIZE: float = BattleView.HEX_SIZE
const COMBO_COLOR: Color = Color("ffc933")
const DROP_COLOR: Color = Color(0.42, 0.75, 0.55, 0.65)
const RANGE_COLOR: Color = Color(1.0, 0.95, 0.8, 0.6)
const OUTLINE_COLOR: Color = Color("1a1714")

var run: RunState
var atlas: GlyphAtlas
## 鼠标指着或者选中的我方单位：高亮它的射程和连线
var focus: OwnedUnit
## 正在拖的人，以及松手会落到的格子（放不下时是空的）
var drag_units: Array = []
var drag_cells: PackedInt32Array = PackedInt32Array()
var drag_at: Vector2 = Vector2.ZERO
var hover_enemy_cell: int = -1

var _map: BattleMap
var _map_layer: MapLayer
var _pixel: PackedVector2Array = PackedVector2Array()
## 字体必须由节点持有，见 GlyphPainter
var _font: SystemFont = SystemFont.new()


func _init() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	_font.font_weight = 700
	_map_layer = MapLayer.new()
	_map_layer.show_behind_parent = true
	add_child(_map_layer)


func bind(p_run: RunState) -> void:
	run = p_run
	_map = run.map()
	_pixel = MapLayer.cell_pixels(_map, HEX_SIZE)
	_map_layer.setup(_map, _pixel, HEX_SIZE)
	focus = null
	drag_units = []
	drag_cells = PackedInt32Array()
	queue_redraw()


func map_size() -> Vector2:
	return MapLayer.pixel_size(_pixel, HEX_SIZE)


## 屏幕坐标 → 战场坐标
func from_screen(at: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * at


## 屏幕上这一点是哪格，地图外是 -1
func cell_at_screen(at: Vector2) -> int:
	var a: Vector2i = Hex.from_pixel(from_screen(at), HEX_SIZE)
	return _map.cell_at(a.x, a.y)


func enemy_at(cell: int) -> UnitDef:
	for p in run.enemies:
		if p[1] == cell:
			return p[0]
	return null


## 某个单位画在哪格：正在拖的按落点算，这样连线会跟着手走
func _cell_of(u: OwnedUnit) -> int:
	var k: int = drag_units.find(u)
	if k >= 0:
		return drag_cells[k] if k < drag_cells.size() else -1
	return u.cell


func _draw() -> void:
	if run == null:
		return
	var zoom: float = maxf(0.05, get_global_transform_with_canvas().get_scale().x)
	for c in drag_cells:
		draw_circle(_pixel[c], HEX_SIZE * 0.85, DROP_COLOR)
	_draw_lanes(zoom)
	for p in run.enemies:
		_draw_token(p[0], _pixel[p[1]], 1.0)
	for u: OwnedUnit in run.units:
		if u.is_deployed() and not drag_units.has(u):
			_draw_token(u.def, _pixel[u.cell], 1.0)
	if focus != null and _cell_of(focus) >= 0:
		var step: float = HEX_SIZE * Hex.SQRT3
		draw_arc(_pixel[_cell_of(focus)], (focus.def.attack_range + 0.5) * step, 0.0, TAU, 48, RANGE_COLOR, 1.5 / zoom, true)
	for k in drag_units.size():
		if k < drag_cells.size():
			_draw_token(drag_units[k].def, _pixel[drag_cells[k]], 0.85)
	if drag_cells.is_empty() and not drag_units.is_empty():
		_draw_token(drag_units[0].def, drag_at, 0.6)
	_draw_combos(zoom)


func _draw_token(d: UnitDef, at: Vector2, alpha: float) -> void:
	var size: float = HEX_SIZE * (BattleView.HERO_SCALE if d.is_hero else BattleView.UNIT_SCALE)
	draw_texture_rect(atlas.texture_for(d), Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(1, 1, 1, alpha))


## 每一路的名字，写在城门上
func _draw_lanes(zoom: float) -> void:
	for lane in _map.gate_areas.size():
		var sum := Vector2.ZERO
		for c in _map.gate_areas[lane]:
			sum += _pixel[c]
		_text(_map.lane_names[lane] + "城门", sum / _map.gate_areas[lane].size(), 14, UiKit.PAPER, zoom)


## 有直接连携的侠客之间连线：在连携半径内是实线，够不着是虚线；指着或拖着谁，就突出他的
func _draw_combos(zoom: float) -> void:
	var heroes: Array = run.heroes().filter(func(u: OwnedUnit) -> bool: return _cell_of(u) >= 0)
	for a: OwnedUnit in heroes:
		for b: OwnedUnit in heroes:
			for p in SkillPairs.combos(a.def, b.def):
				var from: Vector2 = _pixel[_cell_of(a)]
				var to: Vector2 = _pixel[_cell_of(b)]
				var steps: int = _map.distance(_cell_of(a), _cell_of(b))
				var reach: bool = steps <= p.radius
				var focused: bool = a == focus or b == focus or drag_units.has(a) or drag_units.has(b)
				# 隔得太远的（一般是在别的路）平时不画，指着其中一个人时才画，不然满屏虚线
				if not focused and steps > p.radius * 2:
					continue
				var color := Color(COMBO_COLOR, 0.95 if focused else (0.55 if reach else 0.16))
				var arc: PackedVector2Array = _arc(from, to)
				var width: float = (3.0 if focused else 2.0) / zoom
				if reach:
					draw_polyline(arc, color, width, true)
				else:
					for k in range(0, arc.size() - 1, 2):
						draw_line(arc[k], arc[k + 1], color, width, true)
				if focused and reach:
					_text(p.follower_skill.name, arc[arc.size() / 2], 13, COMBO_COLOR, zoom)


## 起手 → 接招，向一侧鼓起的弧线：两个人站在同一排时也不会被中间的棋子挡住，来回两条也不重叠
func _arc(from: Vector2, to: Vector2) -> PackedVector2Array:
	var bulge: Vector2 = (to - from).orthogonal() * 0.28
	var mid: Vector2 = (from + to) * 0.5 + bulge
	var out := PackedVector2Array()
	for k in 21:
		var t: float = k / 20.0
		out.append(from.lerp(mid, t).lerp(mid.lerp(to, t), t))
	return out


func _text(text: String, at: Vector2, size: int, color: Color, zoom: float) -> void:
	draw_set_transform(at, 0.0, Vector2.ONE / zoom)
	var width: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var origin := Vector2(-width * 0.5, size * 0.35)
	draw_string_outline(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, OUTLINE_COLOR)
	draw_string(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	draw_set_transform(Vector2.ZERO)
