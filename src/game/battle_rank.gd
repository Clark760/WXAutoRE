class_name BattleRank
extends RefCounted

## 战报排行（设计文档 4.8）：按单位种类汇总。侠客全局唯一，所以一个侠客一行；弟子和普通敌人一种一行。

enum By { DAMAGE, HEAL, TAKEN }


## 一行：def、count 几个人、alive 还剩几个、value 数值、share 占全队的比例、kills 打倒几个、
## parts 数值的来源 [[功法名或"普攻", 数值], ……]，从多到少（承伤没有来源）。
class Row:
	extends RefCounted
	var def: UnitDef
	var count: int = 0
	var alive: int = 0
	var value: float = 0.0
	var share: float = 0.0
	var kills: int = 0
	var parts: Array = []


## 从高到低，数值是 0 的不列
static func rows(sim: BattleSim, team: int, by: int) -> Array:
	var st: BattleState = sim.st
	var stats: BattleStats = sim.stats
	var values: PackedFloat32Array = [stats.dealt, stats.healed, stats.taken][by]
	var found: Dictionary = {}
	var total: float = 0.0
	for i in st.unit_count:
		if st.team[i] != team:
			continue
		var d: UnitDef = st.unit_def(i)
		if not found.has(d):
			found[d] = Row.new()
			found[d].def = d
		var row: Row = found[d]
		row.count += 1
		row.alive += st.alive[i]
		row.value += values[i]
		row.kills += stats.kills[i]
		total += values[i]
	if by != By.TAKEN:
		_add_parts(sim, team, stats.skill_damage if by == By.DAMAGE else stats.skill_heal, found)
	var out: Array = found.values().filter(func(r: Row) -> bool: return r.value >= 0.5)
	for r: Row in out:
		r.share = r.value / total
	out.sort_custom(func(a: Row, b: Row) -> bool: return a.value > b.value if a.value != b.value else a.def.id < b.def.id)
	return out


static func _add_parts(sim: BattleSim, team: int, per_skill: PackedFloat32Array, found: Dictionary) -> void:
	var by_skill: Dictionary = {}
	for k in per_skill.size():
		var o: int = sim.skills.owner[k]
		if sim.st.team[o] == team and per_skill[k] > 0.0:
			var key: Array = [sim.st.unit_def(o), sim.skills.defs[k]]
			by_skill[key] = by_skill.get(key, 0.0) + per_skill[k]
	for key in by_skill:
		(found[key[0]] as Row).parts.append([key[1].name, by_skill[key]])
	for r: Row in found.values():
		var rest: float = r.value
		for p in r.parts:
			rest -= p[1]
		# 剩下的就是普攻；浮点误差留下的零头不算
		if rest > maxf(0.5, r.value * 0.001):
			r.parts.append(["普攻", rest])
		r.parts.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
