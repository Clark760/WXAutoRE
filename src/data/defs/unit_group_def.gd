class_name UnitGroupDef
extends GameDef

## 关卡里的一组敌人、阵容里的一组我方单位：哪种单位、几个、放在哪块区域、学了哪本秘籍。

var unit: String = ""
var count: int = 1
## 出生区 / 部署区的编号（从左到右 0、1、2…）；-1 表示在所有区域里平均分
var area: int = -1
## 侠客学的秘籍，只有阵容里能写
var manual: String = ""
## finish 之后填好；写了 manual 时是学过以后的那份
var unit_def: UnitDef = null


static func total(groups: Array) -> int:
	var n: int = 0
	for g in groups:
		n += g.count
	return n


## 检查一组配置能不能放进地图的若干区域：区域编号有效、指定区域放得下、总数放得下。
## list_key：报错用的字段名；item_paths：报错路径要不要带上第几项（list_key[k].area）。
static func check_areas(groups: Array, areas: Array, all_cells: int, list_key: String, area_name: String,
		ctx: LoadContext, prefix: String = "", item_paths: bool = true) -> void:
	var per_area: Dictionary = {}
	for k in groups.size():
		var g = groups[k]
		if g.area >= areas.size():
			var path: String = "%s[%d].area" % [list_key, k] if item_paths else list_key
			ctx.error(path, prefix + "地图只有 %d 块%s（编号 0～%d），没有第 %d 块" % [
				areas.size(), area_name, areas.size() - 1, g.area])
		elif g.area >= 0:
			per_area[g.area] = int(per_area.get(g.area, 0)) + g.count
	for a in per_area:
		var size: int = (areas[a] as PackedInt32Array).size()
		if per_area[a] > size:
			ctx.error(list_key, prefix + "第 %d 块%s只有 %d 格，指定放进去的有 %d 个" % [a, area_name, size, per_area[a]])
	var n: int = total(groups)
	if n > all_cells:
		ctx.error(list_key, prefix + "%s一共只有 %d 格，放不下 %d 个单位" % [area_name, all_cells, n])
