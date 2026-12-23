class_name SectLinks
extends RefCounted

## 门派联动（设计文档 5.2、D-021）：按全局上阵的本门侠客数算，不分路；弟子不计数，但能吃到加成。

## 上阵单位里每个门派有几个侠客：SectDef → 人数。defs：上阵的 UnitDef（可以重复）
static func count(defs: Array) -> Dictionary:
	var out: Dictionary = {}
	for d: UnitDef in defs:
		if d.kind == "hero" and d.sect_def != null:
			out[d.sect_def] = int(out.get(d.sect_def, 0)) + 1
	return out


## 已经达到的各档，人数从少到多
static func active(sect: SectDef, heroes: int) -> Array:
	return sect.bonuses.filter(func(b: SectBonusDef) -> bool: return heroes >= b.heroes)
