class_name UnitMarks
extends Node2D

## 战斗时单位身上的标记：点中的单位（射程、正在打谁、驻守的防区）、按数字键找到的一组人、驻守单位头上的"守"字。

const PICK_COLOR: Color = Color("fff3c4")
const GROUP_COLOR: Color = Color("6fd0ff")
const GUARD_COLOR: Color = Color("8fb8ff")

## 点中的单位，-1 = 没有
var picked: int = -1
## 正在突出显示的一组人
var group: PackedInt32Array = PackedInt32Array()

var _sim: BattleSim
var _pos: PackedVector2Array
var _pixel: PackedVector2Array
var _hex_size: float = 16.0
var _text: MapText = MapText.new()


func setup(sim: BattleSim, pos: PackedVector2Array, pixel: PackedVector2Array, hex_size: float) -> void:
	_sim = sim
	_pos = pos
	_pixel = pixel
	_hex_size = hex_size
	picked = -1
	group = PackedInt32Array()
	queue_redraw()


func _draw() -> void:
	if _sim == null:
		return
	var zoom: float = MapText.zoom_of(self)
	var st: BattleState = _sim.st
	var step: float = _hex_size * Hex.SQRT3
	for i in st.unit_count:
		if st.mode[i] == BattleState.MODE_GUARD and st.alive[i] == 1:
			_text.draw(self, "守", _pos[i] + Vector2(_hex_size, _hex_size) * 0.62, clampi(roundi(9.0 * zoom), 9, 15), GUARD_COLOR, zoom)
	for i in group:
		if st.alive[i] == 1:
			draw_arc(_pos[i], _hex_size * 1.2, 0.0, TAU, 28, GROUP_COLOR, 2.5 / zoom, true)
	if picked < 0 or st.alive[picked] == 0:
		return
	var at: Vector2 = _pos[picked]
	if st.mode[picked] == BattleState.MODE_GUARD:
		draw_arc(_pixel[st.home[picked]], (st.guard_radius[picked] + 0.5) * step, 0.0, TAU, 48, Color(GUARD_COLOR, 0.8), 1.5 / zoom, true)
	draw_arc(at, (st.attack_range[picked] + 0.5) * step, 0.0, TAU, 48, Color(PICK_COLOR, 0.45), 1.5 / zoom, true)
	var t: int = st.target[picked]
	if t >= 0:
		draw_line(at, _pos[t], Color(PICK_COLOR, 0.8), 2.0 / zoom, true)
		draw_arc(_pos[t], _hex_size * 1.05, 0.0, TAU, 28, Color("ff7a66"), 2.0 / zoom, true)
	draw_arc(at, _hex_size * 1.3, 0.0, TAU, 32, PICK_COLOR, 3.0 / zoom, true)
