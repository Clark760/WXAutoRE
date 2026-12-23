class_name PrepBoard
extends Node2D

## 备战时的战场（设计文档 4.7）：地图、双方棋子、连携连线、选中和编组的标记、框选的框、拖动时的落点预览。
## 只负责画和"鼠标在哪格、指着谁"，拖放的规则在 PrepScreen。

const HEX_SIZE: float = BattleView.HEX_SIZE
const COMBO_COLOR: Color = Color("ffc933")
const DROP_COLOR: Color = Color(0.42, 0.75, 0.55, 0.65)
const RANGE_COLOR: Color = Color(1.0, 0.95, 0.8, 0.6)
const SELECT_COLOR: Color = Color("6fd0ff")
const GUARD_COLOR: Color = UnitMarks.GUARD_COLOR

var run: RunState
var atlas: GlyphAtlas
## 鼠标指着或者选中的我方单位：高亮它的射程和连线
var focus: OwnedUnit
## 选中的人（和 PrepScreen 里是同一个数组），正在拉的框（战场坐标）
var selected: Array = []
var box: Rect2 = Rect2()
## 正在拖的人，以及每个人松手会落到的格子（-1 = 没地方放）
var drag_units: Array = []
var drag_cells: PackedInt32Array = PackedInt32Array()
var drag_at: Vector2 = Vector2.ZERO
var hover_enemy_cell: int = -1
## 正拖着一本秘籍：能学的人描金圈；停在 trial_unit 身上时，连线按他学了以后（trial_defs，见 SkillPairs.trial）画
var learners: Array = []
var trial_unit: OwnedUnit
var trial_defs: Dictionary = {}

var _map: BattleMap
var _map_layer: MapLayer
var _pixel: PackedVector2Array = PackedVector2Array()
var _text: MapText = MapText.new()


func _init() -> void:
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
	box = Rect2()
	learners = []
	trial_unit = null
	trial_defs = {}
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


## 格子中心的战场坐标
func cell_center(cell: int) -> Vector2:
	return _pixel[cell]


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
	var zoom: float = MapText.zoom_of(self)
	for c in drag_cells:
		if c >= 0:
			draw_circle(_pixel[c], HEX_SIZE * 0.85, DROP_COLOR)
	_draw_lanes(zoom)
	for p in run.enemies:
		_draw_token(p[0], _pixel[p[1]], 1.0)
	for u: OwnedUnit in run.units:
		if u.is_deployed() and not drag_units.has(u):
			_draw_token(u.def, _pixel[u.cell], 1.0)
			_draw_marks(u, _pixel[u.cell], zoom)
	if focus != null and _cell_of(focus) >= 0:
		var step: float = HEX_SIZE * Hex.SQRT3
		draw_arc(_pixel[_cell_of(focus)], (focus.def.attack_range + 0.5) * step, 0.0, TAU, 48, RANGE_COLOR, 1.5 / zoom, true)
		if focus.guard:
			draw_arc(_pixel[_cell_of(focus)], (focus.def.guard_radius + 0.5) * step, 0.0, TAU, 48, GUARD_COLOR, 2.0 / zoom, true)
	var nowhere: bool = true
	for k in drag_units.size():
		if k < drag_cells.size() and drag_cells[k] >= 0:
			nowhere = false
			_draw_token(drag_units[k].def, _pixel[drag_cells[k]], 0.85)
	if nowhere and not drag_units.is_empty():
		_draw_token(drag_units[0].def, drag_at, 0.6)
	_draw_combos(zoom)
	if box.has_area():
		draw_rect(box, Color(SELECT_COLOR, 0.16))
		draw_rect(box, SELECT_COLOR, false, 1.5 / zoom)


func _draw_token(d: UnitDef, at: Vector2, alpha: float) -> void:
	var size: float = HEX_SIZE * (BattleView.HERO_SCALE if d.is_hero else BattleView.UNIT_SCALE)
	draw_texture_rect(atlas.texture_for(d), Rect2(at - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(1, 1, 1, alpha))


## 选中的描一圈；编了组的在右下角写组号，驻守的是蓝底，没编组但驻守的写"守"；学了秘籍的在右上角写秘籍的字
func _draw_marks(u: OwnedUnit, at: Vector2, zoom: float) -> void:
	if selected.has(u):
		draw_arc(at, HEX_SIZE * (1.12 if u.def.is_hero else 0.88), 0.0, TAU, 32, SELECT_COLOR, 2.5 / zoom, true)
	if learners.has(u):
		draw_arc(at, HEX_SIZE * 1.12, 0.0, TAU, 32, UiKit.GREEN if u == trial_unit else UiKit.GOLD, (4.0 if u == trial_unit else 2.0) / zoom, true)
	if u.manual != null:
		var top: Vector2 = at + Vector2(HEX_SIZE, -HEX_SIZE) * 0.58
		var side: Vector2 = Vector2(14.0, 14.0) / zoom
		draw_rect(Rect2(top - side * 0.5, side), UiKit.manual_color(u.manual))
		_text.draw(self, u.manual.glyph, top, 10, UiKit.PAPER, zoom)
	if u.group > 0 or u.guard:
		var corner: Vector2 = at + Vector2(HEX_SIZE, HEX_SIZE) * 0.58
		draw_circle(corner, 7.0 / zoom, Color("2f5fb0") if u.guard else Color("4a4036"), true, -1.0, true)
		_text.draw(self, str(u.group) if u.group > 0 else "守", corner, 10, UiKit.PAPER, zoom)


## 每一路的名字，写在城门上
func _draw_lanes(zoom: float) -> void:
	for lane in _map.gate_areas.size():
		var sum := Vector2.ZERO
		for c in _map.gate_areas[lane]:
			sum += _pixel[c]
		_text.draw(self, _map.lane_names[lane] + "城门", sum / _map.gate_areas[lane].size(), 14, UiKit.PAPER, zoom)


func _def_of(u: OwnedUnit) -> UnitDef:
	return trial_defs.get(u, u.learned)


## 有直接连携的侠客之间连线：在连携半径内是实线，够不着是虚线；指着或拖着谁，就突出他的
func _draw_combos(zoom: float) -> void:
	var heroes: Array = run.heroes().filter(func(u: OwnedUnit) -> bool: return _cell_of(u) >= 0)
	for a: OwnedUnit in heroes:
		for b: OwnedUnit in heroes:
			for p in SkillPairs.combos(_def_of(a), _def_of(b)):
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
					_text.draw(self, p.follower_skill.name, arc[arc.size() / 2], 13, COMBO_COLOR, zoom)


## 起手 → 接招，向一侧鼓起的弧线：两个人站在同一排时也不会被中间的棋子挡住，来回两条也不重叠
func _arc(from: Vector2, to: Vector2) -> PackedVector2Array:
	var bulge: Vector2 = (to - from).orthogonal() * 0.28
	var mid: Vector2 = (from + to) * 0.5 + bulge
	var out := PackedVector2Array()
	for k in 21:
		var t: float = k / 20.0
		out.append(from.lerp(mid, t).lerp(mid.lerp(to, t), t))
	return out
