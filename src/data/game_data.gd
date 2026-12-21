class_name GameData
extends RefCounted

## 加载完成的全部数据：只读，运行时只用这里的 Def 对象，不再读原始 JSON（设计文档 8.2 第 7 步）。

## type_id → { id → GameDef }
var tables: Dictionary = {}
## 单个对象类型：type_id → GameDef
var singles: Dictionary = {}
## Array of ModInfo，按加载顺序
var mods: Array = []
## 本体数据有错：游戏进不去
var fatal: bool = false
## 需要给人看的全部问题（Array of LoadProblem）：本体的错误、被禁用的 Mod 的错误
var problems: Array = []


func table(type_id: String) -> Dictionary:
	return tables.get(type_id, {})


func unit(id: String) -> UnitDef:
	return table("units").get(id)


func map_def(id: String) -> MapDef:
	return table("maps").get(id)


func stage(id: String) -> StageDef:
	return table("stages").get(id)


func lineup(id: String) -> LineupDef:
	return table("lineups").get(id)


func scenario(id: String) -> ScenarioDef:
	return table("scenarios").get(id)


func tag(id: String) -> TagDef:
	return table("tags").get(id)


func formulas() -> FormulasDef:
	return singles.get("formulas")


## 按 id 排序的调试场景
func scenarios_sorted() -> Array:
	var ids: Array = table("scenarios").keys()
	ids.sort()
	var out: Array = []
	for id in ids:
		out.append(table("scenarios")[id])
	return out


func problem_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for p in problems:
		out.append(p.format())
	return out


func enabled_mods() -> Array:
	return mods.filter(func(m: ModInfo) -> bool: return m.enabled)
