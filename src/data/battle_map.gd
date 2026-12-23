class_name BattleMap
extends RefCounted

## 解析后的战场地图（设计文档 6.1）。
## 格子用整数下标表示；逻辑层只通过下标、轴向坐标和 Hex.distance 访问格子，看不到偏移坐标。

enum CellType { FLOOR, WALL, SPAWN, DEPLOY, GATE }

var width: int = 0
var height: int = 0
var cell_count: int = 0

var cell_type: PackedByteArray = PackedByteArray()
var cell_q: PackedInt32Array = PackedInt32Array()
var cell_r: PackedInt32Array = PackedInt32Array()

## cell * 6 + 方向 → 邻格下标；越界或墙为 -1。城门格保留（敌人能走），我方另看 walk_ally。
var neighbors: PackedInt32Array = PackedInt32Array()
## 敌人能站的格子：除墙以外全部。
var walk_enemy: PackedByteArray = PackedByteArray()
## 我方能站的格子：既不是墙也不是城门。
var walk_ally: PackedByteArray = PackedByteArray()

var gate_cells: PackedInt32Array = PackedInt32Array()
var spawn_cells: PackedInt32Array = PackedInt32Array()
var deploy_cells: PackedInt32Array = PackedInt32Array()
## 出生区、部署区按连通块分组，从左到右排序（关卡数据里的 area 编号就是这里的下标）。
var spawn_areas: Array[PackedInt32Array] = []
var deploy_areas: Array[PackedInt32Array] = []

## 一路对应一片连着的城门格，从左到右（设计文档 6.7 的预警、敌情汇总按路算）
var gate_areas: Array[PackedInt32Array] = []
## 每格属于哪一路：离它最近（按走路）的那片城门。墙和走不到城门的格子是 -1
var lane_of: PackedInt32Array = PackedInt32Array()
var lane_names: PackedStringArray = PackedStringArray()

var q_min: int = 0
var q_max: int = 0


## 轴向坐标 → 格子下标；不在地图内返回 -1。
func cell_at(q: int, r: int) -> int:
	if r < 0 or r >= height:
		return -1
	var col: int = q + ((r - (r & 1)) >> 1)
	if col < 0 or col >= width:
		return -1
	return r * width + col


func axial(cell: int) -> Vector2i:
	return Vector2i(cell_q[cell], cell_r[cell])


func distance(a: int, b: int) -> int:
	return Hex.distance_qr(cell_q[a], cell_r[a], cell_q[b], cell_r[b])


## 两格之间的直线上有没有墙（突进用，按六角格直线插值逐格检查）
func line_clear(a: int, b: int) -> bool:
	var n: int = distance(a, b)
	for k in range(1, n):
		var t: float = float(k) / n
		# 加一点偏移，避免正好落在两格边界上时结果来回跳
		var c: Vector2i = Hex.round_axial(lerpf(cell_q[a], cell_q[b], t) + 0.0001, lerpf(cell_r[a], cell_r[b], t) + 0.0002)
		var cell: int = cell_at(c.x, c.y)
		if cell < 0 or cell_type[cell] == CellType.WALL:
			return false
	return true


func to_pixel(cell: int, size: float) -> Vector2:
	return Hex.to_pixel(axial(cell), size)
