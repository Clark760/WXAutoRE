class_name VariantSet
extends RefCounted

## 一组"先写类型名、参数随类型变"的声明，例如全部目标选择器。
## 加载校验、自动生成的文档都读这里（设计文档 8.3）。

var title: String = ""
var description: String = ""
## 对象里写类型名的键，如 "selector"、"op"
var type_key: String = ""
## 解析成哪个类。所有类型共用一个扁平的类：code 是编号，type_name 是名字，其余是各类型参数的并集
var def_script: Script
var variants: Array = []


func _init(p_title: String = "", p_type_key: String = "", p_script: Script = null, p_description: String = "") -> void:
	title = p_title
	type_key = p_type_key
	def_script = p_script
	description = p_description


func add(name: String, code: int, text: String, fields: Array, example: Dictionary) -> VariantSet:
	var v := VariantSpec.new()
	v.name = name
	v.code = code
	v.description = text
	v.fields = fields
	v.example = example
	variants.append(v)
	return self


func find(name: String) -> VariantSpec:
	for v in variants:
		if v.name == name:
			return v
	return null


func names() -> PackedStringArray:
	var out := PackedStringArray()
	for v in variants:
		out.append(v.name)
	return out
