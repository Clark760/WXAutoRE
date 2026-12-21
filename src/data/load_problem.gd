class_name LoadProblem
extends RefCounted

## 加载数据时发现的一个问题：出在哪个 Mod、哪个文件、第几条记录、哪个字段。

var mod_id: String = ""
var file: String = ""
## 记录在文件里的序号（从 0 开始）；-1 表示问题不属于某一条记录（比如整个文件格式错）
var record_index: int = -1
var record_id: String = ""
## 字段路径，如 stats.hp、enemies[2].unit
var path: String = ""
var message: String = ""


func _init(p_mod: String = "", p_file: String = "", p_index: int = -1, p_id: String = "",
		p_path: String = "", p_message: String = "") -> void:
	mod_id = p_mod
	file = p_file
	record_index = p_index
	record_id = p_id
	path = p_path
	message = p_message


## 例：[mods/base/data/units/弟子.json] 第 3 条（disciple_x）stats.hp：应当是数字，实际是文本 "abc"
func format() -> String:
	var loc: String = "[%s]" % (file if file != "" else "Mod %s" % mod_id)
	if record_index >= 0:
		loc += " 第 %d 条" % (record_index + 1)
		if record_id != "":
			loc += "（%s）" % record_id
	if path != "":
		loc += path if loc.ends_with("）") else " " + path
	return loc + "：" + message
