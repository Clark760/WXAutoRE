class_name BattleLog
extends RefCounted

## 战斗日志（设计文档 4.8）：把战斗事件写成一条条人看得懂的话。
## 只写侠客、精英、首领的功法和生死；普通单位倒下按路、每 2 秒合成一条，不然两百人能刷出几百行。
## 界面每个画面帧调用一次 update()，自己按 entries 里新增的部分显示。

enum Kind { SKILL, COMBO, FALL, GATE }

const MERGE_SECONDS: float = 2.0
## 同一路的告急至少隔这么久再报一次
const GATE_AGAIN: float = 6.0


class Entry:
	extends RefCounted
	var time: float = 0.0
	var kind: int = Kind.SKILL
	## 对我方是好事 1、坏事 -1、说不上 0（界面按它上色）
	var mood: int = 0
	var text: String = ""
	## 说的是哪个单位，-1 = 没有
	var unit: int = -1


var entries: Array = []

var _sim: BattleSim
var _seq: int = 0
## 这 2 秒里各路倒下的普通单位：[敌人数, 我方人数]
var _fallen: Array = []
var _merge_until: float = 0.0
var _warned_at: PackedFloat32Array = PackedFloat32Array()
var _ended: bool = false


func _init(sim: BattleSim) -> void:
	_sim = sim
	_warned_at.resize(sim.map.lane_names.size())
	_warned_at.fill(-GATE_AGAIN)
	_reset_fallen()


func update(lanes: LaneStatus) -> void:
	if _ended:
		return
	var ev: BattleEvents = _sim.events
	_seq = maxi(_seq, ev.seq - BattleEvents.CAPACITY)
	while _seq < ev.seq:
		_read(ev, _seq % BattleEvents.CAPACITY)
		_seq += 1
	if _sim.time >= _merge_until:
		_flush_fallen()
	for lane in lanes.nearest.size():
		if lanes.is_danger(lane) and _sim.time - _warned_at[lane] >= GATE_AGAIN:
			_warned_at[lane] = _sim.time
			_add(Kind.GATE, -1, "%s告急：%s离城门只剩 %d 步" % [_lane_name(lane), _name(lanes.front[lane]), lanes.nearest[lane]],
					lanes.front[lane])
	if not _sim.is_running():
		_ended = true
		_flush_fallen()
		match _sim.outcome:
			BattleSim.Outcome.WIN:
				_add(Kind.GATE, 1, "敌人全灭，守住了")
			BattleSim.Outcome.LOSS_BREACH:
				var b: int = _sim.breach_unit
				_add(Kind.GATE, -1, "%s从%s踏上了城门" % [_name(b), _lane_name(_sim.map.lane_of[_sim.st.cell[b]])], b)
			BattleSim.Outcome.LOSS_DEADLOCK:
				_add(Kind.GATE, -1, "打了 %d 秒还没分出胜负，按失守算" % int(BattleSim.DEADLOCK_SECONDS))


func _read(ev: BattleEvents, k: int) -> void:
	var a: int = ev.a[k]
	var b: int = ev.b[k]
	var now: float = ev.time[k]
	var ours: bool = _sim.st.team[a] == BattleState.TEAM_ALLY
	if ev.type[k] == BattleEvents.Type.DEATH:
		_read_death(a, b, ev.skill[k], now)
		return
	if (_sim.st.flags[a] & BattleState.FLAG_HERO) == 0:
		return
	match ev.type[k]:
		BattleEvents.Type.CAST:
			var one: bool = ev.count[k] == 1 and b != a
			var parts := PackedStringArray(["%s%s放出「%s」" % [_name(a), "对%s" % _name(b) if one else "", _skill_name(ev.skill[k])]])
			if ev.count[k] > 1:
				parts.append("作用到 %d 人" % ev.count[k])
			if ev.damage[k] >= 0.5:
				parts.append("伤害 %d" % roundi(ev.damage[k]))
			if ev.heal[k] >= 0.5:
				parts.append("治疗 %d" % roundi(ev.heal[k]))
			_add(Kind.SKILL, 0 if ours else -1, "，".join(parts), a, now)
		BattleEvents.Type.COMBO:
			var text: String = "连携：%s接上%s，使出「%s」" % [_name(a), _name(b), _skill_name(ev.skill[k])]
			# 没有施法时间的，放出来那一条就在前面：合成一条，把打了多少接在后面
			var last: Entry = entries[-1] if not entries.is_empty() else null
			if last != null and last.kind == Kind.SKILL and last.unit == a and is_equal_approx(last.time, now):
				entries.pop_back()
				var comma: int = last.text.find("，")
				text += last.text.substr(comma) if comma >= 0 else ""
			_add(Kind.COMBO, 1, text, a, now)
		BattleEvents.Type.FAIL:
			_add(Kind.SKILL, -1 if ours else 0, "%s的「%s」没放成" % [_name(a), _skill_name(ev.skill[k])], a, now)


func _read_death(i: int, killer: int, skill: int, now: float) -> void:
	var st: BattleState = _sim.st
	var ours: bool = st.team[i] == BattleState.TEAM_ALLY
	if (st.flags[i] & BattleState.FLAG_HERO) == 0:
		var lane: int = _sim.map.lane_of[st.cell[i]]
		if lane >= 0:
			_fallen[lane][1 if ours else 0] += 1
			if _merge_until == INF:
				_merge_until = now + MERGE_SECONDS
		return
	var how: String = ""
	if killer >= 0 and st.team[killer] != st.team[i]:
		how = "，被%s%s打倒" % [_name(killer), "用「%s」" % _skill_name(skill) if skill >= 0 else ""]
	_add(Kind.FALL, -1 if ours else 1, "%s倒下了%s" % [_name(i), how], i, now)


func _reset_fallen() -> void:
	_merge_until = INF
	_fallen = []
	for lane in _sim.map.lane_names.size():
		_fallen.append([0, 0])


func _flush_fallen() -> void:
	for lane in _fallen.size():
		if _fallen[lane][0] > 0:
			_add(Kind.FALL, 1, "%s打倒 %d 个敌人" % [_lane_name(lane), _fallen[lane][0]])
		if _fallen[lane][1] > 0:
			_add(Kind.FALL, -1, "%s倒下 %d 个弟子" % [_lane_name(lane), _fallen[lane][1]])
	_reset_fallen()


func _add(kind: int, mood: int, text: String, unit: int = -1, now: float = -1.0) -> void:
	var e := Entry.new()
	e.time = now if now >= 0.0 else _sim.time
	e.kind = kind
	e.mood = mood
	e.text = text
	e.unit = unit
	entries.append(e)


func _name(i: int) -> String:
	return _sim.st.unit_def(i).name if i >= 0 else "敌人"


func _skill_name(k: int) -> String:
	return _sim.skills.defs[k].name


func _lane_name(lane: int) -> String:
	return _sim.map.lane_names[lane] if lane >= 0 else "阵中"
