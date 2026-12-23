class_name CastLayer
extends Node2D

## 施法表现层：功法名飘字、施法者到目标的连线、连携的金线、单位头上的状态字。
## 只读 BattleSim 的事件缓冲和状态；字号按屏幕像素算，缩放镜头时始终看得清。
## 需要的数值都通过 setup() 传进来，不反向引用 BattleView。

const POPUP_SECONDS: float = 1.1
const LINE_SECONDS: float = 0.35
const COMBO_SECONDS: float = 0.9
const MAX_POPUPS: int = 40
const MAX_LINES: int = 160
const MAX_BUFF_GLYPHS: int = 3

const ALLY_COLOR: Color = Color("ffe9a8")
const ENEMY_COLOR: Color = Color("ff9d8a")
const COMBO_COLOR: Color = Color("ffc933")
const FAIL_COLOR: Color = Color("b9b2a6")
const OUTLINE_COLOR: Color = Color("1a1714")

var _sim: BattleSim
## 每个单位当前画在哪（BattleView 每帧更新，阵亡后停在最后的位置）
var _pos: PackedVector2Array
var _unit_size: float = 25.0
var _now: float = 0.0
## 读到事件缓冲的哪一条了
var _seq: int = 0
## 每条：[文字, 单位, 颜色, 开始时间, 往上错开几行]
var _popups: Array[Array] = []
## 每条：[起点单位, 终点单位, 颜色, 开始时间, 持续多久, 线宽]
var _lines: Array[Array] = []
## 字体必须由节点持有，见 GlyphPainter
var _font: SystemFont = SystemFont.new()


func _init() -> void:
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	_font.font_weight = 700


func setup(sim: BattleSim, pos: PackedVector2Array, unit_size: float) -> void:
	_sim = sim
	_pos = pos
	_unit_size = unit_size
	_seq = 0
	_popups.clear()
	_lines.clear()
	queue_redraw()


func refresh(render_time: float) -> void:
	_now = render_time
	_read_events()
	_popups = _popups.filter(func(p: Array) -> bool: return _now - p[3] < POPUP_SECONDS)
	_lines = _lines.filter(func(l: Array) -> bool: return _now - l[3] < l[4])
	queue_redraw()


func _read_events() -> void:
	var ev: BattleEvents = _sim.events
	# 落后太多（比如切到后台再回来）时，被覆盖的就不补了
	_seq = maxi(_seq, ev.seq - BattleEvents.CAPACITY)
	while _seq < ev.seq:
		var k: int = _seq % BattleEvents.CAPACITY
		_seq += 1
		var a: int = ev.a[k]
		var b: int = ev.b[k]
		var color: Color = ALLY_COLOR if _sim.st.team[a] == BattleState.TEAM_ALLY else ENEMY_COLOR
		match ev.type[k]:
			BattleEvents.Type.CAST:
				_popup(_sim.skills.defs[ev.skill[k]].name, a, color, ev.time[k], 0)
			BattleEvents.Type.COMBO:
				_popup("连携", a, COMBO_COLOR, ev.time[k], 1)
				_line(a, b, COMBO_COLOR, ev.time[k], COMBO_SECONDS, 4.0)
			BattleEvents.Type.HIT:
				if a != b:
					_line(a, b, color, ev.time[k], LINE_SECONDS, 2.0)
			BattleEvents.Type.FAIL:
				_popup("打断", a, FAIL_COLOR, ev.time[k], 0)


func _popup(text: String, unit: int, color: Color, born: float, row: int) -> void:
	if _popups.size() >= MAX_POPUPS:
		_popups.pop_front()
	_popups.append([text, unit, color, born, row])


func _line(from: int, to: int, color: Color, born: float, seconds: float, width: float) -> void:
	if _lines.size() >= MAX_LINES:
		_lines.pop_front()
	_lines.append([from, to, color, born, seconds, width])


func _draw() -> void:
	if _sim == null:
		return
	var zoom: float = maxf(0.05, get_global_transform_with_canvas().get_scale().x)
	for l in _lines:
		var color: Color = l[2]
		color.a = 1.0 - (_now - l[3]) / l[4]
		draw_line(_pos[l[0]], _pos[l[1]], color, l[5] / zoom, true)
	_draw_buff_glyphs(zoom)
	for p in _popups:
		var t: float = clampf((_now - p[3]) / POPUP_SECONDS, 0.0, 1.0)
		var size: int = 17
		var at: Vector2 = _pos[p[1]] - Vector2(0.0, _unit_size * 1.0 + (10.0 + 22.0 * t + 19.0 * p[4]) / zoom)
		var color: Color = p[2]
		color.a = 1.0 - maxf(0.0, t - 0.6) / 0.4
		_text(p[0], at, size, color, zoom)


## 头上的状态字，每个单位最多 3 个
func _draw_buff_glyphs(zoom: float) -> void:
	var st: BattleState = _sim.st
	var buffs: BattleBuffs = _sim.buffs
	var size: int = clampi(roundi(8.0 * zoom), 9, 16)
	for i in st.unit_count:
		var b: int = st.buff_head[i]
		if b < 0 or st.alive[i] == 0:
			continue
		var at: Vector2 = _pos[i] - Vector2(0.0, _unit_size * 0.95)
		var shown: int = 0
		while b >= 0 and shown < MAX_BUFF_GLYPHS:
			var d: BuffDef = buffs.def[b]
			if d.glyph != "":
				_text(d.glyph, at + Vector2((shown - 0.5) * (size + 2) / zoom, 0.0), size, d.color, zoom)
				shown += 1
			b = buffs.next[b]


## 以 at 为中心写字，size 是屏幕像素
func _text(text: String, at: Vector2, size: int, color: Color, zoom: float) -> void:
	draw_set_transform(at, 0.0, Vector2.ONE / zoom)
	var width: float = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var origin := Vector2(-width * 0.5, size * 0.35)
	draw_string_outline(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(OUTLINE_COLOR, color.a))
	draw_string(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	draw_set_transform(Vector2.ZERO)
