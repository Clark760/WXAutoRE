class_name BreachReplay
extends RefCounted

## 失败回放（设计文档 6.7）：战斗是确定性的，所以不存录像，按同样的布阵和种子重新算一遍。
## 先快进到破门前 SECONDS 秒（分到多个画面帧里算，不卡），再由界面照常播放；一路记下破门那个敌人的脚印。

const SECONDS: float = 5.0
## 离多近算"从身边经过"
const PASS_RADIUS: int = 3

var sim: BattleSim
var breacher: int = -1
## 破门的敌人走过的格子，按先后
var route: PackedInt32Array = PackedInt32Array()

var _start_tick: int = 0
## 它从哪些我方单位身边经过
var _passed: Dictionary = {}


func _init(run: RunState, finished: BattleSim) -> void:
	breacher = finished.breach_unit
	_start_tick = finished.tick_index - roundi(SECONDS / BattleSim.TICK)
	sim = run.build_battle()


## 快进，最多花 budget_ms 毫秒；返回 true 表示已经到了可以开始播放的时刻
func warm_up(budget_ms: float) -> bool:
	var until: int = Time.get_ticks_usec() + int(budget_ms * 1000.0)
	while sim.tick_index < _start_tick and sim.is_running():
		sim.tick()
		record()
		if Time.get_ticks_usec() >= until:
			break
	return sim.tick_index >= _start_tick or not sim.is_running()


## 每个逻辑帧之后调用一次
func record() -> void:
	if breacher < 0:
		return
	var st: BattleState = sim.st
	var c: int = st.cell[breacher]
	if route.is_empty() or route[-1] != c:
		route.append(c)
	for i in st.unit_count:
		if st.alive[i] == 1 and st.team[i] == BattleState.TEAM_ALLY and sim.map.distance(c, st.cell[i]) <= PASS_RADIUS:
			_passed[i] = true


func passed_count() -> int:
	return _passed.size()
