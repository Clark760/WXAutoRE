class_name DefSchema
extends RefCounted

## 一种数据的结构：放在哪个目录、由哪些字段组成、解析成哪个 Def 类。
## 例：type_id = "units" → 读取每个 Mod 的 data/units/*.json，每条记录解析成一个 UnitDef。

var type_id: String = ""
var title: String = ""
var description: String = ""
## 解析出来的对象类型（脚本），必须能无参数 new()
var def_script: Script
var fields: Array = []
## 单个对象（如 formulas.json）：各 Mod 按字段合并，后加载的覆盖同名字段
var single: bool = false
## 只给开发和压测用的数据（文档里单独标出）
var dev_only: bool = false
## 列表项（如关卡里的一条敌人配置）：没有 id
var has_id: bool = true


func _init(p_type_id: String = "", p_title: String = "", p_script: Script = null, p_description: String = "") -> void:
	type_id = p_type_id
	title = p_title
	def_script = p_script
	description = p_description


func add(f: FieldSpec) -> DefSchema:
	fields.append(f)
	return self


func field(key: String) -> FieldSpec:
	for f in fields:
		if f.key == key:
			return f
	return null
