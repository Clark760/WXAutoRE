class_name OwnedUnit
extends RefCounted

## 玩家手里的一个单位：侠客，或者一队弟子里的一个人。

var def: UnitDef
## 部署在哪一格，-1 = 没上阵
var cell: int = -1
## 弟子属于哪一队；侠客是 -1
var squad: int = -1


func _init(p_def: UnitDef = null, p_squad: int = -1) -> void:
	def = p_def
	squad = p_squad


func is_deployed() -> bool:
	return cell >= 0
