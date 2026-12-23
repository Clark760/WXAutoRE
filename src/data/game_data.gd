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

## 状态标签、技能标签各自已经用掉的位数（TagDef.finish 用）
var _tag_bits: Dictionary = {}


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


func buff(id: String) -> BuffDef:
	return table("buffs").get(id)


func skill(id: String) -> SkillDef:
	return table("skills").get(id)


func manual(id: String) -> ManualDef:
	return table("manuals").get(id)


func sect(id: String) -> SectDef:
	return table("sects").get(id)


func chapter(id: String) -> ChapterDef:
	return table("chapters").get(id)


func economy() -> EconomyDef:
	return singles.get("economy")


func next_tag_bit(kind: String) -> int:
	var bit: int = _tag_bits.get(kind, 0)
	_tag_bits[kind] = bit + 1
	return bit


func formulas() -> FormulasDef:
	return singles.get("formulas")


## 按 id 排序的调试场景
func scenarios_sorted() -> Array:
	return sorted("scenarios")


## 某个类型的全部记录，按 id 排序：结果和加载顺序无关，需要稳定顺序的地方（卡池、列表）都用它
func sorted(type_id: String) -> Array:
	var ids: Array = table(type_id).keys()
	ids.sort()
	return ids.map(func(id: String) -> GameDef: return table(type_id)[id])


## 侠客按星级、id 排序
func heroes() -> Array:
	var out: Array = sorted("units").filter(func(d: UnitDef) -> bool: return d.kind == "hero")
	out.sort_custom(func(a: UnitDef, b: UnitDef) -> bool: return a.star < b.star if a.star != b.star else a.id < b.id)
	return out


## 能招的弟子：有门派的在前，按 id 排序
func disciples() -> Array:
	var out: Array = sorted("units").filter(func(d: UnitDef) -> bool: return d.kind == "disciple")
	out.sort_custom(func(a: UnitDef, b: UnitDef) -> bool:
		return a.sect != "" if (a.sect != "") != (b.sect != "") else a.id < b.id)
	return out


func problem_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for p in problems:
		out.append(p.format())
	return out


func enabled_mods() -> Array:
	return mods.filter(func(m: ModInfo) -> bool: return m.enabled)
