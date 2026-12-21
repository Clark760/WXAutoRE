class_name ModInfo
extends RefCounted

## 发现的一个 Mod：文件夹、mod.json 内容、是否本体、加载结果。

var root: String = ""
## 来自 res://mods 的是本体（内置）Mod：它们出错游戏进不去；来自 user://mods 的出错只禁用自己
var builtin: bool = false
var manifest: ModManifest = null
var enabled: bool = true
## 没加载时的原因，如"数据有错"、"依赖的 Mod 没有加载"
var status: String = "已加载"
## Array of LoadProblem
var problems: Array = []


func id() -> String:
	return manifest.id if manifest != null else root.get_file()


func display_name() -> String:
	return manifest.name if manifest != null else root.get_file()


func disable(reason: String, p_problems: Array = []) -> void:
	enabled = false
	status = reason
	problems.append_array(p_problems)
