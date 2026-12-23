class_name LevelDef
extends RefCounted

## 门派的一级：上阵上限、升到这一级的累计经验、商店的星级概率（设计文档 4.4、4.6）。

var unit_cap: int = 10
var xp: int = 0
## 1～5 星的概率，下标 0 是 1 星
var star_odds: PackedFloat64Array = PackedFloat64Array()
