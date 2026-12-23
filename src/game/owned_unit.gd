class_name OwnedUnit
extends RefCounted

## 玩家手里的一个单位：侠客，或者一队弟子里的一个人。

const NO_SPOT: Vector2i = Vector2i(1 << 20, 0)

var def: UnitDef
## 学的秘籍，null = 没有。只有侠客有
var manual: ManualDef = null:
	set(m):
		manual = m
		learned = m.applied(def) if m != null else def
## 学了秘籍以后的定义，没有秘籍时就是 def：功法、搭配、战斗都看它
var learned: UnitDef
## 部署在哪一格，-1 = 没上阵
var cell: int = -1
## 弟子属于哪一队；侠客是 -1
var squad: int = -1
## 编在第几组（1～9），0 = 没有编组
var group: int = 0
## 行为模式（设计文档 6.5）：true = 驻守，只在部署格周围迎敌；false = 迎击，主动找敌人
var guard: bool = false
## 最近一次站在哪（轴向坐标），下阵、换关以后还留着：整组再拖上场时照着它保持队形
var spot: Vector2i = NO_SPOT


func _init(p_def: UnitDef = null, p_squad: int = -1) -> void:
	def = p_def
	learned = p_def
	squad = p_squad


func is_deployed() -> bool:
	return cell >= 0
