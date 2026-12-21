class_name LoadContext
extends RefCounted

## 解析和检查数据时的"当前位置"：正在处理哪个 Mod、哪个文件、第几条记录。报错都通过它记到 LoadReport。

var report: LoadReport
var mod_id: String = ""
var file: String = ""
var index: int = -1
var record_id: String = ""
## 单个对象类型（如 formulas.json）由多个 Mod 按字段合并：顶层键 → [mod_id, 文件]，报错归到改了那个键的 Mod
var key_sources: Dictionary = {}


func _init(p_report: LoadReport = null) -> void:
	report = p_report if p_report != null else LoadReport.new()


func at(p_mod: String, p_file: String, p_index: int = -1, p_id: String = "") -> LoadContext:
	mod_id = p_mod
	file = p_file
	index = p_index
	record_id = p_id
	key_sources = {}
	return self


func error(path: String, message: String) -> void:
	var m: String = mod_id
	var f: String = file
	if not key_sources.is_empty() and path != "":
		var top: String = path.get_slice(".", 0).get_slice("[", 0)
		if key_sources.has(top):
			m = key_sources[top][0]
			f = key_sources[top][1]
	report.add(LoadProblem.new(m, f, index, record_id, path, message))
