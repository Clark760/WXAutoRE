class_name BattleClock
extends RefCounted

## 把真实时间换成固定步长的逻辑帧：倍速、暂停、一帧最多补几个逻辑帧。
## 正式战斗、失败回放、演示和窗口压测都用它。

const MAX_SUBSTEPS: int = 3
const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
## 保留最近多少个逻辑帧的耗时
const KEEP_MS: int = 100

var speed_index: int = 0
var paused: bool = false
## 额外的快慢，回放时用来放慢
var scale: float = 1.0
var acc: float = 0.0
## 最近 KEEP_MS 个逻辑帧各花了多少毫秒
var tick_ms: PackedFloat64Array = PackedFloat64Array()
## 每个逻辑帧之后调用一次（压测采样、回放记录路线）
var after_tick: Callable


func reset() -> void:
	acc = 0.0
	paused = false
	tick_ms.clear()


func speed() -> float:
	return SPEEDS[speed_index] * scale


func faster(step: int) -> void:
	speed_index = clampi(speed_index + step, 0, SPEEDS.size() - 1)


func advance(sim: BattleSim, delta: float) -> void:
	if paused or not sim.is_running():
		return
	acc += delta * speed()
	var steps: int = 0
	while acc >= BattleSim.TICK and steps < MAX_SUBSTEPS and sim.is_running():
		var t0: int = Time.get_ticks_usec()
		sim.tick()
		tick_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
		if tick_ms.size() > KEEP_MS:
			tick_ms.remove_at(0)
		if after_tick.is_valid():
			after_tick.call()
		acc -= BattleSim.TICK
		steps += 1
	if steps == MAX_SUBSTEPS or not sim.is_running():
		acc = minf(acc, BattleSim.TICK)


## 画面用的时间：逻辑时间 + 还没走完的那一截
func render_time(sim: BattleSim) -> float:
	return sim.time + acc
