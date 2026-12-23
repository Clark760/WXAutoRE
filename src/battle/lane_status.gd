class_name LaneStatus
extends RefCounted

## 每一路的战况：双方各剩多少人、最靠前的敌人离城门还有几步（设计文档 6.7 的城门预警）。
## 只读 BattleSim，界面隔一小会儿调用一次 update()。

## 敌人离城门不到这么多步就预警
const WARN_STEPS: int = 5
const NONE: int = 1 << 20

var enemies: PackedInt32Array = PackedInt32Array()
var allies: PackedInt32Array = PackedInt32Array()
## 最靠前的敌人离城门的步数，没有敌人是 NONE
var nearest: PackedInt32Array = PackedInt32Array()
## 最靠前的那个敌人，没有是 -1（画中画跟着它）
var front: PackedInt32Array = PackedInt32Array()


func update(sim: BattleSim) -> void:
	var lanes: int = sim.map.lane_names.size()
	for list: PackedInt32Array in [enemies, allies, nearest, front]:
		list.resize(lanes)
	enemies.fill(0)
	allies.fill(0)
	nearest.fill(NONE)
	front.fill(-1)
	var st: BattleState = sim.st
	for i in st.unit_count:
		if st.alive[i] == 0:
			continue
		var c: int = st.cell[i]
		var lane: int = sim.map.lane_of[c]
		if lane < 0:
			continue
		if st.team[i] == BattleState.TEAM_ALLY:
			allies[lane] += 1
		else:
			enemies[lane] += 1
			var steps: int = sim.gate_field.dist[c]
			if steps < nearest[lane]:
				nearest[lane] = steps
				front[lane] = i


func is_danger(lane: int) -> bool:
	return nearest[lane] < WARN_STEPS


func any_danger() -> bool:
	for lane in nearest.size():
		if is_danger(lane):
			return true
	return false
