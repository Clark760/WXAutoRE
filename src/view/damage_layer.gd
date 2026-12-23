class_name DamageLayer
extends Node2D

## 伤害数字（设计文档 9.5）：同一个单位 0.45 秒内挨的打合成一个数。只读 BattleStats 的累计数字，不占事件缓冲。
## 暴击和功法用大字，优先显示；普攻的小数字只在镜头拉近时才出，不然两百人满屏都是数字。

const MERGE_SECONDS: float = 0.45
const LIFE_SECONDS: float = 0.85
const MAX_NUMBERS: int = 70
## 镜头放大到这么多倍，才显示普攻的小数字
const DETAIL_ZOOM: float = 1.35

const CRIT_COLOR: Color = Color("ff9a3c")
const SKILL_COLOR: Color = Color("ffe08a")
const PLAIN_COLOR: Color = Color("efe6d6")
const OURS_COLOR: Color = Color("ff8b7e")
const HEAL_COLOR: Color = Color("86e0a3")

var _sim: BattleSim
var _pos: PackedVector2Array
var _unit_size: float = 25.0
var _now: float = 0.0
## 每个单位已经显示到多少了、下一次最早什么时候再显示
var _shown_taken: PackedFloat32Array = PackedFloat32Array()
var _shown_heal: PackedFloat32Array = PackedFloat32Array()
var _next_at: PackedFloat32Array = PackedFloat32Array()
## 每条：[文字, 位置, 字号, 颜色, 开始时间, 重不重要]
var _numbers: Array[Array] = []
var _text: MapText = MapText.new()


## pos 和 CastLayer 用同一个数组：每个单位当前画在哪
func setup(sim: BattleSim, pos: PackedVector2Array, unit_size: float) -> void:
	_sim = sim
	_pos = pos
	_unit_size = unit_size
	_numbers.clear()
	# 回放是从半路开始看的：前面已经发生的不补
	_shown_taken = sim.stats.taken.duplicate()
	_shown_heal = sim.stats.got_heal.duplicate()
	_next_at.resize(sim.st.unit_count)
	_next_at.fill(0.0)
	queue_redraw()


func refresh(render_time: float) -> void:
	_now = render_time
	if visible:
		_collect()
	_numbers = _numbers.filter(func(n: Array) -> bool: return _now - n[4] < LIFE_SECONDS)
	queue_redraw()


func _collect() -> void:
	var stats: BattleStats = _sim.stats
	var taken: PackedFloat32Array = stats.taken
	var healed: PackedFloat32Array = stats.got_heal
	var st: BattleState = _sim.st
	var detail: bool = MapText.zoom_of(self) >= DETAIL_ZOOM
	for i in st.unit_count:
		if (taken[i] == _shown_taken[i] and healed[i] == _shown_heal[i]) or _now < _next_at[i]:
			continue
		var since: float = _next_at[i] - MERGE_SECONDS
		_next_at[i] = _now + MERGE_SECONDS
		var damage: int = roundi(taken[i] - _shown_taken[i])
		var heal: int = roundi(healed[i] - _shown_heal[i])
		_shown_taken[i] = taken[i]
		_shown_heal[i] = healed[i]
		if damage > 0:
			var ours: bool = st.team[i] == BattleState.TEAM_ALLY
			if stats.crit_at[i] > since:
				_push(i, str(damage), 18, OURS_COLOR if ours else CRIT_COLOR, detail or not ours)
			elif stats.skill_at[i] > since:
				_push(i, str(damage), 16, OURS_COLOR if ours else SKILL_COLOR, true)
			elif detail:
				_push(i, str(damage), 13, OURS_COLOR if ours else PLAIN_COLOR, false)
		if heal > 0:
			_push(i, "+%d" % heal, 15, HEAL_COLOR, true, 1)


func _push(i: int, text: String, size: int, color: Color, important: bool, row: int = 0) -> void:
	if _numbers.size() >= MAX_NUMBERS:
		if not important:
			return
		# 满了就挤掉最早的一个小数字；全是大数字时挤掉最早的
		var old: int = 0
		for k in _numbers.size():
			if not _numbers[k][5]:
				old = k
				break
		_numbers.remove_at(old)
	# 按单位错开一点，挨在一起的人数字不会叠成一团
	var offset := Vector2(((i * 7) % 5 - 2) * 3.0, -_unit_size * (0.35 + 0.5 * row))
	_numbers.append([text, _pos[i] + offset, size, color, _now, important])


func _draw() -> void:
	if _sim == null:
		return
	var zoom: float = MapText.zoom_of(self)
	for n in _numbers:
		var t: float = clampf((_now - n[4]) / LIFE_SECONDS, 0.0, 1.0)
		var color: Color = n[3]
		color.a = 1.0 - maxf(0.0, t - 0.55) / 0.45
		_text.draw(self, n[0], n[1] - Vector2(0.0, 20.0 * t / zoom), n[2], color, zoom)
